#!/usr/bin/env bash
# Kurani - rebuild-upstream.sh
# ---------------------------------------------------------------------------
# Recompila um pacote upstream do Devuan Excalibur (base Trixie) com os
# patches do Kurani, gerando <versão>+kurani1 e binários prontos para o
# repositório APT do Kurani.
#
# Fluxo automatizado:
#   1. usa uma lista deb-src temporária (Excalibur/updates/security)
#   2. instala as dependências de compilação (apt-get build-dep)
#   3. baixa e extrai as fontes (apt-get source)
#   4. aplica upstream/patches/<pacote>/*.patch com patch -p1
#   5. adiciona entrada de changelog +kurani1 via dch
#   6. compila apenas binários (dpkg-buildpackage -b -us -uc), sem testes
#   7. copia os .deb para o diretório de saída (pool do repositório)
#
# Uso: sudo scripts/rebuild-upstream.sh <pacote> [dir_saida]
#      KURANI_SKIP_BUILD=1 ...   (para após aplicar patches; teste rápido)
# ---------------------------------------------------------------------------
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

PKG="${1:?uso: $0 <pacote> [dir_saida]}"
OUT_DIR="${2:-${KURANI_WORK:-/tmp/kurani-build}/upstream-pool}"
WORK_ROOT="${KURANI_UPSTREAM_WORK:-${KURANI_WORK:-/tmp/kurani-build}/upstream}"
MIRROR="${DEVUAN_MIRROR:-http://deb.devuan.org/merged}"
SUITE="${DEVUAN_SUITE:-excalibur}"
CONF="$REPO_ROOT/upstream/rebuild.conf"

log() { printf '\033[1;34m[kurani-upstream]\033[0m %s\n' "$*"; }
die() { echo "ERRO: $*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "precisa de root (apt-get build-dep e instalação de ferramentas)."
for t in apt-get dpkg-source dpkg-buildpackage dpkg-parsechangelog dch patch; do
    command -v "$t" >/dev/null 2>&1 || die "'$t' não encontrado. Instale: apt-get install devscripts dpkg-dev patch build-essential"
done

# Config do pacote: pacote|dir_patches|descricao|build_deps_minimas|extra_src(opcionais)
LINE="$(grep -E "^${PKG}\|" "$CONF" 2>/dev/null | head -1 || true)"
[ -n "$LINE" ] || die "pacote '$PKG' não está em upstream/rebuild.conf"
IFS='|' read -r _pkg PATCH_DIR DESC BUILD_DEPS EXTRA_SRC <<< "$LINE"
PATCH_DIR="${PATCH_DIR:-upstream/patches/$PKG}"
DESC="${DESC:-melhorias de usabilidade do Kurani}"
BUILD_DEPS="${KURANI_BUILD_DEPS:-${BUILD_DEPS:-}}"
EXTRA_SRC="${KURANI_EXTRA_SRC_DEPS:-${EXTRA_SRC:-}}"

# Dependências extras compiladas do código-fonte e instaladas em /usr/local
# (para o que não existe no runner do GitHub). Lista separada por vírgulas.
install_extra_src_dep() {
    local dep="$1"
    case "$dep" in
        yyjson)
            log "Instalando yyjson 0.10.0 do código-fonte em /usr/local..."
            local t; t="$(mktemp -d /tmp/kurani-yyjson-XXXXXX)"
            curl -fsSL https://github.com/ibireme/yyjson/archive/refs/tags/0.10.0.tar.gz -o "$t/yyjson.tar.gz" \
                || die "falha ao baixar o yyjson 0.10.0"
            tar -xzf "$t/yyjson.tar.gz" -C "$t"
            # Estática + PIC: o fastfetch embute o yyjson e não depende de
            # /usr/local/lib. Compartilhada quebraria o dpkg-shlibdeps e o
            # pacote exigiria uma libyyjson0 local em runtime.
            cmake -S "$t/yyjson-0.10.0" -B "$t/build" -DCMAKE_BUILD_TYPE=Release \
                -DCMAKE_INSTALL_PREFIX=/usr/local -DBUILD_SHARED_LIBS=OFF \
                -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
                -DYYJSON_BUILD_TESTS=OFF -DYYJSON_BUILD_EXAMPLES=OFF \
                -DYYJSON_BUILD_DOCS=OFF -DYYJSON_ENABLE_COVERAGE=OFF >/dev/null \
                || die "cmake do yyjson falhou"
            cmake --build "$t/build" -j"$(nproc)" >/dev/null || die "compilação do yyjson falhou"
            cmake --install "$t/build" >/dev/null || die "instalação do yyjson falhou"
            ldconfig 2>/dev/null || true
            rm -rf "$t"
            ;;
        *) die "dependência extra de código-fonte desconhecida: $dep" ;;
    esac
}

# Chave pública do arquivo Devuan (versionada em config/), usada com signed-by
# na lista temporária de fontes. Sem isso o apt do runner não verifica o InRelease.
DEVUAN_KEYRING="$REPO_ROOT/config/devuan-archive-keyring.gpg"
[ -s "$DEVUAN_KEYRING" ] || die "keyring do Devuan ausente: $DEVUAN_KEYRING"

