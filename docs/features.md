# Recursos (features)

## Sistema base

- **Devuan Excalibur 6** (Debian 13 Trixie) criado do zero com `debootstrap --variant=minbase`.
- **SysVinit como padrão:** `sysvinit-core`, `sysv-rc`, `initscripts`, `eudev`, `elogind`, `libpam-elogind`, `polkitd`, `dbus`.
- **Sem systemd:** a etapa 02 do build aborta se `systemd` for instalado; `verify-repo.sh` proíbe `systemd*`, `snapd`, `flatpak` e PIM na lista de pacotes.
- **Backports:** `excalibur-backports` com `/etc/apt/preferences.d/99-backports` (`Pin-Priority: 100`, opt-in). Nada é puxado sem `-t excalibur-backports`.
- **Zero telemetria / zero snap / zero flatpak pré-instalado:** o arquivo `flathub.flatpakrepo` vem pronto em `/etc/flatpak/remotes.d/` apenas como suporte.

## KDE Plasma 6 enxuto

Pacotes principais (KDE vanilla enxuto): `kde-plasma-desktop` com `--no-install-recommends`, `plasma-desktop`, `plasma-workspace`, `systemsettings`, `kscreen`, `sddm`, `sddm-theme-breeze`, `plasma-nm`, `plasma-pa`, `polkit-kde-agent-1`, `dolphin`, `konsole`, `kate`, `kdialog`, `kde-spectacle` (captura de tela), `ark`, `okular`, `kcalc`, `kfind`, `gwenview`, `plasma-systemmonitor`, `kwalletmanager`, `breeze-gtk-theme`, `gvfs`/`gvfs-backends`, `kio-extras`, `ffmpegthumbs`, `kdegraphics-thumbnailers`, `print-manager`/`cups`, `firefox-esr`, `pipewire`, `wireplumber`, `pipewire-alsa`, `network-manager`, `wpasupplicant`.

Sem `kmail`, `akregator`, `kontact`, `kde-full` ou suíte PIM.

## Central Kurani (Python + Qt6)

Reescrita em **Python 3 + Qt6 (PyQt6)**: interface moderna com barra lateral de categorias (Início, Hardware, Aplicativos, Sistema, Rede, Diagnóstico), busca instantânea (`Ctrl+F`, `Esc` limpa), cartões de ação com ícone, descrição, selo e estado **Instalado / Não instalado** (via `dpkg-query`), tema claro/escuro conforme o Plasma, atalhos (`F5` atualiza) e barra de status.

- Clique em um cartão → diálogo mostra o **comando exato**, com **Copiar comando**, **Cancelar** e **Executar no Konsole** (via `kurani-magic-cmd`, com sudo e log).
- Ferramentas na barra lateral: Diagnóstico, Serviços SysVinit, Recuperação, Ajuda e Instalar.
- Também embutidos como cartões: **Logs da Central** (últimas 300 linhas) e **Sobre o Kurani** (relatório do sistema com botão Copiar).
- Se o PyQt6 não estiver disponível, `central-kurani --dry-run`/`--text` continuam funcionando pela linha de comando.
- O tema da Central segue o modo ativo: **somente claro** ou **somente escuro** (barra lateral, cartões e textos no mesmo modo, sem misturar).
- Cada ação é **idempotente** e grava **logs** em `/var/log/kurani/central-kurani.log` (fallback `~/.local/state/kurani/`).

Ícone na Área de Trabalho, no menu e na barra lateral.

### Ações da Central

- **Início:** Atualizar o sistema, Diagnóstico, LibreOffice Fresh, Kernel atual, zram, Recuperação.
- **Hardware:** NVIDIA, Broadcom (Wi-Fi), firmwares, kernel atual (backports), kernel LTS (6.12), zram, TRIM em SSDs.
- **Aplicativos:** LibreOffice Fresh, codecs, Flatpak + Flathub, atualizar Flatpaks, Steam/Lutris, Otimização para jogos (`kurani-gaming`), Extras (`kurani-extras`), Desenvolvimento (`kurani-devel`), Design (`kurani-design`).
- **Comunidade:** Wallpapers da comunidade (`kurani-wallpapers`, pacote opcional fora do ISO).
- **Sistema:** Atualizar, reparar pacotes (APT/dpkg), limpar caches/órfãos, regenerar GRUB, backups com Timeshift.
- **Rede:** Flatpak + Flathub, atualizar Flatpaks.
- **Diagnóstico:** doctor, serviços SysVinit, recuperação, ajuda, instalador, logs e sobre.

