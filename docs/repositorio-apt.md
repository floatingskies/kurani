# Repositório de programas e versões recompiladas

O Kurani tem um repositório de programas próprio, assinado, publicado no GitHub Pages:

- Endereço: `https://floatingskies.github.io/kurani/debian`
- Versão: `excalibur`, base do Debian 13
- Componente: `main`
- Arquitetura: `amd64`
- Branch: `gh-pages`, atualizada pelo workflow `.github/workflows/build-repo.yml`
- Site do Kurani (página inicial): `https://floatingskies.github.io/kurani/`
- Página do repositório na web: `https://floatingskies.github.io/kurani/debian/`

## O que tem no repositório

1. **Pacotes do Kurani**, gerados a partir de `packaging/`:
   - `kurani-base-config`, `kurani-magic`, `kurani-calamares`, `kurani-archive-keyring`, `kurani-repo` e `kurani-apt-guard`;
   - `kurani-desktop`, `kurani-extras`, `kurani-gaming`, `kurani-devel`, `kurani-design`, `kurani-rescue`, `kurani-trabalho`, `kurani-financas`, `kurani-cidadao` e `kurani-brasil`;
   - programação e editores: `kurani-compiladores`, `kurani-rust`, `kurani-node`, `kurani-go`, `kurani-java`, `kurani-python`, `kurani-vscodium`, `kurani-vscode`, `kurani-programacao` e `kurani-editores`;
   - web, redes, retrogaming e multimídia: `kurani-web`, `kurani-redes`, `kurani-retrogaming` e `kurani-multimidia`.
2. **Versões recompiladas de programas do Devuan**, listadas em `upstream/rebuild.conf`, com patches em `upstream/patches/`. Elas recebem a versão `<versão>+kurani1`. Hoje são:
   - `nano`, com números de linha, autoindentação, mouse, quebra de linha, barra de status e tabulação de 4 espaços por padrão;
   - `fastfetch`, com a logo do Kurani aparecendo no lugar da logo padrão.

Os índices usam `Acquire-By-Hash: yes`, e a página do repositório em `/kurani/debian/` lista os pacotes com a versão de cada um. A página inicial `/kurani/` é o site do Kurani, copiado de `website/` pelo `build-repo.sh --site website`.

### VSCodium e VS Code: repositórios oficiais

Os `.deb` do VSCodium (`codium`, ~152 MB) e do VS Code (`code`, ~250 MB) passam do limite de 100 MB por arquivo do GitHub, então **não** entram no pool nem no `gh-pages` do Kurani. O pacote `kurani-repo` adiciona os repositórios oficiais, com chaves locais em `/usr/share/keyrings`:

- VSCodium: `https://repo.vscodium.dev/deb`, suíte `vscodium`, componente `main`, chave `/usr/share/keyrings/vscodium.gpg` (`/etc/apt/sources.list.d/vscodium.sources`);
- Microsoft VS Code: `https://packages.microsoft.com/repos/code`, suíte `stable`, componente `main`, chave `/usr/share/keyrings/microsoft-vscode.gpg` (`/etc/apt/sources.list.d/vscode.list`).

`kurani-vscodium` e `kurani-vscode` continuam no repositório Kurani e dependem de `codium` e `code`; o APT baixa e atualiza os editores direto dos repositórios oficiais. O workflow `build-repo.yml` só publica os pacotes Kurani/upstream (leves), sem baixar os `.deb` grandes.

## Assinatura

- Chave: Kurani Archive Signing Key, RSA 4096, validade de 5 anos.
- Endereço da chave: `kurani-archive@users.noreply.github.com`.
- Impressão digital: `3AA0EACA866D31DE4ED14FD6C786C78AF852238B`.
- Chave pública: `repo/kurani-archive-keyring.gpg` e o pacote `kurani-archive-keyring`.
- Chave privada: fica só no segredo `KURANI_GPG_PRIVATE_KEY` do GitHub Actions, nunca no repositório.
- Arquivos assinados: `Release`, `InRelease` e `Release.gpg`.

O `build-repo.sh` confere a assinatura com a chave pública antes de aceitar o repositório.

## Como usar em outro sistema

```bash
# 1. chave pública
sudo wget -O /usr/share/keyrings/kurani-archive-keyring.gpg \
  https://floatingskies.github.io/kurani/kurani-archive-keyring.gpg

# 2. fonte do APT
sudo wget -O /etc/apt/sources.list.d/kurani.list \
  https://floatingskies.github.io/kurani/kurani.list

# 3. atualizar e instalar
sudo apt update
sudo apt install kurani-repo kurani-apt-guard
```

No próprio Kurani isso já vem pronto. O pacote `kurani-repo` configura a fonte assinada e coloca prioridade 600 para os pacotes do Kurani, para que entrem como atualização. O backports continua com prioridade 100 e só é usado quando você pede.

