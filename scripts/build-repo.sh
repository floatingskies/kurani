#!/usr/bin/env bash
# Kurani - build-repo.sh
# ---------------------------------------------------------------------------
# Constrói o repositório APT do Kurani (mini-PPA) em uma árvore de diretório
# pronta para o GitHub Pages:
#
#   <out>/debian/dists/excalibur/{Release,InRelease,Release.gpg}
#   <out>/debian/dists/excalibur/main/binary-amd64/{Packages,Packages.gz,Packages.bz2}
#   <out>/debian/pool/main/*.deb
#   <out>/kurani-archive-keyring.gpg, <out>/kurani.list, <out>/debian/index.html
#   <out>/index.html, <out>/styles.css, <out>/main.js, <out>/assets/ (site de --site)
#
# Inclui:
#   - todos os pacotes locais de packaging/ (kurani-*)
#   - .deb extras de --pool-extra (rebuilds upstream com +kuraniN)
#
# Assinatura: use --gpg-key <KEYID> (chave secreta já importada no chaveiro)
# ou a variável KURANI_GPG_KEY_ID. Sem chave, gera Release não assinado e
# avisa (não publique sem assinatura em produção).
#
# Uso:
#   scripts/build-repo.sh [--out DIR] [--pool-extra DIR] [--site DIR] [--gpg-key KEYID]
# ---------------------------------------------------------------------------
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

OUT_DIR="$REPO_ROOT/repo-out"
EXTRA_POOL=""
SITE_DIR="$REPO_ROOT/website"
GPG_KEY="${KURANI_GPG_KEY_ID:-}"
# Chaveiro isolado opcional (CI usa um GNUPGHOME temporario e descartavel).
if [ -n "${KURANI_GNUPGHOME:-}" ]; then
    export GNUPGHOME="$KURANI_GNUPGHOME"
fi
SUITE="excalibur"
COMP="main"
ARCH="amd64"
BASE_URL="https://floatingskies.github.io/kurani"

log()  { printf '\033[1;34m[kurani-repo]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[kurani-repo]\033[0m %s\n' "$*"; }
die()  { echo "ERRO: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
    case "$1" in
        --out)        OUT_DIR="${2:?}"; shift 2 ;;
        --pool-extra) EXTRA_POOL="${2:?}"; shift 2 ;;
        --site)       SITE_DIR="${2:?}"; shift 2 ;;
        --gpg-key)    GPG_KEY="${2:?}"; shift 2 ;;
        -h|--help)    sed -n '2,25p' "$0"; exit 0 ;;
        *) die "argumento desconhecido: $1" ;;
    esac
done

for t in apt-ftparchive dpkg-deb gzip sha256sum; do
    command -v "$t" >/dev/null 2>&1 || die "'$t' não encontrado."
done
command -v bzip2 >/dev/null 2>&1 || warn "bzip2 ausente; Packages.bz2 não será gerado."

OUT_DIR="$(mkdir -p "$OUT_DIR" && cd "$OUT_DIR" && pwd)"
DIST="$OUT_DIR/debian/dists/$SUITE"
POOL="$OUT_DIR/debian/pool/main"
TMP="$(mktemp -d /tmp/kurani-build-repo-XXXXXX)"
trap 'rm -rf "$TMP"' EXIT

# Conteúdo gerado é reconstruído do zero (idempotente).
rm -rf "$OUT_DIR/debian"
mkdir -p "$POOL" "$DIST/$COMP/binary-$ARCH"

