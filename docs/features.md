# Recursos do Kurani

## Versão 26.12

A versão atual é a **Kurani 26.12**. A partir dela o número da versão usa o ano e o mês (estilo Ubuntu): `26.12` é dezembro de 2026.

Quem está na 13.4.1 atualiza pelo próprio sistema, sem reinstalar: `sudo apt update && sudo apt full-upgrade -y` e depois `sudo kurani-migrate` (ou Central > Sistema > **Migrar 13.4.1 para 26.12**). Para o `dpkg`, `26.12` é mais nova que `13.4.1`, então os pacotes `kurani-*` sobem de versão e a marca do sistema é atualizada pelo `kurani-base-config`. O guia completo está em [migracao-26.12.md](migracao-26.12.md).

A 26.12 traz os novos wallpapers da comunidade (com as variantes **Kurani Calma**, de zona calma para painel e rótulos), tipografia/hinting/DPI alinhados entre Qt6, GTK3/4 e Konsole, perfil do Konsole de baixo brilho com margem interna, o `kurani-migrate` (migração 13.4.1 → 26.12 sem reinstalar), o `kurani-wallpaper-sync` (leva o wallpaper atual do Plasma para a tela de login SDDM, tema Breeze) e as atualizações de segurança automáticas com aviso de atualizações no Plasma. Também traz os metapacotes `kurani-web` (desenvolvimento web), `kurani-redes` (redes e infraestrutura), `kurani-retrogaming` (jogos retrô) e `kurani-multimidia` (áudio, vídeo e streaming), com ações na Central, além de melhorias de busca e navegação na Central.

## Sistema base

- Devuan Excalibur (base do Debian 13) feito do zero com `debootstrap`.
- SysVinit como padrão: `sysvinit-core`, `sysv-rc`, `initscripts`, `eudev`, `elogind`, `libpam-elogind`, `polkitd` e `dbus`.
- Sem systemd. A etapa 02 do build para se o systemd aparecer, e o `verify-repo.sh` proíbe `systemd`, `snapd`, `flatpak` e programas de e-mail e agenda na lista de pacotes.
- Backports do Excalibur com prioridade 100. Nada é instalado do backports sem pedir.
- Nada de coleta de dados, snap ou flatpak pré-instalado. O arquivo do Flathub em `/etc/flatpak/remotes.d/` só existe como apoio para quem quiser usar Flatpak depois.

## KDE Plasma 6 enxuto

O desktop usa KDE Plasma 6 nos padrões do Breeze, com o pacote `kde-plasma-desktop` e `--no-install-recommends`.

Programas do desktop:

- Plasma, Configurações do Sistema, KScreen, SDDM e tema Breeze;
- Konsole com perfil **Kurani** (margem interna 7 px, DejaVu Sans Mono 10 e esquema **Kurani Low Contrast** de baixo brilho);
- tipografia alinhada: Noto Sans 10 em Qt6/GTK3/GTK4, DejaVu Sans Mono 10 no Konsole, hinting `hintslight`/RGB e 96 DPI em `/etc/fonts/conf.d/99-kurani-hinting.conf`, `/etc/gtk-3.0/settings.ini`, `/etc/gtk-4.0/settings.ini` e no `kdeglobals`;
- painel inferior no layout padrão do Plasma 6, sem lançadores duplicados ou `appletsrc` customizado, com relógio e datas em `pt_BR.UTF-8`;
- sessão gráfica, bloqueio de tela, OSD de brilho/volume, notificações e energia via `elogind`/Powerdevil/KWin, sem unidades do systemd;
- Módulos de configuração (KCM) no Configurações do Sistema: monitores e brilho (KScreen, Powerdevil com DDC/CI e KGAMMA), Bluetooth (Bluedevil), energia (Powerdevil), tela de login (SDDM), tablet Wacom, discos SMART, Thunderbolt, firewall (plasma-firewall com UFW), tarefas agendadas (cron), informações do sistema (KinFocenter) e editor de menu (KMenuEdit);
- gerenciador de rede e de áudio do Plasma, agente Polkit do KDE;
- Dolphin, Konsole, Kate, KDialog, Spectacle, Ark, Okular, KCalc, KFind, Gwenview, Monitor do Sistema e KWallet;
- tema GTK Breeze, GVFS, KIO Extras, miniaturas de vídeo e imagem;
- impressão com Print Manager e CUPS;
- Firefox ESR, NetworkManager e wpa_supplicant.
- Loja de aplicativos (KDE Discover), com PackageKit/APT, catálogo AppStream e ícones grandes e HiDPI. Funciona sem systemd, porque o PackageKit é ativado pelo D-Bus. Os backends Flatpak, Snap e fwupd não entram no ISO padrão.
- Som com PipeWire, WirePlumber, PipeWire-Pulse, ALSA, UCM (notebooks novos) e fones Bluetooth. Sem systemd, o som é iniciado no login pelo `kurani-audio`.

Não entram KMail, Akregator, Kontact, `kde-full` nem outros programas de e-mail e agenda.

## Central Kurani

A Central é feita em Python 3 com PyQt6 (Qt6).

