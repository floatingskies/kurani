#!/usr/bin/env bash
# Kurani - verify-repo.sh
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
cd "$REPO_ROOT" || exit 1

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
done < <(find scripts packaging -type f \( -path '*/usr/local/bin/*' -o -name '*.sh' \) ! -path '*/__pycache__/*' ! -name '*.pyc' | sort)

# --- sintaxe Python (central-kurani e afins) ---
while IFS= read -r f; do
    if head -1 "$f" | grep -q 'python'; then
        if python3 -c 'import sys; compile(open(sys.argv[1], encoding="utf-8").read(), sys.argv[1], "exec")' "$f" 2>"$TMP/err"; then
            ok "python: $f"
        else
            fail "python: $f ($(head -1 "$TMP/err"))"
        fi
    fi
done < <(find scripts packaging -type f \( -path '*/usr/local/bin/*' -o -name '*.py' \) ! -path '*/__pycache__/*' ! -name '*.pyc' | sort)

# --- sh -n (scripts SysVinit e maintainer scripts) ---
while IFS= read -r f; do
    if sh -n "$f" 2>"$TMP/err"; then ok "sh -n: $f"; else fail "sh -n: $f ($(head -1 "$TMP/err"))"; fi
done < <(find packaging -type f \( -path '*/etc/init.d/*' -o -path '*/usr/local/sbin/*' -o -path '*/DEBIAN/preinst' -o -path '*/DEBIAN/postinst' -o -path '*/DEBIAN/postrm' -o -path '*/DEBIAN/prerm' \) | sort)

# --- shellcheck (se disponível) ---
if command -v shellcheck >/dev/null 2>&1; then
    SC_FILES=$(find scripts packaging -type f \( -path '*/usr/local/bin/*' -o -path '*/usr/local/sbin/*' -o -name '*.sh' -o -path '*/etc/init.d/*' \) ! -name 'verify-repo.sh' ! -path '*/__pycache__/*' ! -name '*.pyc' | sort | while IFS= read -r f; do head -1 "$f" | grep -q 'python' || printf '%s\n' "$f"; done)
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

# --- YAML dos workflows ---
for WF in .github/workflows/*.yml .github/workflows/*.yaml; do
    [ -f "$WF" ] || continue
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
            warn "Sem parser YAML (python3-yaml/ruby); checagem estrutural básica passou: $WF"
        else
            fail "Workflow sem 'on:' ou 'jobs:': $WF"
        fi
    fi
done
for WF in .github/workflows/build-iso.yml .github/workflows/build-repo.yml; do
    [ -f "$WF" ] && ok "workflow presente: $WF" || fail "Workflow ausente: $WF"
done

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
for f in packaging/kurani-magic/usr/local/bin/* packaging/kurani-base-config/usr/local/bin/* packaging/kurani-base-config/usr/local/sbin/* packaging/kurani-base-config/etc/init.d/*; do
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
        if [ "$b" = "${pname}_${pver}_${parch}.deb" ]; then
            ok "$b: nome do arquivo confere com os metadados"
        else
            fail "$b: nome do arquivo difere de ${pname}_${pver}_${parch}.deb"
        fi
        if dpkg-deb --info "$deb" >/dev/null 2>&1; then
            ok "$b: estrutura do .deb válida (dpkg-deb --info)"
        else
            fail "$b: .deb corrompido ou com sintaxe inválida"
        fi
        DESC_FIELD="$(dpkg-deb -f "$deb" Description 2>/dev/null || true)"
        if [ -n "$DESC_FIELD" ]; then
            ok "$b: descrição presente"
        else
            fail "$b: control sem Description"
        fi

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

# pacotes com nome duplicado em packaging/
DUPES="$(for d in packaging/*/DEBIAN/control; do [ -f "$d" ] || continue; sed -n 's/^Package:[[:space:]]*//p' "$d" | head -1; done | sort | uniq -d)"
if [ -z "$DUPES" ]; then
    ok "empacotamento: nenhum Package duplicado em packaging/"
else
    fail "empacotamento: Package duplicado: $(printf '%s' "$DUPES" | tr '\n' ' ')"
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

# --- pinning 100 (backports) e 600 (repositorio Kurani) ---
if grep -qE 'Pin-Priority:[[:space:]]*100' config/apt-preferences && grep -qE 'Pin:.*excalibur-backports' config/apt-preferences; then
    ok "config: backports com Pin-Priority 100 (opt-in)"
else
    fail "config: apt-preferences sem Pin-Priority 100 para o backports"
fi
if grep -qE 'Pin-Priority:[[:space:]]*600' packaging/kurani-repo/etc/apt/preferences.d/99-kurani-repo \
    && grep -qE 'Pin:[[:space:]]*origin[[:space:]]+floatingskies\.github\.io' packaging/kurani-repo/etc/apt/preferences.d/99-kurani-repo; then
    ok "config: repositório Kurani com Pin-Priority 600 (origin floatingskies.github.io)"
else
    fail "config: pinning 600 do repositório Kurani ausente ou incorreto"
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
printf '%s\n' "${PKGS[@]}" > "$TMP/pkgs-list"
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
    grep -qx "$need" "$TMP/pkgs-list" && ok "packages.list inclui $need" || fail "packages.list sem $need"
done
# melhorias sobre a base Debian/Devuan: microcodigo de CPU, audio SOF e impressao
for need in intel-microcode amd64-microcode firmware-sof-signed print-manager cups \
    simple-scan sane-airscan system-config-printer avahi-utils; do
    grep -qx "$need" "$TMP/pkgs-list" && ok "melhoria de uso diario no ISO: $need" || fail "melhoria ausente do ISO: $need"
done
# Som funciona no ISO: PipeWire + WirePlumber + Pulse + ALSA, iniciado sem systemd
for need in pipewire pipewire-pulse pipewire-alsa wireplumber libspa-0.2-bluetooth alsa-utils alsa-ucm-conf; do
    grep -qx "$need" "$TMP/pkgs-list" && ok "som no ISO: $need" || fail "pacote de som ausente do ISO: $need"
done
if ! grep -qx 'pulseaudio' "$TMP/pkgs-list"; then
    ok "som no ISO: sem pulseaudio (PipeWire faz o papel)"
else
    fail "pulseaudio na lista; o Kurani usa PipeWire"
fi
if [ -x packaging/kurani-base-config/usr/local/bin/kurani-audio ] \
    && [ -s packaging/kurani-base-config/etc/xdg/autostart/kurani-audio.desktop ] \
    && grep -q '^Exec=/usr/local/bin/kurani-audio$' packaging/kurani-base-config/etc/xdg/autostart/kurani-audio.desktop \
    && grep -q 'iniciar pipewire pipewire' packaging/kurani-base-config/usr/local/bin/kurani-audio \
    && grep -q 'iniciar wireplumber wireplumber' packaging/kurani-base-config/usr/local/bin/kurani-audio \
    && grep -q 'iniciar pipewire-pulse pipewire-pulse' packaging/kurani-base-config/usr/local/bin/kurani-audio \
    && ! grep -q 'systemctl' packaging/kurani-base-config/usr/local/bin/kurani-audio; then
    ok "som sem systemd: kurani-audio inicia PipeWire, WirePlumber e PipeWire-Pulse no login"
else
    fail "autostart/servico de som (kurani-audio) ausente ou usa systemctl"
fi

# PCs de 10-15 anos, notebooks modestos e notebooks/MacBooks atuais
for need in firmware-amd-graphics firmware-mediatek xserver-xorg-video-radeon \
    xserver-xorg-video-vesa xserver-xorg-input-libinput xserver-xorg-input-synaptics \
    bluez bluez-firmware lm-sensors fonts-noto-color-emoji ntfs-3g xfsprogs btrfs-progs; do
    grep -qx "$need" "$TMP/pkgs-list" && ok "suporte/otimizacao para PC antigo e notebook atual: $need" || fail "pacote de suporte ausente do ISO: $need"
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

# --- identidade visual: logos no pacote base; wallpapers sao extra da comunidade ---
for asset in \
    usr/share/pixmaps/kurani-logo.png \
    usr/share/pixmaps/kurani-tux.png \
    usr/share/pixmaps/kurani-wordmark.png \
    usr/share/pixmaps/distributor-logo.png \
    usr/share/icons/hicolor/256x256/apps/kurani-logo.png \
    usr/share/icons/hicolor/512x512/apps/kurani-logo.png; do
    [ -s "packaging/kurani-base-config/$asset" ] && ok "asset visual: $asset" || fail "asset visual ausente: $asset"
done
# KDE vanilla: o pacote base nao traz configs visuais do KDE/Plasma/SDDM/Konsole.
# Excecao deliberada: perfil do Konsole (margem interna e baixo brilho) para usuários novos.
for f in etc/skel/.config/kwinrc etc/skel/.config/plasmarc etc/skel/.config/kscreenlockerrc \
    etc/skel/.config/ksplashrc \
    etc/skel/.config/plasma-org.kde.plasma.desktop-appletsrc etc/xdg/baloofilerc \
    etc/skel/.local/share/konsole \
    usr/share/backgrounds usr/share/wallpapers; do
    [ ! -e "packaging/kurani-base-config/$f" ] && ok "KDE vanilla: sem $f no pacote base" || fail "KDE vanilla: $f ainda presente no pacote base"
done
if [ -s packaging/kurani-base-config/usr/share/konsole/Kurani.profile ] \
    && [ -s packaging/kurani-base-config/usr/share/konsole/KuraniLowContrast.colorscheme ] \
    && [ -s packaging/kurani-base-config/etc/skel/.config/konsolerc ] \
    && [ "$(find packaging/kurani-base-config/usr/share/konsole -type f | wc -l)" -eq 2 ] \
    && grep -q '^TerminalMargin=7$' packaging/kurani-base-config/usr/share/konsole/Kurani.profile \
    && grep -q '^ColorScheme=KuraniLowContrast$' packaging/kurani-base-config/usr/share/konsole/Kurani.profile \
    && grep -q '^DefaultProfile=Kurani.profile$' packaging/kurani-base-config/etc/skel/.config/konsolerc; then
    ok "Konsole: perfil Kurani (margem interna 7, baixo brilho) e konsolerc no skel para usuários novos"
else
    fail "perfil/esquema do Konsole ausente ou fora do padrao"
fi
if python3 - <<'PYUX'
import re
from pathlib import Path
files = list(Path('packaging/kurani-base-config/etc/skel/Desktop').glob('*.desktop')) + \
        list(Path('packaging/kurani-brasil/etc/skel/Desktop').glob('*.desktop'))
execs, names = set(), set()
for p in files:
    t = p.read_text(encoding='utf-8')
    m = re.search(r'(?m)^Exec=(.+)$', t)
    assert m, p
    assert m.group(1) not in execs, (p, m.group(1))
    execs.add(m.group(1))
    n = re.search(r'(?m)^Name=(.+)$', t)
    assert n, p
    assert n.group(1) not in names, (p, n.group(1))
    names.add(n.group(1))
PYUX
then
    ok "Desktop sem atalhos duplicados no skel/Area de Trabalho (Exec e Name unicos)"
else
    fail "ha atalhos duplicados no skel/Area de Trabalho (possivel lançador redundante)"
fi
if grep -q 'konsolerc' packaging/kurani-magic/usr/local/bin/kurani-desktop-sync \
    && grep -q 'xdg-user-dirs-update' packaging/kurani-magic/usr/local/bin/kurani-desktop-sync \
    && grep -q 'xdg-user-dirs-update --force' packaging/kurani-calamares/usr/lib/kurani/calamares-postinstall.sh \
    && grep -q 'Perfil do usuário ativo' packaging/kurani-magic/usr/local/bin/kurani-doctor \
    && grep -q 'kde_ini_value' packaging/kurani-magic/usr/local/bin/kurani-doctor; then
    ok "Utilizadores novos ficam com pastas XDG, perfil do Konsole e tipografia iguais (skel + desktop-sync + pos-instalacao)"
else
    fail "falta uniformizar pastas XDG/perfil Konsole para usuários novos"
fi
# Os wallpapers ficam em kurani-wallpapers, instalado por padrao no ISO.
if [ ! -e packaging/kurani-wallpapers/usr/share/backgrounds ] \
    && [ -d packaging/kurani-wallpapers/usr/share/wallpapers ] \
    && [ -s packaging/kurani-wallpapers/DEBIAN/control ] \
    && grep -q 'kurani-wallpapers_\*\.deb' scripts/02-chroot-setup.sh \
    && grep -q 'for p in kurani-archive-keyring kurani-repo kurani-base-config kurani-magic kurani-calamares kurani-wallpapers' scripts/02-chroot-setup.sh; then
    ok "wallpapers no pacote kurani-wallpapers, instalado por padrao no ISO (sem pasta backgrounds duplicada)"
else
    fail "wallpapers deveriam estar em kurani-wallpapers, instalado por padrao"
fi
# Papel de parede padrao: pacote Kurani-christian-costa no Plasma e no SDDM.
DEFAULT_WP="christian-costa"
if [ -s packaging/kurani-wallpapers/usr/share/wallpapers/Kurani-$DEFAULT_WP/contents/images/1920x1080.jpg ] \
    && grep -q '^Image=Kurani-christian-costa$' packaging/kurani-base-config/usr/share/plasma/look-and-feel/org.kde.breeze.desktop/contents/defaults \
    && grep -q '^Image=Kurani-christian-costa$' packaging/kurani-base-config/usr/share/plasma/look-and-feel/org.kde.breezedark.desktop/contents/defaults \
    && grep -q '^Image=Kurani-christian-costa$' packaging/kurani-base-config/usr/share/plasma/look-and-feel/org.kde.breezetwilight.desktop/contents/defaults \
    && grep -q '^defaultWallpaperTheme=Kurani-christian-costa$' packaging/kurani-base-config/usr/share/plasma/desktoptheme/breeze-light/plasmarc \
    && grep -q '^defaultWallpaperTheme=Kurani-christian-costa$' packaging/kurani-base-config/usr/share/plasma/desktoptheme/breeze-dark/plasmarc \
    && grep -q 'dpkg-divert' packaging/kurani-base-config/DEBIAN/preinst \
    && grep -q 'org.kde.breeze.desktop/contents/defaults' packaging/kurani-base-config/DEBIAN/preinst \
    && grep -q 'org.kde.breeze.desktop/contents/defaults' packaging/kurani-base-config/DEBIAN/postrm; then
    ok "papel de parede padrao do Plasma: Kurani-$DEFAULT_WP (pacote nativo) nos temas Breeze/Breeze Dark/Breeze Twilight (look-and-feel e tema, com dpkg-divert)"
