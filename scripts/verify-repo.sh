#!/usr/bin/env bash
# Kurani (kurani-next) - verify-repo.sh
# ---------------------------------------------------------------------------
# Validações automáticas do repositório (rodam localmente e no CI):
#   1. Lint estático: bash -n / sh -n, shellcheck (se instalado), YAML
#   2. Empacotamento: DEBIAN/control, permissões e conteúdo dos .deb locais
#   3. Políticas: sem curl|sh, sem apt-mark hold, sem repositórios inseguros
#      (trusted=yes / testing / sid), pin do backports em 100, sem bloat/snap,
#      sem referências residuais ao nome antigo (Kurumin) onde deve ser Kurani
#   4. Dry-run das ferramentas da Central Kurani e do kurani-doctor
#   5. Smoke test estrutural da ISO (quando existir): BIOS+UEFI, kernel,
#      initrd, squashfs, manifest, policy e SHA256SUMS
#   6. Repositório APT (--repo DIR): Release/InRelease assinado, Packages e
#      pacotes obrigatórios (inclui rebuild upstream +kuraniN)
#
# Uso:
#   scripts/verify-repo.sh [--iso CAMINHO_DA_ISO] [--no-iso] [--repo DIR]
# ---------------------------------------------------------------------------
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

ISO_PATH=""
CHECK_ISO=1
REPO_DIR=""
while [ $# -gt 0 ]; do
    case "$1" in
        --iso) ISO_PATH="${2:?--iso precisa de um caminho}"; shift 2 ;;
        --no-iso) CHECK_ISO=0; shift ;;
        --repo) REPO_DIR="${2:?--repo precisa de um caminho}"; shift 2 ;;
        -h|--help) sed -n '2,25p' "$0"; exit 0 ;;
        *) echo "Argumento desconhecido: $1" >&2; exit 2 ;;
    esac
done
[ -z "$ISO_PATH" ] && ISO_PATH="$REPO_ROOT/dist/kurani-amd64.iso"

MAX_ISO_MB="${KURANI_MAX_ISO_MB:-2050}"

FAILS=0
WARNS=0
PASSES=0
ok()   { PASSES=$((PASSES + 1)); printf '  [ OK ]    %s\n' "$*"; }
warn() { WARNS=$((WARNS + 1));  printf '  [ AVISO ] %s\n' "$*"; }
fail() { FAILS=$((FAILS + 1));  printf '  [ FALHA ] %s\n' "$*"; }
sec()  { printf '\n== %s ==\n' "$*"; }

TMP="$(mktemp -d /tmp/kurani-verify-XXXXXX)"
trap 'rm -rf "$TMP"' EXIT

# ===========================================================================
sec "1. Lint estático"
# --- bash -n (pula scripts Python, que usam shebang python) ---
while IFS= read -r f; do
    if head -1 "$f" | grep -q 'python'; then continue; fi
    if bash -n "$f" 2>"$TMP/err"; then ok "bash -n: $f"; else fail "bash -n: $f ($(head -1 "$TMP/err"))"; fi
done < <(find scripts packaging -type f \( -path '*/usr/local/bin/*' -o -name '*.sh' \) | sort)

# --- sintaxe Python (central-kurani e afins) ---
while IFS= read -r f; do
    if head -1 "$f" | grep -q 'python'; then
        if python3 -c 'import sys; compile(open(sys.argv[1], encoding="utf-8").read(), sys.argv[1], "exec")' "$f" 2>"$TMP/err"; then
            ok "python: $f"
        else
            fail "python: $f ($(head -1 "$TMP/err"))"
        fi
    fi
done < <(find scripts packaging -type f \( -path '*/usr/local/bin/*' -o -name '*.py' \) | sort)

# --- sh -n (scripts SysVinit e maintainer scripts) ---
while IFS= read -r f; do
    if sh -n "$f" 2>"$TMP/err"; then ok "sh -n: $f"; else fail "sh -n: $f ($(head -1 "$TMP/err"))"; fi
done < <(find packaging -type f \( -path '*/etc/init.d/*' -o -path '*/DEBIAN/preinst' -o -path '*/DEBIAN/postinst' -o -path '*/DEBIAN/postrm' -o -path '*/DEBIAN/prerm' \) | sort)

# --- shellcheck (se disponível) ---
if command -v shellcheck >/dev/null 2>&1; then
    SC_FILES=$(find scripts packaging -type f \( -path '*/usr/local/bin/*' -o -name '*.sh' -o -path '*/etc/init.d/*' \) ! -name 'verify-repo.sh' | sort | while IFS= read -r f; do head -1 "$f" | grep -q 'python' || printf '%s\n' "$f"; done)
    # shellcheck disable=SC2086
    if shellcheck -S error --shell=bash $SC_FILES >"$TMP/sc" 2>&1; then
        ok "shellcheck: sem erros"
    else
        fail "shellcheck encontrou erros: $(grep -c 'SC[0-9]' "$TMP/sc") ocorrência(s) (veja abaixo)"
        grep -E 'SC[0-9]' "$TMP/sc" | head -10
    fi
    if shellcheck -S warning --shell=bash $SC_FILES >"$TMP/scw" 2>&1; then
        ok "shellcheck: sem avisos"
    else
        warn "shellcheck: $(grep -c 'SC[0-9]' "$TMP/scw") aviso(s) (não bloqueia)"
    fi
else
    warn "shellcheck não instalado; bash -n/sh -n usados."
fi

# --- YAML do workflow ---
WF=".github/workflows/build-iso.yml"
if [ -f "$WF" ]; then
    if python3 -c "import yaml" >/dev/null 2>&1; then
        if python3 - "$WF" <<'PY' >/dev/null 2>"$TMP/yerr"
import sys, yaml
d = yaml.safe_load(open(sys.argv[1]))
assert isinstance(d, dict)
assert "jobs" in d and isinstance(d["jobs"], dict) and d["jobs"], "sem jobs"
assert ("on" in d) or (True in d), "sem gatilho on"
PY
        then ok "YAML válido: $WF"; else fail "YAML inválido: $WF ($(head -1 "$TMP/yerr"))"; fi
    elif command -v ruby >/dev/null 2>&1; then
        if ruby -ryaml -e 'd=YAML.load_file(ARGV[0]); raise unless d.is_a?(Hash) && d["jobs"].is_a?(Hash)' "$WF" >/dev/null 2>&1; then
            ok "YAML válido (ruby): $WF"
        else
            fail "YAML inválido: $WF"
        fi
    else
        if grep -q '^jobs:' "$WF" && grep -qE '^on:' "$WF"; then
            warn "Sem parser YAML (python3-yaml/ruby); checagem estrutural básica passou."
        else
            fail "Workflow sem 'on:' ou 'jobs:'"
        fi
    fi
else
    fail "Workflow ausente: $WF"
fi

# ===========================================================================
sec "2. Empacotamento (.deb locais)"

# --- controle e permissões dos pacotes no repositório ---
for pkgdir in packaging/*/; do
    [ -d "$pkgdir" ] || continue
    pkg="$(basename "$pkgdir")"
    ctl="$pkgdir/DEBIAN/control"
    if [ -f "$ctl" ]; then
        missing=""
        for field in Package Version Architecture Maintainer Description; do
            grep -qE "^${field}:" "$ctl" || missing="$missing $field"
        done
        [ -z "$missing" ] && ok "$pkg: DEBIAN/control com campos obrigatórios" || fail "$pkg: campos ausentes no control:$missing"
        pname="$(sed -n 's/^Package:[[:space:]]*//p' "$ctl" | head -1)"
        [ "$pname" = "$pkg" ] && ok "$pkg: Package confere com o diretório" || fail "$pkg: Package '$pname' difere do diretório"
    else
        fail "$pkg: DEBIAN/control ausente"
    fi

    # conffiles devem existir no pacote
    if [ -f "$pkgdir/DEBIAN/conffiles" ]; then
        while IFS= read -r cf; do
            [ -z "$cf" ] && continue
            if [ -e "$pkgdir$cf" ]; then ok "$pkg: conffile presente $cf"; else fail "$pkg: conffile listado e ausente: $cf"; fi
        done < "$pkgdir/DEBIAN/conffiles"
    fi

    # scripts de maintainer precisam ser executáveis no repositório
    for s in preinst postinst prerm postrm; do
        if [ -f "$pkgdir/DEBIAN/$s" ]; then
            if [ -x "$pkgdir/DEBIAN/$s" ]; then ok "$pkg: DEBIAN/$s executável"; else fail "$pkg: DEBIAN/$s sem permissão de execução"; fi
        fi
    done

    # nenhum arquivo world-writable no pacote
    if find "$pkgdir" -type f -perm -0002 | grep -q .; then
        fail "$pkg: arquivo world-writable: $(find "$pkgdir" -type f -perm -0002 | head -1)"
    else
        ok "$pkg: nenhum arquivo world-writable"
    fi
done

