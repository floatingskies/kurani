#!/usr/bin/env bash
# Kurani (kurani-next) - test-migrate-ci.sh
# ---------------------------------------------------------------------------
# Teste real da migracao 13.4.1 -> 26.12 em container Debian 13 (trixie):
#   1. extrai a arvore da base 13.4.1 (commit antigo) e gera os .deb 13.4.1;
#   2. instala a base 13.4.1 (base-config, magic, repo, keyring, apt-guard e
#      Servicos do Brasil);
#   3. gera o repositorio local 26.12 (nao assinado, so para o teste) e
#      aponta o APT para ele, sem depender do GitHub Pages;
#   4. copia o kurani-migrate atual e roda --dry-run;
#   5. roda o kurani-migrate de verdade (apt full-upgrade dos kurani-*) e
#      confere versoes, /etc/os-release, dpkg-divert e arquivos novos.
#
# Roda como root dentro do container. Uso:
#   bash scripts/test-migrate-ci.sh
# ---------------------------------------------------------------------------
set -euo pipefail

OLD_COMMIT="${KURANI_OLD_COMMIT:-d41d335779724880457c1128ff76b265a4b62036}"
WORK="${KURANI_MIGRATE_WORK:-/tmp/kurani-migrate-ci}"
BASE_PKGS=(kurani-archive-keyring kurani-repo kurani-base-config kurani-magic kurani-brasil kurani-apt-guard)