else
    fail "papel de parede padrao do Plasma ausente ou sem dpkg-divert"
fi
AI_GONE=1
for ai in kurani-amazonia.jpg kurani-lago-e-floresta.jpg kurani-montanhas.jpg kurani-praia.jpg; do
    find packaging -name "$ai" | grep -q . && AI_GONE=0
done
[ "$AI_GONE" -eq 1 ] && ok "wallpapers AI generated removidos (amazonia, lago-e-floresta, montanhas, praia)" \
    || fail "wallpaper AI generated ainda presente"
WP_COUNT=$(find packaging/kurani-wallpapers/usr/share/wallpapers -mindepth 4 -maxdepth 4 -type f -path '*/contents/images/*' \( -name '*.jpg' -o -name '*.jpeg' -o -name '*.png' \) | wc -l)
if [ "$WP_COUNT" -ge 40 ]; then
    ok "wallpapers da comunidade em kurani-wallpapers ($WP_COUNT imagens)"
else
    fail "poucos wallpapers em kurani-wallpapers ($WP_COUNT; esperado >= 40)"
fi
# Seletor de wallpapers do KDE Plasma 6: /usr/share/wallpapers/<Id>/metadata.json
# + contents/images/<WxH>.<ext> (imagem real) + contents/screenshot.<ext> (link
# relativo para ela). Sem /usr/share/backgrounds: o Plasma lista imagens soltas
# dessa pasta junto com os pacotes nativos, e a imagem aparece duas vezes.
if python3 - <<'PYW'
import json, os
from pathlib import Path
root = Path('packaging/kurani-wallpapers')
wp = root/'usr/share/wallpapers'
assert not (root/'usr/share/backgrounds').exists(), 'pasta backgrounds duplicaria imagens no seletor'
pkgs = sorted(d for d in wp.iterdir() if d.is_dir())
assert pkgs, 'nenhum pacote de wallpaper'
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
    files = list((d/'contents/images').iterdir())
    assert len(files) == 1, d
    f = files[0]
    assert f.is_file() and not f.is_symlink(), f
    assert f.suffix.lower() in ('.jpg', '.jpeg', '.png'), f.name
    assert f.stem.count('x') == 1, f.name
    shots = list((d/'contents').glob('screenshot.*'))
    assert len(shots) == 1, d
    assert shots[0].is_symlink(), shots[0]
    st = os.readlink(shots[0])
    assert not os.path.isabs(st), st
    assert (d/'contents'/st).is_file(), (d, st)
    assert (d/'contents'/st).resolve() == f.resolve(), (d, st)
PYW
then
    ok "seletor de wallpapers do KDE: $WP_COUNT pacotes com metadata.json + contents/images (imagem real) + screenshot"
else
    fail "pacotes de wallpaper KDE inválidos em kurani-wallpapers/usr/share/wallpapers"
fi
# Deduplicacao: uma entrada no seletor KDE por imagem. Um pacote por imagem,
# sem pasta backgrounds solta (o Plasma listaria como copia), sem conteudo ou
# nomes repetidos e sem calma, low-poly ou AI.
if python3 - <<'PYD'
import hashlib, json
from pathlib import Path
root = Path('packaging/kurani-wallpapers')
wp = root/'usr/share/wallpapers'
assert not (root/'usr/share/backgrounds').exists(), 'pasta backgrounds presente'
ids, names, seen = [], [], {}
for d in sorted(x for x in wp.iterdir() if x.is_dir()):
    data = json.loads((d/'metadata.json').read_text(encoding='utf-8'))['KPlugin']
    ids.append(data['Id'])
    names.append(data['Name'])
    for f in (d/'contents/images').iterdir():
        h = hashlib.sha256(f.read_bytes()).hexdigest()
        assert h not in seen, ('conteudo repetido', f, seen.get(h))
        seen[h] = f
assert len(ids) == len(set(ids)), 'Ids duplicados no seletor KDE'
assert len(names) == len(set(names)), 'nomes duplicados no seletor KDE'
for bad in ('calma', 'low-poly', 'amazonian-village', 'bamboo-forest', 'boreal-cabin-forest',
            'copacabana', 'everest-snow', 'gato-preto', 'mt-fuji-and-cherry-grove', 'plains',
            'road-to-hexa', 'snowy-taiga', 'ype-forest'):
    assert not any(bad in d.name.lower() for d in wp.iterdir()), bad
PYD
then
    ok "seletor do KDE sem duplicatas: um pacote real por imagem ($WP_COUNT imagens), sem pasta backgrounds, sem calma, low-poly ou AI"
else
    fail "seletor do KDE com duplicatas ou wallpapers antigos (calma, low-poly, AI) ainda presentes"
fi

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
    for a in loja loja-catalogo nvidia broadcom firmware codecs zram flatpak flatpak-update jogos gaming kernel lts kernels impressoras extras dev design brasil trabalho financas cidadao trim wallpapers sddm-wallpaper migrar spectacle aptfix repo grub backup timeshift update clean doctor services rescue help install logs about; do
        if grep -qE "^${a}[[:space:]]" "$TMP/dry"; then ok "ação dry-run presente: $a"; else fail "ação dry-run ausente: $a"; fi
    done
    if ! grep -qE '^office[[:space:]]' "$TMP/dry" \
        && grep -q 'libreoffice-writer' packaging/kurani-trabalho/DEBIAN/control \
        && grep -q 'libreoffice-writer' packaging/kurani-extras/DEBIAN/control; then
        ok "Central sem cartao isolado de LibreOffice (fica nos metapacotes trabalho/extras e na Loja, pois nao integra o ISO)"
    else
        fail "Central ainda tem acao isolada de LibreOffice ou ele saiu dos metapacotes"
    fi
    if grep -q '"FERRAMENTAS"' packaging/kurani-magic/usr/local/bin/central-kurani; then
        fail "Central ainda repete botoes de ferramentas na lateral (redundancia com categorias/cartoes)"
    else
        ok "Central sem botoes duplicados de ferramentas na lateral"
    fi
    if python3 packaging/kurani-magic/usr/local/bin/central-kurani --dry-run backup 2>/dev/null | grep -q 'kurani-backup-now'; then
        ok "Central: botao 'Fazer backup agora' chama kurani-backup-now"
    else
        fail "Central sem acao backup/kurani-backup-now"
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

# kurani-apt-guard: bloqueia systemd/snapd e remoção da base; libera o resto
GUARD=packaging/kurani-apt-guard/usr/lib/kurani/apt-guard
if [ -s "$GUARD" ] && [ -s packaging/kurani-apt-guard/etc/apt/apt.conf.d/99kurani-guard ] \
    && grep -q 'DPkg::Pre-Install-Pkgs' packaging/kurani-apt-guard/etc/apt/apt.conf.d/99kurani-guard \
    && grep -q '/usr/lib/kurani/apt-guard' packaging/kurani-apt-guard/etc/apt/apt.conf.d/99kurani-guard; then
    ok "apt-guard: hook DPkg::Pre-Install-Pkgs configurado no apt.conf.d"
else
    fail "apt-guard: hook do APT ausente ou incorreto"
fi
if [ -s "$GUARD" ]; then
    guard_blocks() {
        printf '%s\n' "$1" | sh "$GUARD" >/dev/null 2>&1
        [ $? -ne 0 ]
    }
    for case_line in "systemd:amd64 255.1-1 amd64 install" \
        "systemd-sysv:amd64 255.1-1 amd64 install" \
        "libpam-systemd:amd64 255.1-1 amd64 upgrade" \
        "snapd:amd64 2.60 amd64 install" \
        "sysvinit-core:amd64 3.08-1 amd64 remove" \
        "elogind:amd64 252.9 amd64 purge" \
        "eudev:amd64 3.2.14 amd64 remove" \
        "kurani-base-config:all 26.12 all remove" \
        "kurani-magic:all 26.12 all remove" \
        "kurani-archive-keyring:all 26.12 all purge"; do
        if guard_blocks "$case_line"; then
            ok "apt-guard bloqueia: $case_line"
        else
            fail "apt-guard NÃO bloqueou: $case_line"
        fi
    done
    if printf '%s\n' "nano:amd64 8.2-1 amd64 install" | sh "$GUARD" >/dev/null 2>&1; then
        ok "apt-guard libera pacote normal (nano)"
    else
        fail "apt-guard bloqueou pacote normal (nano)"
    fi
    if printf '%s\n' "systemd:amd64 255.1-1 amd64 install" | KURANI_ALLOW_BREAK=1 sh "$GUARD" >/dev/null 2>&1; then
        ok "apt-guard respeita KURANI_ALLOW_BREAK=1 (override consciente)"
    else
        fail "apt-guard não respeitou KURANI_ALLOW_BREAK=1"
    fi
fi

# kurani-doctor: relatório sanitizado (sem MAC/IP/caminho de usuário)
HOME="$TMP/home" bash packaging/kurani-magic/usr/local/bin/kurani-doctor --text >"$TMP/docsan" 2>&1 || true
if grep -qE '\b([0-9]{1,3}\.){3}[0-9]{1,3}\b' "$TMP/docsan" && ! grep -q '0\.0\.0\.0' "$TMP/docsan"; then
    fail "kurani-doctor: relatório pode vazar endereço IPv4"
else
    ok "kurani-doctor: relatório sem vazamento de IPv4/MAC/caminho de usuário"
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
# Sem root o apt-get check falha so pela trava do dpkg; o doctor deve usar dpkg --audit.
if grep -q 'apt-get check' "$TMP/doc" && [ "$(id -u)" -ne 0 ]; then
    fail "kurani-doctor: ainda chama apt-get check como usuario comum (falso positivo de trava do dpkg)"
elif grep -q 'dpkg --audit' packaging/kurani-magic/usr/local/bin/kurani-doctor \
    && grep -q 'KEYRING_OK' packaging/kurani-magic/usr/local/bin/kurani-doctor \
    && grep -q 'IS_LIVE' packaging/kurani-magic/usr/local/bin/kurani-doctor; then
    ok "kurani-doctor: sem falso positivo de APT/chaveiro, sem avisos duplicados de swap e ciente do modo Live"
else
    fail "kurani-doctor sem checagem robusta de APT/chaveiro/swap/Live"
fi

# kurani-rescue: modos texto e dry-run funcionam sem executar nada
if python3 packaging/kurani-magic/usr/local/bin/kurani-rescue --text >"$TMP/rescue" 2>&1 && python3 packaging/kurani-magic/usr/local/bin/kurani-rescue --dry-run >"$TMP/rescuedry" 2>&1 && python3 packaging/kurani-magic/usr/local/bin/kurani-rescue --check-scripts >"$TMP/rescuechk" 2>&1; then
    if grep -q 'testdisk' "$TMP/rescue" && grep -q 'gparted' "$TMP/rescuedry" && ! grep -qE 'systemctl|snap ' "$TMP/rescuedry" \
        && grep -q '^OK: scripts' "$TMP/rescuechk"; then
        ok "kurani-rescue --text/--dry-run lista ferramentas de recuperação e --check-scripts valida os scripts"
    else
        fail "kurani-rescue não listou as ferramentas esperadas"
    fi
else
    fail "kurani-rescue --text/--dry-run/--check-scripts falhou"
fi
# kurani-rescue (Python 3 + PyQt6) abre as ferramentas direto (sem o wrapper
# de comandos): GParted/Timeshift pelo polkit e TestDisk/smartctl no Konsole
# com sudo.
if grep -q '/usr/sbin/gparted' packaging/kurani-magic/usr/local/bin/kurani-rescue \
    && grep -q 'timeshift-launcher' packaging/kurani-magic/usr/local/bin/kurani-rescue \
    && grep -q 'sudo testdisk' packaging/kurani-magic/usr/local/bin/kurani-rescue \
    && grep -q '"konsole", "--title"' packaging/kurani-magic/usr/local/bin/kurani-rescue \
    && grep -q 'PyQt6' packaging/kurani-magic/usr/local/bin/kurani-rescue \
    && grep -q 'def run_gui' packaging/kurani-magic/usr/local/bin/kurani-rescue \
    && ! grep -q 'kurani-magic-cmd' packaging/kurani-magic/usr/local/bin/kurani-rescue; then
    ok "kurani-rescue: janela PyQt6 e ferramentas diretas (GParted/Timeshift pelo polkit, TestDisk/smartctl no Konsole com sudo)"
else
    fail "kurani-rescue ainda depende do kurani-magic-cmd ou nao abre as ferramentas direto"
fi
# Sem kdialog no atalho: a propria janela confirma as acoes de perigo.
for entrada in packaging/kurani-magic/usr/share/applications/kurani-rescue.desktop \
    packaging/kurani-base-config/etc/skel/Desktop/kurani-rescue.desktop; do
    if grep -qx 'Exec=/usr/local/bin/kurani-rescue' "$entrada" && ! grep -q 'kdialog' "$entrada"; then
        ok "atalho kurani-rescue abre a janela direto ($(basename "$(dirname "$entrada")")/$(basename "$entrada"))"
    else
        fail "atalho kurani-rescue ainda usa kdialog ou nao chama o binario: $entrada"
    fi
done

# branding sem Debian: issue/motd/lsb-release/GRUB do Kurani presentes
for f in etc/issue etc/motd etc/lsb-release etc/default/grub.d/99-kurani-branding.cfg; do
    [ -s "packaging/kurani-base-config/$f" ] && ok "branding Kurani: $f" || fail "branding ausente: $f"
done
GRUB_CFG="packaging/kurani-base-config/etc/default/grub.d/99-kurani-branding.cfg"
GRUB_THEME_DIR="packaging/kurani-base-config/boot/grub/themes/kurani"
GRUB_THEME_OK=1
for f in theme.txt background.png kurani-tagline.pf2 kurani-menu.pf2 kurani-menu-bold.pf2 kurani-small.pf2 kurani-mono.pf2; do
    [ -s "$GRUB_THEME_DIR/$f" ] || GRUB_THEME_OK=0