- Barra lateral com categorias: Início, Hardware, Aplicativos, Brasil, Sistema, Rede, Diagnóstico e Comunidade. A barra de rolagem vertical só aparece quando a lista não cabe na janela.
- Busca com `Ctrl+F` em todas as categorias, cartões com ícone, descrição e o estado Instalado ou Não instalado. Os cartões crescem conforme o texto (com quebra de linha) e mostram a descrição completa também na dica de tela (tooltip), sem cortar a última linha. Clicar em uma categoria limpa a busca, e cartões de ferramentas mostram **Abrir** em vez do texto de comando.
- Rodapé da barra lateral com o kernel e o init em texto curto (`Kernel ... · SysVinit`), sem repetir `init init`.
- Clique em um cartão para ver o comando exato. Você pode copiar, cancelar ou executar no Konsole.
- Tema claro ou escuro conforme o Plasma.
- Ferramentas na barra lateral: Serviços do Brasil, Diagnóstico, Serviços, Recuperação, Ajuda e Instalar.
- Cartões de Logs da Central e Sobre o Kurani.
- Cada ação pode ser executada de novo sem problema e fica registrada em `/var/log/kurani/central-kurani.log`. O pacote `kurani-magic` cria essa pasta com escrita para `root` e para o grupo `adm`; se o usuário não tiver permissão, o log vai para `~/.local/state/kurani/central-kurani.log` sem mostrar erro.
- Todas as ações mostram o comando real antes de executar e respeitam `--dry-run` (na janela, use `KURANI_DRY_RUN=1 central-kurani` para só registrar os comandos, sem executar).
- Também funciona sem interface gráfica: `central-kurani --dry-run`, `--text` e `--version`.

### O que dá para fazer pela Central

- **Início:** atualizar o sistema, Serviços do Brasil, `kurani-trabalho`, `kurani-financas`, abrir o diagnóstico, instalar o LibreOffice Fresh, trocar de kernel, ativar zram, abrir a recuperação.
- **Hardware:** driver NVIDIA, Wi-Fi Broadcom, firmwares, kernel atual do backports, kernel LTS, **Kernels e recuperação de boot**, zram, TRIM em SSD.
- **Aplicativos:** Loja de aplicativos (Discover), atualizar catálogo da Loja, LibreOffice Fresh, **Impressoras e scanners**, codecs, Flatpak com Flathub, atualizar Flatpaks, **desenvolvimento web (`kurani-web`)**, **multimídia (`kurani-multimidia`)**, **jogos retrô (`kurani-retrogaming`)**, Steam e Lutris, pacote de jogos, `kurani-extras`, `kurani-devel` e `kurani-design`.
- **Kernels:** **Kernels e recuperação de boot** lista os kernels instalados, remove versões antigas com segurança e cria uma entrada de reserva no GRUB para o kernel anterior.
- **Brasil:** app Serviços do Brasil, `kurani-trabalho`, `kurani-financas` e `kurani-cidadao`.
- **Comunidade:** wallpapers da comunidade (já instalados por padrão; o cartão reinstala).
- **Sistema:** atualizar, reparar pacotes, limpar cache e pacotes órfãos, regenerar o GRUB, **Fazer backup agora** e **Backups com Timeshift**.
- **Rede:** **Redes e infraestrutura (`kurani-redes`)**, Flatpak com Flathub e atualizar Flatpaks.
- **Diagnóstico:** doctor, serviços, recuperação, ajuda, instalador, logs e sobre.

Alguns comandos que a Central usa:

| Ação | O que é executado |
|------|-------------------|
| Driver NVIDIA | `apt-get install -y -t excalibur-backports nvidia-driver nvidia-settings nvidia-vulkan-icd firmware-nvidia-gsp firmware-misc-nonfree` |
| Wi-Fi Broadcom | `firmware-brcm80211` e `broadcom-sta-dkms` 6.30.223.271-33 do pool oficial do Debian 13; se falhar, `firmware-b43-installer` |
| Firmwares extras | `firmware-linux`, `firmware-linux-nonfree`, `firmware-misc-nonfree`, `firmware-iwlwifi`, `firmware-realtek`, `firmware-atheros` |
| Codecs | `ffmpeg`, `vlc` e plugins do GStreamer |
| zram | reescreve `/etc/default/zramswap`, ativa com `update-rc.d` e reinicia o serviço |
| Flatpak | instala o `flatpak` e adiciona o Flathub |
| Steam e Lutris | instala pelo Flatpak |
| Kernel atual | `apt-get install -y -t excalibur-backports linux-image-amd64 linux-headers-amd64` e `update-grub` |
| Kernel LTS | `apt-get install -y -t excalibur linux-image-amd64 linux-headers-amd64` e `update-grub` |
| LibreOffice Fresh | `libreoffice-writer`, `calc`, `impress`, `draw`, `gtk3` e `l10n-pt-br` pelo backports |
| Loja de aplicativos | abre `/usr/bin/plasma-discover` (KDE Discover) |
| Catálogo da Loja | `apt-get update` + `kurani-appstream-sync` (ou `appstreamcli refresh-cache --force`) |
| Flatpak | `apt-get install -y flatpak plasma-discover-backend-flatpak` e adiciona o Flathub |
| Extras | `apt-get install -y kurani-extras` |
| Serviços do Brasil | abre `kurani-brasil` (atalhos para bancos, Caixa, FGTS, INSS, Gov.br, IRPF, MEI, Correios, Consumidor e WhatsApp Web) |
| Trabalho | `apt-get install -y kurani-trabalho` |
| Finanças | `apt-get install -y kurani-financas` |
| Cidadania | `apt-get install -y kurani-cidadao` |
| Jogos | `apt-get install -y kurani-gaming` e `sysctl --system` |
| Desenvolvimento web | `apt-get install -y kurani-web` (Node, PHP/Composer, Python, Nginx, SQLite e ferramentas web) |
| Redes e infraestrutura | `apt-get install -y kurani-redes` (Wireshark, nmap, Ansible, OpenSSH, UFW e outras) |
| Jogos retrô | `apt-get install -y kurani-retrogaming` (RetroArch, Mednafen, ScummVM, DOSBox, MAME e joystick) |
| Multimídia | `apt-get install -y kurani-multimidia` (mpv, VLC, FFmpeg, Audacity, Kdenlive, OBS, HandBrake e mais) |
| Wallpapers | `apt-get install -y kurani-wallpapers` (reinstala; já vem por padrão, com os wallpapers novos) |
| Wallpaper do Plasma no SDDM | `kurani-wallpaper-sync` (copia o wallpaper atual do Plasma para o SDDM Breeze, mantendo a logo) |
| Migrar 13.4.1 → 26.12 | `kurani-migrate` (corrige o repositório, roda `apt full-upgrade`, garante wallpapers, sincroniza o SDDM e confere a versão, sem reinstalar) |
| Desenvolvimento | `apt-get install -y kurani-devel` |
| Compiladores | `apt-get install -y kurani-compiladores` (GCC, Clang, CMake, Ninja, Meson, GDB, Valgrind) |
| Rust | `apt-get install -y kurani-rust` (rustc, cargo, clippy, rustfmt) |
| Node.js | `apt-get install -y kurani-node` (nodejs, npm, TypeScript) |
| Go | `apt-get install -y kurani-go` (golang-go) |
| Java | `apt-get install -y kurani-java` (JDK 21) |
| Python | `apt-get install -y kurani-python` (python3-full, dev, pip, venv, tk, ipython3) |
| VSCodium | `apt-get install -y kurani-vscodium` (instala o `codium` do repositório oficial `repo.vscodium.dev`, configurado pelo `kurani-repo`) |
| VS Code | `apt-get install -y kurani-vscode` (instala o `code` do repositório oficial da Microsoft, configurado pelo `kurani-repo`) |
| Programação completa | `apt-get install -y kurani-programacao` (todas as linguagens e compiladores) |
| Editores | `apt-get install -y kurani-editores` (Neovim, micro, Vim, Kate) |
| Design | `apt-get install -y kurani-design` |
| TRIM | `fstrim -av` |
| Reparar pacotes | `apt-get update`, `dpkg --configure -a`, `apt-get install -f`, `apt-get autoremove --purge` |
| GRUB | `update-grub` |
| Fazer backup agora | `/usr/local/bin/kurani-backup-now` (configura se preciso e cria um snapshot do sistema com Timeshift; rápido no Btrfs) |
| Timeshift | instala se faltar e abre o programa para ver, restaurar ou excluir backups |
| Atualizar Flatpaks | `flatpak update -y` |

### `kurani-magic-cmd`

Mostra o comando antes de executar. Dá para ver e executar no Konsole, apenas ver o comando ou cancelar. Também aceita `--dry-run` e `--text`, e grava tudo em `/var/log/kurani/central-kurani.log`.

### `kurani-services`

Mostra os serviços de `/etc/init.d` e permite iniciar, parar, reiniciar ou marcar para subir no boot, sempre mostrando o comando antes.

### `kurani-help`

Ajuda em português, sem internet, com tópicos sobre Wi-Fi, instalar programas, desenvolvimento web, redes, multimídia, retrogaming, atualizar o sistema e o kernel, serviços e SysVinit, drivers, zram, instalação no disco e atalhos.

### `kurani-welcome`

Janela de boas-vindas no primeiro login, mostrada uma vez só. Tem botões para a Central Kurani, Serviços do Brasil, Ajuda, Recuperação, Diagnóstico e, no sistema ao vivo, Instalar o Kurani.

### `kurani-migrate`

Guia a migração de uma instalação 13.4.1 para a 26.12 sem reinstalar. Corrige o endereço antigo do repositório, garante chave e lista assinada, roda `apt-get update` e `apt-get full-upgrade -y`, instala `kurani-wallpapers`, limpa pacotes e cache, atualiza o catálogo da Loja, aplica os arquivos de identidade 26.12 (se o DPkg tiver mantido os antigos), preenche a tipografia/hinting/DPI de todos os utilizadores existentes sem sobrescrever preferências, atualiza o perfil do Konsole/pastas XDG e sincroniza o wallpaper do Plasma com o SDDM. Aceita `--check` e `--dry-run`. Também está na Central, em **Sistema > Migrar 13.4.1 para 26.12**.

### `kurani-typography-sync`

Aplica tipografia, hinting e DPI ao perfil do utilizador atual (ou de `KURANI_HOME`): adiciona somente as chaves ausentes em `[General]` do `~/.config/kdeglobals` e nos `~/.config/gtk-3.0/settings.ini` e `gtk-4.0/settings.ini` que já existam. Fontes, DPI, hinting ou outras preferências já definidas pelo utilizador ficam como estão. É chamado pelo `kurani-migrate` para todos os utilizadores de `/home` e pelo `kurani-desktop-sync` no login.

### `kurani-kernels`

Ferramenta da Central (**Hardware > Kernels e recuperação de boot**): lista os kernels instalados e marca o kernel em uso; remove versões antigas com `apt-get purge` dos pacotes `linux-image-*`/`linux-headers-*` (mantendo o kernel em uso, o mais novo ou o de reserva e os metapacotes) e atualiza o GRUB; cria `/etc/grub.d/40_kurani-fallback` com uma entrada de reserva para o kernel anterior, útil quando o kernel novo não inicia. A interface mostra o comando exato e pede confirmação antes de executar. Também aceita `--list`, `--remove-old`, `--fallback [--fallback-version VER]` e `--dry-run`.

