# Kurani 26.12

O **Kurani** é uma distribuição Linux brasileira, leve e sem complicação, feita para quem quer um computador funcionando sem depender de hardware novo. Ele nasce do **Devuan Excalibur** (base do Debian 13, sem `systemd`) e combina **SysVinit**, **KDE Plasma 6** enxuto (padrões do Breeze) e um repositório de pacotes próprio (`kurani-next`) já configurado de fábrica.

- **Versão atual:** `26.12` (numeração `YY.MM`, estilo Ubuntu: dezembro de 2026).
- **Migração sem reinstalar (13.4.1 → 26.12):** `sudo apt update && sudo apt full-upgrade -y` e depois `sudo kurani-migrate` (ou *Central > Sistema > Migrar 13.4.1 para 26.12*). Ver `docs/migracao-26.12.md`.

---

## O que você encontra no Kurani

- Sistema leve, que roda bem em computadores de 10 a 15 anos e em notebooks modestos, e também em notebooks e MacBooks atuais.
- KDE Plasma 6 nos padrões do Breeze, sem temas e efeitos extras pesando na máquina.
- Instalador gráfico simples (Calamares), que particiona o disco, instala o sistema e configura o GRUB para BIOS ou UEFI.
- Dois kernels: o mais recente como padrão, para reconhecer hardware novo, e o 6.12 como opção de reserva no menu de inicialização.
- Tudo em português do Brasil desde o primeiro boot.
- Programas essenciais já instalados: navegador Firefox, Dolphin, Konsole, Kate, Okular, Gwenview, Ark, calculadora, captura de tela, impressão e Bluetooth.
- Loja de aplicativos do KDE (Discover), com PackageKit/APT e catálogo AppStream, para procurar, instalar e atualizar programas com interface gráfica.
- App **Serviços do Brasil** já instalado, com atalhos para Caixa, Banco do Brasil, FGTS, Meu INSS, Bolsa Família, Gov.br, Receita Federal (IRPF/e-CAC), certificados digitais ICP-Brasil (Meu Certificado, VALIDAR e ITI), Carteira de Trabalho, CNH, TSE, Correios, MEI, Simples Nacional, eSocial, Consumidor.gov.br e WhatsApp Web.
- **IRPF e certificados digitais:** `kurani-irpf` acha o instalador oficial do IRPF para Linux na página da Receita Federal, baixa para `~/Downloads/IRPF` e executa como usuário (sem root; traz o Java). `kurani-certificados` testa leitor e token A3 (pcscd/OpenSC), lista certificados, registra o OpenSC no Firefox e Chromium, importa certificado A1 (.pfx/.p12) nos bancos NSS e abre Meu Certificado e VALIDAR.
- Recuperação e diagnóstico: GParted, TestDisk, PhotoRec, smartmontools, ddrescue, Timeshift, memtest86+ e uma central de recuperação.
- Qualquer senha é aceita na instalação, sem tamanho mínimo obrigatório e sem limite de caracteres.
- Drivers e firmwares para placas de vídeo, Wi-Fi, áudio e microcódigo de processador da Intel e da AMD.
- Compressão de memória (`zram`) ativada por padrão, para o sistema continuar usável com pouca memória RAM.

---

## Destaques da 26.12

- **Identidade visual:** 47 papéis de parede no pacote `kurani-wallpapers`, com um único pacote por imagem no seletor do KDE (sem duplicatas), tipografia/hinting/DPI alinhados entre Qt6, GTK3/4 e Konsole, e perfil *Kurani Low Contrast* no Konsole.
- **Sincronização da tela de login:** `kurani-wallpaper-sync` e `kurani-wallpaper-watch` levam o fundo atual do Plasma para o SDDM (tema Breeze), preservando o emblema do Kurani.
- **Segurança automatizada:** serviço SysVinit `kurani-updates` com instalação automática de `excalibur-security` e notificação no Plasma via `kurani-update-notify`.
- **Diagnóstico sanitizado:** `kurani-doctor` mascara MAC, IPv4, caminhos de `/home` e e-mails antes de exibir/copiar o relatório, sugerindo comandos de correção com confirmação.

---

## Sistema base e não-systemd

- **Base:** Devuan Excalibur feito do zero com `debootstrap`.
- **Init e sessão:** `sysvinit-core`, `sysv-rc`, `initscripts`, `eudev`, `elogind`, `libpam-elogind`, `polkitd` e `dbus`.
- **Guardrails:** a etapa 02 do build para se o `systemd` aparecer; `verify-repo.sh` proíbe `systemd`, `snapd`, `flatpak` e programas de e-mail e agenda (`KMail`, `Akregator`, `Kontact`, `kde-full`) na lista de pacotes.
- **Repositórios:** `kurani-repo` (prioridade `600`) e `excalibur-backports` (prioridade `100`, opt-in). Sem coleta de dados, Snap ou Flatpak pré-instalados (apenas apoio em `/etc/flatpak/remotes.d/`).
- **Áudio:** PipeWire, WirePlumber, PipeWire-Pulse, ALSA, UCM (notebooks novos) e fones Bluetooth, iniciados no login pelo `kurani-audio`.