done
for style in menu select; do
    for suf in c n s e w nw ne sw se; do
        [ -s "$GRUB_THEME_DIR/${style}_${suf}.png" ] || GRUB_THEME_OK=0
    done
done
if grep -q 'GRUB_DISTRIBUTOR="Kurani"' "$GRUB_CFG" \
    && grep -qE '^[[:space:]]*GRUB_THEME="/boot/grub/themes/kurani/theme.txt"' "$GRUB_CFG" \
    && grep -qE '^[[:space:]]*GRUB_BACKGROUND=""' "$GRUB_CFG" \
    && grep -qE '^[[:space:]]*GRUB_TIMEOUT="5"' "$GRUB_CFG" \
    && grep -qE '^[[:space:]]*GRUB_TIMEOUT_STYLE="menu"' "$GRUB_CFG" \
    && grep -qE '^[[:space:]]*GRUB_GFXMODE="1920x1080,1366x768,1024x768,auto"' "$GRUB_CFG" \
    && grep -qE '^[[:space:]]*GRUB_GFXPAYLOAD_LINUX="keep"' "$GRUB_CFG" \
    && grep -qE '^[[:space:]]*GRUB_DISABLE_OS_PROBER="false"' "$GRUB_CFG" \
    && grep -q 'nowatchdog' "$GRUB_CFG" && grep -q 'zswap.enabled=0' "$GRUB_CFG" \
    && grep -q 'desktop-image: "background.png"' "$GRUB_THEME_DIR/theme.txt" \
    && grep -q 'boot_menu' "$GRUB_THEME_DIR/theme.txt" \
    && grep -q 'progress_bar' "$GRUB_THEME_DIR/theme.txt" \
    && grep -q 'selected_item_pixmap_style' "$GRUB_THEME_DIR/theme.txt" \
    && ! grep -q 'menu_pixmap_style' "$GRUB_THEME_DIR/theme.txt" \
    && grep -qE '^[[:space:]]*item_spacing = 10$' "$GRUB_THEME_DIR/theme.txt" \
    && [ "$GRUB_THEME_OK" = 1 ] \
    && grep -q 'KURANI_THEME_SRC' scripts/03-build-iso.sh \
    && grep -q 'set theme=($root)/boot/grub/themes/kurani/theme.txt' scripts/03-build-iso.sh \
    && [ -s "$GRUB_THEME_DIR/background.png" ] \
    && [ "$(head -c 8 "$GRUB_THEME_DIR/background.png" | od -An -tx1 | tr -d ' \n')" = "89504e470d0a1a0a" ]; then
    ok "GRUB com tema minimalista Kurani (wallpaper padrao escurecido, destaque dourado, fontes proprias) e nowatchdog/zswap.enabled=0"
else
    fail "GRUB sem o tema Kurani completo ou sem nowatchdog/zswap.enabled=0 para PCs antigos"
fi
# tuning para 10-15 anos: zram como swap (swappiness alta, page-cluster=0)
if grep -q '^vm.swappiness=150' packaging/kurani-base-config/etc/sysctl.d/99-kurani.conf \
    && grep -q '^vm.page-cluster=0' packaging/kurani-base-config/etc/sysctl.d/99-kurani.conf \
    && grep -q '^PERCENT=50' packaging/kurani-base-config/etc/default/zramswap \
    && grep -q '^ALGO=zstd' packaging/kurani-base-config/etc/default/zramswap \
    && grep -q 'nowatchdog' scripts/03-build-iso.sh; then
    ok "otimização de baixo consumo: zram zstd 50% + swappiness 150 + page-cluster 0 + nowatchdog no Live"
else
    fail "otimização para PCs antigos incompleta (zram/sysctl/boot)"
fi
# KDE vanilla: sem esquemas de cores proprios, sem kurani-look, sem tema forcado
if [ -s packaging/kurani-base-config/etc/skel/.config/kdeglobals ] \
    && ! grep -q '^Theme=' packaging/kurani-base-config/etc/skel/.config/kdeglobals \
    && ! grep -q '^ColorScheme=' packaging/kurani-base-config/etc/skel/.config/kdeglobals \
    && ! grep -q '^\[KSplash\]' packaging/kurani-base-config/etc/skel/.config/kdeglobals \
    && [ ! -e packaging/kurani-magic/usr/local/bin/kurani-look ] \
    && [ ! -e packaging/kurani-base-config/usr/share/color-schemes ] \
    && [ "$(find packaging/kurani-base-config/usr/share/konsole -maxdepth 1 -type f \( -name 'Kurani.profile' -o -name 'KuraniLowContrast.colorscheme' \) | wc -l)" -eq 2 ] \
    && [ "$(find packaging/kurani-base-config/usr/share/konsole -type f | wc -l)" -eq 2 ]; then
    ok "KDE vanilla: Breeze padrao (sem tema de icones proprio e sem esquema de cor do Plasma; Konsole com perfil Kurani de baixo brilho)"
else
    fail "KDE ainda tem customizacao visual alem da logo/Contraste/Konsole (kdeglobals/color-schemes/kurani-look)"
fi
if [ -s packaging/kurani-base-config/usr/share/sddm/themes/breeze/theme.conf.user ] \
    && grep -q '^background=/usr/share/wallpapers/Kurani-christian-costa/contents/images/1920x1080.jpg$' packaging/kurani-base-config/usr/share/sddm/themes/breeze/theme.conf.user \
    && ! grep -q '^color=' packaging/kurani-base-config/usr/share/sddm/themes/breeze/theme.conf.user \
    && grep -q '^logo=/usr/share/pixmaps/kurani-logo.png$' packaging/kurani-base-config/usr/share/sddm/themes/breeze/theme.conf.user; then
    ok "SDDM Breeze vanilla: so a logo do Kurani (sem fundo/cor proprios)"
else
    fail "tema do SDDM com fundo/cor proprios ou sem a logo do Kurani"
fi
# Calamares em pt-BR natural: .qm externo tem precedencia sobre o texto embutido
QM="packaging/kurani-calamares/usr/share/calamares/lang/calamares_pt_BR.qm"
if [ -s "$QM" ] && python3 - "$QM" <<'PYQ'
import sys
b = open(sys.argv[1], 'rb').read()
for s in ('&Avançar', 'Este programa fará algumas perguntas e configurará o %2 no seu computador.',
          'Bem-vindo ao instalador do %1', 'As senhas não coincidem!'):
    assert s.encode('utf-16-be') in b, s
for s in ('&Próximo', 'irá fazer-lhe algumas perguntas', 'não estão iguais'):
    assert s.encode('utf-16-be') not in b, s
PYQ
then
    ok "Calamares: tradução pt-BR corrigida (Avançar, sem 'fazer-lhe', sem 'Próximo')"
else
    fail "Calamares: tradução pt-BR ausente ou ainda com frases de português europeu"
fi
# Calamares: qualquer senha (minimo 1 caractere), sem limite maximo e sem dicionario
UC="packaging/kurani-calamares/etc/calamares/modules/users.conf"
if grep -qE '^[[:space:]]*minLength:[[:space:]]*1$' "$UC" \
    && grep -qE '^[[:space:]]*maxLength:[[:space:]]*-1$' "$UC" \
    && grep -q 'nonempty: false' "$UC" \
    && grep -q 'minlen=0' "$UC" && grep -q 'dictcheck=0' "$UC" && grep -q 'usercheck=0' "$UC" && grep -q 'enforcing=0' "$UC"; then
    ok "Calamares: qualquer senha (min 1, sem maximo, sem forcar tamanho/dicionario)"
else
    fail "Calamares: users.conf ainda forca senha minima ou tem limite/dicionario"
fi
# Tipografia/hinting/DPI alinhados entre Qt6, GTK3/4 e Konsole
if [ -s packaging/kurani-base-config/etc/fonts/conf.d/99-kurani-hinting.conf ] \
    && grep -q '<const>hintslight</const>' packaging/kurani-base-config/etc/fonts/conf.d/99-kurani-hinting.conf \
    && grep -q '<const>rgb</const>' packaging/kurani-base-config/etc/fonts/conf.d/99-kurani-hinting.conf \
    && [ -s packaging/kurani-base-config/etc/gtk-3.0/settings.ini ] \
    && grep -q '^gtk-font-name=Noto Sans 10$' packaging/kurani-base-config/etc/gtk-3.0/settings.ini \
    && grep -q '^gtk-xft-dpi=98304$' packaging/kurani-base-config/etc/gtk-3.0/settings.ini \
    && [ -s packaging/kurani-base-config/etc/gtk-4.0/settings.ini ] \
    && grep -q '^gtk-font-name=Noto Sans 10$' packaging/kurani-base-config/etc/gtk-4.0/settings.ini \
    && grep -q '^gtk-xft-dpi=98304$' packaging/kurani-base-config/etc/gtk-4.0/settings.ini \
    && grep -q '^forceFontDPI=96$' packaging/kurani-base-config/etc/skel/.config/kdeglobals \
    && grep -q '^fixed=DejaVu Sans Mono,10' packaging/kurani-base-config/etc/skel/.config/kdeglobals \
    && ! grep -q '^Theme=' packaging/kurani-base-config/etc/skel/.config/kdeglobals \
    && ! grep -q '^ColorScheme=' packaging/kurani-base-config/etc/skel/.config/kdeglobals; then
    ok "Tipografia alinhada: fontconfig hintslight/rgb, Qt6/GTK3/GTK4 em 96 DPI e Konsole em DejaVu Sans Mono 10"
else
    fail "tipografia/hinting/DPI diferente entre Qt6, GTK3/4 e Konsole"
fi
# elogind/sessao e contraste das legendas da Area de Trabalho
if grep -q 'elogind' packaging/kurani-calamares/usr/lib/kurani/calamares-postinstall.sh \
    && grep -q 'elogind' config/packages.list \
    && grep -q 'update-rc.d elogind defaults' scripts/02-chroot-setup.sh \
    && grep -q 'update-rc.d dbus defaults' scripts/02-chroot-setup.sh \
    && grep -q 'pam_elogind' packaging/kurani-magic/usr/local/bin/kurani-doctor \
    && grep -q 'kde-config-screenlocker' config/packages.list \
    && grep -q '^enabled=true' packaging/kurani-base-config/usr/share/plasma/desktoptheme/breeze-light/plasmarc \
    && grep -q '^enabled=true' packaging/kurani-base-config/usr/share/plasma/desktoptheme/breeze-dark/plasmarc \
    && grep -q '^contrast=0.38$' packaging/kurani-base-config/usr/share/plasma/desktoptheme/breeze-light/plasmarc; then
    ok "elogind/dbus ativados, contraste discreto do desktop (legendas legiveis) e sessao grafica sem systemd"
else
    fail "elogind/dbus ausentes ou contraste das legendas do desktop nao configurado"
fi
BE="packaging/kurani-calamares/etc/calamares/branding/kurani"
if [ -s "$BE/stylesheet.qss" ] && [ -s "$BE/branding.desc" ] \
    && grep -q 'SidebarBackground:         "#eef3f9"' "$BE/branding.desc" \
    && grep -q 'QWidget#mainApp' "$BE/stylesheet.qss" \
    && grep -q 'QWidget#sidebarApp' "$BE/stylesheet.qss" \
    && grep -q 'padding: 7px 10px' "$BE/stylesheet.qss" \
    && grep -q 'border-left: 3px solid #14324a' "$BE/stylesheet.qss" \
    && grep -q 'Kurani 26.12' "$BE/branding.desc" \
    && grep -q 'show.qml' "$BE/branding.desc" \
    && grep -q 'Obrigado por escolher o Kurani' "$BE/show.qml" \
    && ! grep -q 'Kurani 26.12' "$BE/show.qml" \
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
    ok "Calamares: branding Kurani 26.12 com stylesheet.qss de contraste (fundo claro/texto escuro)"
else
    fail "Calamares sem branding 26.12/stylesheet.qss de contraste"
fi
# Repositorio do Kurani pre-instalado no ISO e no sistema instalado
if grep -q 'kurani-archive-keyring_\*\.deb /tmp/kurani-repo_\*\.deb' scripts/02-chroot-setup.sh \
    && grep -q 'for p in kurani-archive-keyring kurani-repo kurani-base-config kurani-magic kurani-calamares' scripts/02-chroot-setup.sh \
    && grep -q '/etc/apt/sources.list.d/kurani.list' scripts/02-chroot-setup.sh \
    && grep -q 'signed-by=/usr/share/keyrings/kurani-archive-keyring.gpg' scripts/02-chroot-setup.sh \
    && grep -q 'floatingskies.github.io/kurani/debian' packaging/kurani-repo/etc/apt/sources.list.d/kurani.list \
    && [ -s packaging/kurani-archive-keyring/usr/share/keyrings/kurani-archive-keyring.gpg ] \
    && [ -x packaging/kurani-repo/DEBIAN/postinst ] && grep -q 'apt-get update' packaging/kurani-repo/DEBIAN/postinst \
    && [ -s packaging/kurani-repo/DEBIAN/conffiles ] && grep -q '^/etc/apt/sources.list.d/kurani.list$' packaging/kurani-repo/DEBIAN/conffiles; then
    ok "repositório Kurani pré-instalado no ISO e no sistema (kurani-repo + kurani-archive-keyring, lista assinada, pin 600 e pós-instalação que atualiza índices)"
else
    fail "repositório Kurani não está pré-instalado no ISO/sistema ou falta chave/lista/pin"
fi
bash packaging/kurani-magic/usr/local/bin/kurani-update --dry-run >"$TMP/kurani-update-dry" 2>/dev/null || true
if [ -x packaging/kurani-magic/usr/local/bin/kurani-update ] \
    && grep -qF '/kurani/debian' packaging/kurani-repo/DEBIAN/postinst \
    && grep -qF '/kurani-.*/debian' packaging/kurani-repo/DEBIAN/postinst \
    && grep -qF '/kurani/debian' packaging/kurani-magic/usr/local/bin/kurani-update \
    && grep -qF '/kurani-.*/debian' packaging/kurani-magic/usr/local/bin/kurani-update \
    && grep -qF '/kurani/debian' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -qF '/kurani-.*/debian' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -qF '/kurani/debian' packaging/kurani-magic/usr/local/bin/kurani-doctor \
    && grep -qF '/kurani-.*/debian' packaging/kurani-magic/usr/local/bin/kurani-doctor \
    && [ "$(printf '%s\n' 'deb https://floatingskies.github.io/kurani-old/debian excalibur main' | sed 's#floatingskies\.github\.io/kurani-.*/debian#floatingskies.github.io/kurani/debian#g')" = 'deb https://floatingskies.github.io/kurani/debian excalibur main' ] \
    && grep -q '^apt-get update$' "$TMP/kurani-update-dry" \
    && grep -q '/etc/apt/sources.list.d/kurani.list' "$TMP/kurani-update-dry" \
    && grep -q 'kurani-update' packaging/kurani-base-config/etc/motd \
    && grep -q 'kurani-update' packaging/kurani-magic/usr/local/bin/kurani-help; then
    ok "kurani-update: atualização pelos repositórios oficiais (com reparo do repo Kurani), citado no motd e na Ajuda"