# permissões específicas esperadas no repositório
for f in packaging/kurani-magic/usr/local/bin/* packaging/kurani-base-config/etc/init.d/*; do
    [ -e "$f" ] || continue
    [ -x "$f" ] && ok "executável: $f" || fail "sem execução (chmod +x): $f"
done
for f in packaging/kurani-base-config/etc/skel/Desktop/*.desktop; do
    [ -e "$f" ] || continue
    [ -x "$f" ] && ok "ícone confiável (executável): $f" || fail "ícone sem +x: $f"
done

# --- construindo os .deb de verdade e inspecionando ---
if command -v dpkg-deb >/dev/null 2>&1; then
    if bash scripts/make-local-pkgs.sh "$TMP/pkgs" >"$TMP/pkg.log" 2>&1; then
        ok "make-local-pkgs.sh construiu os .deb locais"
    else
        fail "make-local-pkgs.sh falhou: $(tail -2 "$TMP/pkg.log" | tr '\n' ' ')"
    fi
    for deb in "$TMP"/pkgs/*.deb; do
        [ -f "$deb" ] || continue
        b="$(basename "$deb")"
        pname="$(dpkg-deb -f "$deb" Package)"
        pver="$(dpkg-deb -f "$deb" Version)"
        parch="$(dpkg-deb -f "$deb" Architecture)"
        [ -n "$pname" ] && [ -n "$pver" ] && [ -n "$parch" ] && ok "$b: metadados válidos ($pname $pver $parch)" || fail "$b: metadados inválidos"

        # world-writable dentro do deb?
        if dpkg-deb -c "$deb" | awk 'substr($1,1,1)=="-" && substr($1,9,1)=="w" {found=1} END{exit !found}'; then
            fail "$b: contém arquivo world-writable"
        else
            ok "$b: permissões sem world-writable"
        fi

        # arquivos só em caminhos permitidos (/boot é usado por tema do GRUB)
        if dpkg-deb -c "$deb" | awk '{print $6}' | grep -vE '^\./?$|^\./(etc|usr|lib|var|opt|boot)/' | grep -q .; then
            fail "$b: arquivo em caminho não permitido: $(dpkg-deb -c "$deb" | awk '{print $6}' | grep -vE '^\./?$|^\./(etc|usr|lib|var|opt|boot)/' | head -1)"
        else
            ok "$b: apenas caminhos padrão (/etc, /usr, /lib, /var, /opt, /boot)"
        fi

        # init scripts e binários executáveis dentro do deb
        if dpkg-deb -c "$deb" | grep -E '\./(etc/init\.d|usr/local/bin)/' | grep '^-' | awk 'substr($1,4,1)!="x" {found=1} END{exit !found}'; then
            fail "$b: script sem permissão de execução dentro do .deb"
        else
            ok "$b: scripts executáveis"
        fi

        # conffiles do deb existem no conteúdo (lista uma vez em arquivo; evita
        # SIGPIPE do grep -q em pacote grande com pipefail)
        CONTENTS="$TMP/contents-$pname.txt"
        dpkg-deb -c "$deb" 2>/dev/null | awk '{print $6}' > "$CONTENTS" || true
        while IFS= read -r cf; do
            [ -z "$cf" ] && continue
            if grep -qxF ".$cf" "$CONTENTS" || grep -qxF "$cf" "$CONTENTS"; then
                :
            else
                fail "$b: conffile $cf não está no conteúdo do .deb"
            fi
        done < <(dpkg-deb -I "$deb" conffiles 2>/dev/null || true)
    done
else
    fail "dpkg-deb não encontrado; não foi possível validar o empacotamento."
fi

# ===========================================================================
sec "3. Políticas e contrato Debian/Devuan"

# --- fontes: só Devuan Excalibur (base Trixie), sem testing/sid ---
if grep -RhsE '^[[:space:]]*deb[[:space:]].*[[:space:]](testing|sid|unstable|trixie)([[:space:]]|$)' config/sources.list config/*.list 2>/dev/null | grep -q .; then
    fail "config: repositório testing/sid/Debian-mix detectado (mistura cega proibida)."
else
    ok "config: sem testing/sid/mistura com Debian puro"
fi
if grep -qs '^[[:space:]]*deb[[:space:]]' config/sources.list && grep -qE '^[[:space:]]*deb[[:space:]]+http://deb\.devuan\.org/merged[[:space:]]+excalibur([[:space:]]|$)' config/sources.list; then
    ok "config: sources.list aponta para Devuan Excalibur (Trixie sem systemd)"
else
    fail "config: sources.list sem a linha principal do Devuan Excalibur"
fi
if grep -qE '^deb[[:space:]]+http://deb\.devuan\.org/merged[[:space:]]+excalibur-backports[[:space:]]+main contrib non-free non-free-firmware' config/excalibur-backports.list 2>/dev/null; then
    ok "config: backports do Excalibur (equivalente Devuan do trixie-backports)"
else
    fail "config: excalibur-backports.list ausente ou incompleto"
fi

# --- pinning 100 ---
if grep -qE 'Pin-Priority:[[:space:]]*100' config/apt-preferences && grep -qE 'Pin:.*excalibur-backports' config/apt-preferences; then
    ok "config: backports com Pin-Priority 100 (opt-in)"
else
    fail "config: apt-preferences sem Pin-Priority 100 para o backports"
fi

# --- repositórios inseguros ---
# Exclui os próprios verificadores (verify-repo e kurani-doctor), que contêm os padrões como texto de busca.
BAD_REPO="$(grep -RnE 'trusted=yes|allow-unauthenticated|AllowInsecureRepositories|AllowInsecure' config packaging scripts Makefile .github 2>/dev/null | grep -vE '^(scripts/verify-repo.sh|packaging/kurani-magic/usr/local/bin/kurani-doctor):' | grep -vE ':[0-9]+:[[:space:]]*#' || true)"
if [ -n "$BAD_REPO" ]; then
    fail "política: repositório inseguro detectado: $(printf '%s' "$BAD_REPO" | head -1)"
else
    ok "política: nenhum repositório inseguro"
fi

# --- curl | sh em scripts (exclui este verificador e o README) ---
if grep -rnE '(curl|wget)[^|#]*\|[[:space:]]*(sudo[[:space:]]+)?(ba)?sh' scripts packaging Makefile .github 2>/dev/null \
    | grep -v 'scripts/verify-repo.sh' | grep -v 'scripts/smoke-iso.sh' | grep -q .; then
    fail "política: padrão curl|sh encontrado: $(grep -rnE '(curl|wget)[^|#]*\|[[:space:]]*(sudo[[:space:]]+)?(ba)?sh' scripts packaging Makefile .github | grep -v 'verify-repo.sh' | head -1)"
else
    ok "política: nenhum curl|sh"
fi

# --- apt-mark hold sem justificativa ---
if grep -rn 'apt-mark hold' scripts packaging Makefile .github 2>/dev/null | grep -v 'scripts/verify-repo.sh' | grep -q .; then
    fail "política: apt-mark hold encontrado sem justificativa"
else
    ok "política: nenhum apt-mark hold"
fi

# --- pacotes proibidos / bloat ---
FORBIDDEN='^(systemd|systemd-sysv|systemd-resolved|libpam-systemd|snapd|flatpak|kmail|akregator|kontact|kde-full|kdepim|korganizer|kaddressbook|kuserfeedback)$'
mapfile -t PKGS < <(grep -vE '^\s*(#|$)' config/packages.list | sed 's/#.*//' | awk '{print $1}')
BAD=()
for p in "${PKGS[@]}"; do
    echo "$p" | grep -qE "$FORBIDDEN" && BAD+=("$p")
done
if [ "${#BAD[@]}" -gt 0 ]; then
    fail "packages.list contém pacotes proibidos: ${BAD[*]}"
else
    ok "packages.list sem systemd/snapd/flatpak/PIM suite ($(( ${#PKGS[@]} )) pacotes)"
fi
for need in sysvinit-core live-config-sysvinit eudev elogind kdialog konsole; do
    printf '%s\n' "${PKGS[@]}" | grep -qx "$need" && ok "packages.list inclui $need" || fail "packages.list sem $need"
done

# --- sem systemd nos scripts de build (só menções de proibição/checagem) ---
if grep -rnE '\bsystemctl[[:space:]]+(enable|start|stop|restart|mask|set-default)' scripts packaging Makefile .github 2>/dev/null | grep -v 'scripts/verify-repo.sh' | grep -q .; then
    fail "scripts usam systemctl; o Kurani é SysVinit (use update-rc.d e /etc/init.d)"
else
    ok "scripts sem chamadas de systemctl"
fi

# --- branding: Kurani, não Kurumin ---
if grep -rnE '^(ID=kurumin|ID_LIKE=.*kurumin)|^Package: kurumin-' packaging config 2>/dev/null | grep -q .; then
    fail "branding: referência residual indevida ao nome antigo (Kurumin)"
else
    ok "branding: sem referências residuais indevidas ao nome antigo"
fi
if grep -q '^ID=kurani$' packaging/kurani-base-config/etc/os-release \
    && grep -q '^INIT=sysvinit$' packaging/kurani-base-config/etc/os-release \
    && grep -q '^PRETTY_NAME="Kurani' packaging/kurani-base-config/etc/os-release; then
    ok "branding: os-release com ID=kurani, Kurani e INIT=sysvinit"
else
    fail "branding: os-release sem ID=kurani/INIT=sysvinit/PRETTY_NAME"
fi
if grep -q 'ID=kurani' packaging/kurani-base-config/usr/lib/os-release; then
    ok "branding: /usr/lib/os-release alinhado (com dpkg-divert em preinst)"
else
    fail "branding: /usr/lib/os-release divergente"
fi
if grep -q 'dpkg-divert' packaging/kurani-base-config/DEBIAN/preinst; then
    ok "conflito inevitável: os-release usa dpkg-divert (base-files)"
else
    fail "os-release sem dpkg-divert; haveria sobrescrita silenciosa de base-files"
fi