WORK="$WORK_ROOT/$PKG"
rm -rf "$WORK"
mkdir -p "$WORK" "$WORK/lists/partial" "$WORK/parts" "$OUT_DIR"
cd "$WORK"

# --- 1. Fontes temporárias (não mexe no sources.list do sistema) ---
# O build-dep precisa dos índices binários do host (para resolver as
# dependências) E dos índices de fonte do Devuan (para escolher a versão do
# pacote). Montamos um sourceparts privado com links para as fontes do host
# mais um .list com as linhas deb-src do Excalibur, usando listas próprias.
for f in /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
    [ -f "$f" ] && ln -sf "$f" "$WORK/parts/$(basename "$f")"
done
SRC_LIST="$WORK/parts/kurani-deb-src.list"
cat > "$SRC_LIST" <<EOF
deb-src [signed-by=$DEVUAN_KEYRING] $MIRROR $SUITE main contrib non-free non-free-firmware
deb-src [signed-by=$DEVUAN_KEYRING] $MIRROR $SUITE-updates main contrib non-free non-free-firmware
deb-src [signed-by=$DEVUAN_KEYRING] $MIRROR $SUITE-security main contrib non-free non-free-firmware
EOF
APT_OPTS=(
    -o "Dir::Etc::sourcelist=/dev/null"
    -o "Dir::Etc::sourceparts=$WORK/parts"
    -o "Dir::State::lists=$WORK/lists"
    -o "APT::Get::List-Cleanup=0"
    -o "APT::Sandbox::User=root"
)

log "Atualizando índices de fontes (host + deb-src Devuan)..."
apt-get "${APT_OPTS[@]}" update >/dev/null

DPKG_FLAGS=()
if [ -n "$BUILD_DEPS" ]; then
    # Dependências mínimas (4ª coluna do rebuild.conf): evita Build-Depends
    # opcionais/gigantes que faltam no runner; compila com -d (sem cheque).
    log "Instalando dependências mínimas de compilação: $BUILD_DEPS"
    # shellcheck disable=SC2086
    DEBIAN_FRONTEND=noninteractive apt-get "${APT_OPTS[@]}" install -y --no-install-recommends \
        $(printf '%s' "$BUILD_DEPS" | tr ',' ' ') >/dev/null \
        || die "falha ao instalar build deps mínimas: $BUILD_DEPS"
    DPKG_FLAGS=(-d)
    if [ -n "$EXTRA_SRC" ]; then
        for dep in $(printf '%s' "$EXTRA_SRC" | tr ',' ' '); do install_extra_src_dep "$dep"; done
    fi
else
    log "Instalando dependências de compilação de $PKG..."
    DEBIAN_FRONTEND=noninteractive apt-get "${APT_OPTS[@]}" build-dep -y "$PKG" >/dev/null
fi

# --- 2. Fontes ---
log "Baixando fontes de $PKG..."
apt-get "${APT_OPTS[@]}" source "$PKG" >/dev/null

SRCDIR=""
for d in "$PKG"-*/; do
    [ -f "$d/debian/changelog" ] && SRCDIR="${d%/}"
done
[ -n "$SRCDIR" ] || die "diretório de fontes de $PKG não encontrado."
cd "$SRCDIR"

# --- 3. Patches do Kurani ---
if [ -d "$REPO_ROOT/$PATCH_DIR" ] && ls "$REPO_ROOT/$PATCH_DIR"/*.patch >/dev/null 2>&1; then
    for p in "$REPO_ROOT/$PATCH_DIR"/*.patch; do
        log "Aplicando $(basename "$p")..."
        patch -p1 --forward --batch --no-backup-if-mismatch < "$p"
    done
else
    log "Sem patches em $PATCH_DIR (rebuild limpo)."
fi

# --- 4. Changelog +kuraniN ---
CUR_VER="$(dpkg-parsechangelog -SVersion)"
NEW_VER="${CUR_VER}+kurani1"
log "Nova versão: $NEW_VER"
export DEBEMAIL="Kurani Build <kurani@localhost>"
export DEBFULLNAME="Kurani Build"
dch --newversion "$NEW_VER" --distribution "$SUITE" --force-distribution \
    --urgency=medium "Kurani: $DESC" >/dev/null

if [ "${KURANI_SKIP_BUILD:-0}" = "1" ]; then
    log "KURANI_SKIP_BUILD=1: patches aplicados e changelog atualizado. Parando antes da compilação."
    exit 0
fi

# --- 5. Compilação binária ---
log "Compilando $PKG $NEW_VER (binários apenas, sem testes)..."
export DEB_BUILD_OPTIONS="nocheck${DEB_BUILD_OPTIONS:+ $DEB_BUILD_OPTIONS}"
dpkg-buildpackage -b -us -uc ${DPKG_FLAGS[@]+"${DPKG_FLAGS[@]}"} -j"$(nproc)" > "$WORK/build.log" 2>&1 \
    || { tail -40 "$WORK/build.log" >&2; die "falha ao compilar $PKG (veja $WORK/build.log)"; }

# --- 6. Coleta ---
find "$WORK" -maxdepth 1 -name '*.deb' -exec cp -t "$OUT_DIR" {} +
log "Pacotes gerados em $OUT_DIR:"
find "$OUT_DIR" -maxdepth 1 -name '*.deb' -printf '  - %f\n' | sort