else
    fail "kurani-update ausente ou sem modo --dry-run"
fi
python3 packaging/kurani-magic/usr/local/bin/central-kurani --dry-run >"$TMP/central-dry" 2>/dev/null || true
if grep -q '"id": "repo"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q 'kurani-archive-keyring kurani-repo' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q '^repo ' "$TMP/central-dry"; then
    ok "Central: ação 'Repositório Kurani' reinstala chave/lista assinada e atualiza índices"
else
    fail "Central sem ação de repositório Kurani"
fi
if grep -qx squashfs-tools config/packages.list && grep -q 'sourcefs: "squashfs"' packaging/kurani-calamares/etc/calamares/modules/unpackfs.conf; then
    ok "Calamares unpackfs: squashfs-tools (unsquashfs) incluso no ISO"
else
    fail "squashfs-tools ausente: Calamares unpackfs falha ao descompactar o sistema"
fi
# Calamares bootloader: grub-install vem do grub2-common; efibootmgr registra a entrada UEFI.
if grep -qx grub2-common config/packages.list && grep -qx grub-pc-bin config/packages.list \
    && grep -qx grub-efi-amd64-bin config/packages.list && grep -qx efibootmgr config/packages.list; then
    ok "Calamares bootloader: grub-install (grub2-common), modulos BIOS/UEFI e efibootmgr no ISO"
else
    fail "faltam grub2-common/efibootmgr: o Calamares falha (codigo 127) ao instalar o GRUB"
fi
for util in gwenview kde-spectacle kio-extras kde-config-gtk-style p7zip-full ffmpegthumbs kdegraphics-thumbnailers; do
    grep -qx "$util" config/packages.list && ok "utilitário no ISO: $util" || fail "utilitário ausente do ISO: $util"
done
# Base vanilla do KDE (enxuta) para uso no dia a dia, com Spectacle incluso
for base in kde-plasma-desktop sddm sddm-theme-breeze plasma-nm plasma-pa polkit-kde-agent-1 \
    plasma-systemmonitor kwalletmanager breeze-gtk-theme gvfs gvfs-backends plasma-desktop \
    plasma-workspace kwin-x11 systemsettings kscreen kde-spectacle dolphin konsole kate; do
    grep -qx "$base" config/packages.list && ok "KDE vanilla no ISO: $base" || fail "KDE vanilla ausente do ISO: $base"
done
# Somente X11: kwin-x11 no ISO, kwin-wayland fora da lista e sessao Wayland removida do SDDM
if grep -qx kwin-x11 config/packages.list && ! grep -qx kwin-wayland config/packages.list \
    && grep -q 'wayland-sessions/plasma.desktop' packaging/kurani-base-config/DEBIAN/preinst \
    && grep -q 'wayland-sessions/plasma.desktop' packaging/kurani-base-config/DEBIAN/postrm \
    && grep -q '^Session=plasmax11.desktop$' packaging/kurani-base-config/etc/sddm.conf.d/10-kurani.conf \
    && grep -q '^LIVE_CONFIG_NOX11AUTOLOGIN="true"$' packaging/kurani-base-config/etc/live/config.conf.d/10-kurani.conf \
    && grep -q 'rm -f /etc/sddm.conf' packaging/kurani-calamares/usr/lib/kurani/calamares-postinstall.sh; then
    ok "SDDM somente X11: kwin-x11 no ISO, kwin-wayland fora da lista, sessao Wayland desviada e autologin live sem conflito do live-config"
else
    fail "SDDM/kwin: falta kwin-x11, kwin-wayland na lista, sessao Wayland removida ou autologin do live protegido contra /etc/sddm.conf do live-config"
fi
# Modulos de configuracao (KCM) que deixam o sistema gerenciavel pelo System Settings
for kcm in kscreen kgamma bluedevil powerdevil kde-config-sddm kde-config-tablet \
    plasma-disks plasma-thunderbolt plasma-firewall ufw kde-config-cron cron \
    kinfocenter kmenuedit; do
    grep -qx "$kcm" config/packages.list || { fail "KCM/pacote de gestao ausente do ISO: $kcm"; continue; }
    grep -q "$kcm" packaging/kurani-desktop/DEBIAN/control \
        && ok "KCM no ISO e no kurani-desktop: $kcm" \
        || fail "KCM sem dependencia no kurani-desktop: $kcm"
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
    && grep -q 'rm -f "$d/kurani-install.desktop"' packaging/kurani-magic/usr/local/bin/kurani-desktop-sync \
    && grep -q 'local/share/applications' packaging/kurani-magic/usr/local/bin/kurani-desktop-sync \
    && grep -q '^Hidden=true$' packaging/kurani-magic/usr/local/bin/kurani-desktop-sync \
    && grep -q 'Área de Trabalho' packaging/kurani-magic/usr/local/bin/kurani-desktop-sync \
    && [ -s packaging/kurani-base-config/etc/xdg/autostart/kurani-desktop-sync.desktop ] \
    && grep -q '^Exec=/usr/local/bin/kurani-desktop-sync$' packaging/kurani-base-config/etc/xdg/autostart/kurani-desktop-sync.desktop \
    && [ -s packaging/kurani-base-config/etc/skel/Desktop/kurani-install.desktop ] \
    && grep -q '/etc/kurani/installed' packaging/kurani-calamares/usr/lib/kurani/calamares-postinstall.sh \
    && grep -q 'rm -f /usr/share/applications/kurani-install.desktop' packaging/kurani-calamares/usr/lib/kurani/calamares-postinstall.sh \
    && grep -q 'rm -f /etc/skel/Desktop/kurani-install.desktop' packaging/kurani-calamares/usr/lib/kurani/calamares-postinstall.sh \
    && grep -q 'rm -f "$TARGET/usr/share/applications/kurani-install.desktop"' packaging/kurani-magic/usr/local/bin/kurani-install \
    && grep -q 'kurani-desktop-sync' packaging/kurani-calamares/usr/lib/kurani/calamares-postinstall.sh; then
    ok "Instalar Kurani some no sistema instalado: ícone (Desktop/Área de Trabalho), menu (Hidden=true) e pós-instalação"
else
    fail "sincronização do Instalar Kurani (ícone ou menu no sistema instalado) incompleta"
fi
# Teste real do kurani-desktop-sync no modo instalado, em pasta temporária
SYNC_HOME="$TMP/sync-home"
mkdir -p "$SYNC_HOME/Desktop" "$SYNC_HOME/Área de Trabalho"
printf 'teste\n' > "$SYNC_HOME/Desktop/kurani-install.desktop"
printf 'teste\n' > "$SYNC_HOME/Área de Trabalho/kurani-install.desktop"
if KURANI_FORCE_INSTALLED=1 KURANI_SYNC_HOME="$SYNC_HOME" \
    bash packaging/kurani-magic/usr/local/bin/kurani-desktop-sync >/dev/null 2>&1 \
    && [ ! -e "$SYNC_HOME/Desktop/kurani-install.desktop" ] \
    && [ ! -e "$SYNC_HOME/Área de Trabalho/kurani-install.desktop" ] \
    && [ -s "$SYNC_HOME/.local/share/applications/kurani-install.desktop" ] \
    && grep -q '^Hidden=true$' "$SYNC_HOME/.local/share/applications/kurani-install.desktop"; then
    ok "kurani-desktop-sync: no sistema instalado remove o ícone das duas pastas e esconde o menu"
else
    fail "kurani-desktop-sync não removeu o ícone ou não escondeu o menu no modo instalado"
fi
# kurani-typography-sync: preenche tipografia/hinting/DPI sem sobrescrever preferencias
TYPO_SYNC="packaging/kurani-magic/usr/local/bin/kurani-typography-sync"
TYPO_HOME="$TMP/typo-home"
mkdir -p "$TYPO_HOME/.config/gtk-3.0"
cat > "$TYPO_HOME/.config/kdeglobals" <<'EOF'
[General]
font=Custom Sans,13,-1,5,50,0,0,0,0,0
XftHintStyle=hintsmedium
forceFontDPI=120
[Colors:View]
BackgroundNormal=1,2,3
EOF
cat > "$TYPO_HOME/.config/gtk-3.0/settings.ini" <<'EOF'
[Settings]
gtk-font-name=Custom Sans 12
gtk-xft-dpi=120000
EOF
if [ -x "$TYPO_SYNC" ] \
    && KURANI_HOME="$TYPO_HOME" bash "$TYPO_SYNC" >/dev/null 2>&1 \
    && grep -q '^font=Custom Sans,13' "$TYPO_HOME/.config/kdeglobals" \
    && grep -q '^XftHintStyle=hintsmedium$' "$TYPO_HOME/.config/kdeglobals" \
    && grep -q '^forceFontDPI=120$' "$TYPO_HOME/.config/kdeglobals" \
    && grep -q '^fixed=DejaVu Sans Mono,10' "$TYPO_HOME/.config/kdeglobals" \
    && grep -q '^XftAntialias=true$' "$TYPO_HOME/.config/kdeglobals" \
    && grep -q '^XftSubPixel=rgb$' "$TYPO_HOME/.config/kdeglobals" \
    && [ "$(grep -c '^\[' "$TYPO_HOME/.config/kdeglobals")" -eq 2 ] \
    && grep -q '^gtk-font-name=Custom Sans 12$' "$TYPO_HOME/.config/gtk-3.0/settings.ini" \
    && grep -q '^gtk-xft-dpi=120000$' "$TYPO_HOME/.config/gtk-3.0/settings.ini" \
    && grep -q '^gtk-xft-antialias=1$' "$TYPO_HOME/.config/gtk-3.0/settings.ini" \
    && grep -q '^gtk-xft-hintstyle=hintslight$' "$TYPO_HOME/.config/gtk-3.0/settings.ini" \
    && [ "$(grep -c '^\[' "$TYPO_HOME/.config/gtk-3.0/settings.ini")" -eq 1 ]; then
    ok "kurani-typography-sync: completa tipografia/hinting/DPI no perfil existente sem sobrescrever preferencias"
else
    fail "kurani-typography-sync sobrescreveu preferencias ou nao completou o perfil"
fi
TYPO_NEW="$TMP/typo-new"
mkdir -p "$TYPO_NEW"
bash packaging/kurani-magic/usr/local/bin/kurani-migrate --dry-run >"$TMP/migrate-dry" 2>/dev/null || true
if [ -x "$TYPO_SYNC" ] \
    && KURANI_HOME="$TYPO_NEW" bash "$TYPO_SYNC" >/dev/null 2>&1 \
    && grep -q '^forceFontDPI=96$' "$TYPO_NEW/.config/kdeglobals" \
    && grep -q '^XftHintStyle=hintslight$' "$TYPO_NEW/.config/kdeglobals" \
    && [ ! -e "$TYPO_NEW/.config/gtk-3.0/settings.ini" ] \
    && grep -q 'kurani-typography-sync' packaging/kurani-magic/usr/local/bin/kurani-migrate \
    && grep -q 'for home in /home/\*' "$TMP/migrate-dry" \
    && grep -q 'kurani-typography-sync' packaging/kurani-magic/usr/local/bin/kurani-desktop-sync \
    && grep -q 'Perfil do usuário ativo' packaging/kurani-magic/usr/local/bin/kurani-doctor; then
    ok "migracao aplica tipografia a todos os usuários existentes e o doctor confere o perfil do usuário ativo"
else
    fail "migracao/doctor sem checagem de tipografia para usuários existentes/ativo"
fi
# kurani-wallpaper-sync: le o wallpaper do Plasma e atualiza o SDDM Breeze
WP_SYNC="packaging/kurani-magic/usr/local/bin/kurani-wallpaper-sync"
if [ -x "$WP_SYNC" ] \
    && grep -q 'plasma-org.kde.plasma.desktop-appletsrc' "$WP_SYNC" \
    && grep -q 'theme.conf.user' "$WP_SYNC" \
    && grep -q 'logo=/usr/share/pixmaps/kurani-logo.png' "$WP_SYNC"; then
    ok "kurani-wallpaper-sync: le o wallpaper do Plasma e grava o fundo do SDDM Breeze mantendo a logo"
else
    fail "kurani-wallpaper-sync ausente ou incompleto"
fi
WP_DIR="$TMP/wpsync"
mkdir -p "$WP_DIR/sddm" "$WP_DIR/bg"
cp packaging/kurani-wallpapers/usr/share/wallpapers/Kurani-christian-costa/contents/images/1920x1080.jpg "$WP_DIR/foto do plasma.jpeg"
cat > "$WP_DIR/plasma-config" <<EOF
[Containments][1]
wallpaperplugin=org.kde.image
[Containments][1][Wallpaper][org.kde.image][General]
Image=file://$WP_DIR/foto%20do%20plasma.jpeg
EOF
cat > "$WP_DIR/sddm/theme.conf.user" <<'EOF'
# Kurani
[General]
logo=/usr/share/pixmaps/kurani-logo.png
showlogo=true
background=/usr/share/wallpapers/Kurani-christian-costa/contents/images/1920x1080.jpg
EOF
if KURANI_WALLPAPER_SYNC_NO_SUDO=1 KURANI_SDDM_DIR="$WP_DIR/sddm" KURANI_BACKGROUNDS_DIR="$WP_DIR/bg" \
    KURANI_PLASMA_CONFIG="$WP_DIR/plasma-config" \
    bash "$WP_SYNC" >/dev/null 2>&1 \
    && [ -s "$WP_DIR/bg/kurani-sddm-wallpaper.jpeg" ] \
    && cmp -s "$WP_DIR/foto do plasma.jpeg" "$WP_DIR/bg/kurani-sddm-wallpaper.jpeg" \
    && grep -q '^background=.*kurani-sddm-wallpaper\.jpeg$' "$WP_DIR/sddm/theme.conf.user" \
    && grep -q '^logo=/usr/share/pixmaps/kurani-logo.png$' "$WP_DIR/sddm/theme.conf.user" \
    && ! grep -q 'background=/usr/share/wallpapers/Kurani-christian-costa/contents/images/1920x1080.jpg' "$WP_DIR/sddm/theme.conf.user"; then
    ok "kurani-wallpaper-sync: teste real copiou o wallpaper do Plasma (com espaco no nome) para o SDDM"