| Ação | Comando real (resumo) |
|------|------------------------|
| Drivers NVIDIA | `apt-get install -y -t excalibur-backports nvidia-driver nvidia-settings nvidia-vulkan-icd firmware-nvidia-gsp firmware-misc-nonfree` (fallback sem backports) |
| Wi-Fi Broadcom | `firmware-brcm80211` + `broadcom-sta-dkms` (wl, via dkms/backports) + `firmware-b43-installer` como alternativa |
| Firmwares extras | `firmware-linux`, `firmware-linux-nonfree`, `firmware-misc-nonfree`, `firmware-iwlwifi`, `firmware-realtek`, `firmware-atheros` |
| Codecs de multimídia | `ffmpeg`, `vlc`, plugins GStreamer |
| zram | reescreve `/etc/default/zramswap`, `update-rc.d zramswap defaults`, `/etc/init.d/zramswap restart` |
| Flatpak + Flathub | instala `flatpak` e adiciona o remote `flathub` (`--if-not-exists`) |
| Steam e Lutris | Flatpak com `--noninteractive --or-update` (Steam não está nos repositórios Debian/Devuan) |
| Kernel atual (backports) | `apt-get install -y -t excalibur-backports linux-image-amd64 linux-headers-amd64` + `update-grub` |
| Kernel LTS (base) | `apt-get install -y -t excalibur linux-image-amd64 linux-headers-amd64` + `update-grub` |
| LibreOffice Fresh | `apt-get install -y -t excalibur-backports libreoffice-{writer,calc,impress,draw,gtk3,l10n-pt-br}` |
| Extras do Kurani | `apt-get install -y kurani-extras` (LibreOffice Fresh 26.x + design + dev) |
| Otimização para jogos | `apt-get install -y kurani-gaming && sysctl --system` (GameMode, MangoHud, GOverlay, vkBasalt, Vulkan/Mesa, Wine, vm.max_map_count) |
| Aparência | KDE Plasma vanilla (Breeze); a única mudança é a logo no menu Iniciar |
| Wallpapers da comunidade | `apt-get install -y kurani-wallpapers` (extra opcional, fora do ISO) |
| Desenvolvimento | `apt-get install -y kurani-devel` |
| Design | `apt-get install -y kurani-design` |
| TRIM em SSDs | `fstrim -av` |
| Reparar pacotes | `apt-get update && dpkg --configure -a && apt-get install -f -y && apt-get autoremove --purge -y` |
| Regenerar GRUB | `update-grub` |
| Timeshift | instala (se faltar) e abre `timeshift-gtk` |
| Atualizar Flatpaks | `flatpak update -y` |
| Atualizar / Limpar | `apt update/upgrade/autoremove/clean` |
| Doctor | abre o `kurani-doctor` |
| Serviços (SysVinit) | abre o `kurani-services` |
| Recuperação | abre o `kurani-rescue` |
| Ajuda / Sobre / Logs | abre `kurani-help`, relatório do sistema ou o log da Central |

Modo linha de comando (não precisa de PyQt6 nem de display):

```bash
central-kurani --dry-run            # lista os comandos de todas as ações
central-kurani --dry-run nvidia     # mostra o comando exato de uma ação
central-kurani --text               # resumo por categoria
central-kurani --version            # versão da Central
```

### `kurani-magic-cmd`

- Mostra o comando exato no Konsole antes de executar.
- Opções: **Ver no terminal e executar**, **Apenas ver o comando**, **Cancelar**.
- `--dry-run` e `--text` mostram o comando sem executar (usado no CI).
- Registra início/fim/exit em `/var/log/kurani/central-kurani.log`.

### `kurani-doctor`

Checagem local **somente leitura** (`--text` para terminal/CI):