### `kurani-impressoras`

Assistente da Central (**Aplicativos > Impressoras e scanners**): detecta filas do CUPS (`lpstat`), impressoras de rede (`lpinfo -v` e `avahi-browse`) e scanners (`scanimage -L`, SANE/sane-airscan). Reúne em um só lugar os fluxos de configuração de impressoras (Print Manager/`system-config-printer`), painel administrativo do CUPS, Simple Scan e lista de scanners. Se faltar alguma ferramenta, mostra o comando de instalação e pede confirmação antes de executar. Aceita `--text`, `--dry-run` e `--help`.

### `kurani-doctor`

O `kurani-doctor` mostra o relatório de diagnóstico e, para cada problema detectado, sugere um comando de correção (ou a ferramenta certa da Central). Na janela, escolha a correção, veja o comando exato e confirme antes de executar; o comando roda no Konsole com root e fica registrado no log. Com `--text`, as sugestões e os comandos aparecem em texto puro para suporte/CI.

### `kurani-wallpaper-sync`

Lê o papel de parede atual do KDE Plasma em `~/.config/plasma-org.kde.plasma.desktop-appletsrc` e o coloca como fundo da tela de login (SDDM, tema Breeze), mantendo a logo do Kurani. Imagens do usuário são copiadas para `/usr/share/backgrounds/kurani/` com leitura para o usuário `sddm`. Aceita `--dry-run`, `--file IMAGEM` e `--auto` (modo silencioso do observador).

O `kurani-wallpaper-watch` roda automaticamente pelo autostart `/etc/xdg/autostart/kurani-wallpaper-watch.desktop`: sincroniza o wallpaper no login, observa o arquivo de configuração do Plasma e sincroniza de novo quando o papel de parede muda. Ele chama o `kurani-wallpaper-sync --auto` sem pedir senha pela regra `/etc/sudoers.d/kurani-wallpaper`; o modo automático só aceita imagens do próprio usuário ou de `/usr/share/backgrounds/kurani` e `/usr/share/wallpapers`, e não reescreve o SDDM quando o fundo já está igual. Não é preciso comando nem botão. O script também está na Central, em **Comunidade > Wallpaper do Plasma no SDDM**, e no menu de aplicativos como **Usar wallpaper do Plasma no SDDM**; o novo fundo aparece na próxima tela de login.

## Atualizações automáticas e aviso no Plasma

O Kurani instala sozinho as atualizações de segurança e avisa quando há outras atualizações disponíveis.

- **Serviço SysVinit `kurani-updates`**: roda depois do boot (espera 120 segundos) e a cada 24 horas. É habilitado no boot pelo `kurani-base-config` e pela pós-instalação do Calamares; o comando é `/etc/init.d/kurani-updates start|stop|restart|status`.
- **Segurança primeiro**: o `kurani-updates-run` roda `apt-get update` e instala, com `--only-upgrade`, somente os pacotes da suíte de segurança (`excalibur-security`). Nada de outros repositórios ou backports é instalado sem pedido.
- **Aviso**: depois da verificação, o estado fica em `/var/lib/kurani/updates/status` e a lista em `/var/lib/kurani/updates/available.txt`. O `kurani-update-notify` mostra uma notificação no Plasma (`notify-send`, com fallback para D-Bus e `kdialog`) dizendo quantas atualizações há. Ele roda no login pelo autostart e também é chamado pelo serviço para usuários com sessão aberta. A mesma lista não é notificada duas vezes.
- **Configuração** em `/etc/default/kurani-updates`: `AUTO_SECURITY=1` (instalar segurança automaticamente; use `0` para só avisar), `CHECK_INTERVAL=86400` (segundos entre verificações) e `INITIAL_DELAY=120` (espera depois do boot).
- **Manual**: `sudo kurani-updates-run` verifica e instala segurança agora; `sudo kurani-updates-run --dry-run` mostra o que faria; `kurani-update-notify --text` mostra a mensagem do aviso; o log fica em `/var/log/kurani/updates.log`.
- No sistema ao vivo (ISO) o serviço não roda, porque as atualizações seriam perdidas ao reiniciar.

## Loja de aplicativos (Discover)

O Kurani já vem com a **Loja do KDE Plasma (Discover)**, com nome e descrição em português do Brasil. Ela usa o PackageKit com o backend APT e o catálogo AppStream do sistema.

- Procura programas por nome e por descrição, mostra ícones, capturas de tela e comentários em português.
- Instala, remove e atualiza programas dos repositórios oficiais do Devuan e do repositório assinado do Kurani.
- Também mostra as atualizações do sistema. Para atualizar direto pela Loja, clique em Atualizações e depois em Atualizar tudo.
- Funciona com SysVinit: o `packagekitd` sobe pelo D-Bus, sem systemd.
- O comando `kurani-update`, usado pela Central e pelas boas-vindas, também atualiza o catálogo AppStream no fim.

A Central Kurani tem a ação **Loja de aplicativos (Discover)** e a ação **Atualizar catálogo da Loja** (`apt-get update` + `appstreamcli refresh-cache --force`). As boas-vindas também abrem a Loja.

O Flatpak não vem ativado. Quando você escolhe **Flatpak + Flathub** na Central, o pacote `plasma-discover-backend-flatpak` também é instalado e a aba Flatpak aparece na Loja.

