#!/usr/bin/env bash
# Kurani (kurani-next) - make-local-pkgs.sh
# ---------------------------------------------------------------------------
# Constrói os pacotes .deb locais do Kurani a partir de packaging/:
#   - kurani-base-config  (branding, sysctl, zram SysVinit, skel, wallpapers...)
#   - kurani-magic        (Central Kurani, doctor, ajuda, instalador...)
#
# Assim nenhuma customização sobrescreve arquivos de pacotes do Debian/Devuan
# de forma silenciosa: tudo é propriedade de um pacote registrado no dpkg.
# Use: scripts/make-local-pkgs.sh [diretório de saída]
# ---------------------------------------------------------------------------
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
WORK_DIR="${KURANI_WORK:-/tmp/kurani-build}"
OUT_DIR="${1:-$WORK_DIR/pkgs}"
STAGE_ROOT="$WORK_DIR/pkg-stage"

log() { printf '\033[1;34m[kurani-pkg]\033[0m %s\n' "$*"; }
die() { echo "ERRO: $*" >&2; exit 1; }

command -v dpkg-deb >/dev/null 2>&1 || die "dpkg-deb não encontrado."

rm -rf "$STAGE_ROOT"
mkdir -p "$STAGE_ROOT" "$OUT_DIR"

built=0
for pkgdir in "$REPO_ROOT"/packaging/*/; do
    [ -d "$pkgdir/DEBIAN" ] || continue
    pkg="$(basename "$pkgdir")"
    control_src="$pkgdir/DEBIAN/control"
    [ -f "$control_src" ] || die "$pkg: DEBIAN/control ausente."

    version="$(sed -n 's/^Version:[[:space:]]*//p' "$control_src" | head -1)"
    arch="$(sed -n 's/^Architecture:[[:space:]]*//p' "$control_src" | head -1)"
    [ -n "$version" ] || die "$pkg: Version vazia no control."
    [ -n "$arch" ] || arch="all"

    stage="$STAGE_ROOT/$pkg"
    cp -a "$pkgdir" "$stage"

    # Permissões canônicas.
    find "$stage" -type d -exec chmod 0755 {} +
    find "$stage" -type f -exec chmod 0644 {} +
    chmod 0755 "$stage/DEBIAN"
    for s in preinst postinst prerm postrm config; do
        [ -f "$stage/DEBIAN/$s" ] && chmod 0755 "$stage/DEBIAN/$s"
    done
    [ -d "$stage/usr/local/bin" ] && find "$stage/usr/local/bin" -type f -exec chmod 0755 {} +
    [ -d "$stage/usr/local/sbin" ] && find "$stage/usr/local/sbin" -type f -exec chmod 0755 {} +
    [ -d "$stage/etc/init.d" ] && find "$stage/etc/init.d" -type f -exec chmod 0755 {} +
    [ -d "$stage/usr/lib/kurani" ] && find "$stage/usr/lib/kurani" -type f -exec chmod 0755 {} +
    [ -d "$stage/etc/sudoers.d" ] && find "$stage/etc/sudoers.d" -type f -exec chmod 0440 {} +
    # Atalhos na Área de Trabalho precisam ser executáveis para o Plasma confiar neles.
    [ -d "$stage/etc/skel/Desktop" ] && find "$stage/etc/skel/Desktop" -name '*.desktop' -exec chmod 0755 {} +

    # Installed-Size real (em KiB), sem contar o próprio DEBIAN.
    size_kb="$(du -sk --exclude=DEBIAN "$stage" | cut -f1)"
    sed -i "s/^Installed-Size:.*/Installed-Size: $size_kb/" "$stage/DEBIAN/control"

    out="$OUT_DIR/${pkg}_${version}_${arch}.deb"
    dpkg-deb --root-owner-group --build "$stage" "$out" >/dev/null
    log "Pacote local: $out (Installed-Size: ${size_kb} KiB)"
    built=$((built + 1))
done

[ "$built" -gt 0 ] || die "Nenhum pacote encontrado em packaging/."
log "Total: $built pacote(s) local(is) em $OUT_DIR"