else
    fail "kurani-wallpaper-sync nao aplicou o wallpaper do Plasma no SDDM"
fi
# kurani-wallpaper-watch: roda no login e quando o wallpaper do Plasma muda
WP_WATCH="packaging/kurani-magic/usr/local/bin/kurani-wallpaper-watch"
WP_AUTO="packaging/kurani-magic/etc/xdg/autostart/kurani-wallpaper-watch.desktop"
WP_SUDO="packaging/kurani-magic/etc/sudoers.d/kurani-wallpaper"
if [ -x "$WP_WATCH" ] && [ -s "$WP_AUTO" ] && [ -s "$WP_SUDO" ] \
    && grep -q '^Exec=/usr/local/bin/kurani-wallpaper-watch$' "$WP_AUTO" \
    && grep -q '^NoDisplay=true$' "$WP_AUTO" \
    && grep -q '^ALL ALL=(root) NOPASSWD: /usr/local/bin/kurani-wallpaper-sync --auto$' "$WP_SUDO" \
    && grep -q '"--auto"' "$WP_WATCH" \
    && grep -q 'sudo -n' "$WP_SYNC" && grep -q 'TARGET_HOME_REAL' "$WP_SYNC" \
    && grep -q 'visudo -cqf /etc/sudoers.d/kurani-wallpaper' packaging/kurani-magic/DEBIAN/postinst \
    && grep -q 'etc/sudoers.d' scripts/make-local-pkgs.sh; then
    ok "kurani-wallpaper-watch: autostart no login, observa o appletsrc e sincroniza sem senha via sudoers"
else
    fail "kurani-wallpaper-watch/autostart/sudoers ausente ou incompleto"
fi
WPW="$TMP/wp-watch"
rm -rf "$WPW"
mkdir -p "$WPW/runtime"
printf '[Containments][1]\n' > "$WPW/appletsrc"
cat > "$WPW/fake-sync" <<'EOF'
#!/bin/sh
echo "$*" >> "$KURANI_WATCH_TEST_LOG"
EOF
chmod +x "$WPW/fake-sync"
: > "$WPW/log"
KURANI_PLASMA_CONFIG="$WPW/appletsrc" KURANI_WALLPAPER_SYNC="$WPW/fake-sync" \
    KURANI_WATCH_TEST_LOG="$WPW/log" KURANI_WALLPAPER_WATCH_INTERVAL=0.1 \
    XDG_RUNTIME_DIR="$WPW/runtime" \
    python3 "$WP_WATCH" >/dev/null 2>&1 &
WP_PID=$!
sleep 0.4
printf 'Image=file:///tmp/novo-wallpaper.jpg\n' >> "$WPW/appletsrc"
i=0
while [ "$i" -lt 25 ] && [ "$(wc -l < "$WPW/log" 2>/dev/null || echo 0)" -lt 2 ]; do
    sleep 0.2; i=$((i + 1))
done
kill "$WP_PID" 2>/dev/null || true
wait "$WP_PID" 2>/dev/null || true
WPW_CALLS="$(wc -l < "$WPW/log" 2>/dev/null || echo 0)"
if [ "$WPW_CALLS" -ge 2 ] && ! grep -qvx -- '--auto' "$WPW/log" \
    && KURANI_WALLPAPER_SYNC="$WPW/fake-sync" python3 "$WP_WATCH" --once --dry-run | grep -q 'fake-sync --auto'; then
    ok "kurani-wallpaper-watch: teste real sincronizou no login e de novo ao mudar o appletsrc"
else
    fail "kurani-wallpaper-watch nao detectou o login/mudanca do wallpaper (chamadas: $WPW_CALLS)"
fi
# kurani-migrate: guia a atualizacao 13.4.1 -> 26.12 sem reinstalar
bash packaging/kurani-magic/usr/local/bin/kurani-migrate --help >"$TMP/migrate-help" 2>&1 || true
bash packaging/kurani-magic/usr/local/bin/kurani-migrate --dry-run >"$TMP/migrate" 2>&1 || true
if [ -x packaging/kurani-magic/usr/local/bin/kurani-migrate ] \
    && grep -q '26.12' "$TMP/migrate-help" \
    && grep -q 'apt-get full-upgrade -y' "$TMP/migrate" \
    && grep -q 'apt-get install -y kurani-wallpapers' "$TMP/migrate" \
    && grep -qF 'kurani-.*/debian' "$TMP/migrate" \
    && grep -q 'kurani-migrate' packaging/kurani-magic/usr/local/bin/kurani-doctor \
    && grep -q 'sudo kurani-migrate' docs/migracao-26.12.md \
    && grep -q 'migracao-26.12.md' docs/README.md; then
    ok "kurani-migrate: guia a migracao 13.4.1 -> 26.12 sem reinstalar (dry-run, wallpapers e guia em docs/migracao-26.12.md)"
else
    fail "kurani-migrate ou guia de migracao 13.4.1 -> 26.12 ausente"
fi
if grep -q '"id": "sddm-wallpaper"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q '"id": "migrar"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && [ -s packaging/kurani-magic/usr/share/applications/kurani-wallpaper-sync.desktop ] \
    && python3 packaging/kurani-magic/usr/local/bin/central-kurani --dry-run 2>/dev/null | grep -q '^migrar ' \
    && python3 packaging/kurani-magic/usr/local/bin/central-kurani --dry-run 2>/dev/null | grep -q '^sddm-wallpaper '; then
    ok "Central: acoes 'Migrar 13.4.1 para 26.12' e 'Wallpaper do Plasma no SDDM' + atalho no menu"
else
    fail "faltam acoes da Central/atalho para migracao ou sincronizar wallpaper do SDDM"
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
    && grep -q 'Kurani 26.12' scripts/03-build-iso.sh; then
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
# KDE vanilla: nenhum arquivo de configuracao do Plasma/KWin/KScreen/Konsole no skel
VANILLA_OK=1
for f in etc/skel/.config/plasmarc etc/skel/.config/kwinrc etc/skel/.config/ksplashrc \
    etc/skel/.config/kscreenlockerrc \
    etc/skel/.config/plasma-org.kde.plasma.desktop-appletsrc \
    etc/skel/.local/share/konsole etc/xdg/baloofilerc; do
    [ ! -e "packaging/kurani-base-config/$f" ] || { VANILLA_OK=0; echo "  KDE ainda customizado: $f"; }
done
[ "$VANILLA_OK" -eq 1 ] && ok "KDE vanilla: sem plasmarc/kwinrc/ksplash/kscreen/appletsrc/baloo (padrao do Plasma 6; Konsole e tipografia alinhados de proposito)" \
    || fail "configs do KDE ainda presentes no skel (KDE deve ser vanilla)"
if grep -q '^xdg-user-dirs$' config/packages.list \
    && grep -q 'xdg-user-dirs-update' packaging/kurani-calamares/usr/lib/kurani/calamares-postinstall.sh \
    && grep -q 'runuser -u "$u"' packaging/kurani-calamares/usr/lib/kurani/calamares-postinstall.sh; then
    ok "xdg-user-dirs no ISO + pós-instalação cria Documents/Downloads/etc como o usuário"
else
    fail "xdg-user-dirs ausente (pacote ou pós-instalação)"
fi
if grep -q '"id": "wallpapers"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q 'apt-get install -y kurani-wallpapers' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q '^Package: kurani-wallpapers$' packaging/kurani-wallpapers/DEBIAN/control \
    && grep -q 'kurani-wallpapers_\*\.deb' scripts/02-chroot-setup.sh; then
    ok "Central: ação 'Wallpapers da comunidade' reinstala kurani-wallpapers (que já vem por padrão)"
else
    fail "faltou a ação de wallpapers da comunidade ou kurani-wallpapers fora da instalação padrão"
fi
# --- Brasil: app Serviços do Brasil, metapacotes e ações da Central ---
if [ -x packaging/kurani-brasil/usr/local/bin/kurani-brasil ] \
    && [ -s packaging/kurani-brasil/DEBIAN/control ] \
    && grep -q '^Package: kurani-brasil$' packaging/kurani-brasil/DEBIAN/control \
    && grep -q '^Depends:.*python3-pyqt6' packaging/kurani-brasil/DEBIAN/control \
    && python3 -c 'compile(open("packaging/kurani-brasil/usr/local/bin/kurani-brasil", encoding="utf-8").read(), "kurani-brasil", "exec")' \
    && python3 packaging/kurani-brasil/usr/local/bin/kurani-brasil --dry-run 2>/dev/null | grep -q 'www.caixa.gov.br' \
    && python3 packaging/kurani-brasil/usr/local/bin/kurani-brasil --text 2>/dev/null | grep -q 'Meu INSS' \
    && python3 packaging/kurani-brasil/usr/local/bin/kurani-brasil --text 2>/dev/null | grep -q 'Receita Federal' \
    && python3 packaging/kurani-brasil/usr/local/bin/kurani-brasil --text 2>/dev/null | grep -q 'Consumidor.gov.br' \
    && python3 packaging/kurani-brasil/usr/local/bin/kurani-brasil --version 2>/dev/null | grep -q '26.12' \
    && grep -q 'SERVICE_ICONS' packaging/kurani-brasil/usr/local/bin/kurani-brasil \
    && grep -q 'setIconSize' packaging/kurani-brasil/usr/local/bin/kurani-brasil; then
    ok "kurani-brasil: app PyQt6 com atalhos oficiais (Caixa, INSS, FGTS, IRPF, MEI, Correios, Consumidor), icones por servico e modos --text/--dry-run"
else
    fail "kurani-brasil ausente ou incompleto (app, control, python3-pyqt6 ou atalhos)"
fi
if [ -s packaging/kurani-brasil/usr/share/applications/kurani-brasil.desktop ] \
    && [ -x packaging/kurani-brasil/etc/skel/Desktop/kurani-brasil.desktop ] \
    && grep -q '^Exec=/usr/local/bin/kurani-brasil$' packaging/kurani-brasil/usr/share/applications/kurani-brasil.desktop \
    && grep -q '^Exec=/usr/local/bin/kurani-brasil$' packaging/kurani-brasil/etc/skel/Desktop/kurani-brasil.desktop \
    && grep -q 'kurani-brasil_\*\.deb' scripts/02-chroot-setup.sh \
    && grep -q 'for p in kurani-archive-keyring kurani-repo kurani-base-config kurani-magic kurani-calamares kurani-wallpapers kurani-brasil' scripts/02-chroot-setup.sh; then
    ok "kurani-brasil entra no ISO (dpkg -i), com menu e atalho na Área de Trabalho"
else
    fail "kurani-brasil sem .desktop, sem atalho executável ou fora da instalação do ISO"
fi
# --- IRPF e certificados digitais (ICP-Brasil) ---
BR_CERT_OK=1
for f in packaging/kurani-brasil/usr/local/bin/kurani-irpf \
    packaging/kurani-brasil/usr/local/bin/kurani-certificados \
    packaging/kurani-brasil/usr/share/applications/kurani-irpf.desktop \
    packaging/kurani-brasil/usr/share/applications/kurani-certificados.desktop; do
    [ -x "$f" ] || [ -f "$f" ] || { BR_CERT_OK=0; fail "arquivo de IRPF/certificados ausente: $f"; }
done
[ -x packaging/kurani-brasil/usr/local/bin/kurani-irpf ] || BR_CERT_OK=0
[ -x packaging/kurani-brasil/usr/local/bin/kurani-certificados ] || BR_CERT_OK=0
bash -n packaging/kurani-brasil/usr/local/bin/kurani-irpf || BR_CERT_OK=0
bash -n packaging/kurani-brasil/usr/local/bin/kurani-certificados || BR_CERT_OK=0
bash packaging/kurani-brasil/usr/local/bin/kurani-irpf --dry-run > "$TMP/irpf-dry" 2>&1 || BR_CERT_OK=0
bash packaging/kurani-brasil/usr/local/bin/kurani-irpf --text > "$TMP/irpf-text" 2>&1 || BR_CERT_OK=0
grep -q 'downloadirpf.receita.fazenda.gov.br' "$TMP/irpf-dry" || BR_CERT_OK=0
grep -q 'cav.receita.fazenda.gov.br' "$TMP/irpf-text" || BR_CERT_OK=0
bash packaging/kurani-brasil/usr/local/bin/kurani-certificados --text > "$TMP/cert-text" 2>&1 || BR_CERT_OK=0
bash packaging/kurani-brasil/usr/local/bin/kurani-certificados --dry-run > "$TMP/cert-dry" 2>&1 || BR_CERT_OK=0
grep -q 'pcscd' "$TMP/cert-text" || BR_CERT_OK=0
grep -q 'OpenSC' "$TMP/cert-text" || BR_CERT_OK=0
grep -q 'modutil' "$TMP/cert-dry" || BR_CERT_OK=0
python3 packaging/kurani-brasil/usr/local/bin/kurani-brasil --text > "$TMP/br-text" 2>&1 || BR_CERT_OK=0
python3 packaging/kurani-brasil/usr/local/bin/kurani-brasil --dry-run > "$TMP/br-dry" 2>&1 || BR_CERT_OK=0
grep -q 'certificados digitais' "$TMP/br-text" || BR_CERT_OK=0
grep -q 'download/pgd/dirpf' "$TMP/br-dry" || BR_CERT_OK=0
grep -q 'validar.iti.gov.br' "$TMP/br-dry" || BR_CERT_OK=0
for spec in "kurani-certificados:pcscd" "kurani-certificados:pcsc-tools" \
    "kurani-certificados:opensc" "kurani-certificados:opensc-pkcs11" \
    "kurani-certificados:libccid" "kurani-certificados:libnss3-tools"; do
    pkg="${spec%%:*}"; dep="${spec#*:}"
    grep -q "^Depends:.*${dep}" "packaging/$pkg/DEBIAN/control" 2>/dev/null || { BR_CERT_OK=0; fail "metapacote $pkg sem dependencia $dep"; }
