# Kurani (kurani-next)

**Distribuição brasileira, tradicional e leve**, baseada no **Devuan Excalibur** (= Debian 13 Trixie sem systemd) com **SysVinit**, **KDE Plasma 6 enxuto** e um **repositório APT próprio no GitHub** (nosso "mini-PPA"). Herdeiro espiritual do Kurumin, trabalha junto com o upstream e protege a base contra quebras.

| | |
|---|---|
| **ISO Live/Install** | `kurani-amd64.iso` (híbrida BIOS+UEFI, padrão ~1 GB / 900+ MB, limite 2050 MB) |
| **Repositório APT** | `https://floatingskies.github.io/kurani-next/debian` (`excalibur main`, assinado) |
| **Init** | SysVinit (PID 1 = `/sbin/init`), sem systemd |
| **Desktop** | KDE Plasma 6 enxuto (sem PIM suite, sem snap, sem telemetria) |
| **Documentação** | [`docs/`](docs/README.md) |

## Destaques

- **Base sólida:** Devuan Excalibur (Debian 13 Trixie) com `sysvinit-core`, `eudev`, `elogind`, `polkitd` — sem branding do Debian (`issue`, `motd`, `lsb-release`, GRUB e Calamares com a marca Kurani).
- **Dois kernels:** o **atual** pelo `excalibur-backports` (ex.: 7.x) como padrão, e o **LTS** 6.12 da base como alternativa no GRUB.
- **ISO enxuto (~1 GB):** o desktop essencial (Plasma 6, Calamares, recuperação, dois kernels, `fastfetch`) cabe em 900+ MB. O que pesa (LibreOffice Fresh 26.x, GIMP, Inkscape, Krita, Blender, Kdenlive, OBS Studio, toolchain de desenvolvimento) fica no metapacote **`kurani-extras`**, do repositório APT.
- **Instalador Calamares** com configuração própria para SysVinit (`kurani-calamares`): particiona, instala GRUB BIOS/UEFI, remove resíduos do live e reativa serviços com `update-rc.d`.
- **Recuperação:** GParted, TestDisk/PhotoRec, smartmontools, ddrescue, partclone, fsarchiver, memtest86+, Timeshift e a central `kurani-rescue` (com pacote de diagnóstico).
- **Extras sob demanda:** `kurani-extras` (escritório, design e desenvolvimento), `kurani-gaming` (GameMode, MangoHud, GOverlay, vkBasalt, Vulkan/Mesa, Wine e sysctl de jogos, estilo MX Linux), além de `kurani-devel` e `kurani-design`.
- **Drivers sob demanda:** Central com **NVIDIA** (driver 550 do backports, nvidia-settings, Vulkan, GSP) e **Broadcom** (firmware `firmware-brcm80211`/brcmfmac no ISO + `broadcom-sta-dkms`/wl e `firmware-b43-installer`).
- **Metapacotes no repo:** `kurani-desktop`, `kurani-extras`, `kurani-gaming`, `kurani-devel`, `kurani-design`, `kurani-rescue`.
- **Logo do Kurani em todo lugar:** os 3 menus Iniciar (Kickoff, Kicker e Dashboard) usam `distributor-logo-symbolic.svg` (tema de ícones `Kurani`, que herda `breeze,hicolor` e tem só SVG, sem PNG fixo; o `currentColor`/`ColorScheme-Text` do Breeze recolore conforme o tema claro/escuro). Ícones da Área de Trabalho distintos: Central (`system-software-install`), Ajuda (`help-contents`), Recuperação (`drive-harddisk`) e Instalar (`kurani-tux`). `fastfetch` com o ASCII art do `kurani-logo.txt` em azul-marinho: config padrão em `/etc/xdg/fastfetch/config.jsonc` (vale já no ISO) e patch `+kurani1` com detecção por `ID=kurani`.
- **Customizações como pacotes `.deb` locais:** `kurani-base-config`, `kurani-magic`, `kurani-calamares`, `kurani-repo`, `kurani-archive-keyring`, `kurani-apt-guard` — nada é copiado por cima de arquivos do Debian/Devuan.
- **Central Kurani (Python + Qt6):** interface moderna com categorias, busca, cartões com estado instalado/não instalado, tema claro/escuro e prévia do comando real (NVIDIA, Broadcom, firmware, codecs, zram, Flatpak, Steam/Lutris, otimização para jogos, wallpapers da comunidade, LibreOffice Fresh, kernels atual/LTS, dev, design, TRIM, reparo de APT, GRUB, Timeshift, diagnóstico, recuperação, logs), com `--dry-run` e logs em `/var/log/kurani/`.
- **Experiência de uso:** boas-vindas em PyQt6 em português com atalhos grandes (Central, Atualizar o sistema, Ajuda, Recuperação, Diagnóstico e, só no Live, Instalar; sem "Instalar" depois de instalado, com o ícone removido da Área de Trabalho e da Central), ferramentas da Central abrindo com um clique, português do Brasil primeiro no Live, no Calamares e no sistema instalado, `kurani-install` abrindo o Calamares via sudo com a sessão gráfica, pastas XDG (`Documents`, `Downloads`, `Music`, `Pictures`, `Videos`) criadas no login e na instalação, e Calamares com contraste corrigido em toda a janela (QSS em `#mainApp`/`#sidebarApp`).
- **Usabilidade:** `kurani-doctor` (diagnóstico), `kurani-services` (serviços SysVinit), `kurani-rescue`, `kurani-help`, `kurani-welcome`, instalador `kurani-install` (abre o Calamares).
- **Anti-quebras:** `kurani-apt-guard` bloqueia `systemd`/`snapd` e a remoção da base; backports com pin 100; `verify-repo.sh` valida tudo no CI.
- **Otimizado para PCs de 10-15 anos e notebooks modestos:** zram zstd (50% da RAM) com `vm.swappiness=150`/`vm.page-cluster=0`, `nowatchdog` e `zswap.enabled=0` no boot, sysctl de baixo consumo, drivers de vídeo/entrada para hardware antigo e atual (Intel, AMD `amdgpu`/`radeon`, NVIDIA `nouveau`, `vesa`, `libinput`, `synaptics`), firmwares (`firmware-amd-graphics`, `firmware-mediatek`, `firmware-brcm80211`, `firmware-sof-signed`), microcódigo de CPU, Bluetooth (`bluez`), emojis Noto, NTFS em pen drives e kernel 6.12+ do backports para notebooks/MacBooks atuais.
- **Repositório pré-instalado:** `kurani-repo` + `kurani-archive-keyring` já vêm no ISO e no sistema instalado (lista assinada + pin 600 + índices atualizados no pós-instalação), com `kurani-update` e a ação **Repositório Kurani** na Central para atualizar e reparar. Utilitários leves inclusos: Spectacle (`kde-spectacle`), Gwenview, Okular, Ark, Kate, Dolphin, Konsole, Monitor do Sistema, Gerenciador de Carteiras (KWallet), miniaturas (`ffmpegthumbs`, `kdegraphics-thumbnailers`), KIO Extras, `gvfs`/`gvfs-backends` (lixeira/rede/MTP), `kde-config-gtk-style`, `breeze-gtk-theme`, `print-manager`/`cups`, p7zip.
- **Repositório próprio:** pacotes do Kurani + rebuilds de upstream com patches (`+kurani1`, exemplos: `nano`, `fastfetch`), `Acquire-By-Hash`, assinados com a chave do repositório e publicados no GitHub Pages.
- **Versão 13.4.1 - Araçá:** plano em [`VERSION`](VERSION) e [`docs/versoes.md`](docs/versoes.md). Pacotes com `Version: 13.4.1`; marca nos arquivos do sistema, Calamares, Central, Ajuda e terminal.
- **KDE Plasma vanilla (enxuto):** o Plasma 6 fica nos padrões do Breeze — sem temas, paletas, ícones, efeitos ou layout próprios. A única mudança visual é a **logo do Kurani no menu Iniciar** (tema de ícones `Kurani`, que herda o Breeze) e a logo na tela de login do SDDM. Wallpapers são um **extra opcional da comunidade**: pacote `kurani-wallpapers` (fora do ISO padrão), com créditos nos nomes dos arquivos e pacotes nativos para o seletor de wallpapers do KDE (`/usr/share/wallpapers/Kurani-*`), instalável pela Central > Comunidade ou com `apt install kurani-wallpapers`. Removidos os 4 wallpapers AI (`amazonia`, `lago-e-floresta`, `montanhas`, `praia`). GRUB sem tema visual (menu de texto padrão, sem o starfield do Devuan, só nome Kurani) e Calamares com contraste corrigido (`stylesheet.qss`), senha livre (sem mínimo de tamanho, sem limite máximo e sem checagem de dicionário).
- **Upstream e base Debian/Devuan:** pacotes oficiais do Devuan Excalibur (o backports é opt-in) e pacotes upstream recompilados com patch pequeno (`upstream/rebuild.conf`: `fastfetch` com a logo do Kurani e `nano` com padrões amigáveis). Na base, microcódigo de CPU (`intel-microcode`/`amd64-microcode`), áudio SOF (`firmware-sof-signed`), impressão (`print-manager` + `cups`), zram SysVinit e sysctl de baixo consumo.