- espaço livre em `/`;
- APT: sem `trusted=yes`/insecure, chaveiros presentes, `apt-get check`;
- pin do backports em 100;
- init SysVinit (PID 1 = `init`) e ausência de `systemd`;
- zram/swap;
- GPU/DRM (`/dev/dri`, `lspci -k`, dica de `nvidia-driver` em GPUs NVIDIA);
- ausência de `snapd`, PIM suite e telemetria; Baloo desligado;
- serviços SysVinit essenciais habilitados (`network-manager`, `sddm`, `zramswap`).

### `kurani-services`

Gerenciador gráfico de serviços `/etc/init.d`: estado (ativo/parado), habilitado no boot, `status`, `start`, `stop`, `restart`, `update-rc.d defaults/remove` — sempre mostrando o comando real no Konsole.

### `kurani-help`

Ajuda rápida em PT-BR, sem internet: internet/Wi-Fi, instalar programas, atualizar sistema e kernel, serviços e init (SysVinit, sem systemd), drivers/zram, instalação no disco, atalhos e dicas.

### `kurani-welcome`

Janela de boas-vindas no primeiro login (autostart, uma única vez; marcador `~/.config/kurani-welcome.done`), com atalhos para Central Kurani, Instalar Kurani, Ajuda e Wi-Fi.

## Escritório e extras: `kurani-extras`

- O **ISO padrão fica em ~1 GB (900+ MB)**: LibreOffice, GIMP, Inkscape, Krita, Blender, Kdenlive, OBS Studio e o toolchain de desenvolvimento **não** entram nele.
- Quem quer tudo isso instala o metapacote **`kurani-extras`** (Central Kurani > Aplicativos > Extras, ou `apt install kurani-extras`).
- **LibreOffice Fresh:** o metapacote depende de `libreoffice-writer/calc/impress/draw/gtk3 (>= 4:26~)`, o que puxa a série **26.x Fresh do `excalibur-backports`** em vez da 25.2 (Still) da base. `libreoffice-l10n-pt-br` completa o português.
- O botão **LibreOffice Fresh** da Central continua instalando só o LibreOffice (via backports, com fallback para a base).

## Drivers: NVIDIA, Broadcom e firmwares

- **NVIDIA:** ação `nvidia` instala do `excalibur-backports` o driver proprietário 550 (`nvidia-driver`), `nvidia-settings`, `nvidia-vulkan-icd` (Vulkan) e `firmware-nvidia-gsp`, com fallback para a base. `kurani-doctor` avisa quando há GPU NVIDIA sem driver.
- **Broadcom Wi-Fi:** `firmware-brcm80211` (brcmfmac, Wi-Fi Broadcom modernos) já vem no ISO para funcionar no live; a ação `broadcom` instala `firmware-brcm80211`, `broadcom-sta-dkms` (driver `wl` proprietário, via DKMS com os headers do kernel e backports) e, se falhar, `firmware-b43-installer` (BCM43xx antigos). A ação termina com `update-initramfs -u`.
- **Firmwares extras:** ação `firmware` instala `firmware-linux`, `firmware-linux-nonfree`, `firmware-misc-nonfree`, `firmware-iwlwifi`, `firmware-realtek`, `firmware-atheros` e `firmware-brcm80211`.

## Jogos: `kurani-gaming` (estilo MX Linux)

- Metapacote **`kurani-gaming`**: `gamemode` (`gamemoderun`), `mangohud`, `goverlay`, `vkbasalt`, `vulkan-tools`, `mesa-vulkan-drivers`, `libvulkan1`, `vulkan-validationlayers`, `wine`, `wine64` e `mesa-utils`.
- `/etc/sysctl.d/99-kurani-gaming.conf`: `vm.max_map_count = 2147483642` (Proton/Wine/Steam/Lutris).
- Ação **Otimização para jogos** na Central instala o metapacote e aplica o sysctl; a ação **Steam e Lutris** instala os dois via Flatpak. Com o driver NVIDIA instalado, o `nvidia-vulkan-icd` entra junto.
- Dicas no fim da ação: `gamemoderun %command%` e `MANGOHUD=1` nas opções de inicialização dos jogos.

## Kernels: atual (backports) + LTS

