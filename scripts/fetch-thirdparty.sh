#!/usr/bin/env bash
# Kurani (kurani-next) - fetch-thirdparty.sh
# ---------------------------------------------------------------------------
# Baixa os pacotes .deb oficiais de terceiros que o repositorio APT do Kurani
# publica junto com os pacotes kurani-*:
#   - VSCodium (pacote codium, licenca MIT) - release oficial no GitHub;
#   - Visual Studio Code (pacote code, licenca Microsoft) - download oficial.
#
# O .deb entra no pool do repositorio e o indice e assinado pelo Kurani.
# O pacote kurani-vscodium depende de codium; kurani-vscode depende de code.
#
# Uso:
#   scripts/fetch-thirdparty.sh [dir_saida]     (padrao: upstream-pool)
# Variaveis:
#   KURANI_SKIP_THIRDPARTY=1   nao baixa nada (apenas sai com sucesso)
# ---------------------------------------------------------------------------
set -euo pipefail

OUT_DIR="${1:-upstream-pool}"
ARCH="amd64"
VSCODE_URL="https://update.code.visualstudio.com/latest/linux-deb-x64/stable"
VSCODIUM_LATEST="https://github.com/VSCodium/vscodium/releases/latest"

log()  { printf '\033[1;34m[kurani-thirdparty]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[kurani-thirdparty]\033[0m %s\n' "$*" >&2; }

if [ "${KURANI_SKIP_THIRDPARTY:-0}" = "1" ]; then
    log "KURANI_SKIP_THIRDPARTY=1: pacotes de terceiros ignorados."
    exit 0
fi

if ! command -v curl >/dev/null 2>&1; then
    warn "curl ausente; nao foi possivel baixar VSCodium/VS Code."
    exit 1
fi
if ! command -v dpkg-deb >/dev/null 2>&1; then
    warn "dpkg-deb ausente; nao foi possivel validar os pacotes de terceiros."
    exit 1
fi

mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"

valid_deb() { # $1 = arquivo, $2 = pacote esperado
    local f="$1" pkg="$2" got
    [ -s "$f" ] || return 1
    dpkg-deb --info "$f" >/dev/null 2>&1 || return 1
    got="$(dpkg-deb -f "$f" Package 2>/dev/null || true)"
    [ "$got" = "$pkg" ] || { warn "$(basename "$f"): pacote '$got' difere de '$pkg'."; return 1; }
    return 0
}

have_deb_for() { # $1 = pacote esperado
    local f
    for f in "$OUT_DIR"/*.deb; do
        [ -f "$f" ] || continue
        if [ "$(dpkg-deb -f "$f" Package 2>/dev/null || true)" = "$1" ]; then
            return 0
        fi
    done
    return 1
}

download_vscodium() {
    local loc tag asset url dest tmp
    loc="$(curl -fsSI --retry 2 --max-time 30 "$VSCODIUM_LATEST" 2>/dev/null \
        | tr -d '\r' | awk 'tolower($1)=="location:"{print $2}' | tail -n 1)"
    tag="${loc##*/tag/}"
    if [ -z "$tag" ] || [ "$tag" = "$loc" ]; then
        warn "Nao foi possivel descobrir a versao mais nova do VSCodium no GitHub."
        return 1
    fi
    asset="codium_${tag}_${ARCH}.deb"
    url="https://github.com/VSCodium/vscodium/releases/download/${tag}/${asset}"
    dest="$OUT_DIR/$asset"
    if valid_deb "$dest" codium; then
        log "VSCodium ja presente: $(basename "$dest")"
        return 0
    fi
    tmp="$dest.part"
    log "Baixando VSCodium $tag ($asset)..."
    if curl -fL --retry 2 --connect-timeout 20 --max-time 900 "$url" -o "$tmp" \
            && valid_deb "$tmp" codium; then
        mv -f "$tmp" "$dest"
        log "VSCodium pronto: $(basename "$dest")"
        return 0
    fi
    rm -f "$tmp"
    warn "Falha ao baixar o VSCodium; o pacote kurani-vscodium ficara sem o codium neste build."
    return 1
}

download_vscode() {
    local final asset dest tmp
    final="$(curl -fsSLI --retry 2 --max-time 40 -o /dev/null -w '%{url_effective}' "$VSCODE_URL" 2>/dev/null || true)"
    asset="${final##*/}"
    case "$asset" in
        code_*_${ARCH}.deb) ;;
        *) asset="code_latest_${ARCH}.deb" ;;
    esac
    dest="$OUT_DIR/$asset"
    if valid_deb "$dest" code; then
        log "VS Code ja presente: $(basename "$dest")"
        return 0
    fi
    tmp="$dest.part"
    log "Baixando VS Code estavel ($asset)..."
    if curl -fL --retry 2 --connect-timeout 20 --max-time 900 "$VSCODE_URL" -o "$tmp" \
            && valid_deb "$tmp" code; then
        mv -f "$tmp" "$dest"
        log "VS Code pronto: $(basename "$dest")"
        return 0
    fi
    rm -f "$tmp"
    warn "Falha ao baixar o VS Code; o pacote kurani-vscode ficara sem o code neste build."
    return 1
}

RC=0
if have_deb_for codium; then
    log "VSCodium ja no pool: ok."
else
    download_vscodium || RC=1
fi
if have_deb_for code; then
    log "VS Code ja no pool: ok."
else
    download_vscode || RC=1
fi

log "Pacotes de terceiros em $OUT_DIR:"
for f in "$OUT_DIR"/*.deb; do
    [ -f "$f" ] || continue
    case "$(basename "$f")" in
        codium_*|code_*) printf '  - %s\n' "$(basename "$f")" ;;
    esac
done
exit "$RC"