---

## KDE Plasma 6 e loja de aplicativos

- Instalado com `kde-plasma-desktop --no-install-recommends` sobre Breeze: KScreen, SDDM, Bluedevil, Powerdevil (com DDC/CI e KGAMMA), `plasma-firewall` (UFW), KinFocenter, KMenuEdit, Dolphin, Konsole, Kate, KDialog, Spectacle, Ark, Okular, KCalc, KFind, Gwenview, Monitor do Sistema, KWallet, GVFS, KIO Extras, Print Manager/CUPS, Firefox ESR, NetworkManager e `wpa_supplicant`.
- **Tipografia:** `Noto Sans 10` em Qt6/GTK3/GTK4, `DejaVu Sans Mono 10` no Konsole, `hintslight`/RGB e 96 DPI em `/etc/fonts/conf.d/99-kurani-hinting.conf`, `settings.ini` (GTK 3/4) e `kdeglobals`.
- **Painel:** layout padrão do Plasma 6, sem lançadores duplicados ou `appletsrc` customizado, com relógio e datas em `pt_BR.UTF-8`.
- **Discover:** funciona com PackageKit/APT e AppStream ativado via D-Bus. `fwupd` (dependência de `systemd-sysusers` no Devuan) e Snap ficam fora por desenho; o backend Flatpak entra quando você ativa Flatpak + Flathub.

---

## Download, instalação e pós-instalação

1. Grave `kurani-amd64.iso` (modo Live + instalador Calamares 3.3, BIOS e UEFI) com Balena Etcher ou `dd`.
2. O Calamares usa tradução `pt_BR` corrigida (`/usr/share/calamares/lang/calamares_pt_BR.qm`), janela `900x600` centrada e senha livre. Após instalar, `/usr/lib/kurani/calamares-postinstall.sh` remove o `sudo` sem senha do Live e `/etc/live`, ativa serviços SysVinit (`network-manager`, `sddm`, `zramswap`, `kurani-bootcheck`, `cron`, `elogind`, `dbus`), regenera o GRUB e oculta *Instalar Kurani* via `/etc/kurani/installed` e `kurani-desktop-sync`.
3. **Ferramentas principais:**
   - **Central Kurani (`central-kurani`):** PyQt6 com categorias (`Início`, `Hardware`, `Aplicativos`, `Brasil`, `Sistema`, `Rede`, `Diagnóstico`, `Comunidade`), `Ctrl+F`, prévia de comando, `--dry-run` (`KURANI_DRY_RUN=1`), `--text` e log em `/var/log/kurani/central-kurani.log` (fallback em `~/.local/state/kurani/central-kurani.log`).
   - **Backups (`Timeshift`):** snapshots Btrfs (`@` fora de `@home`) ou RSYNC; agendamento diário às 12:15 via `/etc/cron.d/kurani-backup` e botão *Fazer backup agora* (`kurani-backup-now`).
   - **Kernels e boot:** dual-kernel no GRUB (Backports padrão + LTS `6.12`), gestão e entrada de reserva via `kurani-kernels`.
   - **Impressoras, serviços e ajuda:** `kurani-impressoras`, `kurani-services`, `kurani-welcome`, `kurani-help`, `kurani-magic-cmd` e `kurani-rescue` (GParted, TestDisk, PhotoRec, `smartmontools`, `ddrescue`, `partclone`, `fsarchiver`, `memtest86+`).
   - **Recuperação (`kurani-rescue`):** janela PyQt6 com 8 categorias (Triagem, Discos e arquivos, Sistema e boot, Pacotes e atualizações, Rede e acesso remoto, Usuários e sessão, Backup e clonagem, Suporte T.I), busca, 6 indicadores de estado (sistema, disco, memória, carga, backup e sessão) e 61 ações em cartões, com a cor da Central Kurani (claro/escuro). Cada ação que altera ou apaga dados pede confirmação; scripts bash rodam no Konsole (root com `sudo -v`; GParted e Timeshift pelo polkit). Inclui triagens (rede, lentidão, disco, Plasma, áudio, impressora, temperatura), GParted/TestDisk/PhotoRec, `smartctl`, `fsck`, montagem, GRUB/initramfs/kernels, serviços SysVinit, doctor, APT, Wi-Fi/SSH/firewall, senha e perfil, backup com Timeshift e assistente de rsync, clone com ddrescue, relatório e pacote de diagnóstico anonimizável. Modos CLI: `--text`, `--dry-run`, `--check-scripts`, `--diagnostico [--anonimo] [--saida DIR]`, `--relatorio`, `--version` e `--help`.
   - **Atualizações automáticas:** serviço SysVinit `kurani-updates` (`/etc/default/kurani-updates`), instalando `excalibur-security` e notificando via `kurani-update-notify`.

---

## Expansão via Central, APT e metapacotes