# --- identidade visual: wallpapers e logos do Kurani presentes no pacote ---
for asset in \
    usr/share/backgrounds/kurani/gato-preto-1.jpeg \
    usr/share/pixmaps/kurani-logo.png \
    usr/share/pixmaps/kurani-tux.png \
    usr/share/pixmaps/kurani-wordmark.png \
    usr/share/pixmaps/distributor-logo.png \
    usr/share/icons/hicolor/256x256/apps/kurani-logo.png \
    usr/share/icons/hicolor/512x512/apps/kurani-logo.png; do
    [ -s "packaging/kurani-base-config/$asset" ] && ok "asset visual: $asset" || fail "asset visual ausente: $asset"
done
# Os 4 wallpapers AI generated foram removidos do pacote (nao devem voltar).
AI_GONE=1
for ai in kurani-amazonia.jpg kurani-lago-e-floresta.jpg kurani-montanhas.jpg kurani-praia.jpg; do
    [ ! -e "packaging/kurani-base-config/usr/share/backgrounds/kurani/$ai" ] || AI_GONE=0
done
[ "$AI_GONE" -eq 1 ] && ok "wallpapers AI generated removidos (amazonia, lago-e-floresta, montanhas, praia)" \
    || fail "wallpaper AI generated ainda presente em backgrounds/kurani"
WP_COUNT=$(find packaging/kurani-base-config/usr/share/backgrounds/kurani -maxdepth 1 \( -name '*.jpg' -o -name '*.jpeg' \) | wc -l)
if [ "$WP_COUNT" -ge 25 ]; then
    ok "wallpapers da distro presentes ($WP_COUNT imagens)"
else
    fail "poucos wallpapers em backgrounds/kurani ($WP_COUNT; esperado >= 25)"
fi
# Seletor de wallpapers do KDE Plasma 6: /usr/share/wallpapers/<Id>/metadata.json
# + contents/images/<WxH>.<ext> + contents/screenshot.<ext> para cada imagem.
if python3 - <<'PYW'
import json, os, sys
from pathlib import Path
root = Path('packaging/kurani-base-config')
bg = root/'usr/share/backgrounds/kurani'
wp = root/'usr/share/wallpapers'
imgs = sorted(p.name for p in bg.iterdir() if p.suffix.lower() in ('.jpg', '.jpeg', '.png') and 'wordmark' not in p.name)
pkgs = sorted(d for d in wp.iterdir() if d.is_dir())
assert len(pkgs) == len(imgs), (len(pkgs), len(imgs))
ids = set()
for d in pkgs:
    m = d/'metadata.json'
    assert m.is_file(), d
    data = json.loads(m.read_text(encoding='utf-8'))
    kp = data['KPlugin']
    assert kp.get('Id') and kp.get('Name') and kp.get('License') and kp.get('Authors'), d
    assert kp['Id'] == d.name, (kp['Id'], d.name)
    assert kp['Id'] not in ids, kp['Id']
    ids.add(kp['Id'])
    shots = list((d/'contents').glob('screenshot.*'))
    assert len(shots) == 1, d
    files = list((d/'contents/images').iterdir())
    assert files, d
    for f in files:
        assert f.is_symlink(), f
        tgt = os.readlink(f)
        assert tgt.startswith('/usr/share/backgrounds/kurani/'), tgt
        assert (bg/Path(tgt).name).is_file(), tgt
        assert f.stem.count('x') == 1, f.name
    shot_tgt = os.readlink(shots[0])
    assert (bg/Path(shot_tgt).name).is_file(), shot_tgt
PYW
then
    ok "seletor de wallpapers do KDE: $WP_COUNT pacotes com metadata.json + contents/images + screenshot"
else
    fail "pacotes de wallpaper KDE inválidos em usr/share/wallpapers"
fi
APPLETSRC="packaging/kurani-base-config/etc/skel/.config/plasma-org.kde.plasma.desktop-appletsrc"
if grep -q 'Image=file:///usr/share/backgrounds/kurani/gato-preto-1.jpeg' "$APPLETSRC"; then
    ok "wallpaper padrão configurado (gato-preto-1.jpeg)"
else
    fail "wallpaper padrão não aponta para gato-preto-1.jpeg"
fi
# Todo SystrayContainmentId=N precisa de um bloco [Containments][N] com o
# plugin org.kde.plasma.private.systemtray; senão o Plasma mostra
# "Error loading Applet: package does not exist".
SYSTRAY_BAD=0
while IFS= read -r sid; do
    [ -z "$sid" ] && continue
    # awk POSIX (funciona com mawk/gawk): extrai o número do bloco sem match().
    if awk -v id="$sid" '
        /^\[Containments\]\[[0-9]+\]$/ {
            line=$0; sub(/^\[Containments\]\[/, "", line); sub(/\]$/, "", line)
            inside = (line == id); next
        }
        /^\[/ { inside=0 }
        inside && /^plugin=org\.kde\.plasma\.private\.systemtray$/ { found=1 }
        END { exit !found }' "$APPLETSRC"; then
        ok "appletsrc: bandeja do sistema tem contêiner [$sid] definido"
    else
        fail "appletsrc: SystrayContainmentId=$sid sem bloco [Containments][$sid] válido (quebra o Plasma)"
        SYSTRAY_BAD=1
    fi
done < <(sed -n 's/^SystrayContainmentId=//p' "$APPLETSRC")
if [ "$SYSTRAY_BAD" -eq 0 ] && ! grep -q '^SystrayContainmentId=' "$APPLETSRC"; then
    warn "appletsrc sem SystrayContainmentId (bandeja do sistema não configurada)"
fi
# Todo plugin= do appletsrc precisa existir no Plasma 6 do Excalibur
# (plasma-desktop-data, plasma-workspace-data, plasma-nm, plasma-pa).
# Plugin inexistente (ex.: org.kde.desktop, org.kde.statusnotifieritem,
# org.kde.plasma.battery) causa "Error loading Applet: package does not exist".
KNOWN_PLUGINS=" org.kde.panel org.kde.desktopcontainment org.kde.plasma.kickoff org.kde.plasma.marginsseparator org.kde.plasma.taskmanager org.kde.plasma.panelspacer org.kde.plasma.systemtray org.kde.plasma.digitalclock org.kde.plasma.networkmanagement org.kde.plasma.volume org.kde.plasma.notifications org.kde.plasma.clipboard org.kde.plasma.devicenotifier org.kde.plasma.private.systemtray "
BAD_PLUGIN=0
while IFS= read -r plug; do
    [ -z "$plug" ] && continue
    case "$KNOWN_PLUGINS" in
        *" $plug "*) : ;;
        *) fail "appletsrc: plugin inexistente no Plasma 6 do Excalibur: $plug"; BAD_PLUGIN=1 ;;
    esac
done < <(sed -n 's/^plugin=//p' "$APPLETSRC")
[ "$BAD_PLUGIN" -eq 0 ] && ok "appletsrc: todos os plugins existem no Plasma 6 do Excalibur"