VSCodium (`codium`) e VS Code (`code`) não ficam no pool do repositório Kurani: os `.deb` passam de 100 MB e o GitHub bloqueia arquivos assim. O pacote `kurani-repo` adiciona os repositórios oficiais `repo.vscodium.dev` e `packages.microsoft.com/repos/code`, com as chaves em `/usr/share/keyrings`; assim `kurani-vscodium`, `kurani-vscode`, `codium` e `code` instalam direto do upstream, com atualizações normais pelo APT.

O backend de firmware (`fwupd`) não é instalado, porque o pacote do Devuan depende de um componente do systemd (`systemd-sysusers`). O backend Snap também fica de fora, porque o Kurani não usa snap.

## Programas extras: `kurani-extras`

A ISO padrão tem cerca de 1 GB e não inclui programas pesados. LibreOffice, GIMP, Inkscape, Krita, Blender, Kdenlive, OBS Studio e ferramentas de desenvolvimento ficam no pacote `kurani-extras`, instalável pela Central ou com `apt install kurani-extras`.

O LibreOffice do meta pacote é a versão 26.x do backports, com tradução em português. O botão próprio de LibreOffice Fresh na Central instala só o LibreOffice.

## Dia a dia no Brasil

O repositório e a Central têm pacotes para quem usa o computador para trabalhar, pagar contas e resolver documentos:

- **`kurani-brasil`** já vem na ISO. É um app em Python e PyQt6 com atalhos para os sites oficiais mais usados: Caixa, Banco do Brasil, Itaú, Bradesco, Santander, Nubank, Meu INSS, FGTS, Bolsa Família e CadÚnico, seguro-desemprego, Gov.br, Receita Federal (IRPF e e-CAC), Carteira de Trabalho Digital, CNH Digital, TSE, Correios, Portal do Empreendedor (MEI), Simples Nacional, eSocial, Consumidor.gov.br, WhatsApp Web, Gmail, Outlook, Google Drive, Meet e Telegram Web. Tem busca, abre no navegador padrão e não guarda senhas nem dados. Também funciona no terminal com `kurani-brasil --text` e `--dry-run`. Fica no menu e na Área de Trabalho.
- **`kurani-trabalho`**: Thunderbird em português do Brasil, LibreOffice Writer, Calc e Impress com corretor, Simple Scan e sane-airscan, Remmina (RDP), FileZilla, KDE Connect, PDF Arranger e configuração de impressoras.
- **`kurani-financas`**: HomeBank, GnuCash, KMyMoney, LibreOffice Calc, PDF Arranger e Java para os programas do governo e do IRPF.
- **`kurani-cidadao`**: app Serviços do Brasil, Chromium, Java, PDF Arranger e corretor em português.

Todos são instalados pela Central, categoria Brasil, ou com `apt install`.

## Drivers

- **NVIDIA:** a Central instala o driver proprietário do backports com `nvidia-settings`, Vulkan e firmware GSP. Se o backports falhar, usa a base.
- **Wi-Fi Broadcom:** `firmware-brcm80211` já vem na ISO para o Wi-Fi funcionar no sistema ao vivo. A Central instala `firmware-brcm80211`, `dkms` e o `broadcom-sta-dkms` **6.30.223.271-33** baixado do pool oficial do Debian 13 (`http://ftp.de.debian.org/debian/pool/non-free/b/broadcom-sta/broadcom-sta-dkms_6.30.223.271-33_amd64.deb`), porque o DKMS do repositório base está quebrado no Debian 13. Se falhar, usa o `firmware-b43-installer` para placas antigas.
- **Firmwares extras:** a Central instala os firmwares de Wi-Fi e placas de vídeo mais comuns.

## Jogos e retrogaming: `kurani-gaming` e `kurani-retrogaming`

O pacote `kurani-gaming` instala GameMode, MangoHud, GOverlay, vkBasalt, ferramentas Vulkan, Mesa, Wine e `mesa-utils`. Também aplica `vm.max_map_count = 2147483642` em `/etc/sysctl.d/99-kurani-gaming.conf`, necessário para Steam, Lutris e Proton.

A Central instala Steam e Lutris pelo Flatpak. As dicas de uso são `gamemoderun %command%` e `MANGOHUD=1` nas opções de inicialização dos jogos.

O pacote `kurani-retrogaming` traz emuladores do upstream: RetroArch com os núcleos libretro disponíveis no Debian 13 (NES, SNES, Game Boy/Color, GBA, NDS, Virtual Boy e WonderSwan), Mednafen, ScummVM, DOSBox, MAME, `joystick`, `jstest-gtk` e `qjoypad`. Jogos, ROMs e BIOS não acompanham o pacote. A Central tem a ação **Jogos retrô (kurani-retrogaming)**.

## Desenvolvimento web, redes, infraestrutura e multimídia

- **`kurani-web`:** Node.js, npm e TypeScript (`kurani-node`), PHP 8 com Composer e extensões SQLite/MySQL, Nginx, Python 3 com Django, Flask, pip e venv, SQLite, cliente MariaDB/MySQL, HTTPie, jq, curl e git. A Central tem a ação **Desenvolvimento web**.
- **`kurani-redes`:** Wireshark/tshark, nmap, tcpdump, mtr-tiny, traceroute, bind9-dnsutils, whois, netcat-openbsd, socat, ethtool, bridge-utils, sshfs, Ansible, OpenSSH (cliente e servidor), tmux, UFW/Gufw, iperf3, curl, rsync e wget. A Central tem a ação **Redes e infraestrutura**, na categoria Rede.
- **`kurani-multimidia`:** mpv, VLC, FFmpeg, plugins GStreamer (bad/ugly/good/libav/alsa/PipeWire), Audacity, OpenShot, Kdenlive, OBS Studio, HandBrake, yt-dlp, MKVToolNix, Kid3, Picard e EasyTAG. A Central tem a ação **Multimídia**.

