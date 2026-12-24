#!/usr/bin/env bash
# Kurani (kurani-next) - 03-build-iso.sh
# ---------------------------------------------------------------------------
# Gera a ISO híbrida (BIOS + UEFI) do Kurani (Devuan Excalibur + SysVinit):
#   - Limpeza final rigorosa do chroot antes do SquashFS
#   - SquashFS com zstd nível 19 (máxima compressão)
#   - Copia kernel e initramfs (live-boot) para /live
#   - Cria grub.cfg com as entradas Live (live-config-sysvinit + usuário kurani)
#   - Gera packages.manifest e backports.policy (dentro e fora da ISO)
#   - Empacota com grub-mkrescue (xorriso): híbrida BIOS+UEFI
#   - Gera SHA256SUMS e verifica o limite (2050 MB por padrão)
# ---------------------------------------------------------------------------
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

WORK_DIR="${KURANI_WORK:-/tmp/kurani-build}"
CHROOT_DIR="$WORK_DIR/chroot"
ISO_DIR="$WORK_DIR/iso"
DIST_DIR="${KURANI_DIST:-$REPO_ROOT/dist}"
ISO_NAME="${KURANI_ISO_NAME:-kurani-amd64.iso}"
ISO_PATH="$DIST_DIR/$ISO_NAME"

# Compressão: zstd nível 19 (pode trocar para xz com BCJ x86 se preferir).
SQUASH_COMP="${KURANI_SQUASH_COMP:-zstd}"
ZSTD_LEVEL="${KURANI_ZSTD_LEVEL:-19}"
SQUASH_BLOCK="${KURANI_SQUASH_BLOCK:-1M}"

# Limite duro: 2050 MB (decimal). Alvo: ~1,94 GB.
MAX_ISO_MB="${KURANI_MAX_ISO_MB:-2050}"
MAX_ISO_BYTES=$(( MAX_ISO_MB * 1000000 ))

log() { printf '\033[1;34m[kurani]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[kurani]\033[0m %s\n' "$*"; }
die() { echo "ERRO: $*" >&2; exit 1; }

if [ "$(id -u)" -ne 0 ]; then
    echo "ERRO: execute como root (sudo $0)." >&2
    exit 1
fi
[ -d "$CHROOT_DIR" ] || die "chroot não existe. Rode as etapas 01 e 02 antes."

# Verifica dependências do host.
for tool in mksquashfs grub-mkrescue xorriso sha256sum; do
    command -v "$tool" >/dev/null 2>&1 || \
        die "'$tool' não encontrado no host. Instale: sudo apt-get install squashfs-tools grub-pc-bin grub-efi-amd64-bin xorriso mtools coreutils"
done

# Nada pode estar montado dentro do chroot ao gerar o SquashFS.
for d in "$CHROOT_DIR/proc" "$CHROOT_DIR/sys" "$CHROOT_DIR/dev" "$CHROOT_DIR/dev/pts" "$CHROOT_DIR/run"; do
    if mountpoint -q "$d" 2>/dev/null; then
        die "$d ainda está montado. Desmonte antes de gerar o SquashFS (ou rode make clean)."
    fi
done