| Categoria / Ação | Comando ou pacote principal | Notas |
| :--- | :--- | :--- |
| Atualização / catálogo | `kurani-update` / `kurani-updates-run` | Requer `root` para instalar; atualiza AppStream |
| Serviços do Brasil | `kurani-brasil` | Atalhos oficiais (bancos, Gov.br, INSS, IRPF, certificados, MEI); `--text` / `--dry-run` |
| IRPF | `kurani-irpf` | Instalador oficial do IRPF para Linux (Receita Federal), e-CAC e instruções |
| Certificados digitais | `kurani-certificados` / `kurani-certificados` | Token A3 (pcscd/OpenSC), A1 (.pfx/.p12), registro nos navegadores e links do ITI |
| Trabalho / Finanças / Cidadania | `kurani-trabalho`, `kurani-financas`, `kurani-cidadao` | LibreOffice/Thunderbird, finanças e cidadania |
| Criação e multimídia | `kurani-extras`, `kurani-design` | Mantém a ISO base em ~1 GB; LibreOffice Fresh 26.x |
| Jogos | `kurani-gaming` + Flatpak | GameMode, MangoHud, Vulkan, `vm.max_map_count`; Steam/Lutris via Flathub |
| Desenvolvimento | `kurani-devel`, `kurani-compiladores`, `kurani-rust`, `kurani-node`, `kurani-go`, `kurani-java`, `kurani-python`, `kurani-editores`, `kurani-programacao` | Conjuntos modulares |
| Editores externos | `kurani-vscodium`, `kurani-vscode` | Repositórios oficiais configurados por `kurani-repo` (evita `.deb` > 100 MB no pool) |
| Base e recuperação | `kurani-desktop`, `kurani-rescue` | Central, Calamares, repositório, proteção e recuperação |

---

## Identidade, visual e repositório

- **Marca e `dpkg-divert`:** `motd`, `issue`, `lsb-release`, `os-release` (`ID=kurani`, `ID_LIKE="devuan debian"`), GRUB, Calamares, Central, boas-vindas e `fastfetch` (ASCII até 24 colunas) pertencem ao `kurani-base-config`.
- **Plasma e GRUB:** `[ContrastEffect]` (`0,38`) no `plasmarc`, tema minimalista Kurani em `/boot/grub/themes/kurani` (`GRUB_TIMEOUT=5`, `GRUB_DISABLE_OS_PROBER=false`) e `kurani-wallpaper-watch` via `/etc/sudoers.d/kurani-wallpaper`.
- **Repositório e proteção:** `https://floatingskies.github.io/kurani-next/debian` assinado; `kurani-apt-guard` bloqueia `systemd`/`snapd` e remoção de itens essenciais (override explícito: `KURANI_ALLOW_BREAK=1`). Rebuilds `+kurani1` atuais: `nano` e `fastfetch` (critérios em `upstream/README.md`). Detalhes em `repositorio-apt.md`.
- **Sistema ao vivo:** `live-boot`, `live-config`, `live-config-sysvinit`, `live-tools`, `user-setup`, usuário `kurani` com `sudo` no Live e `kurani-bootcheck` (`KURANI_BOOT_OK` no console serial).

### SysVinit no lugar do systemd

| Com systemd seria | No Kurani |
| :--- | :--- |
| `systemctl start sddm` | `/etc/init.d/sddm start` |
| `systemctl enable zramswap` | `update-rc.d zramswap defaults` |
| `systemctl status NetworkManager` | `/etc/init.d/network-manager status` |
| `journalctl -xe` | `tail -f /var/log/syslog` ou `dmesg` |
| `systemd-resolved` | NetworkManager cuida de `/etc/resolv.conf` |
| `logind` | `elogind` |
| `udev` | `eudev` |
| `systemctl poweroff` | `poweroff` |

---

## Hardware, compatibilidade e avisos

- **Memória e boot:** `zram` (`zstd`, 50% RAM), `vm.swappiness=150`, `vm.page-cluster=0`, `vm.vfs_cache_pressure=50`, `vm.dirty_ratio=20`, `vm.watermark_boost_factor=0`, `kernel.sched_autogroup_enabled=1`, `nowatchdog` e `zswap.enabled=0`.
- **Vídeo e entrada:** Intel, `amdgpu`, `radeon`, `nouveau`, `vesa`; `libinput` (atuais/MacBooks) e `synaptics` (touchpads antigos).
- **Drivers:** NVIDIA pelo `excalibur-backports` (fallback na base); Broadcom com `firmware-brcm80211` no Live e `broadcom-sta-dkms` 6.30.223.271-33 (validar integridade/espelho ao baixar do pool do Debian 13).
- **MacBooks:** Intel/antigos com `brcmfmac`/DKMS; modelos com chip T2 exigem firmware extraído do macOS (não incluído); Apple Silicon não é alvo nativo do ISO `amd64`.
- **Senhas:** sem mínimo ou máximo por padrão — evite senhas fracas em máquinas expostas à rede, SSH ou multiusuário.

---

## Build, verificação e créditos

```bash
sudo apt-get install -y ca-certificates curl wget xz-utils gpgv dpkg-dev \
    xorriso squashfs-tools zstd mtools dosfstools grub-pc-bin grub-efi-amd64-bin fdisk parted
sudo make build
make verify