- **Kernel atual:** metapacote `linux-image-amd64` do `excalibur-backports` (no build atual, 7.x) com `linux-headers-amd64` — padrão no GRUB e no live.
- **Kernel LTS:** `linux-image-amd64` da base Excalibur (série 6.12 LTS) permanece instalado; o GRUB mostra as duas entradas ("Kurani GNU/Linux" para o mais novo e "Kurani GNU/Linux, com Linux 6.12..." para o LTS).
- O botão **Kernel LTS** da Central reinstala a série LTS com prioridade da base (`-t excalibur`); o botão **Kernel atual** sobe pelo backports.
- Firmware do backports: `firmware-linux` continua disponível pela Central.

## Instalador: Calamares

- Pacote `calamares` (3.3) + `kurani-calamares` (configuração própria, sem `calamares-settings-debian`).
- `kurani-install` abre o Calamares (fallback `KURANI_USE_RSYNC=1 kurani-install` usa o instalador simples em kdialog+rsync).
- Configuração **para SysVinit**: sem `services-systemd`; a etapa `shellprocess@kurani-postinstall` roda `/usr/lib/kurani/calamares-postinstall.sh` dentro do chroot instalado e:
  - remove `/etc/sudoers.d/kurani-live`, `/etc/live`, autologin do SDDM e o serviço `live-config`;
  - reativa `network-manager`, `sddm`, `zramswap`, `kurani-bootcheck` e `cron` com `update-rc.d`;
  - mantém teclado `br` quando o usuário não trocou;
  - regenera o GRUB com o nome Kurani e os dois kernels.
- Módulo `packages` (backend apt) remove `live-boot`, `live-config`, `live-config-sysvinit`, `live-tools`, `user-setup` e `kurani-calamares` do sistema instalado.
- Branding próprio (`branding.desc`, `show.qml`, logo e Tux) e `finished.conf` com `reboot` em vez de `systemctl`.
- Bootloader: GRUB para BIOS e UEFI (`efiBootLoader: grub`, `installEFIFallback: true`).

## Recuperação e manutenção

- **No ISO:** `gparted`, `testdisk` (TestDisk/PhotoRec), `smartmontools`, `gddrescue`, `partclone`, `fsarchiver`, `memtest86+` e `timeshift`.
- **`kurani-rescue`** (menu kdialog + `--text`, `--dry-run`, `--diagnostico`):
  - GParted, TestDisk, saúde dos discos (`smartctl`), instruções de clonagem (`ddrescue`/`fsarchiver`), Timeshift, terminal e pacote `/tmp/kurani-diagnostico-*.tar.gz` com `kurani-doctor`, `lsblk`, `df`, `lspci`, `dmesg`, `smartctl` e final do syslog.
- Ícone na Área de Trabalho, item no menu e atalho na Central Kurani.
- `memtest86+` aparece no GRUB (via `update-grub`).

## Desenvolvedores, designers e outras áreas

- **No ISO padrão:** nada de toolchain pesado/design (só o essencial do desktop, `fastfetch`, Calamares e recuperação).
- **Metapacotes no repositório APT:**
  - `kurani-desktop` — identidade, Central, Calamares, repositório e guarda;
  - `kurani-extras` — LibreOffice Fresh 26.x + GIMP, Inkscape, Krita, Blender, Kdenlive, OBS Studio + desenvolvimento;
  - `kurani-devel` — git, build-essential, cmake, gdb, Python 3 (pip/venv), jq, tree, shellcheck, vim-tiny;
  - `kurani-design` — GIMP, Inkscape, Krita, Blender, Kdenlive, OBS Studio;
  - `kurani-rescue` — ferramentas de recuperação.
- Atalhos na Central: **Extras** (`apt install kurani-extras`), **Desenvolvimento** (`apt install kurani-devel`) e **Design** (`apt install kurani-design`).

## Marca própria (base técnica Debian 13 / Devuan Excalibur)

- O que aparece para o usuário é **Kurani**: `motd`, `issue`, `lsb-release`, `os-release` (`ID=kurani`), GRUB, Calamares, Central, boas-vindas e fastfetch. A base Devuan Excalibur/Debian 13 continua sendo usada nos pacotes e nas fontes APT, mas não aparece como se fosse a distro.
- `ID_LIKE="devuan debian"` e os codinomes ficam no `os-release` só para compatibilidade de scripts/APT.