Todos usam pacotes do upstream (Devuan/Debian) e podem ser instalados pela Central ou com `apt install`.

## Kernels

- O kernel mais novo vem do backports e é o padrão no GRUB e no sistema ao vivo.
- O kernel LTS 6.12 fica instalado na base. O GRUB mostra as duas entradas.
- A Central tem botões para reinstalar o kernel LTS ou atualizar para o kernel atual.

## Instalador Calamares

O Kurani usa o Calamares 3.3 com configuração própria, sem `calamares-settings-debian`.

O comando `kurani-install` abre o Calamares com a sessão gráfica. Ainda existe o instalador simples antigo: `KURANI_USE_RSYNC=1 kurani-install`.

A configuração foi feita para SysVinit, sem módulos do systemd. A janela usa 900x600 com posicionamento central (cabe em telas de VM/QEMU de 1024x768); a barra lateral tem fundo claro e item ativo azul Kurani com texto branco. Depois de instalar, o script `/usr/lib/kurani/calamares-postinstall.sh` roda dentro do sistema novo e:

- remove o sudo sem senha do sistema ao vivo e a pasta `/etc/live`;
- ativa `network-manager`, `sddm`, `zramswap`, `kurani-bootcheck`, `cron`, `elogind` e `dbus` com `update-rc.d`;
- mantém o teclado `br` se você não trocou;
- regenera o GRUB com o nome Kurani e os dois kernels.

O instalador remove os pacotes do sistema ao vivo e o próprio pacote `kurani-calamares`. No fim, reinicia com `reboot` (SysVinit).

O GRUB é instalado em BIOS e em UEFI.

Depois da instalação, o **Instalar Kurani** some da Área de Trabalho (inclusive pastas em português, como Área de Trabalho), do menu de aplicativos, das boas-vindas e da Central. O `kurani-install` também se recusa a abrir e só mostra um aviso. Se uma atualização de pacote restaurar o arquivo do menu, o `kurani-desktop-sync` esconde o item de novo no próximo login com um arquivo local `Hidden=true`.

A senha do usuário é livre. Pode ter 1 caractere ou mais, sem limite máximo e sem checagem de força.

O Calamares usa uma tradução em português do Brasil corrigida pelo Kurani (`/usr/share/calamares/lang/calamares_pt_BR.qm`). Frases travadas como "irá fazer-lhe algumas perguntas" e o botão "Próximo" foram trocadas por textos naturais em pt-BR, como "Este programa fará algumas perguntas e configurará o %2 no seu computador." e "Avançar".

## Backup fácil do sistema (Timeshift)

O Kurani já deixa o **Timeshift** configurado para criar pontos de restauração do sistema, sem precisar passar pelo assistente na primeira vez.

- **Btrfs com `@` e `@home` (padrão do Kurani ao escolher Btrfs):** o `kurani-backup-setup` configura snapshots nativos (`btrfs_mode=true`) no próprio disco, sem precisar de outra partição. O `/home` fica fora do snapshot, para o backup ser só do sistema e continuar rápido; seus arquivos pessoais não são alterados ao restaurar.
- **ext4/xfs (ou Btrfs fora do padrão):** se houver uma única partição Linux (ext4, xfs ou btrfs) desmontada e diferente da raiz, o modo RSYNC é configurado nela automaticamente. Se não houver (caso comum de instalação em uma partição só), abra **Backups com Timeshift** uma vez e escolha o disco/partição de destino; depois o backup diário funciona sozinho.
- **Agendamento:** o arquivo `/etc/cron.d/kurani-backup` roda `timeshift --check --scripted` todos os dias às 12:15, com retenção de 7 backups diários, 4 semanais e 2 mensais (configuração em `/etc/timeshift/timeshift.json`). O log fica em `/var/log/kurani/backup.log`. O serviço SysVinit `kurani-backup-setup` roda no boot para configurar o Timeshift no sistema instalado; no sistema ao vivo ele não roda.
- **Botão na Central:** **Sistema > Fazer backup agora** (também em **Início**) chama o `kurani-backup-now`, que garante a configuração e cria um snapshot na hora. No Btrfs é rápido; no modo RSYNC copia os arquivos para a partição de backup. Se ainda não houver destino, o botão explica como escolher em **Backups com Timeshift**.
- **Restaurar:** use **Backups com Timeshift** na Central (ou o `kurani-rescue`) para ver os pontos, restaurar o sistema ou excluir backups antigos.
- **Comandos:** `sudo kurani-backup-setup` configura (preserva escolhas já feitas no Timeshift; use `--force` para regravar), `kurani-backup-setup --dry-run` mostra o modo detectado e o JSON sem gravar, `sudo kurani-backup-now` cria o backup agora e `timeshift --list` lista os pontos.

## Recuperação e manutenção

Na ISO e no sistema instalado:

- GParted, TestDisk e PhotoRec;
- smartmontools para ver a saúde dos discos;
- ddrescue, partclone e fsarchiver;
- memtest86+ no menu do GRUB;
- Timeshift para backups (já configurado; veja **Backup fácil do sistema** acima).

O `kurani-rescue` abre um menu com essas ferramentas, com opção de terminal e geração de um pacote de diagnóstico com `kurani-doctor`, `lsblk`, `df`, `lspci`, `dmesg`, `smartctl` e o final do log do sistema.