O endereço antigo, com sufixo no caminho (diferente de `https://floatingskies.github.io/kurani/debian`), não existe mais e dá erro 404; o repositório no GitHub agora se chama `kurani`. Se uma instalação antiga ainda usar esse endereço, o `kurani-repo` e o `kurani-update` trocam sozinhos para `https://floatingskies.github.io/kurani/debian`. A ação **Repositório Kurani** da Central faz a mesma troca e reinstala a fonte assinada.

### Instalação antiga sem `apt update`

Quem instalou antes da renomeação pode ainda ter a lista apontando para o endereço antigo; nesse caso o `apt update` falha com 404 e o pacote novo não chega sozinho. Baixe e rode o corrigidor oficial (sem pipe) para trocar a URL e atualizar os índices:

```bash
curl -fsSL https://raw.githubusercontent.com/floatingskies/kurani/main/scripts/fix-old-repo-url.sh -o /tmp/fix-old-repo-url.sh
sudo bash /tmp/fix-old-repo-url.sh
```

O script confere `/etc/apt/sources.list.d/kurani.list` e outras listas APT, troca qualquer URL com sufixo no caminho por `https://floatingskies.github.io/kurani/debian` e roda `apt-get update`. Aceita `--dry-run` para só mostrar o que faria. Depois, `sudo apt full-upgrade -y` instala o `kurani-update`, o `kurani-migrate` e o `kurani-repo` novos.

## Gerar o repositório localmente

```bash
make repo                          # gera repo-out/ sem assinatura, para teste
make repo GPG_KEY=<KEYID>          # gera assinado
bash scripts/verify-repo.sh --no-iso --repo repo-out
```

O `scripts/build-repo.sh` aceita:

- `--out DIR`: pasta de saída (padrão `repo-out`);
- `--pool-extra DIR`: inclui os `.deb` das versões recompiladas;
- `--site DIR`: pasta do site copiada para a raiz do GitHub Pages (padrão: `website/`);
- `--gpg-key KEYID`, ou `KURANI_GPG_KEY_ID`: assina os índices.

Sem chave, o repositório é gerado sem assinatura e o script avisa.

## Pacotes extras

```bash
sudo apt install kurani-desktop   # Central, Calamares, repositório e proteção
sudo apt install kurani-extras    # LibreOffice Fresh, GIMP, Inkscape, Krita, Blender, Kdenlive, OBS Studio e desenvolvimento
sudo apt install kurani-gaming    # GameMode, MangoHud, GOverlay, vkBasalt, Vulkan, Mesa, Wine e ajuste de jogos
sudo apt install kurani-retrogaming # RetroArch, libretro, Mednafen, ScummVM, DOSBox, MAME e joystick
sudo apt install kurani-web       # Node, PHP/Composer, Python (Django/Flask), Nginx, SQLite e ferramentas web
sudo apt install kurani-redes     # Wireshark, nmap, tcpdump, Ansible, OpenSSH, UFW e ferramentas de rede
sudo apt install kurani-multimidia # mpv, VLC, FFmpeg, Audacity, Kdenlive, OBS, HandBrake, yt-dlp e mais
sudo apt install kurani-devel     # git, build-essential, cmake, gdb, Python 3, jq, shellcheck
sudo apt install kurani-design    # GIMP, Inkscape, Krita, Blender, Kdenlive e OBS Studio
sudo apt install kurani-compiladores # GCC, Clang, CMake, Ninja, Meson, GDB, Valgrind
sudo apt install kurani-rust      # rustc, cargo, clippy e rustfmt
sudo apt install kurani-node      # Node.js, npm e TypeScript
sudo apt install kurani-go        # Go (golang-go)
sudo apt install kurani-java      # Java (JDK 21)
sudo apt install kurani-python    # Python completo (full, dev, pip, venv, tk, ipython3)
sudo apt install kurani-vscodium  # VSCodium (codium), editor livre sem telemetria
sudo apt install kurani-vscode    # Visual Studio Code oficial da Microsoft (code)
sudo apt install kurani-programacao # todas as linguagens e compiladores
sudo apt install kurani-editores  # Neovim, micro, Vim, source-highlight e Kate
sudo apt install kurani-rescue    # GParted, TestDisk, smartmontools, ddrescue, partclone, fsarchiver, memtest86+ e Timeshift
sudo apt install kurani-trabalho  # Thunderbird pt-BR, LibreOffice, Simple Scan/sane-airscan, Remmina, FileZilla, KDE Connect, PDF Arranger, impressoras
sudo apt install kurani-financas  # HomeBank, GnuCash, KMyMoney, LibreOffice Calc, PDF Arranger e Java (IRPF)
sudo apt install kurani-cidadao  # Serviços do Brasil, Chromium, Java, PDF Arranger e corretor pt-BR
sudo apt install kurani-brasil    # App com atalhos para Caixa, BB, FGTS, INSS, Receita/IRPF, MEI, Simples, eSocial, Correios, Consumidor e WhatsApp Web
```