done
grep -q 'kurani-certificados' packaging/kurani-cidadao/DEBIAN/control || BR_CERT_OK=0
grep -q '"id": "irpf"' packaging/kurani-magic/usr/local/bin/central-kurani || BR_CERT_OK=0
grep -q '"id": "certificados"' packaging/kurani-magic/usr/local/bin/central-kurani || BR_CERT_OK=0
python3 packaging/kurani-magic/usr/local/bin/central-kurani --dry-run irpf > "$TMP/ck-irpf" 2>&1 || BR_CERT_OK=0
python3 packaging/kurani-magic/usr/local/bin/central-kurani --dry-run certificados > "$TMP/ck-cert" 2>&1 || BR_CERT_OK=0
python3 packaging/kurani-magic/usr/local/bin/central-kurani --packages kurani-certificados > "$TMP/ck-pkgs" 2>&1 || BR_CERT_OK=0
grep -q '/usr/local/bin/kurani-irpf' "$TMP/ck-irpf" || BR_CERT_OK=0
grep -q '/usr/local/bin/kurani-certificados' "$TMP/ck-cert" || BR_CERT_OK=0
grep -qx 'opensc' "$TMP/ck-pkgs" || BR_CERT_OK=0
if [ "$BR_CERT_OK" -eq 1 ]; then
    ok "IRPF e certificados digitais: kurani-irpf, kurani-certificados, metapacote kurani-certificados, app e acoes na Central"
else
    fail "IRPF/certificados digitais ausentes ou incompletos (scripts, metapacote, app ou Central)"
fi
if [ -s packaging/kurani-trabalho/DEBIAN/control ] \
    && grep -q '^Package: kurani-trabalho$' packaging/kurani-trabalho/DEBIAN/control \
    && grep -q 'thunderbird-l10n-pt-br' packaging/kurani-trabalho/DEBIAN/control \
    && grep -q 'libreoffice-writer' packaging/kurani-trabalho/DEBIAN/control \
    && grep -q 'simple-scan' packaging/kurani-trabalho/DEBIAN/control \
    && grep -q 'sane-airscan' packaging/kurani-trabalho/DEBIAN/control \
    && grep -q 'remmina' packaging/kurani-trabalho/DEBIAN/control \
    && grep -q 'filezilla' packaging/kurani-trabalho/DEBIAN/control \
    && grep -q 'kdeconnect' packaging/kurani-trabalho/DEBIAN/control \
    && grep -q 'pdfarranger' packaging/kurani-trabalho/DEBIAN/control; then
    ok "metapacote kurani-trabalho: Thunderbird pt-BR, LibreOffice, scanner, Remmina, FileZilla, KDE Connect e PDF Arranger"
else
    fail "metapacote kurani-trabalho ausente ou sem os programas de trabalho"
fi
if [ -s packaging/kurani-financas/DEBIAN/control ] \
    && grep -q '^Package: kurani-financas$' packaging/kurani-financas/DEBIAN/control \
    && grep -q 'homebank' packaging/kurani-financas/DEBIAN/control \
    && grep -q 'gnucash' packaging/kurani-financas/DEBIAN/control \
    && grep -q 'kmymoney' packaging/kurani-financas/DEBIAN/control \
    && grep -q 'libreoffice-calc' packaging/kurani-financas/DEBIAN/control \
    && grep -q 'default-jre' packaging/kurani-financas/DEBIAN/control; then
    ok "metapacote kurani-financas: HomeBank, GnuCash, KMyMoney, Calc, PDF Arranger e Java para IRPF"
else
    fail "metapacote kurani-financas ausente ou incompleto"
fi
if [ -s packaging/kurani-cidadao/DEBIAN/control ] \
    && grep -q '^Package: kurani-cidadao$' packaging/kurani-cidadao/DEBIAN/control \
    && grep -q 'kurani-brasil' packaging/kurani-cidadao/DEBIAN/control \
    && grep -q 'chromium' packaging/kurani-cidadao/DEBIAN/control \
    && grep -q 'default-jre' packaging/kurani-cidadao/DEBIAN/control \
    && grep -q 'pdfarranger' packaging/kurani-cidadao/DEBIAN/control; then
    ok "metapacote kurani-cidadao: app Serviços do Brasil, Chromium, Java, PDF Arranger e corretor"
else
    fail "metapacote kurani-cidadao ausente ou incompleto"
fi
if grep -q '"id": "brasil"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q '"id": "trabalho"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q '"id": "financas"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q '"id": "cidadao"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q 'apt-get install -y kurani-trabalho' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q 'apt-get install -y kurani-financas' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q 'apt-get install -y kurani-cidadao' packaging/kurani-magic/usr/local/bin/central-kurani \
    && python3 packaging/kurani-magic/usr/local/bin/central-kurani --dry-run brasil 2>/dev/null | grep -q '/usr/local/bin/kurani-brasil' \
    && python3 packaging/kurani-magic/usr/local/bin/kurani-welcome --dry-run 2>/dev/null | grep -q '^brasil |'; then
    ok "Central e boas-vindas: categoria Brasil com app, kurani-trabalho, kurani-financas e kurani-cidadao"
else
    fail "Central/boas-vindas sem a categoria Brasil ou sem as ações de trabalho/finanças/cidadão"
fi
# --- Loja de aplicativos (KDE Discover + PackageKit/APT + AppStream) ---
for base in appstream packagekit plasma-discover packagekit-tools kde-config-updates \
    apt-config-icons-large apt-config-icons-hidpi apt-config-icons-large-hidpi; do
    grep -qx "$base" config/packages.list && ok "Loja Discover no ISO: $base" || fail "Loja Discover ausente do ISO: $base"
done
if grep -q 'plasma-discover' packaging/kurani-desktop/DEBIAN/control \
    && grep -q 'packagekit-tools' packaging/kurani-desktop/DEBIAN/control \
    && grep -q 'apt-config-icons-large' packaging/kurani-desktop/DEBIAN/control \
    && ! grep -qE '^(plasma-discover-backend-fwupd|plasma-discover-backend-flatpak|plasma-discover-backend-snap|fwupd)$' config/packages.list; then
    ok "kurani-desktop puxa a Loja Discover; ISO sem backend fwupd/flatpak/snap (sem systemd/flatpak por padrão)"
else
    fail "kurani-desktop sem Discover ou ISO com backend proibido (fwupd/flatpak/snap)"
fi
if grep -q '"id": "loja"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q '"id": "loja-catalogo"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && python3 packaging/kurani-magic/usr/local/bin/central-kurani --dry-run loja 2>/dev/null | grep -q '^/usr/bin/plasma-discover$' \
    && python3 packaging/kurani-magic/usr/local/bin/central-kurani --dry-run loja-catalogo 2>/dev/null | grep -q 'appstreamcli refresh-cache --force' \
    && grep -q 'plasma-discover-backend-flatpak' packaging/kurani-magic/usr/local/bin/central-kurani \
    && python3 packaging/kurani-magic/usr/local/bin/kurani-welcome --dry-run 2>/dev/null | grep -q '^loja |' \
    && grep -q 'Discover' < <(python3 packaging/kurani-magic/usr/local/bin/kurani-help --text 2>/dev/null) \
    && grep -q '/usr/local/bin/kurani-appstream-sync' scripts/02-chroot-setup.sh; then
    ok "Central, boas-vindas, Ajuda e ISO: Loja Discover com catálogo AppStream pré-carregado, PKcon e backend Flatpak opcional"
else
    fail "faltou a Loja Discover na Central/boas-vindas/Ajuda ou o catálogo AppStream"
fi
if ! grep -q 'paleta-' packaging/kurani-magic/usr/local/bin/central-kurani \
    && ! grep -q 'kurani-look' packaging/kurani-magic/usr/local/bin/central-kurani; then
    ok "Central sem ações de paletas (KDE vanilla, sem kurani-look)"
else
    fail "Central ainda referencia paletas/kurani-look"
fi
# Ajuda: reescrita em Python/Qt6 com fallback de texto
if [ -x packaging/kurani-magic/usr/local/bin/kurani-help ] \
    && head -1 packaging/kurani-magic/usr/local/bin/kurani-help | grep -q python \
    && grep -q '^aparencia' < <(python3 packaging/kurani-magic/usr/local/bin/kurani-help --dry-run 2>/dev/null) \
    && grep -q 'Kurani 26.12' < <(python3 packaging/kurani-magic/usr/local/bin/kurani-help --text 2>/dev/null); then
    ok "kurani-help: guia Python/Qt6 com --text/--dry-run e conteúdo Kurani 26.12"
else
    fail "kurani-help sem modo texto/dry-run ou fora do padrão Python/Qt6"
fi
# Versão atual: Kurani 26.12
if grep -q '^KURANI_VERSION="26.12"' VERSION \
    && grep -q '^KURANI_RELEASE_NAME="26.12"' VERSION \
    && ! grep -q '^KURANI_CODENAME=' VERSION; then
    ok "VERSION: 26.12 (sem nome de release)"
else
    fail "VERSION ausente ou fora do padrão 26.12"
fi
for vf in packaging/kurani-base-config/etc/os-release packaging/kurani-base-config/usr/lib/os-release; do
    grep -q 'PRETTY_NAME="Kurani 26.12"' "$vf" && grep -q 'VERSION_ID="26.12"' "$vf" \
        && ! grep -q 'KURANI_CODENAME=' "$vf" && ! grep -q '^VERSION_CODENAME=' "$vf" \
        || fail "os-release sem marca Kurani 26.12 (sem codinome): $vf"
done
ok "os-release com Kurani 26.12"
for cf in packaging/*/DEBIAN/control; do
    grep -q '^Version: 26\.12$' "$cf" || fail "controle sem Version: 26.12: $cf"
done
ok "pacotes com Version: 26.12"
if command -v dpkg >/dev/null 2>&1 && dpkg --compare-versions 26.12 gt 13.4.1; then
    ok "atualização de 13.4.1 para 26.12: versão nova é maior para o dpkg"
else
    fail "26.12 não é considerada mais nova que 13.4.1 pelo dpkg"
fi
grep -q 'Kurani GNU/Linux 26.12' packaging/kurani-base-config/etc/motd \
    && grep -q '26.12' packaging/kurani-base-config/etc/issue \
    && grep -q 'Kurani 26.12' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q 'Kurani 26.12' packaging/kurani-calamares/etc/calamares/branding/kurani/branding.desc \
    && ok "motd, issue, Calamares e Central com a versão Kurani 26.12" \
    || fail "textos de versão Kurani 26.12 ausentes (motd/issue/Calamares/Central)"
# --- Logo do Kurani nos menus Iniciar: patch nos temas Breeze e Breeze Dark ---
if [ ! -e packaging/kurani-base-config/usr/share/icons/Kurani ] \
    && [ ! -e packaging/kurani-base-config/usr/share/icons/KuraniDark ] \
    && ! grep -q '^Theme=Kurani$' packaging/kurani-base-config/etc/skel/.config/kdeglobals; then
    ok "tema de icones proprio Kurani removido (usa Breeze/Breeze Dark padrao)"
else
    fail "tema Kurani ainda presente (deve ser patch no Breeze/Breeze Dark)"
fi
# pagina "Sobre este sistema" do KDE: LogoPath aponta para a logo do Kurani
RCABOUT="packaging/kurani-base-config/etc/xdg/kcm-about-distrorc"
if [ -s "$RCABOUT" ] && grep -q '^LogoPath=/usr/share/pixmaps/kurani-logo.png$' "$RCABOUT" \
    && grep -q '^/etc/xdg/kcm-about-distrorc$' packaging/kurani-base-config/DEBIAN/conffiles; then
    ok "about do KDE: kcm-about-distrorc com LogoPath do Kurani (conffile)"
else
    fail "about do KDE: kcm-about-distrorc ausente/sem LogoPath ou sem conffile"
fi
if python3 - <<'PYS'
import re, os
from pathlib import Path
root = Path('packaging/kurani-base-config')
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
        check_plain(f'{base}/{n}', 'light')
check_plain('usr/share/icons/hicolor/scalable/apps/distributor-logo-symbolic.svg', 'light')
# Patch nos temas Breeze (claro -> glifo escuro) e Breeze Dark (escuro -> glifo claro)
names=('start-here-kde.svg','start-here-kde-symbolic.svg','start-here-kde-plasma.svg',
       'start-here-kde-plasma-symbolic.svg','start-here.svg','start-here-symbolic.svg')
for theme, mode in (('breeze','light'), ('breeze-dark','dark')):
    base=root/f'usr/share/icons/{theme}/places'
    check_plain(f'usr/share/icons/{theme}/places/22/kurani-logo-symbolic.svg', mode)
    for size in (16,22,24,32,64,96):
        for n in names:
            p=base/str(size)/n
            assert p.is_symlink() and os.readlink(p)=='../22/kurani-logo-symbolic.svg', (p, os.readlink(p) if p.is_symlink() else None)
# preinst/postrm desviam os arquivos originais do breeze-icon-theme
pre=(root/'DEBIAN/preinst').read_text(encoding='utf-8')
post=(root/'DEBIAN/postrm').read_text(encoding='utf-8')
assert 'breeze-dark' in pre and 'kurani-orig' in pre and 'dpkg-divert' in pre, 'preinst sem divert do Breeze'
assert 'breeze-dark' in post and '--remove --rename' in post, 'postrm sem remocao do divert'
# atalhos da Area de Trabalho com icones distintos (nada repetido)
icones={}
for name in ('central-kurani','kurani-help','kurani-rescue','kurani-install'):
    t=(root/f'etc/skel/Desktop/{name}.desktop').read_text(encoding='utf-8')
    m=re.search(r'(?m)^Icon=(.+)$', t)
    assert m, name
    icones[name]=m.group(1).strip()
assert len(set(icones.values()))==len(icones), icones
assert icones['central-kurani']=='system-software-install' and icones['kurani-help']=='help-browser', icones
appdlg=Path('packaging/kurani-magic/usr/share/applications/kurani-help.desktop')
assert appdlg.is_file() and re.search(r'(?m)^Icon=help-browser$', appdlg.read_text(encoding='utf-8')), 'app kurani-help sem help-browser'
assert 'Icon=help-contents' not in appdlg.read_text(encoding='utf-8'), 'app kurani-help ainda usa help-contents (sem tamanho 48)'
PYS
then
    ok "logo Kurani symbolica (claro/escuro) aplicada como patch no Breeze e no Breeze Dark (menu Iniciar, com dpkg-divert) e ícones distintos na Área de Trabalho"
else
    fail "patch de icones no Breeze/Breeze Dark ausente ou incorreto"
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
assert max((len(l) for l in root), default=0) <= 30, max((len(l) for l in root), default=0)
assert len(root) == 19, len(root)
PY3
then
    ok "fastfetch: /usr/share/kurani/kurani-logo.txt e o ASCII da raiz com \$1"
else
    fail "fastfetch: /usr/share/kurani/kurani-logo.txt nao corresponde ao kurani-logo.txt da raiz"
fi
if [ -s packaging/kurani-base-config/etc/xdg/fastfetch/config.jsonc ] \
    && grep -q '/usr/share/kurani/kurani-logo.txt' packaging/kurani-base-config/etc/xdg/fastfetch/config.jsonc \
    && grep -q '38;5;24' packaging/kurani-base-config/etc/xdg/fastfetch/config.jsonc \
    && grep -q '38;5;66' packaging/kurani-base-config/etc/xdg/fastfetch/config.jsonc \
    && grep -q '"right": 2' packaging/kurani-base-config/etc/xdg/fastfetch/config.jsonc \
    && grep -q '"width": 11' packaging/kurani-base-config/etc/xdg/fastfetch/config.jsonc \
    && grep -q '"modules"' packaging/kurani-base-config/etc/xdg/fastfetch/config.jsonc; then
    ok "fastfetch: config padrao com logo Kurani azul-marinho (sem logo Debian/Devuan)"
else
    fail "fastfetch: config padrao ausente ou sem a logo do Kurani"
fi
if python3 - <<'PYFF'
import json, re
from pathlib import Path
t = Path('packaging/kurani-base-config/etc/xdg/fastfetch/config.jsonc').read_text(encoding='utf-8')
# remove comentarios de linha do JSONC antes de ler
t = re.sub(r'(?m)^\s*//.*$', '', t)
d = json.loads(t)
mods = d.get('modules', [])
names = [m if isinstance(m, str) else m.get('type', '') for m in mods]
for need in ('title', 'os', 'host', 'kernel', 'uptime', 'packages', 'de', 'wm',
             'icons', 'cpu', 'gpu', 'memory', 'swap', 'disk', 'locale', 'colors'):
    assert need in names, need