## Para desenvolvedores e designers

Os pacotes do repositório:

- `kurani-desktop`: Central, Calamares, repositório e proteção;
- `kurani-extras`: LibreOffice Fresh, GIMP, Inkscape, Krita, Blender, Kdenlive, OBS Studio e desenvolvimento;
- `kurani-devel`: git, build-essential, cmake, gdb, Python 3 com pip e venv, jq, tree, shellcheck e vim-tiny;
- `kurani-compiladores`: GCC, G++, Clang, LLD, LLDB, make, CMake, Ninja, Meson, Autotools, pkg-config, GDB, Valgrind, ccache e strace;
- `kurani-rust`: rustc, cargo, rust-clippy e rustfmt;
- `kurani-node`: nodejs, npm e node-typescript;
- `kurani-go`: golang-go;
- `kurani-java`: default-jdk (JDK 21);
- `kurani-python`: python3-full, python3-dev, pip, venv, Tkinter e IPython;
- `kurani-vscodium`: VSCodium (pacote `codium`, licença MIT), com Git, vindo do repositório oficial do VSCodium configurado pelo `kurani-repo`;
- `kurani-vscode`: Visual Studio Code oficial (pacote `code`), com Git, vindo do repositório oficial da Microsoft configurado pelo `kurani-repo`;
- `kurani-programacao`: junta kurani-devel, compiladores, Rust, Node.js, Go, Python e Java;
- `kurani-web`: desenvolvimento web com Node.js, PHP/Composer, Python, Nginx, SQLite e ferramentas;
- `kurani-redes`: redes e infraestrutura com Wireshark, nmap, Ansible, OpenSSH, UFW e outras;
- `kurani-retrogaming`: RetroArch, núcleos libretro, Mednafen, ScummVM, DOSBox, MAME e joystick;
- `kurani-multimidia`: mpv, VLC, FFmpeg, Audacity, Kdenlive, OBS Studio, HandBrake, yt-dlp e outros;
- `kurani-editores`: Neovim, micro, Vim, source-highlight e Kate;
- `kurani-design`: GIMP, Inkscape, Krita, Blender, Kdenlive e OBS Studio;
- `kurani-rescue`: ferramentas de recuperação;
- `kurani-trabalho`, `kurani-financas` e `kurani-cidadao`: trabalho, finanças e cidadania;
- `kurani-brasil`: aplicativo Serviços do Brasil.

Todos podem ser instalados pela Central ou com `apt install`.

## Identidade e visual

- O sistema aparece como Kurani em `motd`, `issue`, `lsb-release`, `os-release`, GRUB, Calamares, Central, boas-vindas e fastfetch. O `os-release` usa `ID=kurani` e `ID_LIKE="devuan debian"` para os scripts continuarem funcionando.
- Os arquivos de identidade pertencem ao pacote `kurani-base-config` e usam `dpkg-divert` sobre os originais do `base-files`.
- O `fastfetch` mostra a logo do Kurani à esquerda e as informações do sistema à direita: sistema, máquina, kernel, tempo ligado, pacotes, shell, tela, desktop, janelas, tema, ícones, fonte, terminal, CPU, GPU, memória, swap, disco, IP local, bateria, idioma e cores. O ASCII novo tem 19 linhas (até 29 colunas visíveis), com o prefixo `$1` em cada linha para aplicar o azul-marinho, sem espaços sobrando no fim das linhas, com margens curtas e cores de baixo brilho para caber em janelas estreitas.
- O contraste discreto dos temas Breeze e Breeze Dark (`[ContrastEffect]` no `plasmarc`, contraste 0,38) ajuda a ler as legendas dos ícones da Área de Trabalho sobre papéis de parede claros. O Plasma já desenha o rótulo em branco com sombra; os wallpapers **Kurani Calma** reforçam a leitura com uma zona calma (gradiente inferior e vinheta suave no canto dos ícones).
- O KDE Plasma fica nos padrões do Breeze. As mudanças visuais são a logo do Kurani no menu Iniciar e na tela de login do SDDM, e o papel de parede padrão `kurani-christian-costa.jpg` no Plasma e no SDDM. A logo e o papel de parede entram como patch nos próprios temas Breeze e Breeze Dark (arquivos `start-here*` com a logo simbólica e os arquivos de padrões do tema, com `dpkg-divert`), sem criar um tema de ícones separado. O único perfil visual extra é o do Konsole (baixo brilho e margem), para leitura confortável no terminal.
- O GRUB usa o tema minimalista **Kurani**: o wallpaper padrão `kurani-christian-costa.jpg` escurecido, letreiro Kurani branco, fonte DejaVu, menu com painel translúcido e item selecionado em dourado, contagem regressiva e dicas de teclado. O tema fica em `/boot/grub/themes/kurani` e também é usado no menu da ISO ao vivo; se o vídeo não suportar `gfxterm`, o GRUB cai no menu de texto. O `99-kurani-branding.cfg` liga o tema e ajusta `GRUB_TIMEOUT=5`, `GRUB_TIMEOUT_STYLE=menu`, `GRUB_GFXMODE` (1920x1080, 1366x768, 1024x768, auto), `GRUB_GFXPAYLOAD_LINUX=keep` e `GRUB_DISABLE_OS_PROBER=false` para mostrar outros sistemas.
- Os wallpapers da comunidade ficam no pacote `kurani-wallpapers`, instalado por padrão, com créditos no nome de cada arquivo: são 42 imagens, incluindo os 12 wallpapers novos (Amazonian Village, Bamboo Forest, Boreal Cabin Forest, Copacabana, Everest Snow, Low Poly Dog 2 e 3, Mt Fuji and Cherry Grove, Plains, Road to Hexa, Snowy Taiga e Ype Forest) e as 4 variantes **Kurani Calma** (Christian Costa, Copacabana, Mt Fuji e Plains), todas com pacote nativo no seletor do KDE Plasma. O `kurani-christian-costa.jpg` é o padrão do Plasma e do SDDM.
- O `kurani-wallpaper-sync` coloca o wallpaper escolhido no Plasma também na tela de login (SDDM, tema Breeze), mantendo a logo do Kurani. Isso acontece sozinho no login e ao trocar o papel de parede, pelo `kurani-wallpaper-watch`.
- Calamares com cores corrigidas para o texto ficar legível, barra lateral com item ativo azul Kurani e padding reforçado, janela 900x600 centrada para caber em VM/QEMU 1024x768, e a mesma marca Kurani 26.12.
- Depois de instalar no disco, o Calamares remove/oculta o atalho **Instalar Kurani** da Área de Trabalho e do menu, e a Central esconde a ação de instalação pelo marcador `/etc/kurani/installed`; as pastas XDG e o perfil do Konsole ficam iguais para utilizadores novos.