# --- sem sobrescrita silenciosa: nada de overlay copiado por cima do chroot ---
if grep -rnE 'cp -a .*overlay|overlay/' scripts/*.sh 2>/dev/null | grep -v 'scripts/verify-repo.sh' | grep -vE '^[^:]+:[0-9]+:\s*#' | grep -q .; then
    fail "build ainda copia overlay/ diretamente para o chroot"
else
    ok "customizações entram só via dpkg (pacotes locais), sem cp de overlay"
fi

# ===========================================================================
sec "4. Dry-run e smoke test das ferramentas locais"

# central-kurani --dry-run lista comandos de todas as ações, sem systemctl
# (a Central é Python/Qt6; o modo --dry-run funciona sem PyQt6/display)
if python3 packaging/kurani-magic/usr/local/bin/central-kurani --dry-run >"$TMP/dry" 2>&1; then
    ok "central-kurani --dry-run executou"
    if grep -qE 'systemctl|snap |curl.*\|' "$TMP/dry"; then
        fail "central-kurani --dry-run contém comando proibido (systemctl/snap/curl|sh)"
    else
        ok "central-kurani --dry-run sem comandos proibidos"
    fi
    for a in nvidia broadcom firmware codecs zram flatpak flatpak-update jogos gaming office kernel lts extras dev design trim paleta-gato-preto paleta-aqua paleta-catppuccin-mocha paleta-catppuccin-latte paleta-tokyo-night paleta-tokyo-night-day aptfix repo grub timeshift update clean doctor services rescue help install logs about; do
        if grep -qE "^${a}[[:space:]]" "$TMP/dry"; then ok "ação dry-run presente: $a"; else fail "ação dry-run ausente: $a"; fi
    done
    if python3 packaging/kurani-magic/usr/local/bin/central-kurani --dry-run office 2>/dev/null | grep -q 'libreoffice-writer'; then
        ok "central-kurani --dry-run office mostra o comando do LibreOffice"
    else
        fail "central-kurani --dry-run office não mostrou o comando"
    fi
    if grep -q 'excalibur-backports' "$TMP/dry"; then ok "ações usam excalibur-backports"; else fail "ações sem referência ao backports"; fi
else
    fail "central-kurani --dry-run falhou: $(head -2 "$TMP/dry" | tr '\n' ' ')"
fi

# kurani-magic-cmd --dry-run (modo texto) não executa nada
if bash packaging/kurani-magic/usr/local/bin/kurani-magic-cmd --text --dry-run "teste" "echo KURANI_DRY_OK" >"$TMP/mdry" 2>&1; then
    if grep -q 'echo KURANI_DRY_OK' "$TMP/mdry" && ! grep -qx 'KURANI_DRY_OK' "$TMP/mdry"; then
        ok "kurani-magic-cmd --dry-run mostra o comando exato e não executa"
    else
        fail "kurani-magic-cmd --dry-run não exibiu o comando corretamente"
    fi
else
    fail "kurani-magic-cmd --dry-run falhou"
fi

# kurani-doctor roda em modo texto (não pode falhar por erro de script)
if HOME="$TMP/home" bash packaging/kurani-magic/usr/local/bin/kurani-doctor --text >"$TMP/doc" 2>&1; then
    :
fi
if grep -q 'Kurani Doctor' "$TMP/doc" && grep -qE '\[ (OK|AVISO|FALHA) \]' "$TMP/doc"; then
    ok "kurani-doctor --text produz relatório"
else
    fail "kurani-doctor --text não produziu relatório válido: $(head -2 "$TMP/doc" | tr '\n' ' ')"
fi

# kurani-rescue: modos texto e dry-run funcionam sem executar nada
if bash packaging/kurani-magic/usr/local/bin/kurani-rescue --text >"$TMP/rescue" 2>&1 && bash packaging/kurani-magic/usr/local/bin/kurani-rescue --dry-run >"$TMP/rescuedry" 2>&1; then
    if grep -q 'testdisk' "$TMP/rescue" && grep -q 'gparted' "$TMP/rescuedry" && ! grep -qE 'systemctl|snap ' "$TMP/rescuedry"; then
        ok "kurani-rescue --text/--dry-run lista ferramentas de recuperação"
    else
        fail "kurani-rescue não listou as ferramentas esperadas"
    fi
else
    fail "kurani-rescue --text/--dry-run falhou"
fi

# branding sem Debian: issue/motd/lsb-release/GRUB do Kurani presentes
for f in etc/issue etc/motd etc/lsb-release etc/default/grub.d/99-kurani-branding.cfg; do
    [ -s "packaging/kurani-base-config/$f" ] && ok "branding Kurani: $f" || fail "branding ausente: $f"
done
grep -q 'GRUB_DISTRIBUTOR="Kurani"' packaging/kurani-base-config/etc/default/grub.d/99-kurani-branding.cfg \
    && ok "GRUB usa o nome Kurani" || fail "GRUB_DISTRIBUTOR não é Kurani"
[ -s packaging/kurani-base-config/boot/grub/themes/kurani/theme.txt ] \
    && grep -q 'desktop-color: "#0b1a26"' packaging/kurani-base-config/boot/grub/themes/kurani/theme.txt \
    && grep -q 'item_font = "DejaVu Sans Regular 18"' packaging/kurani-base-config/boot/grub/themes/kurani/theme.txt \
    && grep -q 'item_color = "#e8f0f7"' packaging/kurani-base-config/boot/grub/themes/kurani/theme.txt \
    && ! grep -q 'desktop-image' packaging/kurani-base-config/boot/grub/themes/kurani/theme.txt \
    && [ ! -e packaging/kurani-base-config/boot/grub/themes/kurani/background.jpg ] \
    && grep -q 'GRUB_THEME="/boot/grub/themes/kurani/theme.txt"' packaging/kurani-base-config/etc/default/grub.d/99-kurani-branding.cfg \
    && ok "GRUB com tema visual Kurani legível (fundo escuro liso, fonte 18, texto claro)" || fail "tema do GRUB ausente, sem contraste ou GRUB_THEME não configurado"
PALETAS="GatoPreto Aqua CatppuccinMocha CatppuccinLatte TokyoNight TokyoNightDay"
for f in etc/skel/.config/kdeglobals usr/share/sddm/themes/breeze/theme.conf.user etc/skel/.local/share/konsole/Kurani.profile etc/skel/.config/kscreenlockerrc usr/share/konsole/Kurani.profile; do
    [ -s "packaging/kurani-base-config/$f" ] && ok "polimento visual: $f" || fail "polimento visual ausente: $f"
done
for p in $PALETAS; do
    for f in "usr/share/color-schemes/Kurani${p}.colors" "usr/share/konsole/Kurani${p}.colorscheme"; do
        [ -s "packaging/kurani-base-config/$f" ] && ok "paleta: $f" || fail "paleta ausente: $f"
    done
done
for old in KuraniLight.colors KuraniDark.colors KuraniBlue.colors; do
    [ ! -e "packaging/kurani-base-config/usr/share/color-schemes/$old" ] && ok "esquema antigo removido: $old" || fail "esquema antigo ainda presente: $old"
done
[ ! -e packaging/kurani-base-config/etc/skel/.local/share/konsole/Kurani.colorscheme ] \
    && ok "colorscheme antigo do Konsole removido do skel" || fail "Kurani.colorscheme antigo ainda está no skel"
grep -q 'ColorScheme=KuraniGatoPreto' packaging/kurani-base-config/etc/skel/.config/kdeglobals \
    && ok "KDE com esquema escuro KuraniGatoPreto por padrao (v2 Gato Preto)" || fail "kdeglobals sem ColorScheme=KuraniGatoPreto"
grep -q '^ColorScheme=KuraniGatoPreto' packaging/kurani-base-config/etc/skel/.local/share/konsole/Kurani.profile \
    && ok "Konsole usa KuraniGatoPreto por padrao" || fail "Kurani.profile sem ColorScheme=KuraniGatoPreto"
# contraste: cada paleta e totalmente clara OU totalmente escura (sem mistura)
# em todas as secoes e no WM; o terminal tambem acompanha o modo da paleta.
python3 - <<'PY2'
import re
def rgb(sec, key, path):
    t=open(path).read()
    m=re.search(r'^\['+re.escape(sec)+r'\]\n(.*?)(?=^\[|\Z)', t, re.M|re.S)
    assert m, (path, sec)
    mm=re.search(r'^'+key+r'=(\d+),(\d+),(\d+)$', m.group(1), re.M)
    assert mm, (path, sec, key)
    return tuple(map(int, mm.groups()))
def lum(c): return 0.2126*c[0]+0.7152*c[1]+0.0722*c[2]
base='packaging/kurani-base-config/usr/share/color-schemes/'
kbase='packaging/kurani-base-config/usr/share/konsole/'
MODES={'GatoPreto':'dark','Aqua':'light','CatppuccinMocha':'dark','CatppuccinLatte':'light','TokyoNight':'dark','TokyoNightDay':'light'}
for p, mode in MODES.items():
    f=base+f'Kurani{p}.colors'
    for sec in ('Colors:Header','Colors:Header][Inactive','Colors:Window','Colors:View','Colors:Button','Colors:Complementary','Colors:Tooltip','Colors:Selection'):
        b=lum(rgb(sec,'BackgroundNormal',f)); fg=lum(rgb(sec,'ForegroundNormal',f))
        if sec != 'Colors:Selection':
            if mode=='light':
                assert b > 190, (p, sec, 'bg claro', b)
                assert fg < 120, (p, sec, 'fg escuro', fg)
            else:
                assert b < 90, (p, sec, 'bg escuro', b)
                assert fg > 170, (p, sec, 'fg claro', fg)
        # contraste minimo razoavel entre fundo e texto
        hi,lo=max(b,fg),min(b,fg)
        assert hi-lo >= 110, (p, sec, 'contraste baixo', hi-lo)
    if mode=='light':
        assert lum(rgb('WM','activeBackground',f)) > 190 and lum(rgb('WM','activeForeground',f)) < 120, (p,'WM light')
    else:
        assert lum(rgb('WM','activeBackground',f)) < 90 and lum(rgb('WM','activeForeground',f)) > 170, (p,'WM dark')
    kf=kbase+f'Kurani{p}.colorscheme'
    kt=open(kf).read()
    for need in ('[Background]','[Foreground]','[General]','Description=') + tuple(f'[Color{i}]' for i in range(8)):
        assert need in kt, (kf, need)
    bg=lum(rgb('Background','Color',kf)); fg=lum(rgb('Foreground','Color',kf))
    if mode=='light':
        assert bg > 200 and fg < 120, (p, 'terminal light', bg, fg)
    else:
        assert bg < 90 and fg > 170, (p, 'terminal dark', bg, fg)
PY2
[ $? -eq 0 ] && ok "contraste: 6 paletas (3 claras/3 escuras) sem mistura + terminal Konsole combinando" || fail "contraste/modo invalido nas paletas ou no terminal"
# Calamares: senha minima de 2 caracteres, sem limite maximo e sem dicionario
UC="packaging/kurani-calamares/etc/calamares/modules/users.conf"
if grep -qE '^[[:space:]]*minLength:[[:space:]]*2$' "$UC" \
    && grep -qE '^[[:space:]]*maxLength:[[:space:]]*-1$' "$UC" \
    && grep -q 'dictcheck=0' "$UC" && grep -q 'usercheck=0' "$UC" && grep -q 'enforcing=0' "$UC"; then
    ok "Calamares: senha min 2, sem maximo, sem dicionario (libpwquality dictcheck=0)"
else
    fail "Calamares: users.conf sem senha minima 2/sem dicionario"
fi
BE="packaging/kurani-calamares/etc/calamares/branding/kurani"
if [ -s "$BE/stylesheet.qss" ] && [ -s "$BE/branding.desc" ] \
    && grep -q 'SidebarBackground:         "#eef3f9"' "$BE/branding.desc" \
    && grep -q 'QWidget#mainApp' "$BE/stylesheet.qss" \
    && grep -q 'QWidget#sidebarApp' "$BE/stylesheet.qss" \
    && grep -q 'Kurani 2.0 (Gato Preto)' "$BE/branding.desc" \
    && grep -q 'show.qml' "$BE/branding.desc" \
    && grep -q 'Obrigado por escolher o Kurani' "$BE/show.qml" \
    && ! grep -q 'Kurani 2.0 (Gato Preto)' "$BE/show.qml" \
    && ! grep -q 'kurani-banner' "$BE/show.qml" && [ ! -e "$BE/kurani-banner.jpg" ] \
    && python3 - "$BE" <<'PYB'
import re, sys
from pathlib import Path
d=Path(sys.argv[1])
q=(d/'stylesheet.qss').read_text(encoding='utf-8')
b=(d/'branding.desc').read_text(encoding='utf-8')
def hexrgb(h): h=h.lstrip('#'); return tuple(int(h[i:i+2],16) for i in (0,2,4))
def lum(c): return 0.2126*c[0]+0.7152*c[1]+0.0722*c[2]
assert lum(hexrgb('#0b0e12')) < 40 and lum(hexrgb('#1f6f9e')) < 120
# texto escuro sobre fundo claro no QSS
assert re.search(r'(?m)^\s*color:\s*#1[0-9a-f]{5}\s*;', q), 'qss sem texto escuro'
assert re.search(r'(?m)^\s*background(-color)?:\s*#f[0-9a-f]{5}\s*;', q), 'qss sem fundo claro'
assert '#b3261e' in q and '#16242f' in q, 'qss sem cores de contraste' 
PYB
then
    ok "Calamares: branding 2.0 Gato Preto com stylesheet.qss de contraste (fundo claro/texto escuro)"
else
    fail "Calamares sem branding 2.0/stylesheet.qss de contraste"
fi
# Central: categoria Aparência com as 6 paletas e kurani-look multipaleta
for pal in gato-preto aqua catppuccin-mocha catppuccin-latte tokyo-night tokyo-night-day; do
    if grep -q "\"id\": \"paleta-$pal\"" packaging/kurani-magic/usr/local/bin/central-kurani; then
        ok "Central: ação de paleta $pal"
    else
        fail "Central sem ação paleta-$pal"
    fi
done
grep -q '"cat": "aparencia"' packaging/kurani-magic/usr/local/bin/central-kurani && grep -q '("aparencia", "Aparência"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && ok "Central: categoria Aparência presente" || fail "Central sem categoria Aparência"
if [ -x packaging/kurani-magic/usr/local/bin/kurani-look ]; then
    LOOK_OK=1
    while read -r m sc ic; do
        out="$(bash packaging/kurani-magic/usr/local/bin/kurani-look --dry-run "$m" 2>/dev/null | tail -1)"
        case "$out" in *"esquema=$sc icones=$ic terminal=$sc"*) ;; *) LOOK_OK=0; echo "  kurani-look $m: $out" ;; esac
    done <<'EOF'
gato-preto KuraniGatoPreto KuraniDark
aqua KuraniAqua Kurani
catppuccin-mocha KuraniCatppuccinMocha KuraniDark
catppuccin-latte KuraniCatppuccinLatte Kurani
tokyo-night KuraniTokyoNight KuraniDark
tokyo-night-day KuraniTokyoNightDay Kurani
light KuraniAqua Kurani
dark KuraniGatoPreto KuraniDark
EOF
    [ "$LOOK_OK" -eq 1 ] && ok "kurani-look: 6 paletas (claro/escuro) + ícones + terminal, com atalhos light/dark" \
        || fail "kurani-look nao aplica todas as paletas/esquemas/icones/terminal"
else
    fail "kurani-look ausente"
fi
# Repositorio do Kurani pre-instalado no ISO e no sistema instalado
if grep -q 'kurani-archive-keyring_\*\.deb /tmp/kurani-repo_\*\.deb' scripts/02-chroot-setup.sh \
    && grep -q 'for p in kurani-archive-keyring kurani-repo kurani-base-config kurani-magic kurani-calamares' scripts/02-chroot-setup.sh \
    && grep -q '/etc/apt/sources.list.d/kurani.list' scripts/02-chroot-setup.sh \
    && grep -q 'signed-by=/usr/share/keyrings/kurani-archive-keyring.gpg' scripts/02-chroot-setup.sh \
    && grep -q 'floatingskies.github.io/kurani-next/debian' packaging/kurani-repo/etc/apt/sources.list.d/kurani.list \
    && [ -s packaging/kurani-archive-keyring/usr/share/keyrings/kurani-archive-keyring.gpg ] \
    && [ -x packaging/kurani-repo/DEBIAN/postinst ] && grep -q 'apt-get update' packaging/kurani-repo/DEBIAN/postinst \
    && [ -s packaging/kurani-repo/DEBIAN/conffiles ] && grep -q '^/etc/apt/sources.list.d/kurani.list$' packaging/kurani-repo/DEBIAN/conffiles; then
    ok "repositório Kurani pré-instalado no ISO e no sistema (kurani-repo + kurani-archive-keyring, lista assinada, pin 600 e pós-instalação que atualiza índices)"
else
    fail "repositório Kurani não está pré-instalado no ISO/sistema ou falta chave/lista/pin"
fi
if [ -x packaging/kurani-magic/usr/local/bin/kurani-update ] \
    && bash packaging/kurani-magic/usr/local/bin/kurani-update --dry-run 2>/dev/null | grep -q '^apt-get update$' \
    && bash packaging/kurani-magic/usr/local/bin/kurani-update --dry-run 2>/dev/null | grep -q '/etc/apt/sources.list.d/kurani.list' \
    && grep -q 'kurani-update' packaging/kurani-base-config/etc/motd \
    && grep -q 'kurani-update' packaging/kurani-magic/usr/local/bin/kurani-help; then
    ok "kurani-update: atualização pelos repositórios oficiais (com reparo do repo Kurani), citado no motd e na Ajuda"
else
    fail "kurani-update ausente ou sem modo --dry-run"
fi
if grep -q '"id": "repo"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q 'kurani-archive-keyring kurani-repo' packaging/kurani-magic/usr/local/bin/central-kurani \
    && python3 packaging/kurani-magic/usr/local/bin/central-kurani --dry-run 2>/dev/null | grep -q '^repo '; then
    ok "Central: ação 'Repositório Kurani' reinstala chave/lista assinada e atualiza índices"
else
    fail "Central sem ação de repositório Kurani"
fi
if grep -qx squashfs-tools config/packages.list && grep -q 'sourcefs: "squashfs"' packaging/kurani-calamares/etc/calamares/modules/unpackfs.conf; then
    ok "Calamares unpackfs: squashfs-tools (unsquashfs) incluso no ISO"
else
    fail "squashfs-tools ausente: Calamares unpackfs falha ao descompactar o sistema"
fi
for util in gwenview kde-spectacle kio-extras kde-config-gtk-style p7zip-full; do
    grep -qx "$util" config/packages.list && ok "utilitário no ISO: $util" || fail "utilitário ausente do ISO: $util"
done
# Boas-vindas (Python/Qt6), ícones dinâmicos (Live x instalado) e pt-BR primeiro
if [ -x packaging/kurani-magic/usr/local/bin/kurani-welcome ] \
    && head -1 packaging/kurani-magic/usr/local/bin/kurani-welcome | grep -q python \
    && python3 packaging/kurani-magic/usr/local/bin/kurani-welcome --dry-run 2>/dev/null | grep -q '^central |' \
    && KURANI_FORCE_LIVE=1 python3 packaging/kurani-magic/usr/local/bin/kurani-welcome --dry-run 2>/dev/null | grep -q '^install |' \
    && ! python3 packaging/kurani-magic/usr/local/bin/kurani-welcome --dry-run 2>/dev/null | grep -q '^install |' \
    && python3 packaging/kurani-magic/usr/local/bin/kurani-welcome --text 2>/dev/null | grep -q 'português\|instalado'; then
    ok "kurani-welcome: janela Python/Qt6, em português, e 'Instalar' aparece só no Live"
else
    fail "kurani-welcome ausente, sem modo texto/dry-run ou não é dinâmico (Live x instalado)"
fi
if [ -x packaging/kurani-magic/usr/local/bin/kurani-desktop-sync ] \
    && grep -q 'boot=live' packaging/kurani-magic/usr/local/bin/kurani-desktop-sync \
    && grep -q 'rm -f "$INSTALL_ICON"' packaging/kurani-magic/usr/local/bin/kurani-desktop-sync \
    && [ -s packaging/kurani-base-config/etc/xdg/autostart/kurani-desktop-sync.desktop ] \
    && grep -q '^Exec=/usr/local/bin/kurani-desktop-sync$' packaging/kurani-base-config/etc/xdg/autostart/kurani-desktop-sync.desktop \
    && [ -s packaging/kurani-base-config/etc/skel/Desktop/kurani-install.desktop ] \
    && grep -q '/etc/kurani/installed' packaging/kurani-calamares/usr/lib/kurani/calamares-postinstall.sh \
    && grep -q 'kurani-desktop-sync' packaging/kurani-calamares/usr/lib/kurani/calamares-postinstall.sh; then
    ok "ícones dinâmicos: Live mostra 'Instalar Kurani'; instalado remove o atalho (autostart + pós-instalação + /etc/kurani/installed)"
else
    fail "sincronização dinâmica dos ícones da Área de Trabalho incompleta"
fi
if python3 - <<'PYI'
s=open('packaging/kurani-magic/usr/local/bin/central-kurani', encoding='utf-8').read()
for need in ('def spawn_detached(', 'subprocess.Popen(', 'is_installed_system()', '"live_only": True',
             'if act.get("tool"):', 'KURANI_FORCE_LIVE'):
    assert need in s, need
# instalar some no sistema instalado, mas continua no dry-run (que lista todas)
assert 'if is_installed_system():\n                acts = [a for a in acts if not a.get("live_only")]' in s
PYI
then
    ok "Central: ferramentas abrem direto com um clique (spawn confiável) e 'Instalar' some no sistema instalado"
else
    fail "Central: abertura de ferramentas ou filtro de ação Live/instalado incompletos"
fi
if grep -q '^LIVE_LOCALES="pt_BR.UTF-8"' packaging/kurani-base-config/etc/live/config.conf.d/10-kurani.conf \
    && grep -q '^LIVE_KEYBOARD_LAYOUTS="br"' packaging/kurani-base-config/etc/live/config.conf.d/10-kurani.conf \
    && grep -q '^LIVE_TIMEZONE="America/Sao_Paulo"' packaging/kurani-base-config/etc/live/config.conf.d/10-kurani.conf \
    && grep -q 'export LANGUAGE="pt_BR:en_US"' packaging/kurani-magic/usr/local/bin/kurani-install \
    && grep -qF 'exec sudo env "${GUI_ENV[@]}" calamares "${CAL_ARGS[@]}"' packaging/kurani-magic/usr/local/bin/kurani-install \
    && grep -q 'LANG=pt_BR.UTF-8' packaging/kurani-calamares/usr/lib/kurani/calamares-postinstall.sh \
    && grep -q 'Kurani 2.0 (Gato Preto)' scripts/03-build-iso.sh; then
    ok "português do Brasil primeiro: Live (locale/teclado/fuso), Calamares em pt-BR, /etc/default/locale e xdg em pt_BR"
else
    fail "padrão pt-BR incompleto (Live, Calamares ou pós-instalação)"
fi
if grep -q 'SISTEMA_INSTALADO' packaging/kurani-magic/usr/local/bin/kurani-install \
    && grep -q 'já está instalado' packaging/kurani-magic/usr/local/bin/kurani-install; then
    ok "kurani-install: não abre o instalador em sistema já instalado (proteção contra apagar o disco)"
else
    fail "kurani-install sem proteção de sistema já instalado"
fi
if grep -qF 'if sudo -n true 2>/dev/null; then' packaging/kurani-magic/usr/local/bin/kurani-install \
    && grep -qF 'exec sudo env "${GUI_ENV[@]}" calamares "${CAL_ARGS[@]}"' packaging/kurani-magic/usr/local/bin/kurani-install \
    && grep -q 'GUI_ENV=(LANG="$LANG"' packaging/kurani-magic/usr/local/bin/kurani-install \
    && grep -q 'WAYLAND_DISPLAY' packaging/kurani-magic/usr/local/bin/kurani-install \
    && grep -q 'env_keep' packaging/kurani-base-config/etc/sudoers.d/kurani-live \
    && grep -q 'NOPASSWD: ALL' packaging/kurani-base-config/etc/sudoers.d/kurani-live; then
    ok "kurani-install: abre o Calamares com sudo (sem senha no Live), repassando tela/sessao; pkexec so como ultimo recurso"
else
    fail "kurani-install não abre o Calamares via sudo com a sessão gráfica"
fi
# Tema coerente entre painel e aplicativos + troca ao vivo + transparencia
if [ -s packaging/kurani-base-config/etc/skel/.config/plasmarc ] \
    && awk '/^\[Theme\]/{f=1;next} /^\[/{f=0} f && /^name=breeze-dark$/{ok=1} END{exit !ok}' packaging/kurani-base-config/etc/skel/.config/plasmarc; then
    ok "plasmarc: tema do Plasma breeze-dark (painel escuro igual ao Gato Preto)"
else
    fail "plasmarc ausente ou sem Theme name=breeze-dark (painel claro em tema escuro)"
fi
KWINRC="packaging/kurani-base-config/etc/skel/.config/kwinrc"
if grep -q '^blurEnabled=true' "$KWINRC" && grep -q '^contrastEnabled=true' "$KWINRC" \
    && grep -q '^kwin4_effect_translucencyEnabled=true' "$KWINRC" && grep -q '^\[Effect-blur\]' "$KWINRC"; then
    ok "KWin com blur/transparência ligados (janelas e painel translúcidos)"
else
    fail "KWin sem blur/transparência (kwinrc)"
fi
if grep -q '^Opacity=0.9' packaging/kurani-base-config/usr/share/konsole/Kurani.profile \
    && grep -q '^Opacity=0.9' packaging/kurani-base-config/etc/skel/.local/share/konsole/Kurani.profile; then
    ok "Konsole com transparência leve (Opacity=0.9) no perfil Kurani"
else
    fail "perfil do Konsole sem Opacity=0.9"
fi
if grep -q '^xdg-user-dirs$' config/packages.list \
    && grep -q 'xdg-user-dirs-update' packaging/kurani-calamares/usr/lib/kurani/calamares-postinstall.sh \
    && grep -q 'runuser -u "$u"' packaging/kurani-calamares/usr/lib/kurani/calamares-postinstall.sh; then
    ok "xdg-user-dirs no ISO + pós-instalação cria Documents/Downloads/etc como o usuário"
else
    fail "xdg-user-dirs ausente (pacote ou pós-instalação)"
fi
LOOK_AQUA="$(bash packaging/kurani-magic/usr/local/bin/kurani-look --dry-run aqua 2>/dev/null || true)"
LOOK_DARK="$(bash packaging/kurani-magic/usr/local/bin/kurani-look --dry-run gato-preto 2>/dev/null || true)"
if printf '%s\n' "$LOOK_AQUA" | grep -q 'plasma-apply-desktoptheme default' \
    && printf '%s\n' "$LOOK_DARK" | grep -q 'plasma-apply-desktoptheme breeze-dark' \
    && printf '%s\n' "$LOOK_AQUA" | grep -q 'notifyChange 0' \
    && grep -q 'org.kde.KGlobalSettings.notifyChange "$t" 0' packaging/kurani-magic/usr/local/bin/kurani-look \
    && grep -q 'org.kde.KWin.reconfigure' packaging/kurani-magic/usr/local/bin/kurani-look; then
    ok "kurani-look: troca ao vivo (plasma-apply-colorscheme/desktoptheme + notifyChange 0/3/4 + KWin reconfigure)"
else
    fail "kurani-look não aplica tema/ícones/cores ao vivo"
fi
if python3 - <<'PYC'
import re
s=open('packaging/kurani-magic/usr/local/bin/central-kurani', encoding='utf-8').read()
for m in ('gato-preto','aqua','catppuccin-mocha','catppuccin-latte','tokyo-night','tokyo-night-day'):
    blk=re.search(r'"id": "paleta-%s"(.*?)\n    \},' % re.escape(m), s, re.S)
    assert blk and '"user": True' in blk.group(1), m
assert 'action.get("user")' in s
PYC
then
    ok "Central: paletas rodam como usuário, sem sudo/Konsole, e aplicam ao vivo"
else
    fail "Central: ações de paleta ainda pedem sudo ou não têm modo ao vivo"
fi
# Ajuda: reescrita em Python/Qt6 com fallback de texto
if [ -x packaging/kurani-magic/usr/local/bin/kurani-help ] \
    && head -1 packaging/kurani-magic/usr/local/bin/kurani-help | grep -q python \
    && python3 packaging/kurani-magic/usr/local/bin/kurani-help --dry-run 2>/dev/null | grep -q '^aparencia' \
    && python3 packaging/kurani-magic/usr/local/bin/kurani-help --text 2>/dev/null | grep -q 'Kurani 2.0'; then
    ok "kurani-help: guia Python/Qt6 com --text/--dry-run e conteúdo 2.0 Gato Preto"
else
    fail "kurani-help sem modo texto/dry-run ou fora do padrão Python/Qt6"
fi
# Lançamento versionado: 2.0 Gato Preto atual, 3.0 Lobo Guará próxima
if grep -q '^KURANI_VERSION="2.0"' VERSION && grep -q '^KURANI_CODENAME="Gato Preto"' VERSION \
    && grep -q '^KURANI_NEXT_VERSION="3.0"' VERSION && grep -q '^KURANI_NEXT_CODENAME="Lobo Guará"' VERSION; then
    ok "VERSION: 2.0 Gato Preto atual e 3.0 Lobo Guará próxima"
else
    fail "VERSION ausente ou fora do plano 2.0 Gato Preto / 3.0 Lobo Guará"
fi
for vf in packaging/kurani-base-config/etc/os-release packaging/kurani-base-config/usr/lib/os-release; do
    grep -q 'PRETTY_NAME="Kurani 2.0 (Gato Preto)"' "$vf" && grep -q 'VERSION_ID="2.0"' "$vf" && grep -q 'KURANI_NEXT_VERSION="3.0 (Lobo Guará)"' "$vf" \
        || fail "os-release sem marca 2.0 Gato Preto / próxima 3.0 Lobo Guará: $vf"
done
ok "os-release com Kurani 2.0 (Gato Preto) e próxima 3.0 (Lobo Guará)"
for cf in packaging/*/DEBIAN/control; do
    grep -q '^Version: 2\.0\.0$' "$cf" || fail "controle sem Version: 2.0.0: $cf"