## Branding sem Debian

- `/etc/issue`, `/etc/issue.net`, `/etc/motd`, `/etc/lsb-release` e `os-release`: texto e ASCII art do Kurani 13.4.1 - Araçá.
- `GRUB_DISTRIBUTOR="Kurani"` em `/etc/default/grub.d/99-kurani-branding.cfg`, com `GRUB_THEME=""` e `GRUB_BACKGROUND=""` (desliga também o tema starfield do Devuan/Debian: menu de texto padrão do GRUB); `update-grub` roda no `postinst`.
- `/etc/os-release` e `/usr/lib/os-release` já eram do Kurani.
- Todos esses arquivos pertencem ao `kurani-base-config` e usam `dpkg-divert` sobre os arquivos do `base-files`, preservando os originais como `*.debian`.
- Calamares, SDDM, Plasma e a Central Kurani usam a marca Kurani.

## Hardware modesto

- **zram:** `/etc/default/zramswap` com `ALGO=zstd`, `PERCENT=50`, `PRIORITY=100`; serviço SysVinit próprio `/etc/init.d/zramswap`.
- **sysctl:** `vm.swappiness=150`, `vm.page-cluster=0`, `vm.vfs_cache_pressure=50`, `vm.dirty_ratio=20`, `vm.watermark_boost_factor=0`, `kernel.sched_autogroup_enabled=1`.
- **KWin:** padrão do Plasma 6 (sem `kwinrc` próprio).
- **Baloo:** padrão do KDE Plasma 6 (sem config própria; o usuário pode desligar nas Configurações do Sistema).

## PCs antigos (10-15 anos), notebooks modestos e notebooks/MacBooks atuais

- **Swap e memória:** zram SysVinit com zstd e 50% da RAM, `vm.swappiness=150` e `vm.page-cluster=0` (pouca RAM e HDD/SSD lento rodam sem travar), sysctl de baixo consumo e `nowatchdog` + `zswap.enabled=0` no Live e no GRUB instalado (sem swap duplicado).
- **Vídeo e entrada:** `xserver-xorg-video-radeon` (AMD antiga), `amdgpu`, `intel`, `nouveau`, `vesa` (fallback), `xserver-xorg-input-libinput` (notebooks atuais e MacBooks) e `xserver-xorg-input-synaptics` (touchpads antigos).
- **Firmwares e hardware moderno:** `firmware-amd-graphics`, `firmware-mediatek`, `firmware-iwlwifi`, `firmware-realtek`, `firmware-atheros`, `firmware-brcm80211`, `firmware-sof-signed` (áudio em notebooks novos), `intel-microcode`/`amd64-microcode` e `bluez`/`bluez-firmware` (Bluetooth em notebooks e MacBooks).
- **Dia a dia:** `fonts-noto-color-emoji`, `ntfs-3g`, `xfsprogs`, `btrfs-progs`, `lm-sensors`, kernel atual do backports 6.12+ (suporte a hardware novo) mantendo o LTS da base no GRUB.
- **MacBooks:** `brcmfmac` + `firmware-brcm80211` para Wi-Fi Broadcom; Wi-Fi `wl` (`broadcom-sta-dkms`) pela Central Kurani; T2 (2018+) precisa de firmware extra do macOS, que não é redistribuível (instale sob demanda).

## Visual e identidade visual