export DEBIAN_FRONTEND=noninteractive
log() { echo "==> [migrate-ci] $*"; }
die() { echo "ERRO [migrate-ci]: $*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "execute como root (dentro do container)."
command -v git >/dev/null 2>&1 || die "git e necessario para extrair a base 13.4.1."
command -v dpkg-deb >/dev/null 2>&1 || die "dpkg-deb nao encontrado."

rm -rf "$WORK"
mkdir -p "$WORK/old" "$WORK/oldpkgs" "$WORK/repo"

log "Instalando dependencias basicas do Kurani 13.4.1"
apt-get update
apt-get install -y --no-install-recommends \
    ca-certificates dpkg-dev apt-utils gnupg gpgv adduser sysvinit-core \
    kdialog konsole python3 python3-pyqt6 rsync bzip2 >/dev/null

log "Extraindo a base 13.4.1 do commit $OLD_COMMIT"
git archive "$OLD_COMMIT" | tar -x -C "$WORK/old"
grep -q '^Version: 13.4.1$' "$WORK/old/packaging/kurani-base-config/DEBIAN/control" \
    || die "o commit $OLD_COMMIT nao contem a base 13.4.1."

log "Gerando os pacotes .deb 13.4.1"
bash "$WORK/old/scripts/make-local-pkgs.sh" "$WORK/oldpkgs" >/dev/null

log "Instalando a base 13.4.1"
DEBS=()
for p in "${BASE_PKGS[@]}"; do
    DEBS+=("$WORK/oldpkgs/${p}_13.4.1_all.deb")
done
for d in "${DEBS[@]}"; do
    [ -s "$d" ] || die "pacote 13.4.1 ausente: $d"
done
dpkg -i "${DEBS[@]}" >/dev/null 2>&1 || apt-get install -f -y >/dev/null
BASE_VER="$(dpkg-query -W -f='${Version}' kurani-base-config)"
[ "$BASE_VER" = "13.4.1" ] || die "kurani-base-config instalado com versao $BASE_VER (esperado 13.4.1)."
grep -q 'VERSION_ID="13.4.1"' /etc/os-release || die "/etc/os-release nao esta na 13.4.1 antes da migracao."

log "Gerando o repositorio local 26.12 (nao assinado; teste isolado)"
# O script build-repo gera todos os .deb locais atuais e o indice Packages.
bash scripts/build-repo.sh --out "$WORK/repo" >/dev/null 2>&1 \
    || { echo "AVISO: saida do build-repo:"; bash scripts/build-repo.sh --out "$WORK/repo" || true; die "falhou gerar o repositorio 26.12"; }

# O container nao tem a chave privada oficial; usa o repositorio local
# explicitamente como trusted=yes apenas dentro deste teste descartavel.
cat > /etc/apt/sources.list.d/kurani.list <<EOF
deb [trusted=yes] file:$WORK/repo/debian excalibur main
EOF
# Remove qualquer pin que possa impedir o upgrade local.
rm -f /etc/apt/preferences.d/99-kurani-repo
cat > /etc/apt/preferences.d/99-kurani-repo <<'EOF'
Package: *
Pin: release o=Kurani
Pin-Priority: 600
EOF

log "Copiando o kurani-migrate atual para o sistema 13.4.1"
install -m 0755 packaging/kurani-magic/usr/local/bin/kurani-migrate /usr/local/bin/kurani-migrate

log "Testando kurani-migrate --dry-run"
/usr/local/bin/kurani-migrate --dry-run > "$WORK/dry-run.out" 2>&1
grep -q 'apt-get full-upgrade -y' "$WORK/dry-run.out" || die "dry-run sem apt-get full-upgrade -y."
grep -q '13.4.1' "$WORK/dry-run.out" || die "dry-run nao mostra a versao de origem 13.4.1."
grep -q '26.12' "$WORK/dry-run.out" || die "dry-run nao mostra a versao de destino 26.12."
echo "  dry-run OK: $(grep -c . "$WORK/dry-run.out") linhas de comandos e caminhos."

log "Executando a migracao real (upgrade dos pacotes kurani-*)"
/usr/local/bin/kurani-migrate > "$WORK/migrate.out" 2>&1 \
    || { echo "--- saida do kurani-migrate ---"; tail -80 "$WORK/migrate.out"; die "kurani-migrate falhou."; }

log "Conferindo o resultado da migracao"
grep -q 'VERSION_ID="26.12"' /etc/os-release || { cat /etc/os-release; die "/etc/os-release nao chegou na 26.12."; }
[ "$(dpkg-query -W -f='${Version}' kurani-base-config)" = "26.12" ] \
    || die "kurani-base-config nao foi para 26.12."
[ "$(dpkg-query -W -f='${Version}' kurani-magic)" = "26.12" ] \
    || die "kurani-magic nao foi para 26.12."
for p in "${BASE_PKGS[@]}" kurani-wallpapers; do
    st="$(dpkg-query -W -f='${Status} ${Version}' "$p" 2>/dev/null || true)"
    case "$st" in
        *"install ok installed 26.12"*) ;;
        *) die "pacote $p nao ficou instalado na 26.12: $st" ;;
    esac
done
if dpkg-query -W -f='${Package} ${Version}\n' 'kurani-*' 2>/dev/null | grep -q ' 13\.4\.1$'; then
    die "ainda ha pacote kurani-* na 13.4.1 depois da migracao."
fi
# dpkg-divert da identidade deve continuar consistente (sem quebrar base-files).
if command -v dpkg-divert >/dev/null 2>&1; then
    dpkg-divert --list | grep -q '/etc/os-release' \
        || die "dpkg-divert de /etc/os-release desapareceu na migracao."
fi
# Arquivos novos da 26.12 precisam existir depois do upgrade.
for f in /usr/local/bin/kurani-wallpaper-watch /usr/local/bin/kurani-kernels \
         /usr/local/bin/kurani-impressoras /usr/local/bin/kurani-appstream-sync \
         /etc/xdg/autostart/kurani-wallpaper-watch.desktop; do
    [ -e "$f" ] || die "arquivo novo da 26.12 ausente: $f"
done
if [ -f "$WORK/migrate.out" ]; then
    echo "  Ultimas linhas da migracao:"
    tail -5 "$WORK/migrate.out" | sed 's/^/    /'
fi
log "OK: base 13.4.1 migrada de verdade para 26.12 (dry-run + upgrade real dos kurani-*)."
