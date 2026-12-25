# Estrutura do projeto

## Pastas do repositório

```text
.github/workflows/   build-iso.yml e build-repo.yml
config/              listas de pacotes, fontes do Devuan, backports, pinning e chave do Devuan
packaging/           pacotes .deb locais e metapacotes
repo/                chave pública e linha do repositório para os usuários
upstream/            rebuild.conf e patches dos programas recompilados
scripts/             build da ISO, pacotes locais, repositório, verificação e teste em QEMU
docs/                esta documentação
Makefile             atalhos para build, teste e limpeza
README.md
```

## Pacotes `.deb` locais

São gerados por `scripts/make-local-pkgs.sh` com `dpkg-deb`. O build instala esses pacotes dentro do sistema com `dpkg -i` e eles também são publicados no repositório.

### `kurani-base-config`

- Arquivos de identidade: `/etc/os-release`, `/usr/lib/os-release`, `/etc/issue`, `/etc/issue.net`, `/etc/motd` e `/etc/lsb-release`. Como o `base-files` é dono desses caminhos, o pacote usa `dpkg-divert` e guarda os originais como `*.debian`.
- `/etc/default/grub.d/99-kurani-branding.cfg`: nome Kurani no GRUB, tema `/boot/grub/themes/kurani/theme.txt`, timeout 5, `GRUB_GFXMODE` (1920x1080, 1366x768, 1024x768, auto), `GRUB_GFXPAYLOAD_LINUX=keep`, `GRUB_DISABLE_OS_PROBER=false` e os parâmetros `nowatchdog zswap.enabled=0`.
- `/boot/grub/themes/kurani/`: tema minimalista do GRUB2 feito a partir do wallpaper padrão escurecido (`background.png` 1920x1080 com o letreiro Kurani branco e linha dourada), fontes DejaVu em PF2 (`kurani-tagline`, `kurani-menu`, `kurani-menu-bold`, `kurani-small`, `kurani-mono`) e fatias PNG arredondadas para o painel do menu (`menu_*.png`) e o item selecionado dourado (`select_*.png`). O `theme.txt` define um menu compacto à esquerda, sem caixa de painel (só o item selecionado usa o pixmap dourado `select_*.png`), com mais espaço entre os itens (`item_spacing = 10`), contagem regressiva menor (`progress_bar`), dicas de teclado, console e mensagens. Os `menu_*.png` ficam só para a caixa do terminal. A ISO ao vivo copia o tema em `scripts/03-build-iso.sh` e carrega `set theme=...` no `grub.cfg`; o `kurani-migrate` aplica a configuração nova (`*.dpkg-dist`) e roda `update-grub`.
- `/etc/default/zramswap`, `/etc/init.d/zramswap` e `/etc/init.d/kurani-bootcheck`.
- Backup fácil: `/usr/local/sbin/kurani-backup-setup` detecta a raiz e grava `/etc/timeshift/timeshift.json` (snapshots Btrfs com `@`/`@home` ou RSYNC em uma partição Linux desmontada) e `/etc/cron.d/kurani-backup` (diário às 12:15); `/usr/local/bin/kurani-backup-now` cria um backup na hora; `/etc/init.d/kurani-backup-setup` roda o setup no boot do sistema instalado (ativado pelo `postinst` e pelo Calamares). A Central chama o `kurani-backup-now` no botão **Fazer backup agora**.
- Atualizações automáticas: `/etc/default/kurani-updates` (configuração), `/etc/init.d/kurani-updates` (serviço SysVinit ativado no boot), `/usr/local/sbin/kurani-updates-daemon` (espera depois do boot e repete a cada 24 horas), `/usr/local/sbin/kurani-updates-run` (roda `apt-get update`, instala somente a suíte `excalibur-security` e grava `/var/lib/kurani/updates/status` e `available.txt`), `/usr/local/bin/kurani-update-notify` (mostra a notificação no Plasma) e `/etc/xdg/autostart/kurani-update-notify.desktop` (aviso no login). O log fica em `/var/log/kurani/updates.log`; no sistema ao vivo o serviço não roda.
- `/etc/sysctl.d/99-kurani.conf` e `/etc/sysctl.d/99-kurani-gaming.conf`.
- `/etc/sudoers.d/kurani-live`, `/etc/live/config.conf.d/10-kurani.conf`, `/etc/sddm.conf.d/10-kurani.conf` e `/etc/flatpak/remotes.d/flathub.flatpakrepo`.
- Arquivos em `/etc/skel`: atalhos da Área de Trabalho, `kdeglobals` (tipografia e 96 DPI), `konsolerc` (perfil Kurani do Konsole) e autostart das boas-vindas.
- Tipografia e terminal: `/etc/fonts/conf.d/99-kurani-hinting.conf` (hinting `hintslight`, RGB), `/etc/gtk-3.0/settings.ini` e `/etc/gtk-4.0/settings.ini` (Noto Sans 10, 96 DPI), `/usr/share/konsole/Kurani.profile` (margem interna 7, DejaVu Sans Mono 10) e `/usr/share/konsole/KuraniLowContrast.colorscheme` (baixo brilho).
- `/usr/local/bin/kurani-typography-sync`: completa apenas as chaves de tipografia/hinting/DPI ausentes no `~/.config/kdeglobals` e nos `settings.ini` GTK já existentes do usuário; o `kurani-migrate` roda esse auxiliar para todos os usuários de `/home` e o `kurani-desktop-sync` no login, sem sobrescrever preferências.
- Ícones e logos em `/usr/share/icons` e `/usr/share/pixmaps`. A logo do menu Iniciar é um patch nos temas Breeze e Breeze Dark: o pacote substitui os arquivos `start-here*` com `dpkg-divert` (`*.kurani-orig`) e instala a logo simbólica do Kurani, com cor padrão escura no Breeze e clara no Breeze Dark.