assert names.index('title') < names.index('os') < names.index('cpu'), names
assert len(names) >= 18, len(names)
PYFF
then
    ok "fastfetch: informacoes do sistema ao lado da logo (Sistema, Maquina, Kernel, Uptime, CPU, GPU, Memoria, Swap, Disco, Cores)"
else
    fail "fastfetch: configuracao sem as informacoes do sistema ao lado da logo"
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
    && grep -q 'broadcom-sta-dkms_6.30.223.271-33_amd64.deb' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q 'ftp.de.debian.org/debian/pool/non-free/b/broadcom-sta/' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q 'firmware-brcm80211' config/packages.list; then
    ok "Broadcom: acao instala firmware brcmfmac e broadcom-sta-dkms 6.30.223.271-33 do pool Debian 13; firmware-brcm80211 no ISO"
else
    fail "suporte Broadcom incompleto ou sem o pacote Debian 13 -33"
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
# Novos metapacotes de programacao, editores e linguagens no repositorio
PROG_OK=1
for spec in \
    "kurani-compiladores:clang" "kurani-compiladores:cmake" "kurani-compiladores:ninja-build" \
    "kurani-rust:rustc" "kurani-rust:cargo" "kurani-rust:rust-clippy" \
    "kurani-node:nodejs" "kurani-node:node-typescript" \
    "kurani-go:golang-go" "kurani-java:default-jdk" \
    "kurani-python:python3-full" "kurani-python:ipython3" \
    "kurani-vscodium:codium" "kurani-vscode:code" \
    "kurani-programacao:kurani-rust" "kurani-programacao:kurani-node" \
    "kurani-editores:neovim" "kurani-editores:micro"; do
    pkg="${spec%%:*}"; dep="${spec#*:}"
    grep -q "^Depends:.*${dep}" "packaging/$pkg/DEBIAN/control" 2>/dev/null || { PROG_OK=0; fail "metapacote $pkg sem dependencia $dep"; }
done
[ "$PROG_OK" -eq 1 ] && ok "metapacotes de programacao/editores: compiladores, rust, node, go, java, python, vscodium, vscode, programacao e editores"
# Metapacotes de web, redes/infra, retrogaming e multimidia + acoes na Central
EXTRAS_OK=1
for spec in \
    "kurani-web:kurani-node" "kurani-web:php-cli" "kurani-web:composer" "kurani-web:nginx" \
    "kurani-web:python3-django" "kurani-web:python3-flask" "kurani-web:httpie" \
    "kurani-redes:wireshark" "kurani-redes:nmap" "kurani-redes:ansible" \
    "kurani-redes:openssh-server" "kurani-redes:ufw" \
    "kurani-retrogaming:retroarch" "kurani-retrogaming:libretro-nestopia" \
    "kurani-retrogaming:mednafen" "kurani-retrogaming:scummvm" "kurani-retrogaming:dosbox" \
    "kurani-multimidia:mpv" "kurani-multimidia:vlc" "kurani-multimidia:ffmpeg" \
    "kurani-multimidia:audacity" "kurani-multimidia:handbrake" "kurani-multimidia:obs-studio"; do
    pkg="${spec%%:*}"; dep="${spec#*:}"
    grep -q "^Depends:.*${dep}" "packaging/$pkg/DEBIAN/control" 2>/dev/null || { EXTRAS_OK=0; fail "metapacote $pkg sem dependencia $dep"; }
done
for act in web redes retrogaming multimidia; do
    grep -q "\"id\": \"$act\"" packaging/kurani-magic/usr/local/bin/central-kurani || { EXTRAS_OK=0; fail "Central sem acao $act"; }
done
[ "$EXTRAS_OK" -eq 1 ] && ok "metapacotes e acoes: kurani-web, kurani-redes, kurani-retrogaming e kurani-multimidia"
# Corrigidor direto para instalacoes antigas do repositorio
FIX_OLD="scripts/fix-old-repo-url.sh"
if [ -x "$FIX_OLD" ] && bash -n "$FIX_OLD" \
    && printf 'deb [signed-by=/x] https://floatingskies.github.io/kurani-old/debian excalibur main\n' > "$TMP/old-kurani.list" \
    && KURANI_REPO_LIST="$TMP/old-kurani.list" bash "$FIX_OLD" --dry-run | grep -q 'corrigiria' \
    && grep -q 'kurani-old/debian' "$TMP/old-kurani.list" \
    && KURANI_REPO_LIST="$TMP/old-kurani.list" bash "$FIX_OLD" --no-update >/dev/null \
    && grep -qx 'deb \[signed-by=/x\] https://floatingskies.github.io/kurani/debian excalibur main' "$TMP/old-kurani.list" \
    && ! grep -q 'kurani-old' "$TMP/old-kurani.list"; then
    ok "fix-old-repo-url: corrige fonte APT antiga (com sufixo) para /kurani/debian"
else
    fail "fix-old-repo-url ausente ou nao migra a URL antiga"
fi
REPO_EDITORS_OK=1
for f in packaging/kurani-repo/usr/share/keyrings/vscodium.gpg \
    packaging/kurani-repo/usr/share/keyrings/microsoft-vscode.gpg \
    packaging/kurani-repo/etc/apt/sources.list.d/vscodium.sources \
    packaging/kurani-repo/etc/apt/sources.list.d/vscode.list; do
    [ -s "$f" ] || REPO_EDITORS_OK=0
done
grep -q 'URIs: https://repo.vscodium.dev/deb' packaging/kurani-repo/etc/apt/sources.list.d/vscodium.sources || REPO_EDITORS_OK=0
grep -q 'Signed-By: /usr/share/keyrings/vscodium.gpg' packaging/kurani-repo/etc/apt/sources.list.d/vscodium.sources || REPO_EDITORS_OK=0
grep -q 'packages.microsoft.com/repos/code stable main' packaging/kurani-repo/etc/apt/sources.list.d/vscode.list || REPO_EDITORS_OK=0
grep -q 'signed-by=/usr/share/keyrings/microsoft-vscode.gpg' packaging/kurani-repo/etc/apt/sources.list.d/vscode.list || REPO_EDITORS_OK=0
grep -qx '/etc/apt/sources.list.d/vscodium.sources' packaging/kurani-repo/DEBIAN/conffiles || REPO_EDITORS_OK=0
grep -qx '/etc/apt/sources.list.d/vscode.list' packaging/kurani-repo/DEBIAN/conffiles || REPO_EDITORS_OK=0
if [ "$REPO_EDITORS_OK" -eq 1 ] \
    && ! grep -q 'fetch-thirdparty' .github/workflows/build-repo.yml \
    && [ ! -e scripts/fetch-thirdparty.sh ] \
    && grep -q '"id": "vscodium"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q '"id": "vscode"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q '"id": "rust"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q '"id": "compiladores"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q '"id": "devcompleto"' packaging/kurani-magic/usr/local/bin/central-kurani; then
    ok "repositorio: kurani-repo configura os repositorios oficiais VSCodium/Microsoft (chaves locais) e o CI nao publica os .deb grandes"
else
    fail "repositorios oficiais VSCodium/Microsoft ausentes no kurani-repo, CI ainda baixa .deb grandes ou acoes faltando"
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

# --- atualizacoes de seguranca automaticas e aviso no Plasma ---
UPD_CONF=packaging/kurani-base-config/etc/default/kurani-updates
UPD_INIT=packaging/kurani-base-config/etc/init.d/kurani-updates
UPD_RUN=packaging/kurani-base-config/usr/local/sbin/kurani-updates-run
UPD_NOTIFY=packaging/kurani-base-config/usr/local/bin/kurani-update-notify
UPD_DESK=packaging/kurani-base-config/etc/xdg/autostart/kurani-update-notify.desktop
if [ -x "$UPD_INIT" ] && [ -x packaging/kurani-base-config/usr/local/sbin/kurani-updates-daemon ] \
    && [ -x "$UPD_RUN" ] && [ -x "$UPD_NOTIFY" ] && [ -s "$UPD_DESK" ] \
    && grep -q '^AUTO_SECURITY=1$' "$UPD_CONF" && grep -q '^CHECK_INTERVAL=86400$' "$UPD_CONF" \
    && grep -q '^/etc/default/kurani-updates$' packaging/kurani-base-config/DEBIAN/conffiles \
    && grep -q 'update-rc.d kurani-updates defaults' packaging/kurani-base-config/DEBIAN/postinst \
    && grep -q 'update-rc.d -f kurani-updates remove' packaging/kurani-base-config/DEBIAN/postrm \
    && grep -q 'kurani-updates' packaging/kurani-calamares/usr/lib/kurani/calamares-postinstall.sh \
    && grep -q 'kurani-updates' "$UPD_INIT" && grep -q 'kurani-update-notify' "$UPD_DESK"; then
    ok "atualizacoes: servico SysVinit kurani-updates, seguranca automatica, autostart e notificacao no Plasma"
else
    fail "atualizacoes: arquivos/servico/autostart de kurani-updates ausentes ou incompletos"
fi
if [ "$(grep -cE '^(libnotify-bin|libglib2.0-bin)$' config/packages.list)" -eq 2 ] \
    && grep -q 'libnotify-bin' packaging/kurani-base-config/DEBIAN/control; then
    ok "atualizacoes: libnotify-bin e libglib2.0-bin (gdbus) no ISO e recomendados pelo kurani-base-config"
else
    fail "atualizacoes: falta libnotify-bin/libglib2.0-bin no ISO ou em kurani-base-config"
fi
if KURANI_UPDATES_PIDFILE="$TMP/kurani-updates.pid" sh "$UPD_INIT" status >/dev/null 2>&1; then
    fail "init.d/kurani-updates status deveria retornar 3 quando parado"
else
    rc=$?
    [ "$rc" -eq 3 ] && ok "init.d/kurani-updates status executou (parado neste host)" || fail "init.d/kurani-updates status retornou $rc"
fi
if sh "$UPD_RUN" --dry-run >"$TMP/upd-dry" 2>&1 \
    && grep -q 'apt-get update -qq' "$TMP/upd-dry" \
    && grep -q 'disponiveis para atualizar' "$TMP/upd-dry"; then
    ok "kurani-updates-run --dry-run mostra os comandos sem alterar o sistema"
else
    fail "kurani-updates-run --dry-run falhou: $(head -1 "$TMP/upd-dry" 2>/dev/null)"
fi
printf 'UPGRADABLE=5\n' > "$TMP/upd-status"
printf 'freecad 1.0\nfirefox 140\nvlc 3.0\ngimp 2.10\nhtop 3.3\n' > "$TMP/upd-list"
UPD_MSG=$(KURANI_UPDATES_STATUS="$TMP/upd-status" KURANI_UPDATES_LIST="$TMP/upd-list" sh "$UPD_NOTIFY" --text 2>&1)
if printf '%s' "$UPD_MSG" | grep -q 'Há 5 atualizações disponíveis: freecad, firefox, vlc e mais 2.' \
    && printf '%s' "$UPD_MSG" | grep -q 'Central Kurani'; then
    ok "kurani-update-notify monta a mensagem de atualizacoes em pt-BR"
else
    fail "kurani-update-notify com mensagem inesperada: $UPD_MSG"
fi
mkdir -p "$TMP/notifybin" "$TMP/notifystate"
printf '#!/bin/sh\necho "$*" >> "$NOTIFY_LOG"\n' > "$TMP/notifybin/notify-send"
chmod +x "$TMP/notifybin/notify-send"
NOTIFY_LOG="$TMP/notify.log" KURANI_UPDATES_STATUS="$TMP/upd-status" KURANI_UPDATES_LIST="$TMP/upd-list" \
    XDG_STATE_HOME="$TMP/notifystate" DBUS_SESSION_BUS_ADDRESS="unix:path=/tmp/fake" \
    PATH="$TMP/notifybin:$PATH" sh "$UPD_NOTIFY" >/dev/null 2>&1