- **KDE Plasma vanilla (enxuto):** sem esquemas de cores, temas de ícones, layouts, efeitos ou perfis de Konsole próprios — tudo fica nos padrões do Plasma 6/Breeze. A única mudança visual é a **logo do Kurani nos 3 menus Iniciar** (Kickoff, Kicker e Dashboard): tema de ícones `/usr/share/icons/Kurani/`, que herda `breeze,hicolor` e usa só SVG (`scalable/apps`), com `start-here-kde`, `start-here-kde-symbolic`, `start-here` e `start-here-symbolic` apontando para `distributor-logo-symbolic.svg` (`currentColor` + `ColorScheme-Text`, claro/escuro). `[Icons] Theme=Kurani` no `kdeglobals`. O SDDM Breeze mostra só a logo (`/usr/share/sddm/themes/breeze/theme.conf.user`).
- **Wallpapers são extra da comunidade:** o pacote opcional `kurani-wallpapers` (fora do ISO padrão) traz as 26 imagens em `/usr/share/backgrounds/kurani/` (removidos os 4 AI generated `kurani-amazonia`, `kurani-lago-e-floresta`, `kurani-montanhas` e `kurani-praia`) e um pacote nativo por imagem em `/usr/share/wallpapers/Kurani-<nome>/` (`metadata.json` + `contents/images/1920x1080.<ext>` + `contents/screenshot.<ext>`), no formato do Plasma 6. Instale pela Central > Comunidade ou com `apt install kurani-wallpapers`; os créditos ficam no nome de cada arquivo.
- Logos:
  - `kurani-logo.png` (marca "K", 256/512 px e pixmaps) — ícone do sistema e da Central Kurani; versão vetorial em `kurani-logo.svg`/`distributor-logo.svg` (e variantes `-symbolic.svg`) com `currentColor` + classe `ColorScheme-Text` do Breeze;
  - `kurani-tux.png` (Tux + Kurani) — instalador e boas-vindas;
  - `kurani-wordmark.png`, `kurani-tux.png`, `distributor-logo.png` em `/usr/share/pixmaps/`.
- **SDDM:** tema Breeze padrão com autologin do live em X11 (`plasmax11.desktop`) apenas no Live; o pós-instalação remove o autologin.
- **Fastfetch com logo do Kurani:** `/etc/xdg/fastfetch/config.jsonc` (parte do `kurani-base-config`, vale já no ISO) usa `/usr/share/kurani/kurani-logo.txt` (ASCII art do `kurani-logo.txt` da raiz com `$1`) em azul-marinho (256/24). O patch `upstream/patches/fastfetch/kurani-logo.patch` recompila o `fastfetch` (`+kurani1` no repositório APT) com o mesmo ASCII embutido e detecção por `ID=kurani`.
- **Calamares:** `stylesheet.qss` (carregado automaticamente pelo Calamares na pasta do branding) cobrindo `#mainApp`, `#sidebarApp`, `#logoApp` e todos os widgets: fundo claro `#f4f7fb`, texto escuro `#16242f` e destaque azul `#1f6f9e` (antes o texto escuro ficava sobre o fundo escuro vindo do tema do root); branding `Kurani 13.4.1 - Araçá`. Senha do usuário livre: **mínimo de 1 caractere** (`minLength: 1`, `nonempty: false`), sem limite máximo (`maxLength: -1`), sem forçar senha longa e sem checagem de dicionário (`libpwquality` com `minlen=0`, `dictcheck=0`, `usercheck=0`, `maxrepeat=0`, `maxsequence=0`, `enforcing=0`).
- **Boas-vindas e ícones dinâmicos:** `kurani-welcome` reescrita em Python + PyQt6, em português, com cartões grandes (Central, Ajuda, Recuperação, Diagnóstico e, **só no Live**, Instalar o Kurani). No sistema instalado, o instalador some também da Área de Trabalho (`kurani-desktop-sync` no autostart + pós-instalação, marcador `/etc/kurani/installed`) e da Central; `kurani-install` se recusa a abrir em sistema já instalado (proteção contra apagar o disco).
- **Central que abre de verdade:** ferramentas (Diagnóstico, Serviços, Recuperação, Ajuda) abrem com um clique direto, sem tela de confirmação, usando `subprocess.Popen` desacoplado (`start_new_session`), mais confiável que `QProcess.startDetached`; ações de paleta rodam como usuário e ações de root abrem no Konsole pelo `kurani-magic-cmd`.
- **Português do Brasil primeiro:** Live com `LIVE_LOCALES=pt_BR.UTF-8`, teclado `br` e fuso `America/Sao_Paulo` (`live-config`); Calamares aberto com `LANG/LANGUAGE/LC_ALL=pt_BR.UTF-8` (dá para trocar no seletor); pós-instalação grava `/etc/default/locale` em pt-BR e cria as pastas XDG em português (`Documentos`, `Downloads`, `Imagens`, `Música`, `Vídeos`).
- **Ajuda do Kurani:** reescrita em Python + PyQt6 (padrão da Central), com barra lateral de assuntos, busca, conteúdo formatado e tema claro/escuro; funciona sem Qt em `kurani-help --text`, `--dry-run` e `--topic <assunto>`.
- **Painel:** atalhos com IDs reais dos `.desktop` (`org.kde.dolphin.desktop`, `org.kde.konsole.desktop`, `systemsettings.desktop`, `firefox-esr.desktop`) e sem duplicatas `preferred://`, eliminando ícones vazios/quebrados na barra de tarefas.
- **Polimento do desktop:** KDE vanilla (Breeze) com a logo nos 3 menus Iniciar (`distributor-logo-symbolic.svg`) e ícones distintos na Área de Trabalho (Central, Ajuda, Recuperação, Instalar); Central Kurani com modo claro/escuro coerente; SDDM Breeze só com a logo; GRUB sem tema visual (menu de texto padrão, nem o starfield do Devuan) e nome "Kurani"; xdg-user-dirs criando as pastas em português.
- Ícones na Área de Trabalho: Central Kurani, Instalar Kurani, Ajuda do Kurani e Recuperação do Kurani.