### `kurani-magic`

- Programas em `/usr/local/bin`: `central-kurani`, `kurani-magic-cmd`, `kurani-services`, `kurani-doctor`, `kurani-kernels`, `kurani-impressoras`, `kurani-rescue`, `kurani-help`, `kurani-welcome`, `kurani-install`, `kurani-desktop-sync`, `kurani-migrate`, `kurani-wallpaper-sync`, `kurani-wallpaper-watch` e `kurani-appstream-sync`.
- `kurani-rescue` é uma janela PyQt6 (categorias, busca, indicadores de estado, 61 ações em cartões, confirmação para ações de perigo, diálogos de clone com ddrescue e backup com rsync). Cada ação de terminal vira um script bash validado por `--check-scripts` e executado no Konsole (`konsole --title ... --hold -e bash -c ...`), com root via `sudo -v` e GParted/Timeshift pelo polkit. Também tem `--text`, `--dry-run`, `--diagnostico [--anonimo] [--saida DIR]`, `--relatorio` e `--version`.
- `kurani-doctor` é somente leitura até o usuário escolher uma correção: coleta sugestões (`add_fix`) para cada aviso/falha, mostra o comando exato e pede confirmação no `kdialog` antes de abrir o comando no Konsole pelo `kurani-magic-cmd --confirmed`.
- `kurani-kernels` lista os kernels de `dpkg-query` (`linux-image-<versão>`), mantém o kernel em uso e o mais novo/reserva, remove os antigos com `apt-get purge` e gera `/etc/grub.d/40_kurani-fallback` para o kernel de reserva. `kurani-impressoras` detecta filas CUPS, impressoras de rede (`lpinfo`/`avahi-browse`) e scanners (`scanimage -L`) e abre Print Manager, CUPS Admin, Simple Scan ou a instalação das ferramentas que faltam. Ambos têm modos `--text`/`--dry-run` e ações na Central.
- Wallpaper automático: `/etc/xdg/autostart/kurani-wallpaper-watch.desktop` inicia o observador no login; ele chama `kurani-wallpaper-sync --auto` no login e quando `~/.config/plasma-org.kde.plasma.desktop-appletsrc` muda. A regra `/etc/sudoers.d/kurani-wallpaper` (modo 0440, conferida com `visudo` no `postinst`) libera apenas esse comando sem senha; o `--auto` só aceita imagens do usuário ou de `/usr/share/wallpapers`.
- Atalhos em `/usr/share/applications`.
- Depende de `kdialog`, `konsole`, `bash`, `python3`, `python3-pyqt6`, `coreutils` e `apt`. Recomenda `polkitd`.