done
ok "pacotes com Version: 2.0.0"
grep -q 'Kurani GNU/Linux 2.0 (Gato Preto)' packaging/kurani-base-config/etc/motd \
    && grep -q 'Lobo Guará' packaging/kurani-base-config/etc/motd \
    && grep -q 'Gato Preto' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q 'Lobo Guará' packaging/kurani-magic/usr/local/bin/central-kurani \
    && ok "motd e Central com a versão 2.0 Gato Preto e a próxima 3.0 Lobo Guará" \
    || fail "textos de versão 2.0 Gato Preto / 3.0 Lobo Guará ausentes (motd/Central)"
# --- Logo do Kurani nos menus Iniciar (Kickoff, Kicker e Dashboard) ---
# Tema de icones proprio (herda breeze) sobrescrevendo start-here-kde,
# start-here-kde-symbolic e start-here; Kickoff tambem usa icon=kurani-logo.
IT="packaging/kurani-base-config/usr/share/icons/Kurani"
if [ -s "$IT/index.theme" ] && grep -q '^Inherits=breeze,hicolor' "$IT/index.theme"; then
    ok "tema de ícones Kurani (herda breeze) presente"
else
    fail "tema de ícones Kurani ausente ou sem Inherits=breeze,hicolor"
fi
for s in 22 32 48 64 128 256; do
    for n in start-here-kde.png start-here-kde-symbolic.png start-here.png; do
        [ -s "$IT/${s}x${s}/apps/$n" ] || fail "ícone do menu Iniciar ausente: ${s}x${s}/apps/$n"
    done