## PC antigo, notebook modesto e notebook ou MacBook atual

- **Memória:** zram com zstd e 50% da RAM, `vm.swappiness=150`, `vm.page-cluster=0`, `vm.vfs_cache_pressure=50`, `vm.dirty_ratio=20`, `vm.watermark_boost_factor=0` e `kernel.sched_autogroup_enabled=1`.
- **Boot:** `nowatchdog` e `zswap.enabled=0` na ISO e no GRUB instalado, para não usar dois tipos de swap comprimido.
- **Vídeo:** drivers Intel, AMD atual (`amdgpu`), AMD antiga (`radeon`), NVIDIA (`nouveau`) e `vesa` como reserva.
- **Entrada:** `libinput` para notebooks atuais e MacBooks, e `synaptics` para touchpads antigos.
- **Firmwares:** placa de vídeo AMD, Wi-Fi MediaTek, Intel, Realtek, Atheros e Broadcom, áudio SOF de notebooks novos, microcódigo de CPU Intel e AMD.
- **Outros:** Bluetooth (`bluez` e `bluez-firmware`), emojis do Noto, leitura de discos NTFS, ferramentas XFS e Btrfs e `lm-sensors`.
- **MacBooks:** Wi-Fi Broadcom funciona com `brcmfmac` e `firmware-brcm80211`. O driver `wl` pode ser instalado pela Central. MacBooks T2 (2018 em diante) precisam de firmware extraído do macOS, que não pode ser distribuído com o Kurani.

## Sistema ao vivo e instalação

- Pacotes do sistema ao vivo: `live-boot`, `live-config`, `live-config-sysvinit`, `live-tools` e `user-setup`.
- Usuário `kurani` sem senha, com sudo liberado em `/etc/sudoers.d/kurani-live`.
- O menu do GRUB usa o tema Kurani (wallpaper padrão escurecido e destaque dourado) e tem a entrada normal, a opção `nomodeset` para placas com problema e uma entrada de diagnóstico pelo console serial.
- `kurani-bootcheck` grava `KURANI_BOOT_OK` no console serial. Isso é usado pelo teste automático em QEMU.

## Repositório e proteção do sistema

- O repositório fica em `https://floatingskies.github.io/kurani/debian`, com assinatura própria. Detalhes em [repositorio-apt.md](repositorio-apt.md).
- O `kurani-apt-guard` bloqueia instalar systemd ou snap, e bloqueia remover partes essenciais do sistema, como `sysvinit-core`, `eudev`, `elogind` e os pacotes do Kurani. Para permitir de propósito, use `KURANI_ALLOW_BREAK=1`. O `verify-repo.sh` testa esses bloqueios e a liberação de pacotes normais.
- O `kurani-repo` configura a fonte assinada e a prioridade 600 dos pacotes do Kurani.
- Alguns programas do Devuan são recompilados com patches do Kurani e ganham a versão `+kurani1`. Hoje são o nano e o fastfetch. O critério para voltar ao upstream está em `upstream/README.md`.
- O `kurani-doctor` gera um relatório local sanitizado (veja a seção dele acima) e confere `elogind`, D-Bus, `pam_elogind`, bloqueio/energia, tipografia, perfil do Konsole, idioma `pt_BR.UTF-8`, painel sem duplicados, PipeWire/WirePlumber e Btrfs/Timeshift.
- O pacote `kurani-magic` cria `/var/log/kurani` com escrita para `root:adm`; o `kurani-magic-cmd` usa escrita direta, `sudo -n` ou o log do usuário, sempre sem erro de permissão.

## SysVinit no lugar do systemd

| Com systemd seria | No Kurani |
|-------------------|-----------|
| `systemctl start sddm` | `/etc/init.d/sddm start` |
| `systemctl enable zramswap` | `update-rc.d zramswap defaults` |
| `systemctl status NetworkManager` | `/etc/init.d/network-manager status` |
| `journalctl -xe` | `tail -f /var/log/syslog` ou `dmesg` |
| `systemd-resolved` | O NetworkManager cuida de `/etc/resolv.conf` |
| `logind` | `elogind` |
| `udev` | `eudev` |
| `systemctl poweroff` | `poweroff` |

Os serviços próprios do Kurani são o `zramswap` e o `kurani-bootcheck`.