### `kurani-wallpapers`

- `/usr/share/wallpapers/Kurani-*/`: pacote nativo de cada uma das 47 imagens da comunidade para o seletor de papéis de parede do KDE Plasma (`metadata.json` + `contents/images/<WxH>.<ext>` com a imagem real + `contents/screenshot.<ext>` como link relativo para ela), um pacote por imagem, com os créditos no nome de cada pacote. Não há cópia solta em `/usr/share/backgrounds`: o Plasma lista imagens soltas dessa pasta junto com os pacotes nativos, e a mesma imagem apareceria duas vezes no seletor.
- Vem instalado por padrão no ISO; o comando `kurani-wallpaper-sync` copia o wallpaper atual do Plasma para o SDDM (tema Breeze), mantendo a logo.

### `kurani-calamares`

- Depende de `calamares`, `bash` e `rsync`, e substitui `calamares-settings-debian`.
- Configuração em `/etc/calamares`: módulos do instalador e branding em `/etc/calamares/branding/kurani`.
- `/usr/lib/kurani/calamares-postinstall.sh`: limpeza e ajustes depois da instalação, para SysVinit.

### `kurani-brasil`

- `/usr/local/bin/kurani-brasil`: app em Python e PyQt6 com atalhos para sites oficiais do Brasil, com busca e modos `--text` e `--dry-run`.
- `/usr/local/bin/kurani-irpf`: acha o instalador oficial do IRPF para Linux na página da Receita Federal, baixa para `~/Downloads/IRPF` e executa como usuário (sem root). Também abre o e-CAC e as instruções. Modos `--download`, `--text` e `--dry-run`.
- `/usr/local/bin/kurani-certificados`: assistente de certificado digital ICP-Brasil (e-CPF/e-CNPJ): instala os pacotes que faltam, inicia o pcscd, testa leitor/token A3, lista certificados com PKCS#11/OpenSC, registra o OpenSC no Firefox e Chromium, importa A1 (.pfx/.p12) nos bancos NSS e abre Meu Certificado, VALIDAR e ITI. Modos `--text` e `--dry-run`.
- Atalhos em `/usr/share/applications` (Serviços do Brasil, IRPF e Certificados Digitais) e em `/etc/skel/Desktop` (Serviços do Brasil).
- Entra na ISO e no repositório, e depende de `python3` e `python3-pyqt6`.

### Metapacotes

`kurani-desktop`, `kurani-extras`, `kurani-gaming`, `kurani-devel`, `kurani-design`, `kurani-rescue`, `kurani-trabalho`, `kurani-financas`, `kurani-cidadao`, `kurani-certificados`, `kurani-compiladores`, `kurani-rust`, `kurani-node`, `kurani-go`, `kurani-java`, `kurani-python`, `kurani-vscodium`, `kurani-vscode`, `kurani-programacao`, `kurani-editores`, `kurani-web`, `kurani-redes`, `kurani-retrogaming` e `kurani-multimidia`. Eles só declaram dependências e ficam no repositório; `kurani-desktop` também depende de `kurani-brasil`, da Loja Discover (`plasma-discover`), de `packagekit-tools`, de `kde-config-updates` e dos ícones do AppStream.