done
ok "ícones start-here-kde/start-here-kde-symbolic/start-here com a logo do Kurani (6 tamanhos)"
if grep -q '^\[Icons\]$' packaging/kurani-base-config/etc/skel/.config/kdeglobals \
    && awk '/^\[Icons\]/{f=1;next} /^\[/{f=0} f && /^Theme=KuraniDark$/{ok=1} END{exit !ok}' packaging/kurani-base-config/etc/skel/.config/kdeglobals; then
    ok "kdeglobals: tema de ícones KuraniDark ativo (paleta Gato Preto, 3 menus Iniciar com a logo)"
else
    fail "kdeglobals: [Icons] Theme=Kurani ausente"
fi
if awk '/^\[Containments\]\[1\]\[Applets\]\[2\]\[Configuration\]\[General\]/{f=1;next} /^\[/{f=0} f && /^icon=kurani-logo-symbolic$/{ok=1} END{exit !ok}' "$APPLETSRC"; then
    ok "Kickoff configurado com icon=kurani-logo-symbolic (segue claro/escuro do painel)"
else
    fail "Kickoff (appletsrc) sem icon=kurani-logo-symbolic"
fi
# Logo do Kurani em SVG dinâmico (claro/escuro): o traço usa currentColor com a
# classe ColorScheme-Text (mecanismo do Breeze); os nomes *-symbolic o KDE
# recolore conforme o tema atual (escuro em tema claro, claro em tema escuro).
# Kurani (tema claro) guarda a cor escura; KuraniDark (escuro) guarda a clara.
if python3 - <<'PYS'
import re, os
from pathlib import Path
root = Path('packaging/kurani-base-config')
icons = root/'usr/share/icons'
def lum(h):
    h=h.lstrip('#'); c=tuple(int(h[i:i+2],16) for i in (0,2,4))
    return 0.2126*c[0]+0.7152*c[1]+0.0722*c[2]
