# Migrar da 13.4.1 para a 26.12 sem reinstalar

Quem já tem o Kurani 13.4.1 instalado **não precisa baixar a ISO nem reinstalar**. O próprio APT atualiza os pacotes `kurani-*` para a 26.12, mantendo `/home`, programas, configurações e o SysVinit.

Para o `dpkg`, `26.12` é mais nova que `13.4.1`. O repositório oficial do Kurani tem prioridade 600, então os pacotes do Kurani sobem de versão junto com o restante do sistema.

## Caminho rápido (terminal)

Faça um backup antes, se puder (Timeshift ou cópia dos arquivos importantes).

1. Confira e corrija o endereço do repositório. Instalações antigas ainda podem apontar para um endereço com sufixo no caminho (ex.: `.../kurani-old/debian`), que dá erro 404:

```bash
grep floatingskies /etc/apt/sources.list.d/kurani.list
sudo sed -i 's#floatingskies\.github\.io/kurani-.*/debian#floatingskies.github.io/kurani/debian#g' /etc/apt/sources.list.d/kurani.list
```

Se o `apt update` já estiver dando 404, o script oficial faz a troca em todas as listas APT e roda o `apt update` de uma vez:

```bash
curl -fsSL https://raw.githubusercontent.com/floatingskies/kurani/main/scripts/fix-old-repo-url.sh -o /tmp/fix-old-repo-url.sh
sudo bash /tmp/fix-old-repo-url.sh
```

Se o arquivo `/etc/apt/sources.list.d/kurani.list` ou a chave `/usr/share/keyrings/kurani-archive-keyring.gpg` não existirem, restaure os dois (ou use a Central > Sistema > Repositório Kurani):

```bash
sudo apt-get update
sudo apt-get install -y --reinstall kurani-archive-keyring kurani-repo
```

2. Atualize os pacotes, sem instalar o sistema de novo:

```bash
sudo apt update
sudo apt full-upgrade -y
```

3. Finalize a migração com um comando. Ele garante os wallpapers novos, sincroniza o fundo do SDDM com o seu wallpaper do Plasma e confere a versão:

```bash
sudo kurani-migrate
```

Pronto. O comando confere se o sistema respondeu `PRETTY_NAME="Kurani 26.12"`.

## Caminho pela Central Kurani

1. Se a Central ainda for a antiga e o `apt update` falhar com 404, rode primeiro o corrigidor do passo 1 (`fix-old-repo-url.sh`), porque o `kurani-update` antigo ainda não conhece o endereço novo. Depois, use **Sistema > Atualizar o sistema** (ou `kurani-update`) para instalar os pacotes novos.
2. Abra **Sistema > Migrar 13.4.1 para 26.12**. A Central mostra o comando exato antes de executar e roda o `kurani-migrate` no terminal.
3. Opcional: em **Comunidade > Wallpaper do Plasma no SDDM**, coloque o seu papel de parede favorito na tela de login.

## O que o `kurani-migrate` faz

O script não reinstala nada e é seguro para rodar de novo:

- corrige o endereço antigo do repositório do Kurani, se existir;
- garante a chave e a lista assinada do repositório;
- roda `apt-get update` e `apt-get full-upgrade -y`;
- instala o pacote `kurani-wallpapers`, que traz os wallpapers novos e o seletor nativo do KDE Plasma;
- remove pacotes órfãos e limpa o cache do APT;
- atualiza o catálogo AppStream da Loja, quando o `appstreamcli` existe;
- aplica a versão 26.12 nos arquivos de identidade (`/etc/os-release`, `/etc/issue`, `/etc/motd`, `/etc/lsb-release`), se o DPkg tiver mantido os antigos;
- aplica a tipografia, o hinting e o DPI do Kurani (Qt6, GTK3/4 e Konsole) a **todos os usuários existentes**, adicionando apenas chaves ausentes em `~/.config/kdeglobals` e nos `settings.ini` GTK já existentes, sem sobrescrever preferências;
- copia o `konsolerc` Kurani para quem ainda não tem perfil do Konsole e atualiza as pastas XDG;
- copia o wallpaper atual do KDE Plasma para a tela de login (SDDM, tema Breeze);
- confere a versão final e mostra o resultado.

Use `kurani-migrate --check` para ver a versão atual e o estado do repositório, ou `kurani-migrate --dry-run` para ver os comandos sem executar.

## Prompts de configuração durante o `apt`

O APT pode perguntar o que fazer com arquivos de configuração alterados (`sddm.conf.d`, `zramswap`, `theme.conf.user` etc.):

- para arquivos de sistema do Kurani que você não mudou, como `/etc/os-release`, `/etc/issue`, `/etc/motd` e `/etc/lsb-release`, aceite a versão nova do mantenedor;
- se você personalizou algo (por exemplo, `/etc/sddm.conf.d/10-kurani.conf`), escolha manter a sua versão;
- se o DPkg deixar `/etc/os-release.dpkg-dist`, o `kurani-migrate` aplica esse arquivo e o sistema passa a mostrar 26.12.

## Conferir depois da migração

```bash
grep '^PRETTY_NAME=' /etc/os-release
dpkg -s kurani-base-config | grep '^Version:'
kurani-doctor --text
```

O esperado é `PRETTY_NAME="Kurani 26.12"` e `Version: 26.12`. Programas, contas e arquivos do usuário continuam como estavam.

## Wallpapers novos e tela de login

Os wallpapers novos entram pelo pacote `kurani-wallpapers`, que já vem instalado. Eles aparecem em **Configurar Área de Trabalho > Papel de parede** (o seletor nativo do KDE Plasma). O wallpaper escolhido no Plasma vai sozinho para a tela de login: o `kurani-wallpaper-watch` roda no login pelo autostart e observa `~/.config/plasma-org.kde.plasma.desktop-appletsrc`, sincronizando o SDDM quando o papel de parede muda. Não é preciso comando nem botão.

O `kurani-wallpaper-sync` lê a configuração do Plasma, copia a imagem atual para um local legível pelo SDDM e atualiza `/usr/share/sddm/themes/breeze/theme.conf.user` mantendo a logo do Kurani. O novo fundo aparece na próxima tela de login. Também está na Central, em **Comunidade > Wallpaper do Plasma no SDDM**, e pode ser chamado à mão:

```bash
kurani-wallpaper-sync
```

Mais opções:

```bash
kurani-wallpaper-sync --dry-run
kurani-wallpaper-sync --file ~/Imagens/meu-wallpaper.jpg
```

## Se algo der errado

- **`apt update` com 404:** o endereço antigo ainda está na lista; rode o `fix-old-repo-url.sh` do passo 1 (ele troca a URL e atualiza os índices).
- **`NO_PUBKEY` ou chave faltando:** rode `sudo apt-get install -y --reinstall kurani-archive-keyring kurani-repo`.
- **Sistema ainda mostra 13.4.1:** veja se `/etc/os-release.dpkg-dist` existe e rode `sudo kurani-migrate` de novo.
- **Tela de login sem fundo:** rode `sudo kurani-wallpaper-sync --file /usr/share/wallpapers/Kurani-christian-costa/contents/images/1920x1080.jpg` e confira `ls -l /usr/share/sddm/themes/breeze/theme.conf.user`.
- **Ainda com dúvida:** `kurani-doctor --text` mostra o que está fora do padrão.