## Live Boot e instalação

- Pacotes `live-boot`, `live-config`, `live-config-sysvinit`, `live-tools`, `user-setup`.
- Usuário live `kurani` sem senha, `sudo` sem senha via `/etc/sudoers.d/kurani-live` (0440, parte do pacote).
- `kurani-install`: escolhe o disco, cria GPT + ESP FAT32 (512 MB) + raiz ext4, copia com `rsync -aAXH`, gera `/etc/fstab` por UUID, remove resíduos do live (sudoers, autologin, `live-config`, boas-vindas), pede hostname e nova senha, reativa serviços com `update-rc.d`, instala GRUB UEFI e/ou BIOS e roda `update-grub`.
- `kurani-bootcheck`: serviço SysVinit que grava `KURANI_BOOT_OK init=init ...` em `/run/kurani-boot-ok` e no console serial (`ttyS0`), usado no smoke test de QEMU.
- Menu GRUB com entrada normal, `nomodeset` e diagnóstico serial (`console=ttyS0`).

## Repositório APT e anti-quebras

- **Repositório assinado** em `https://floatingskies.github.io/kurani-next/debian` (detalhes em [repositorio-apt.md](repositorio-apt.md)).
- **`kurani-apt-guard`**: hook `DPkg::Pre-Install-Pkgs` que bloqueia instalar `systemd`, `systemd-sysv`, `systemd-resolved`, `libpam-systemd`, `snapd`, `kde-full` e bloquear remover `sysvinit-core`, `initscripts`, `sysv-rc`, `eudev`, `elogind`, `libpam-elogind`, `live-config-sysvinit`, `kurani-base-config`, `kurani-magic` ou `kurani-archive-keyring`. Override: `sudo KURANI_ALLOW_BREAK=1 apt ...`.
- **`kurani-repo`**: fonte APT assinada (`signed-by`) + pin de origem 600 para os pacotes do Kurani.
- **Rebuilds upstream** com patches (`+kurani1`), controlados por `upstream/rebuild.conf`.

## SysVinit (sem systemd): o que muda

| systemd (não existe aqui) | SysVinit (Kurani) |
|---------------------------|-------------------|
| `systemctl start sddm` | `/etc/init.d/sddm start` |
| `systemctl enable zramswap` | `update-rc.d zramswap defaults` |
| `systemctl status NetworkManager` | `/etc/init.d/network-manager status` |
| `journalctl -xe` | `tail -f /var/log/syslog` ou `dmesg` |
| `systemd-resolved` | NetworkManager gera `/etc/resolv.conf` |
| `logind` | `elogind` (+ `libpam-elogind`) |
| `udev` | `eudev` |
| `systemctl poweroff` | `poweroff` / `shutdown -h now` |

Serviços próprios do Kurani: `zramswap` e `kurani-bootcheck`. `sddm`, `network-manager` e `live-config` (backend `live-config-sysvinit`) já trazem scripts `/etc/init.d/`.