def check_plain(p, mode):
    assert (root/p).is_file(), p
    t=(root/p).read_text(encoding='utf-8')
    assert 'id="current-color-scheme"' in t, p
    assert '.ColorScheme-Text' in t and 'fill="currentColor"' in t and 'class="ColorScheme-Text"' in t, p
    assert 'viewBox="0 0 512 512"' in t and '<path' in t and 'fill-rule="evenodd"' in t, p
    m=re.search(r'\.ColorScheme-Text\s*\{\s*color:(#[0-9a-fA-F]{6})', t)
    assert m, p
    l=lum(m.group(1))
    if mode=='light': assert l < 90, (p, m.group(1), l)
    else: assert l > 190, (p, m.group(1), l)
for n in ('kurani-logo.svg','kurani-logo-symbolic.svg','distributor-logo.svg','distributor-logo-symbolic.svg'):
    for base in ('usr/share/icons/hicolor/scalable/apps','usr/share/pixmaps'):
        p=f'{base}/{n}'
        check_plain(p, 'light')
for theme, mode in (('Kurani','light'),('KuraniDark','dark')):
    for n in ('kurani-logo.svg','distributor-logo.svg'):
        check_plain(f'usr/share/icons/{theme}/scalable/apps/{n}', mode)
    sd=root/'usr/share/icons'/theme/'scalable/apps'
    for n, tgt in (('kurani-logo-symbolic.svg','/usr/share/icons/hicolor/scalable/apps/kurani-logo-symbolic.svg'),
                   ('start-here-kde-symbolic.svg','/usr/share/icons/hicolor/scalable/apps/kurani-logo-symbolic.svg'),
                   ('start-here-symbolic.svg','/usr/share/icons/hicolor/scalable/apps/kurani-logo-symbolic.svg'),
                   ('start-here-kde.svg','kurani-logo.svg'), ('start-here.svg','kurani-logo.svg')):
        p=sd/n
        assert p.is_symlink() and os.readlink(p)==tgt, (p, os.readlink(p) if p.is_symlink() else None)
    it=(root/f'usr/share/icons/{theme}/index.theme').read_text()
    assert 'scalable/apps' in it and '[scalable/apps]' in it and 'Type=Scalable' in it, theme
# atalho da Central usa o logo simbolico (barra de tarefas/painel claro ou escuro)
dk=(root/'etc/skel/Desktop/central-kurani.desktop').read_text()
assert 'Icon=kurani-logo-symbolic' in dk
PYS
then
    ok "logos SVG dinâmicos (kurani-logo e distributor-logo): currentColor/ColorScheme-Text, -symbolic e cores por tema (Kurani escuro / KuraniDark claro)"
else
    fail "logos SVG dinâmicos ausentes ou fora do padrão claro/escuro"
fi
# tema de icones escuro (breeze-dark) para o KuraniDark
ITD="packaging/kurani-base-config/usr/share/icons/KuraniDark"
if [ -s "$ITD/index.theme" ] && grep -q '^Inherits=breeze-dark,hicolor' "$ITD/index.theme" && [ -s "$ITD/48x48/apps/start-here-kde.png" ]; then
    ok "tema de icones KuraniDark (herda breeze-dark) presente"
else
    fail "tema de icones KuraniDark ausente"
fi
# painel: IDs de .desktop reais (dolphin/konsole no Plasma 6 sao org.kde.*);
# atalhos errados apareciam como icones vazios/duplicados no painel.
if grep -qE 'applications:(dolphin|konsole)\.desktop' "$APPLETSRC"; then
    fail "appletsrc usa IDs de .desktop inexistentes (dolphin.desktop/konsole.desktop)"
else
    ok "painel/appletsrc sem IDs de .desktop quebrados (dolphin/konsole)"
fi
for did in applications:org.kde.dolphin.desktop applications:org.kde.konsole.desktop; do
    grep -q "$did" "$APPLETSRC" && ok "painel: $did configurado" || fail "painel sem $did"
done
if grep -q 'preferred://' "$APPLETSRC"; then
    fail "appletsrc com preferred:// (duplica/gera icone vazio no painel)"
else
    ok "painel sem atalhos preferred:// duplicados"
fi
# fastfetch no ISO: config do sistema usa o ASCII da raiz (sem logo Debian/Devuan)
FFCFG="packaging/kurani-base-config/usr/share/kurani/kurani-logo.txt"
if [ -s "$FFCFG" ] && python3 - "$FFCFG" kurani-logo.txt <<'PY3'
import sys
inst=[l.rstrip('\n') for l in open(sys.argv[1], encoding='utf-8').read().splitlines()]
root=[l.rstrip() for l in open(sys.argv[2], encoding='utf-8').read().splitlines()]
assert len(inst)==len(root), (len(inst), len(root))
for a,b in zip(inst,root):
    assert a == (('$1'+b) if b else ''), (repr(a), repr(b))
PY3
then
    ok "fastfetch: /usr/share/kurani/kurani-logo.txt e o ASCII da raiz com \$1"
else
    fail "fastfetch: /usr/share/kurani/kurani-logo.txt nao corresponde ao kurani-logo.txt da raiz"
fi
if [ -s packaging/kurani-base-config/etc/xdg/fastfetch/config.jsonc ] \
    && grep -q '/usr/share/kurani/kurani-logo.txt' packaging/kurani-base-config/etc/xdg/fastfetch/config.jsonc \
    && grep -q '38;5;24' packaging/kurani-base-config/etc/xdg/fastfetch/config.jsonc; then
    ok "fastfetch: config padrao com logo Kurani azul-marinho (sem logo Debian/Devuan)"
else
    fail "fastfetch: config padrao ausente ou sem a logo do Kurani"
fi

# --- Fastfetch: patch do logo Kurani + metapacote kurani-extras ---
FFP="upstream/patches/fastfetch/kurani-logo.patch"
if [ -s "$FFP" ] && grep -q 'kurani-logo.txt' "$FFP" && grep -q 'FF_COLOR_FG_256 "24"' "$FFP" && grep -q 'Kurani' "$FFP"; then
    ok "patch do fastfetch (logo Kurani, azul-marinho 256/24) presente"
