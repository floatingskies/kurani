#!/usr/bin/env bash
# Kurani - smoke-iso.sh
# ---------------------------------------------------------------------------
# Smoke test de boot da ISO em QEMU (opcional no CI; precisa de qemu e xorriso).
#   - Extrai kernel e initrd da ISO
#   - Boota com console serial (console=ttyS0) e boot=live ... username=kurani
#   - Espera o marcador KURANI_BOOT_OK (serviço SysVinit kurani-bootcheck)
#   - Falha em Kernel panic, systemd como PID 1 ou timeout
#
# Uso: scripts/smoke-iso.sh [ISO] [timeout_segundos]
# ---------------------------------------------------------------------------
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ISO="${1:-$REPO_ROOT/dist/kurani-amd64.iso}"
TIMEOUT="${2:-300}"

log() { printf '\033[1;34m[kurani-smoke]\033[0m %s\n' "$*"; }
die() { echo "ERRO: $*" >&2; exit 1; }

[ -f "$ISO" ] || die "ISO não encontrada: $ISO"
for t in xorriso qemu-system-x86_64; do
    command -v "$t" >/dev/null 2>&1 || die "'$t' não encontrado."
done

TMP="$(mktemp -d /tmp/kurani-smoke-XXXXXX)"
cleanup() {
    [ -n "${QPID:-}" ] && kill "$QPID" 2>/dev/null || true
    [ -n "${QPID:-}" ] && wait "$QPID" 2>/dev/null || true
    rm -rf "$TMP"
}
trap cleanup EXIT

log "Extraindo kernel/initrd da ISO..."
xorriso -osirrox on -indev "$ISO" \
    -extract /live/vmlinuz "$TMP/vmlinuz" \
    -extract /live/initrd.img "$TMP/initrd.img" >/dev/null 2>&1 \
    || die "Não foi possível extrair kernel/initrd da ISO."

SERIAL="$TMP/serial.log"
ARGS=(
    -m 2048 -smp 2 -display none -no-reboot
    -cdrom "$ISO"
    -kernel "$TMP/vmlinuz" -initrd "$TMP/initrd.img"
    -append "boot=live components username=kurani console=ttyS0,115200n8 nosplash"
    -serial "file:$SERIAL"
    -monitor none
)
if [ -w /dev/kvm ]; then
    log "KVM disponível: usando aceleração."
    ARGS+=(-enable-kvm -cpu host)
else
    log "AVISO: /dev/kvm indisponível; usando emulação TCG (mais lenta)."
fi

log "Iniciando QEMU (timeout ${TIMEOUT}s)..."
qemu-system-x86_64 "${ARGS[@]}" >/dev/null 2>&1 &
QPID=$!

ELAPSED=0
RESULT="timeout"
while [ "$ELAPSED" -lt "$TIMEOUT" ]; do
    sleep 3
    ELAPSED=$((ELAPSED + 3))
    # O console serial pode conter bytes NUL/CR: use -a (texto) para não
    # tratar o log como binário ("binary file matches").
    if grep -aq 'KURANI_FAIL' "$SERIAL" 2>/dev/null; then RESULT="fail-marker"; break; fi
    if grep -aqi 'Kernel panic' "$SERIAL" 2>/dev/null; then RESULT="panic"; break; fi
    if grep -aq 'KURANI_BOOT_OK' "$SERIAL" 2>/dev/null; then RESULT="ok"; break; fi
    if ! kill -0 "$QPID" 2>/dev/null; then RESULT="exited"; break; fi
done

kill "$QPID" 2>/dev/null || true
wait "$QPID" 2>/dev/null || true
QPID=""

log "Resultado: $RESULT após ${ELAPSED}s"
echo "----- serial (últimas 40 linhas) -----"
tail -40 "$SERIAL" 2>/dev/null | tr -d '\000' || true
echo "--------------------------------------"

case "$RESULT" in
    ok)
        MARKER="$(grep -a 'KURANI_BOOT_OK' "$SERIAL" | tr -d '\000\r' | tail -1)"
        echo "$MARKER"
        if echo "$MARKER" | grep -q 'init=init'; then
            log "OK: userspace SysVinit subiu (PID 1 = init) e o marcador de boot foi gravado."
            exit 0
        fi
        die "Boot chegou ao marcador, mas o PID 1 não é o SysVinit: $MARKER"
        ;;
    panic) die "Kernel panic detectado no boot." ;;
    fail-marker) die "Marcador de falha detectado (systemd como PID 1?)." ;;
    exited) die "QEMU encerrou antes do marcador de boot." ;;
    *) die "Timeout: o sistema não chegou ao marcador KURANI_BOOT_OK em ${TIMEOUT}s." ;;
esac