## Programas para o dia a dia no Brasil

O repositório traz pacotes que juntam programas do Devuan que não entram no ISO padrão e um app próprio:

- `kurani-brasil`: app em Python e PyQt6 com atalhos para os sites oficiais mais usados, com busca. Abre tudo no navegador padrão e não guarda dados. Também funciona no terminal com `kurani-brasil --text` e `kurani-brasil --dry-run`.
- `kurani-trabalho`: para trabalhar, estudar e atender clientes, com e-mail, escritório, scanner, acesso remoto e celular conectado.
- `kurani-financas`: para pagar contas, controlar gastos e organizar o Imposto de Renda.
- `kurani-cidadao`: para resolver documentos e benefícios, com o app Serviços do Brasil, Chromium e Java.

Os quatro também aparecem na Central Kurani, na categoria Brasil, e nas boas-vindas.

## Adicionar um programa recompilado

1. Crie o patch em `upstream/patches/<pacote>/meu-patch.patch`, no formato `patch -p1`, com caminhos `a/...` e `b/...`.
2. Adicione uma linha em `upstream/rebuild.conf`:

   ```text
   <pacote>|<pasta dos patches>|<descrição curta que entra no changelog>
   ```

   A quarta coluna é opcional e lista as dependências de compilação, separadas por vírgula. A quinta coluna também é opcional e lista dependências compiladas do código-fonte em `/usr/local`. Exemplo:

   ```text
   fastfetch|upstream/patches/fastfetch|Logo do Kurani|cmake,debhelper-compat,pkgconf,libdbus-1-dev|yyjson
   ```

3. Envie para a branch `main` ou rode o workflow manualmente. O job de compilação gera o `.deb` `<versão>+kurani1` e o job de publicação coloca no repositório.

## Testar a recompilação localmente

```bash
sudo make upstream-rebuild PKG=nano
# Só aplicar patches e changelog, sem compilar:
sudo env KURANI_SKIP_BUILD=1 bash scripts/rebuild-upstream.sh nano upstream-pool
```

O `scripts/rebuild-upstream.sh` faz o seguinte:

1. Cria uma configuração de fontes separada, com as fontes binárias do computador e uma lista temporária `deb-src` do Excalibur, updates e security, usando a chave em `config/devuan-archive-keyring.gpg`.
2. Atualiza os índices em uma pasta própria (`$KURANI_WORK/upstream/<pacote>/lists`), sem mexer nas fontes do sistema.
3. Instala as dependências de compilação.
4. Baixa o código-fonte.
5. Aplica os patches do Kurani.
6. Adiciona `+kurani1` no `debian/changelog`.
7. Compila os binários e copia os `.deb` para `upstream-pool/`.

## O que o workflow `build-repo.yml` faz

1. **verify:** roda `verify-repo.sh --no-iso`.
2. **upstream:** compila os programas listados em `upstream/rebuild.conf` e guarda os pacotes.
3. **publish:** importa a chave privada em um chaveiro GPG temporário e isolado (`$RUNNER_TEMP/kurani-gnupg`, apagado no fim do job), gera o repositório assinado com `build-repo.sh --out public --site website` (que copia o site de `website/` para a raiz do Pages e a página do repositório para `debian/index.html`), valida com `verify-repo.sh --no-iso --repo public` e publica na branch `gh-pages`.

## Arquivos publicados

Além de `Packages*`, `Release`, `InRelease` e `Release.gpg`, o repositório publica:

- `packages.manifest`: lista `Pacote`, `Versão` e `Arquitetura` de todos os `.deb` indexados, ordenada;
- `backports.policy`: regras de prioridade (repositório Kurani em `600`, `excalibur-backports` em `100`, sempre assinado);
- `SHA256SUMS`: somas de todos os arquivos publicados;
- `99-kurani-repo`: arquivo de pinning 600 para instalar em `/etc/apt/preferences.d/`;
- `debian/dists/excalibur/main/binary-amd64/by-hash/SHA256/`: índices imutáveis por hash (`Acquire-By-Hash: yes`).

## Voltar um patch para o upstream

Um patch `+kurani1` só continua enquanto for necessário. O critério para remover o rebuild:

- o patch foi aceito ou o comportamento virou padrão no upstream; ou
- a mudança pode ser feita por configuração do usuário ou pacote menor, sem recompilar;
- o patch deixa de aplicar sem conflito por duas versões seguidas.

Para remover: apague a linha do pacote em `upstream/rebuild.conf`, remova `upstream/patches/<pacote>/` e deixe o repositório publicar a versão oficial do Devuan no próximo ciclo.