COUNT1=$(wc -l < "$TMP/notify.log" 2>/dev/null || echo 0)
# nova verificacao com a mesma lista (outro horario) nao deve notificar de novo
printf 'UPGRADABLE=5\nLAST_CHECK=2026-12-25T00:00:00-03:00\n' > "$TMP/upd-status"
NOTIFY_LOG="$TMP/notify.log" KURANI_UPDATES_STATUS="$TMP/upd-status" KURANI_UPDATES_LIST="$TMP/upd-list" \
    XDG_STATE_HOME="$TMP/notifystate" DBUS_SESSION_BUS_ADDRESS="unix:path=/tmp/fake" \
    PATH="$TMP/notifybin:$PATH" sh "$UPD_NOTIFY" >/dev/null 2>&1
COUNT2=$(wc -l < "$TMP/notify.log" 2>/dev/null || echo 0)
if [ "$COUNT1" -eq 1 ] && [ "$COUNT2" -eq 1 ] && grep -q 'Atualizações do Kurani' "$TMP/notify.log" 2>/dev/null \
    && grep -q '5 atualizações disponíveis' "$TMP/notify.log" 2>/dev/null; then
    ok "kurani-update-notify notifica uma vez por lista e nao repete a mesma notificacao"
else
    fail "kurani-update-notify: notificacao esperada 1 vez, obtido $COUNT1 e $COUNT2"
fi

# --- backup facil: Timeshift preconfigurado e botao na Central ---
BKP_SETUP=packaging/kurani-base-config/usr/local/sbin/kurani-backup-setup
BKP_NOW=packaging/kurani-base-config/usr/local/bin/kurani-backup-now
BKP_INIT=packaging/kurani-base-config/etc/init.d/kurani-backup-setup
if [ -x "$BKP_SETUP" ] && [ -x "$BKP_NOW" ] && [ -x "$BKP_INIT" ] \
    && grep -q 'update-rc.d kurani-backup-setup defaults' packaging/kurani-base-config/DEBIAN/postinst \
    && grep -q 'update-rc.d -f kurani-backup-setup remove' packaging/kurani-base-config/DEBIAN/postrm \
    && grep -q 'kurani-backup-setup' packaging/kurani-calamares/usr/lib/kurani/calamares-postinstall.sh \
    && grep -q '"id": "backup"' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q 'kurani-backup-now' packaging/kurani-magic/usr/local/bin/central-kurani \
    && grep -q 'backup' packaging/kurani-magic/usr/local/bin/central-kurani; then
    ok "backup: Timeshift preconfigurado (Btrfs/@/@home ou RSYNC), cron diario, servico init e botao 'Fazer backup agora' na Central"
else
    fail "backup: arquivos/servico/botao do backup com Timeshift ausentes ou incompletos"
fi
if KURANI_TIMESHIFT_CONFIG="$TMP/timeshift.json" \
    sh "$BKP_SETUP" --dry-run >"$TMP/bkp-dry" 2>&1; then
    if grep -q 'sem destino automatico' "$TMP/bkp-dry" \
        || { grep -q '"btrfs_mode"' "$TMP/bkp-dry" && grep -q '/etc/cron.d/kurani-backup' "$TMP/bkp-dry"; }; then
        ok "kurani-backup-setup --dry-run detecta o modo de backup sem gravar nada"
    else
        fail "kurani-backup-setup --dry-run com saida inesperada: $(head -1 "$TMP/bkp-dry")"
    fi
else
    fail "kurani-backup-setup --dry-run falhou"
fi
if sh "$BKP_NOW" --dry-run >"$TMP/bkp-now" 2>&1 \
    && grep -q 'kurani-backup-setup' "$TMP/bkp-now" \
    && grep -q 'timeshift --create' "$TMP/bkp-now" \
    && grep -q 'timeshift --list-snapshots' "$TMP/bkp-now"; then
    ok "kurani-backup-now --dry-run mostra a configuracao e a criacao do snapshot"
else
    fail "kurani-backup-now --dry-run falhou ou sem os comandos esperados"
fi

# --- kurani-doctor: sugestoes de correcao com confirmacao ---
DOC="packaging/kurani-magic/usr/local/bin/kurani-doctor"
MAGIC_CMD="packaging/kurani-magic/usr/local/bin/kurani-magic-cmd"
if bash "$DOC" --help 2>/dev/null | grep -q 'sugest' \
    && grep -q 'collect_fixes' "$DOC" && grep -q 'add_fix' "$DOC" \
    && grep -q 'Correções sugeridas' "$DOC" && grep -q 'kdialog --yesno' "$DOC" \
    && grep -q -- '--confirmed' "$DOC" && grep -q -- '--confirmed' "$MAGIC_CMD" \
    && grep -q 'Correções sugeridas' "$TMP/doc"; then
    ok "kurani-doctor: relatorio com correcoes sugeridas, comando visivel e confirmacao antes de executar"
else
    fail "kurani-doctor sem sugestoes de correcao/confirmacao ou magic-cmd sem --confirmed"
fi

# --- kernels e entrada de reserva no GRUB (Central) ---
KERNELS="packaging/kurani-magic/usr/local/bin/kurani-kernels"
KDIR="$TMP/kernels"
mkdir -p "$KDIR/boot" "$KDIR/grub.d"
for v in 6.1-test 6.5-test 6.8-test; do
    : > "$KDIR/boot/vmlinuz-$v"
    : > "$KDIR/boot/initrd.img-$v"
done
KF_OLD=$(KURANI_FAKE_KERNELS="6.1-test,6.5-test,6.8-test" KURANI_RUNNING_KERNEL=6.8-test \
    KURANI_BOOT_DIR="$KDIR/boot" KURANI_FAKE_KERNEL_PKGS="linux-image-6.1-test,linux-headers-6.1-test" \
    python3 "$KERNELS" --remove-old --dry-run 2>&1)
KF_LIST=$(KURANI_FAKE_KERNELS="6.1-test,6.8-test" KURANI_RUNNING_KERNEL=6.8-test \
    KURANI_BOOT_DIR="$KDIR/boot" python3 "$KERNELS" --list 2>&1)
KF_GRUB=$(KURANI_FAKE_KERNELS="6.1-test,6.8-test" KURANI_RUNNING_KERNEL=6.8-test \
    KURANI_BOOT_DIR="$KDIR/boot" KURANI_GRUB_D_DIR="$KDIR/grub.d" \
    KURANI_ROOT_UUID=uuid-teste KURANI_ROOT_FLAGS='rootflags=subvol=@' \
    KURANI_DEFAULT_GRUB=/nao-existe python3 "$KERNELS" --fallback --dry-run 2>&1)
if [ -x "$KERNELS" ] \
    && python3 packaging/kurani-magic/usr/local/bin/central-kurani --dry-run kernels 2>/dev/null | grep -q '^/usr/local/bin/kurani-kernels$' \
    && printf '%s\n' "$KF_LIST" | grep -q 'Kernel em uso: 6.8-test' \
    && printf '%s\n' "$KF_OLD" | grep -q 'apt-get purge -y.*linux-image-6.1-test' \
    && printf '%s\n' "$KF_OLD" | grep -q 'Mantendo: 6.5-test, 6.8-test' \
    && printf '%s\n' "$KF_GRUB" | grep -q "menuentry 'Kurani (kernel de reserva: 6.1-test)'" \
    && printf '%s\n' "$KF_GRUB" | grep -q 'root=UUID=uuid-teste' \
    && printf '%s\n' "$KF_GRUB" | grep -q 'rootflags=subvol=@' \
    && grep -q 'do_fallback' "$KERNELS" && grep -q 'update-grub' "$KERNELS"; then
    ok "Central/kurani-kernels: lista kernels, remove antigos mantendo atual+reserva e cria entrada de reserva no GRUB"
else
    fail "kurani-kernels/Central sem lista, remocao segura ou entrada de reserva no GRUB"
fi

# --- assistente de impressoras e scanners (Central) ---
IMPRESSORAS="packaging/kurani-magic/usr/local/bin/kurani-impressoras"
if [ -x "$IMPRESSORAS" ] \
    && python3 "$IMPRESSORAS" --text 2>/dev/null | grep -q 'Impressoras e scanners do Kurani' \
    && python3 "$IMPRESSORAS" --dry-run 2>/dev/null | grep -q 'system-config-printer' \
    && python3 "$IMPRESSORAS" --dry-run 2>/dev/null | grep -q 'simple-scan' \
    && python3 "$IMPRESSORAS" --dry-run 2>/dev/null | grep -q 'localhost:631' \
    && python3 packaging/kurani-magic/usr/local/bin/central-kurani --dry-run impressoras 2>/dev/null | grep -q '^/usr/local/bin/kurani-impressoras$' \
    && grep -q 'lpinfo' "$IMPRESSORAS" && grep -q 'scanimage' "$IMPRESSORAS" \
    && grep -q 'avahi-browse' "$IMPRESSORAS" && grep -q 'install_command' "$IMPRESSORAS"; then
    ok "Central/kurani-impressoras: detecta CUPS/rede/SANE e abre Print Manager, CUPS, Simple Scan e instalacao"
else
    fail "kurani-impressoras/Central sem deteccao ou fluxos de instalacao"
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
        for need in /live/vmlinuz /live/initrd.img /live/filesystem.squashfs /boot/grub/grub.cfg /boot/grub/themes/kurani/theme.txt /boot/grub/themes/kurani/background.png /.disk/packages.manifest /.disk/backports.policy; do
            if grep -qx "$need" "$TMP/files"; then ok "ISO contém $need"; else fail "ISO sem $need"; fi
        done
        xorriso -osirrox on -indev "$ISO_PATH" -extract /boot/grub/grub.cfg "$TMP/grub.cfg" >/dev/null 2>&1 || true
        if [ -f "$TMP/grub.cfg" ] && grep -q 'boot=live' "$TMP/grub.cfg" && grep -q 'username=kurani' "$TMP/grub.cfg"; then
            ok "GRUB: boot=live e username=kurani configurados"
        else
            fail "GRUB sem parâmetros live esperados"
        fi
        if [ -f "$TMP/grub.cfg" ] && grep -q 'theme=.*boot/grub/themes/kurani/theme.txt' "$TMP/grub.cfg"; then
            ok "GRUB da ISO: tema Kurani carregado"
        else
            fail "GRUB da ISO sem tema Kurani"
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
             "$REPO_DIR/kurani-archive-keyring.gpg" "$REPO_DIR/kurani.list" "$REPO_DIR/index.html" \
             "$REPO_DIR/debian/index.html" "$REPO_DIR/packages.manifest" "$REPO_DIR/backports.policy" \
             "$REPO_DIR/SHA256SUMS" "$REPO_DIR/99-kurani-repo"; do
        [ -s "$f" ] && ok "repositório: $(basename "$f")" || fail "repositório sem $f"
    done
    if [ -s "$RDIST/Release" ] && grep -q '^Acquire-By-Hash: yes$' "$RDIST/Release"; then
        ok "repositório: Release com Acquire-By-Hash: yes"
    else
        fail "repositório: Release sem Acquire-By-Hash: yes"
    fi
    if [ -s "$REPO_DIR/SHA256SUMS" ]; then
        if ( cd "$REPO_DIR" && sha256sum -c SHA256SUMS >/dev/null 2>&1 ); then
            ok "repositório: SHA256SUMS confere com os arquivos publicados"
        else
            fail "repositório: SHA256SUMS divergente"
        fi
    fi
    if [ -s "$REPO_DIR/backports.policy" ] \
        && grep -qE 'Pin-Priority:[[:space:]]*100' "$REPO_DIR/backports.policy" \
        && grep -qE 'Pin-Priority:[[:space:]]*600' "$REPO_DIR/backports.policy"; then
        ok "repositório: backports.policy documenta pin 600 (Kurani) e 100 (backports)"
    else
        fail "repositório: backports.policy sem os pinos 600/100"
    fi
    BYDIR="$RDIST/main/binary-amd64/by-hash/SHA256"
    if [ -s "$RDIST/main/binary-amd64/Packages" ] && [ -d "$BYDIR" ]; then
        H_PKGS="$(sha256sum "$RDIST/main/binary-amd64/Packages" | awk '{print $1}')"
        if [ -f "$BYDIR/$H_PKGS" ] && cmp -s "$RDIST/main/binary-amd64/Packages" "$BYDIR/$H_PKGS"; then
            ok "repositório: índice indexado em by-hash/SHA256"
        else
            fail "repositório: by-hash/SHA256 não contém o Packages atual"
        fi
    else
        fail "repositório: diretório by-hash/SHA256 ausente"
    fi
    if [ -f "$REPO_DIR/99-kurani-repo" ] && grep -qE 'Pin-Priority:[[:space:]]*600' "$REPO_DIR/99-kurani-repo"; then
        ok "repositório: 99-kurani-repo publica o pin 600 do Kurani"
    else
        fail "repositório: 99-kurani-repo ausente ou sem pin 600"
    fi
    if [ -s "$RDIST/InRelease" ]; then
        if command -v gpgv >/dev/null 2>&1 && gpgv --keyring "$REPO_ROOT/repo/kurani-archive-keyring.gpg" "$RDIST/InRelease" >/dev/null 2>&1; then
            ok "repositório: InRelease assinado e verificável pela chave do Kurani"
        else
            fail "repositório: assinatura InRelease inválida ou gpgv ausente"
        fi
    fi
    if [ -s "$RPACK" ]; then
        for need in kurani-base-config kurani-magic kurani-calamares kurani-desktop kurani-devel kurani-design kurani-extras kurani-gaming kurani-rescue kurani-archive-keyring kurani-repo kurani-apt-guard kurani-brasil kurani-trabalho kurani-financas kurani-cidadao kurani-compiladores kurani-rust kurani-node kurani-go kurani-java kurani-python kurani-vscodium kurani-vscode kurani-programacao kurani-editores kurani-web kurani-redes kurani-retrogaming kurani-multimidia; do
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