# --- Limpeza final antes do mksquashfs (idempotente) ---
log "Limpeza final do chroot antes do SquashFS..."
rm -rf "$CHROOT_DIR"/var/cache/apt/* \
       "$CHROOT_DIR"/var/lib/apt/lists/* \
       "$CHROOT_DIR"/var/cache/debconf/*-old \
       "$CHROOT_DIR"/var/tmp/* \
       "$CHROOT_DIR"/tmp/* \
       "$CHROOT_DIR"/usr/share/man/* \
       "$CHROOT_DIR"/usr/share/info/* \
       "$CHROOT_DIR"/var/log/* 2>/dev/null || true
# Docs: mantém apenas copyright.
if [ -d "$CHROOT_DIR/usr/share/doc" ]; then
    # Mantém apenas o arquivo copyright de cada pacote (sem {} aninhado no find).
    while IFS= read -r docdir; do
        find "$docdir" -mindepth 1 -maxdepth 1 ! -name copyright -exec rm -rf {} +
    done < <(find "$CHROOT_DIR/usr/share/doc" -mindepth 1 -maxdepth 1 -type d)
fi
# Locales de mensagens: só pt_BR, en_US, en/pt e C.
if [ -d "$CHROOT_DIR/usr/share/locale" ]; then
    find "$CHROOT_DIR/usr/share/locale" -mindepth 1 -maxdepth 1 -type d \
        ! -name 'pt_BR' ! -name 'pt' ! -name 'en' ! -name 'en_US' ! -name 'C' \
        -exec rm -rf {} +
fi
rm -f "$CHROOT_DIR/etc/resolv.conf" 2>/dev/null || true

# --- Kernel e initramfs mais recentes ---
VMLINUZ="$(ls -1 "$CHROOT_DIR"/boot/vmlinuz-* 2>/dev/null | sort -V | tail -1 || true)"
INITRD="$(ls -1 "$CHROOT_DIR"/boot/initrd.img-* 2>/dev/null | sort -V | tail -1 || true)"
[ -n "$VMLINUZ" ] && [ -n "$INITRD" ] || \
    die "kernel/initrd não encontrados em $CHROOT_DIR/boot."
log "Kernel: $(basename "$VMLINUZ")"
log "Initrd: $(basename "$INITRD")"

# --- Prepara árvore da ISO ---
rm -rf "$ISO_DIR"
mkdir -p "$ISO_DIR/live" "$ISO_DIR/boot/grub" "$ISO_DIR/.disk" "$DIST_DIR"

# --- Manifest de pacotes instalados (dentro e fora da ISO) ---
log "Gerando packages.manifest..."
chroot "$CHROOT_DIR" dpkg-query -W -f='${Package}\t${Version}\t${Architecture}\n' \
    | LC_ALL=C sort > "$DIST_DIR/packages.manifest"
cp "$DIST_DIR/packages.manifest" "$ISO_DIR/.disk/packages.manifest"
log "Manifest: $(wc -l < "$DIST_DIR/packages.manifest") pacotes."

# --- Política de backports (documentada e verificável) ---
log "Gerando backports.policy..."
{
    echo "# Kurani (kurani-next) - Política de repositórios e backports"
    echo "# Base: Devuan Excalibur (Debian 13 Trixie), SysVinit, sem systemd"
    echo "# Gerado em: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo
    echo "## Pinning (/etc/apt/preferences.d/99-backports) - prioridade 100 (opt-in)"
    cat "$REPO_ROOT/config/apt-preferences"
    echo
    echo "## Repositório de backports (/etc/apt/sources.list.d/excalibur-backports.list)"
    cat "$REPO_ROOT/config/excalibur-backports.list"
    echo
    echo "## Fontes principais (/etc/apt/sources.list)"
    cat "$REPO_ROOT/config/sources.list"
    echo
    echo "## Regras"
    echo "- Nada é instalado do backports por padrão (Pin-Priority: 100)."
    echo "- Instalação sob demanda: apt -t excalibur-backports install <pacote>"
    echo "- Proibido: testing/sid, fontes sem verificação de assinatura, executar scripts baixados direto na shell."
    echo "- Backports é o equivalente Devuan do trixie-backports (Trixie sem systemd)."
} > "$DIST_DIR/backports.policy"
cp "$DIST_DIR/backports.policy" "$ISO_DIR/.disk/backports.policy"

# --- SquashFS ---
log "Gerando SquashFS ($SQUASH_COMP) — isso pode demorar..."
if [ "$SQUASH_COMP" = "zstd" ]; then
    mksquashfs "$CHROOT_DIR" "$ISO_DIR/live/filesystem.squashfs" \
        -comp zstd -Xcompression-level "$ZSTD_LEVEL" \
        -b "$SQUASH_BLOCK" -noappend -no-progress -processors "$(nproc)"
elif [ "$SQUASH_COMP" = "xz" ]; then
    mksquashfs "$CHROOT_DIR" "$ISO_DIR/live/filesystem.squashfs" \
        -comp xz -Xbcj x86 -b "$SQUASH_BLOCK" -noappend -no-progress -processors "$(nproc)"
else
    die "KURANI_SQUASH_COMP inválido: $SQUASH_COMP (use zstd ou xz)"
fi
log "SquashFS: $(du -h "$ISO_DIR/live/filesystem.squashfs" | cut -f1)"

# --- Kernel, initrd e metadados do live-boot ---
cp "$VMLINUZ" "$ISO_DIR/live/vmlinuz"
cp "$INITRD"  "$ISO_DIR/live/initrd.img"
printf 'Kurani 26.12 - Devuan Excalibur (Debian 13) - SysVinit - KDE Plasma 6\n' > "$ISO_DIR/.disk/info"
printf 'kurani-next\n' > "$ISO_DIR/.disk/base_installable"

# --- Configuração do GRUB (BIOS + UEFI) ---
# Tema minimalista do Kurani (wallpaper padrao escurecido + destaque dourado).
KURANI_THEME_SRC="$REPO_ROOT/packaging/kurani-base-config/boot/grub/themes/kurani"
if [ -d "$KURANI_THEME_SRC" ]; then
    mkdir -p "$ISO_DIR/boot/grub/themes"
    cp -a "$KURANI_THEME_SRC" "$ISO_DIR/boot/grub/themes/"
fi
cat > "$ISO_DIR/boot/grub/grub.cfg" <<'EOF'
# Kurani (kurani-next) - menu de boot da ISO Live
# Base: Devuan Excalibur (Debian Trixie) com SysVinit (sem systemd).
# live-config-sysvinit cria o usuário live "kurani" durante o boot.
set default=0
set timeout=5
set gfxmode=1920x1080,1366x768,1024x768,auto
set gfxpayload=keep
insmod all_video
insmod gfxterm
insmod gfxmenu
insmod png
terminal_output gfxterm
set theme=($root)/boot/grub/themes/kurani/theme.txt
export theme

menuentry "Kurani Live (kurani-next) — iniciar" --class kurani --class linux {
    linux /live/vmlinuz boot=live components username=kurani quiet splash nowatchdog zswap.enabled=0
    initrd /live/initrd.img
}

menuentry "Kurani Live — modo compatibilidade (nomodeset)" --class linux {
    linux /live/vmlinuz boot=live components username=kurani nomodeset nowatchdog zswap.enabled=0
    initrd /live/initrd.img
}

menuentry "Kurani Live — diagnóstico serial (console=ttyS0)" --class linux {
    linux /live/vmlinuz boot=live components username=kurani console=ttyS0,115200n8 nosplash
    initrd /live/initrd.img
}

menuentry "Reiniciar" {
    reboot
}

menuentry "Desligar" {
    halt
}
EOF

# --- Empacota ISO híbrida BIOS+UEFI ---
log "Empacotando ISO híbrida (BIOS+UEFI) com grub-mkrescue..."
rm -f "$ISO_PATH"
# O grub-mkrescue já habilita Rock Ridge/Joliet; passar -rock aqui quebra
# ("-joliet: unknown mode '-rock'"). Só ajustamos volume e nível ISO9660.
grub-mkrescue \
    -o "$ISO_PATH" \
    "$ISO_DIR" \
    -- -volid "KURANI_NEXT" -compliance "iso_9660_level=3"

# --- Checksums de todos os artefatos ---
log "Gerando SHA256SUMS..."
( cd "$DIST_DIR" && sha256sum "$ISO_NAME" packages.manifest backports.policy > SHA256SUMS )

# --- Verificação de tamanho ---
SIZE_BYTES=$(stat -c %s "$ISO_PATH")
SIZE_HUMAN=$(du -h "$ISO_PATH" | cut -f1)
log "ISO gerada: $ISO_PATH ($SIZE_HUMAN / $SIZE_BYTES bytes)"
if [ "$SIZE_BYTES" -gt "$MAX_ISO_BYTES" ]; then
    warn "ATENÇÃO: a ISO passou do limite de ${MAX_ISO_MB} MB ($SIZE_BYTES > $MAX_ISO_BYTES bytes)!"
    exit 2
fi
log "Tamanho dentro do limite (<= ${MAX_ISO_MB} MB). Etapa 03 concluída."