O pacote `kurani-repo` adiciona também os repositórios oficiais do VSCodium (`https://repo.vscodium.dev/deb`, chave `/usr/share/keyrings/vscodium.gpg`) e do VS Code (`https://packages.microsoft.com/repos/code`, chave `/usr/share/keyrings/microsoft-vscode.gpg`). Assim `codium`, `code` e os metapacotes `kurani-vscodium`/`kurani-vscode` instalam direto do upstream, com atualizações pelo APT, sem os `.deb` grandes no `gh-pages` do Kurani.

O desktop usa somente a sessão X11 (`plasmax11.desktop`) com `kwin-x11`. O `kurani-base-config` desvia e remove `/usr/share/wayland-sessions/plasma.desktop`, então o SDDM não oferece a sessão Wayland.

### Metapacotes de web, redes, retrogaming e multimídia

- `kurani-web`: `kurani-node`, PHP 8 (`php-cli`, `php-sqlite3`, `php-mysql`, `php-curl`, `php-mbstring`), Composer, Nginx, Python 3 com Django/Flask/pip/venv, SQLite, cliente MariaDB, HTTPie, jq, curl e git.
- `kurani-redes`: Wireshark, tshark, nmap, tcpdump, mtr-tiny, traceroute, bind9-dnsutils, whois, netcat-openbsd, socat, ethtool, bridge-utils, sshfs, Ansible, OpenSSH (cliente e servidor), tmux, UFW, Gufw, iperf3, curl, rsync e wget.
- `kurani-retrogaming`: RetroArch, `libretro-core-info`, núcleos libretro (Nestopia, bsnes-mercury, mGBA, Gambatte, DeSmuME, Beetle VB e WonderSwan), DOSBox, ScummVM, Mednafen, MAME, `joystick`, `jstest-gtk` e `qjoypad`.
- `kurani-multimidia`: mpv, VLC, FFmpeg, plugins GStreamer, Audacity, Kdenlive, OBS Studio, HandBrake, yt-dlp, MKVToolNix, Kid3, Picard, EasyTAG e OpenShot.

Os quatro são instalados pela Central (Aplicativos, ou Rede no caso do `kurani-redes`) e não entram na ISO padrão.

### Metapacote de certificados digitais

`kurani-certificados` reúne `pcscd`, `pcsc-tools`, `opensc`, `opensc-pkcs11`, `libccid`, `libpcsclite1`, `p11-kit`, `libnss3-tools` e `libengine-pkcs11-openssl` para tokens A3, cartões e certificados A1 no Firefox/Chromium. `kurani-cidadao` depende dele. Tokens com driver próprio (SafeNet/SafeSign) precisam da biblioteca do fabricante.

### `kurani-archive-keyring`

Instala a chave pública do repositório em `/usr/share/keyrings/kurani-archive-keyring.gpg`.

### `kurani-repo`

Instala `/etc/apt/sources.list.d/kurani.list` com `signed-by` e o pin de prioridade 600 para os pacotes do repositório Kurani em `/etc/apt/preferences.d/99-kurani-repo`.

## Loja de aplicativos

A Loja é o KDE Discover (`plasma-discover`), com `packagekit`, `packagekit-tools`, `appstream`, `kde-config-updates` e os metadados de ícones (`apt-config-icons-*`). Todos vêm em `config/packages.list`, e o `kurani-desktop` também depende deles. O PackageKit é iniciado pelo D-Bus, sem systemd. Os backends Flatpak, Snap e fwupd não entram no ISO. Para impressoras e scanners, a ISO inclui `print-manager`, `cups`, `system-config-printer`, `simple-scan`, `sane-airscan`, `sane-utils` e `avahi-utils`; a Central tem o assistente **Impressoras e scanners** (`kurani-impressoras`).

### `kurani-apt-guard`

Instala um hook do APT em `/etc/apt/apt.conf.d/99kurani-guard` e o programa `/usr/lib/kurani/apt-guard`.