## Construir a ISO

```bash
sudo apt-get install -y ca-certificates curl wget xz-utils gpgv dpkg-dev \
    xorriso squashfs-tools zstd mtools dosfstools grub-pc-bin grub-efi-amd64-bin fdisk parted
sudo make build          # valida o repo, gera dist/kurani-amd64.iso + SHA256SUMS + manifest + policy
make verify              # lint, .deb, políticas, dry-run e smoke da ISO
make smoke-iso           # boot em QEMU até o marcador SysVinit (KURANI_BOOT_OK)
```

## Usar o repositório APT

```bash
sudo wget -O /usr/share/keyrings/kurani-archive-keyring.gpg \
  https://floatingskies.github.io/kurani-next/kurani-archive-keyring.gpg
sudo wget -O /etc/apt/sources.list.d/kurani.list \
  https://floatingskies.github.io/kurani-next/kurani.list
sudo apt update
sudo apt install kurani-repo kurani-apt-guard
```

## Estrutura (resumo)

```text
config/      listas de pacotes, fontes Devuan/backports, pinning e keyring Devuan
packaging/   pacotes .deb locais (base-config, magic/Python+Qt6, calamares, repo,
             keyring, apt-guard) + metapacotes (desktop, extras, gaming, devel, design, rescue)
repo/        chave pública e kurani.list do repositório APT
upstream/    rebuild.conf + patches/ (ex.: nano e fastfetch +kurani1)
kurani-logo.txt  ASCII art oficial do logo (usado no patch do fastfetch e na Central)
scripts/     01/02/03 build da ISO, build.sh, make-local-pkgs.sh, build-repo.sh,
             rebuild-upstream.sh, verify-repo.sh, smoke-iso.sh
docs/        documentação completa (propósito, features, versões, build, APT, arquitetura, CI)
.github/     workflows build-iso.yml e build-repo.yml
Makefile     build, verify, check-size, smoke-iso, repo, upstream-rebuild, clean
```

## Documentação

- [Propósito e filosofia](docs/proposito.md)
- [Recursos (features)](docs/features.md)
- [Versões do Kurani (13.4.1 - Araçá)](docs/versoes.md)
- [Arquitetura e pacotes](docs/arquitetura.md)
- [Build da ISO e testes](docs/build.md)
- [Repositório APT e rebuilds upstream](docs/repositorio-apt.md)
- [CI/CD (GitHub Actions)](docs/ci-cd.md)
- [Solução de problemas](docs/solucao-de-problemas.md)

## Licença e créditos

Projeto comunitário inspirado no Kurumin (Carlos E. Morimoto). Base Devuan GNU+Linux (Excalibur, derivada do Debian Trixie) — respeite as licenças dos pacotes distribuídos. Logos do Kurani fornecidos pelo autor do projeto; wallpapers da comunidade (pacote opcional `kurani-wallpapers`), incluindo os extras do Unsplash sob a Unsplash License (créditos no nome de cada arquivo).