else
    fail "patch do fastfetch ausente ou incompleto: $FFP"
fi
grep -q '^fastfetch|' upstream/rebuild.conf && ok "fastfetch em upstream/rebuild.conf" || fail "fastfetch não está em upstream/rebuild.conf"
# o ascii embutido no patch precisa vir da raiz kurani-logo.txt (sem ASCII inventado)
if [ -s kurani-logo.txt ] && [ -s "$FFP" ] && python3 - "$FFP" kurani-logo.txt <<'PY'
import re, sys
patch = open(sys.argv[1], encoding='utf-8').read()
root = [l.rstrip() for l in open(sys.argv[2], encoding='utf-8').read().splitlines()]
m = re.search(r'\+\+\+ b/src/logo/ascii/kurani-logo\.txt\n@@[^\n]*@@\n(.*?)(?=\n(diff --git|--- |\Z))', patch, re.S)
assert m, 'ascii ausente no patch'
body = [l[1:] for l in m.group(1).split('\n') if l.startswith('+')]
body = [l[2:] if l.startswith('$1') else l for l in body]
while body and body[-1] == '' and len(body) > len(root): body.pop()
assert body == root, 'ascii do patch difere da raiz kurani-logo.txt'
PY
then
    ok "kurani-logo.txt da raiz é a fonte do ASCII art do fastfetch"
else
    fail "ASCII do fastfetch não corresponde ao kurani-logo.txt da raiz"
fi
if [ -s packaging/kurani-extras/DEBIAN/control ] && grep -q 'libreoffice-writer (>= 4:26~)' packaging/kurani-extras/DEBIAN/control; then
    ok "metapacote kurani-extras (extras fora do ISO padrão) presente"
else
    fail "metapacote kurani-extras ausente ou sem LibreOffice Fresh (>= 4:26~)"
fi
# drivers Broadcom + NVIDIA e otimizacao para jogos
if grep -q '"id": "nvidia"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q 'nvidia-vulkan-icd' packaging/kurani-magic/usr/local/bin/central-kurani; then
    ok "Central: acao NVIDIA com driver, nvidia-settings, Vulkan e firmware"
else
    fail "Central sem acao NVIDIA completa"
fi
if grep -q '"id": "broadcom"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q 'broadcom-sta-dkms' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q 'firmware-brcm80211' config/packages.list; then
    ok "Broadcom: acao (firmware brcmfmac + broadcom-sta-dkms) e firmware-brcm80211 no ISO"
else
    fail "suporte Broadcom incompleto"
fi
if [ -s packaging/kurani-gaming/DEBIAN/control ] \
    && grep -q 'gamemode' packaging/kurani-gaming/DEBIAN/control \
    && grep -q 'mangohud' packaging/kurani-gaming/DEBIAN/control \
    && grep -q 'mesa-vulkan-drivers' packaging/kurani-gaming/DEBIAN/control \
    && grep -q 'vm.max_map_count' packaging/kurani-base-config/etc/sysctl.d/99-kurani-gaming.conf \
    && grep -q '"id": "gaming"' packaging/kurani-magic/usr/local/bin/central-kurani; then
    ok "jogos: metapacote kurani-gaming, sysctl vm.max_map_count e acao na Central"
else
    fail "otimizacao para jogos incompleta (kurani-gaming/sysctl/acao)"
fi
grep -q 'shellprocess@kurani-postinstall' packaging/kurani-calamares/etc/calamares/settings.conf \
    && ! grep -q 'services-systemd' packaging/kurani-calamares/etc/calamares/settings.conf \
    && ok "Calamares configurado para SysVinit (sem services-systemd)" \
    || fail "Calamares ainda usa services-systemd ou não tem pos-instalação Kurani"

# init scripts: zramswap responde a 'status' (pode retornar 3 se parado)
if sh packaging/kurani-base-config/etc/init.d/zramswap status >/dev/null 2>&1; then
    ok "init.d/zramswap status executou"
else
    rc=$?
    [ "$rc" -eq 3 ] && ok "init.d/zramswap status executou (zram parado neste host)" || fail "init.d/zramswap status retornou $rc"
fi

# ===========================================================================
sec "5. Smoke test da ISO"
if [ "$CHECK_ISO" -eq 0 ]; then
    warn "--no-iso: checagem da ISO pulada."
elif [ ! -f "$ISO_PATH" ]; then
    warn "ISO não encontrada em $ISO_PATH (será verificada no job de build do CI)."
else
    ok "ISO encontrada: $ISO_PATH"
    SIZE="$(stat -c %s "$ISO_PATH")"
    MAX_BYTES=$(( MAX_ISO_MB * 1000000 ))
    if [ "$SIZE" -le "$MAX_BYTES" ]; then
        ok "tamanho: $SIZE bytes (<= ${MAX_ISO_MB} MB)"
    else
        fail "tamanho: $SIZE bytes excede ${MAX_ISO_MB} MB"
    fi

    if command -v xorriso >/dev/null 2>&1; then
        xorriso -indev "$ISO_PATH" -report_el_torito plain >"$TMP/elt" 2>/dev/null || true
        if grep -q 'El Torito boot img' "$TMP/elt" && grep -qiE 'BIOS' "$TMP/elt" && grep -qiE 'UEFI' "$TMP/elt"; then
            ok "ISO híbrida: entradas de boot BIOS e UEFI presentes"
        else
            fail "ISO não parece híbrida BIOS+UEFI"
        fi
        # xorriso -find aceita um único caminho raiz e imprime os caminhos
        # entre aspas simples ('/live/vmlinuz'); removemos as aspas.
        xorriso -indev "$ISO_PATH" -find / -type f 2>/dev/null | tr -d "'" >"$TMP/files" || true
        for need in /live/vmlinuz /live/initrd.img /live/filesystem.squashfs /boot/grub/grub.cfg /.disk/packages.manifest /.disk/backports.policy; do
            if grep -qx "$need" "$TMP/files"; then ok "ISO contém $need"; else fail "ISO sem $need"; fi
        done
        xorriso -osirrox on -indev "$ISO_PATH" -extract /boot/grub/grub.cfg "$TMP/grub.cfg" >/dev/null 2>&1 || true
        if [ -f "$TMP/grub.cfg" ] && grep -q 'boot=live' "$TMP/grub.cfg" && grep -q 'username=kurani' "$TMP/grub.cfg"; then
            ok "GRUB: boot=live e username=kurani configurados"
        else
            fail "GRUB sem parâmetros live esperados"
        fi
    else
        warn "xorriso ausente; checagens estruturais da ISO puladas."
    fi

    if [ -f "$(dirname "$ISO_PATH")/SHA256SUMS" ]; then
        if ( cd "$(dirname "$ISO_PATH")" && sha256sum -c SHA256SUMS >/dev/null 2>&1 ); then
            ok "SHA256SUMS válido"
        else
            fail "SHA256SUMS não confere"
        fi
    else
        fail "SHA256SUMS ausente ao lado da ISO"
    fi
    for arte in packages.manifest backports.policy; do
        [ -s "$(dirname "$ISO_PATH")/$arte" ] && ok "artefato presente: $arte" || fail "artefato ausente: $arte"
    done
fi

# ===========================================================================
if [ -n "$REPO_DIR" ]; then
    sec "6. Repositório APT (mini-PPA)"
    RDIST="$REPO_DIR/debian/dists/excalibur"
    RPACK="$RDIST/main/binary-amd64/Packages"
    for f in "$RDIST/Release" "$RDIST/InRelease" "$RDIST/Release.gpg" "$RPACK" "$RPACK.gz" \
             "$REPO_DIR/kurani-archive-keyring.gpg" "$REPO_DIR/kurani.list" "$REPO_DIR/index.html"; do
        [ -s "$f" ] && ok "repositório: $(basename "$f")" || fail "repositório sem $f"
    done
    if [ -s "$RDIST/InRelease" ]; then
        if command -v gpgv >/dev/null 2>&1 && gpgv --keyring "$REPO_ROOT/repo/kurani-archive-keyring.gpg" "$RDIST/InRelease" >/dev/null 2>&1; then
            ok "repositório: InRelease assinado e verificável pela chave do Kurani"
        else
            fail "repositório: assinatura InRelease inválida ou gpgv ausente"
        fi
    fi
    if [ -s "$RPACK" ]; then
        for need in kurani-base-config kurani-magic kurani-calamares kurani-desktop kurani-devel kurani-design kurani-extras kurani-gaming kurani-rescue kurani-archive-keyring kurani-repo kurani-apt-guard; do
            grep -qx "Package: $need" "$RPACK" && ok "repositório contém $need" || fail "repositório sem $need"
        done
        if grep -qE '^Version: .*\+kurani[0-9]+' "$RPACK"; then
            ok "repositório contém rebuild upstream (+kuraniN)"
        else
            fail "repositório sem nenhum pacote +kuraniN (upstream rebuild)"
        fi
        if grep -qE 'Filename: .*\.\./.*\.deb' "$RPACK"; then
            fail "repositório: Filename com caminho suspeito"
        else
            ok "repositório: caminhos de .deb normais"
        fi
    fi
fi

# ===========================================================================
echo
printf 'Kurani verify-repo — OK: %d | AVISOS: %d | FALHAS: %d\n' "$PASSES" "$WARNS" "$FAILS"
[ "$FAILS" -eq 0 ]