Ele bloqueia instalar `systemd`, `systemd-sysv`, `systemd-resolved`, `libpam-systemd`, `snapd` e `kde-full`. Também bloqueia remover `sysvinit-core`, `initscripts`, `sysv-rc`, `eudev`, `elogind`, `libpam-elogind`, `live-config-sysvinit`, `kurani-base-config`, `kurani-magic` e `kurani-archive-keyring`.

Para liberar de propósito, use `KURANI_ALLOW_BREAK=1`.

## Tudo vai em pacote

Antes, um diretório `overlay/` era copiado por cima do sistema em construção. Isso sobrescreve arquivos sem registro no dpkg e causa problemas em atualizações. Hoje isso não existe mais:

- toda mudança pertence a um pacote;
- o build só instala pacotes `.deb`;
- o `verify-repo.sh` falha se alguém voltar a copiar `overlay/` para dentro do sistema.

## Regras com as fontes do sistema

- Fontes principais apenas de `http://deb.devuan.org/merged`: `excalibur`, `excalibur-updates`, `excalibur-security` e `excalibur-backports`. O `kurani-repo` adiciona os repositórios oficiais do VSCodium e do VS Code, assinados com chaves locais em `/usr/share/keyrings`.
- Sem testing, sid ou mistura com Debian puro.
- Backports com `Pin-Priority: 100`.
- Fontes de código (`deb-src`) só aparecem em lista temporária durante a recompilação, com `signed-by` da chave em `config/`.
- Sem `curl | sh`, sem `apt-mark hold` e sem `trusted=yes`.
- Tudo isso é conferido pelo `verify-repo.sh`.

## Limpeza da imagem

Antes de gerar o SquashFS:

- `apt autoremove --purge`, `apt clean`, listas e cache do APT;
- de `/usr/share/doc`, só fica o arquivo `copyright`;
- remove manuais, `info`, `groff`, `lintian` e completions;
- ficam só os idiomas `pt_BR`, `pt`, `en`, `en_US` e `C`;
- limpa temporários, logs, `machine-id` e `resolv.conf`.

## Arquivos gerados

| Arquivo | Onde | O que é |
|---------|------|---------|
| `kurani-amd64.iso` | `dist/` | ISO que inicia em BIOS e UEFI |
| `SHA256SUMS` | `dist/` | Somas da ISO, do manifesto e da política do backports |
| `packages.manifest` | `dist/` e `/.disk/` na ISO | Pacotes instalados com versão e arquitetura |
| `backports.policy` | `dist/` e `/.disk/` na ISO | Fontes e regras de prioridade |
| site e repositório APT | branch `gh-pages` | Site na raiz (`/kurani/`); pacotes, índices assinados, chave e página do repositório em `/kurani/debian/` |

## Identidade

- O logo principal é o ícone `kurani-logo` e o `distributor-logo`.
- O Tux com o Kurani é o ícone `kurani-tux`, usado no instalador e nas boas-vindas.
- O papel de parede padrão é `Kurani-christian-costa`, em `/usr/share/wallpapers/Kurani-christian-costa/contents/images/1920x1080.jpg`. Ele aparece no Plasma (padrão dos temas Breeze, Breeze Dark e Breeze Twilight, com `dpkg-divert`) e na tela de login do SDDM (tema Breeze).
- Os wallpapers da comunidade ficam no pacote `kurani-wallpapers`, instalado por padrão, com créditos no nome de cada pacote e um único pacote por imagem no seletor do KDE (sem duplicatas). O `kurani-wallpaper-sync` atualiza `/usr/share/sddm/themes/breeze/theme.conf.user` com o wallpaper atual do Plasma. O `kurani-wallpaper-watch` roda no login e ao trocar o papel de parede, sem comando nem botão.
- O painel inferior fica no layout padrão do Plasma 6 (sem `appletsrc` no pacote ou no skel); o `kurani-doctor` alerta se houver lançadores Kickoff duplicados no perfil do usuário e confere `pt_BR.UTF-8` e a sessão via `elogind`/D-Bus.