# --- 1. Pacotes locais (packaging/) ---
log "Construindo pacotes locais do Kurani..."
bash "$SCRIPT_DIR/make-local-pkgs.sh" "$TMP/pkgs"
cp "$TMP"/pkgs/*.deb "$POOL/"

# --- 2. Rebuilds upstream (--pool-extra) ---
if [ -n "$EXTRA_POOL" ]; then
    if [ -d "$EXTRA_POOL" ] && find "$EXTRA_POOL" -maxdepth 2 -name '*.deb' | grep -q .; then
        find "$EXTRA_POOL" -maxdepth 2 -name '*.deb' -exec cp -t "$POOL/" {} +
        log "Rebuilds upstream incluídos: $(find "$EXTRA_POOL" -maxdepth 2 -name '*.deb' | wc -l) .deb"
    else
        warn "--pool-extra sem .deb ($EXTRA_POOL); seguindo só com pacotes locais."
    fi
fi

# --- 3. Índice Packages ---
log "Gerando Packages ($COMP/binary-$ARCH)..."
( cd "$OUT_DIR/debian" && apt-ftparchive packages pool ) > "$DIST/$COMP/binary-$ARCH/Packages"
gzip -9 -nc "$DIST/$COMP/binary-$ARCH/Packages" > "$DIST/$COMP/binary-$ARCH/Packages.gz"
if command -v bzip2 >/dev/null 2>&1; then
    bzip2 -9 -c "$DIST/$COMP/binary-$ARCH/Packages" > "$DIST/$COMP/binary-$ARCH/Packages.bz2"
fi

# --- 3b. by-hash (Acquire-By-Hash): evita download quebrado durante atualizações ---
BYHASH="$DIST/$COMP/binary-$ARCH/by-hash/SHA256"
mkdir -p "$BYHASH"
for f in Packages Packages.gz Packages.bz2; do
    src="$DIST/$COMP/binary-$ARCH/$f"
    [ -s "$src" ] || continue
    h="$(sha256sum "$src" | awk '{print $1}')"
    cp "$src" "$BYHASH/$h"
done

# --- 4. Release ---
log "Gerando Release..."
apt-ftparchive \
    -o "APT::FTPArchive::Release::Origin=Kurani" \
    -o "APT::FTPArchive::Release::Label=Kurani" \
    -o "APT::FTPArchive::Release::Suite=$SUITE" \
    -o "APT::FTPArchive::Release::Codename=$SUITE" \
    -o "APT::FTPArchive::Release::Architectures=$ARCH" \
    -o "APT::FTPArchive::Release::Components=$COMP" \
    -o "APT::FTPArchive::Release::Description=Repositorio APT oficial do Kurani (Devuan Excalibur + SysVinit)" \
    release "$DIST" > "$DIST/Release"
# Índices imutáveis por hash (o apt busca pelo SHA256, sem race em updates).
sed -i '/^Description:/a Acquire-By-Hash: yes' "$DIST/Release"

# --- 5. Assinatura (InRelease + Release.gpg) ---
SIGNED=0
if [ -n "$GPG_KEY" ]; then
    log "Assinando Release com a chave $GPG_KEY..."
    gpg --batch --yes --pinentry-mode loopback --local-user "$GPG_KEY" \
        --digest-algo SHA256 --clearsign -o "$DIST/InRelease" "$DIST/Release"
    gpg --batch --yes --pinentry-mode loopback --local-user "$GPG_KEY" \
        --digest-algo SHA256 -abs -o "$DIST/Release.gpg" "$DIST/Release"
    # Autoverificação com a chave pública versionada no repositório.
    gpgv --keyring "$REPO_ROOT/repo/kurani-archive-keyring.gpg" \
        "$DIST/InRelease" >/dev/null 2>&1 \
        || gpg --no-default-keyring --keyring "$REPO_ROOT/repo/kurani-archive-keyring.gpg" \
               --verify "$DIST/InRelease" >/dev/null 2>&1 \
        || die "A assinatura gerada não confere com repo/kurani-archive-keyring.gpg! Use a chave correta."
    SIGNED=1
else
    warn "Sem --gpg-key: Release NÃO assinado (ok para teste local; não publique assim)."
fi

# --- 6. Arquivos auxiliares para o GitHub Pages ---
cp "$REPO_ROOT/repo/kurani-archive-keyring.gpg" "$OUT_DIR/kurani-archive-keyring.gpg"
cp "$REPO_ROOT/repo/kurani.list" "$OUT_DIR/kurani.list"
cp "$REPO_ROOT/packaging/kurani-repo/etc/apt/preferences.d/99-kurani-repo" "$OUT_DIR/99-kurani-repo"
if [ "$SIGNED" -eq 1 ]; then
    cp "$DIST/InRelease" "$OUT_DIR/InRelease"
fi

# --- 6b. Metadados consistentes do repositorio ---
# packages.manifest: lista estavel (Pacote, Versao, Arquitetura) para auditoria.
log "Gerando packages.manifest, backports.policy e SHA256SUMS..."
awk '/^Package: /{p=$2} /^Version: /{v=$2} /^Architecture: /{a=$2; if (p!="" && v!="" && a!="") {printf "%s\t%s\t%s\n", p, v, a; p=v=a=""}}' \
    "$DIST/$COMP/binary-$ARCH/Packages" | LC_ALL=C sort -u > "$OUT_DIR/packages.manifest"
{
    echo "# Kurani - Politica de repositorios, pinning e backports"
    echo "# Gerado em: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "# Suite: $SUITE | Componente: $COMP | Arquitetura: $ARCH"
    echo
    echo "## Repositorio oficial do Kurani (prioridade 600)"
    cat "$REPO_ROOT/packaging/kurani-repo/etc/apt/preferences.d/99-kurani-repo"
    echo
    echo "## Backports do Excalibur (prioridade 100, opt-in)"
    cat "$REPO_ROOT/config/apt-preferences"
    echo
    echo "## Regras"
    echo "- Repositorio Kurani sempre assinado (InRelease/Release.gpg) e verificado com signed-by."
    echo "- Backports so por pedido explicito: apt -t excalibur-backports install <pacote>"
    echo "- Proibido: testing/sid, fontes sem verificacao de assinatura e executar scripts baixados direto na shell."
    echo "- Indices imutaveis por hash: Acquire-By-Hash: yes."
} > "$OUT_DIR/backports.policy"
log "Artefatos: packages.manifest ($(wc -l < "$OUT_DIR/packages.manifest") pacotes), backports.policy"

COUNT="$(grep -c '^Package: ' "$DIST/$COMP/binary-$ARCH/Packages" || true)"
PKG_ROWS="$(awk '/^Package: /{p=$2} /^Version: /{print "<tr><td><code>" p "</code></td><td>" $2 "</td></tr>"}' "$DIST/$COMP/binary-$ARCH/Packages")"
cat > "$OUT_DIR/debian/index.html" <<EOF
<!doctype html>
<html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Kurani APT Repository</title>
<style>body{font-family:sans-serif;max-width:56rem;margin:2rem auto;padding:0 1rem;line-height:1.55;color:#1b2a38}h1,h2{color:#14324a}code,pre{background:#eef3f8;padding:.15rem .35rem;border-radius:4px}pre{padding:.8rem;overflow:auto}a{color:#1f5f8b}table{border-collapse:collapse;width:100%;margin:.5rem 0}td,th{border-bottom:1px solid #d9e2ea;padding:.35rem .5rem;text-align:left}.badge{display:inline-block;background:#1f6f9e;color:#fff;border-radius:4px;padding:.1rem .5rem;font-size:.8rem}</style></head>
<body>
<h1>Repositório APT do Kurani</h1>
<p><a href="../">&larr; Voltar ao site do Kurani</a></p>
<p><strong>Kurani</strong> — distribuição brasileira, tradicional e leve, baseada no Devuan Excalibur (Debian 13 Trixie sem systemd, SysVinit, KDE Plasma 6). Trabalha junto com o upstream: pacotes próprios + rebuilds de pacotes upstream com patches (<code>+kuraniN</code>).</p>
<p><span class="badge">$([ "$SIGNED" -eq 1 ] && echo "Assinado (InRelease/Release.gpg)" || echo "NÃO assinado")</span> Suíte <code>$SUITE</code> &middot; Componente <code>$COMP</code> &middot; Arquitetura <code>$ARCH</code> &middot; <code>Acquire-By-Hash: yes</code></p>
<h2>Como usar</h2>
<pre>sudo install -m 0644 kurani-archive-keyring.gpg /usr/share/keyrings/
echo "deb [signed-by=/usr/share/keyrings/kurani-archive-keyring.gpg] $BASE_URL/debian $SUITE $COMP" \\
  | sudo tee /etc/apt/sources.list.d/kurani.list
sudo apt update</pre>
<p>Ou instale <code>kurani-archive-keyring</code>, <code>kurani-repo</code> e <code>kurani-apt-guard</code> (proteção contra systemd/snap e remoção da base; pin de origem 600).</p>
<h2>Metapacotes Kurani</h2>
<ul>
<li><code>kurani-desktop</code> — identidade, Central Kurani, Calamares, repositório e guarda.</li>
<li><code>kurani-devel</code> — desenvolvimento: git, build-essential, cmake, gdb, Python 3, jq, shellcheck.</li>
<li><code>kurani-design</code> — design e criação: GIMP, Inkscape, Krita, Blender, Kdenlive, OBS Studio.</li>
<li><code>kurani-extras</code> — extras sob demanda (fora do ISO padrão): LibreOffice Fresh 26.x, design e desenvolvimento.</li>
<li><code>kurani-trabalho</code> — trabalho: Thunderbird em pt-BR, LibreOffice, Simple Scan e sane-airscan, Remmina (RDP), FileZilla, KDE Connect, PDF Arranger e impressoras.</li>
<li><code>kurani-financas</code> — finanças: HomeBank, GnuCash, KMyMoney, LibreOffice Calc, PDF Arranger e Java (IRPF).</li>
<li><code>kurani-cidadao</code> — cidadania: app Serviços do Brasil, IRPF oficial para Linux, certificados digitais ICP-Brasil, Chromium, Java, PDF Arranger e corretor em pt-BR.</li>
<li><code>kurani-certificados</code> — certificado digital ICP-Brasil (e-CPF/e-CNPJ): pcscd, pcsc-tools, OpenSC, opensc-pkcs11, libccid, p11-kit, libnss3-tools e libengine-pkcs11-openssl para tokens A3 e certificados A1 no Firefox/Chromium.</li>
<li><code>kurani-brasil</code> — app com atalhos oficiais: bancos, Caixa, Banco do Brasil, FGTS, Meu INSS, Bolsa Família, Gov.br, Receita Federal (IRPF/e-CAC), Carteira de Trabalho, CNH, TSE, Correios, MEI, Simples Nacional, eSocial, Consumidor.gov.br e WhatsApp Web.</li>
<li><code>kurani-gaming</code> — otimização para jogos: GameMode, MangoHud, GOverlay, vkBasalt, Vulkan/Mesa, Wine e sysctl de jogos (estilo MX Linux).</li>
<li><code>kurani-rescue</code> — recuperação: GParted, TestDisk, smartmontools, ddrescue, partclone, fsarchiver, memtest86+, Timeshift.</li>
<li><code>kurani-compiladores</code> — GCC, G++, Clang, LLD, LLDB, make, CMake, Ninja, Meson, Autotools, GDB, Valgrind, ccache e strace.</li>
<li><code>kurani-rust</code> — Rust: rustc, cargo, clippy e rustfmt.</li>
<li><code>kurani-node</code> — Node.js, npm e TypeScript.</li>
<li><code>kurani-go</code> — Go (golang-go).</li>
<li><code>kurani-java</code> — Java (JDK 21).</li>
<li><code>kurani-python</code> — Python completo: full, dev, pip, venv, Tkinter e IPython.</li>
<li><code>kurani-vscodium</code> — VSCodium (codium), editor livre sem telemetria, com Git.</li>
<li><code>kurani-vscode</code> — Visual Studio Code oficial da Microsoft (code), com Git.</li>
<li><code>kurani-programacao</code> — todos os metapacotes de linguagens e compiladores juntos.</li>
<li><code>kurani-editores</code> — Neovim, micro, Vim, source-highlight e Kate.</li>
<li><code>kurani-web</code> — desenvolvimento web: Node, PHP/Composer, Python (Django/Flask), Nginx, SQLite e ferramentas.</li>
<li><code>kurani-redes</code> — redes e infraestrutura: Wireshark, nmap, Ansible, OpenSSH, UFW e outras.</li>
<li><code>kurani-retrogaming</code> — retrogaming: RetroArch e núcleos libretro, Mednafen, ScummVM, DOSBox e MAME.</li>
<li><code>kurani-multimidia</code> — multimídia: mpv, VLC, FFmpeg, Audacity, OpenShot, Kdenlive, OBS Studio, HandBrake e mais.</li>
</ul>
<h2>Pacotes neste repositório ($COUNT pacotes)</h2>
<table><thead><tr><th>Pacote</th><th>Versão</th></tr></thead><tbody>
$PKG_ROWS
</tbody></table>
<h2>Arquivos</h2>
<ul>
<li><a href="../kurani.list">kurani.list</a> &middot; <a href="../kurani-archive-keyring.gpg">kurani-archive-keyring.gpg</a></li>
<li><a href="dists/$SUITE/InRelease">dists/$SUITE/InRelease</a> &middot; <a href="dists/$SUITE/Release">Release</a> &middot; <a href="dists/$SUITE/Release.gpg">Release.gpg</a></li>
<li><a href="dists/$SUITE/$COMP/binary-$ARCH/Packages">Packages</a> &middot; <a href="dists/$SUITE/$COMP/binary-$ARCH/Packages.gz">Packages.gz</a> &middot; <a href="dists/$SUITE/$COMP/binary-$ARCH/Packages.bz2">Packages.bz2</a></li>
</ul>
<p>Repositório: <a href="https://github.com/floatingskies/kurani">github.com/floatingskies/kurani</a></p>
</body></html>
EOF

# --- 6c. Página inicial do GitHub Pages: site do Kurani (website/) ---
if [ -d "$SITE_DIR" ] && [ -f "$SITE_DIR/index.html" ]; then
    log "Copiando o site do Kurani para a página inicial do GitHub Pages..."
    rm -rf "$OUT_DIR/assets"
    cp "$SITE_DIR/index.html" "$OUT_DIR/index.html"
    for f in styles.css main.js; do
        [ -f "$SITE_DIR/$f" ] && cp "$SITE_DIR/$f" "$OUT_DIR/$f"
    done
    if [ -d "$SITE_DIR/assets" ]; then
        cp -R "$SITE_DIR/assets" "$OUT_DIR/assets"
    fi
else
    warn "Site não encontrado em $SITE_DIR; o index.html da raiz não foi gerado."
fi

# --- 6d. Somas de tudo o que é publicado (inclui o site) ---
( cd "$OUT_DIR" && find . -type f ! -name SHA256SUMS -print0 \
    | LC_ALL=C sort -z | xargs -0 sha256sum > SHA256SUMS )
log "SHA256SUMS gerado com todos os arquivos publicados."

# --- 7. Resumo / checagem mínima ---
log "Pacotes no repositório: $COUNT"
grep '^Package: ' "$DIST/$COMP/binary-$ARCH/Packages" | sed 's/^Package: /  - /'
[ "$COUNT" -gt 0 ] || die "nenhum pacote indexado."
for need in kurani-base-config kurani-magic kurani-calamares kurani-desktop kurani-devel kurani-design kurani-extras kurani-gaming kurani-rescue kurani-wallpapers kurani-archive-keyring kurani-repo kurani-apt-guard kurani-brasil kurani-trabalho kurani-financas kurani-cidadao kurani-certificados kurani-compiladores kurani-rust kurani-node kurani-go kurani-java kurani-python kurani-vscodium kurani-vscode kurani-programacao kurani-editores kurani-web kurani-redes kurani-retrogaming kurani-multimidia; do
    grep -qx "Package: $need" "$DIST/$COMP/binary-$ARCH/Packages" \
        || die "pacote obrigatório ausente no repositório: $need"
done
for need in packages.manifest backports.policy SHA256SUMS 99-kurani-repo debian/index.html; do
    [ -s "$OUT_DIR/$need" ] || die "artefato ausente no repositório: $need"
done
if [ -f "$SITE_DIR/index.html" ]; then
    for need in index.html styles.css main.js; do
        [ -s "$OUT_DIR/$need" ] || die "arquivo do site ausente no Pages: $need"
    done
fi
( cd "$OUT_DIR" && sha256sum -c SHA256SUMS >/dev/null ) || die "SHA256SUMS do repositório não confere."
grep -q '^Acquire-By-Hash: yes$' "$DIST/Release" || die "Release sem Acquire-By-Hash: yes"
if [ "$SIGNED" -eq 1 ]; then
    [ -s "$DIST/InRelease" ] && [ -s "$DIST/Release.gpg" ] || die "assinatura do Release incompleta."
fi
log "Repositório gerado em: $OUT_DIR ($([ "$SIGNED" -eq 1 ] && echo assinado || echo 'NÃO assinado'))"
