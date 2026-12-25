# Kurani 26.12

Distribuição Linux brasileira derivada do **Devuan Excalibur** (base Debian 13, **sem systemd**), com **SysVinit**, **KDE Plasma 6** enxuto (padrões do Breeze) e repositório próprio (`kurani`). Pensada para hardware modesto, manutenção transparente e uso diário sem atrito — na linha do espírito do Kurumin.

- **Site:** [floatingskies.github.io/kurani](https://floatingskies.github.io/kurani/)
- **Repositório de programas:** [floatingskies.github.io/kurani/debian](https://floatingskies.github.io/kurani/debian/)
- **Versão:** `26.12` (numeração `YY.MM`: dezembro de 2026); última release: [v26.12.5](https://github.com/floatingskies/kurani/releases/tag/v26.12.5)
- **Migração (13.4.1 → 26.12):** `sudo apt update && sudo apt full-upgrade -y && sudo kurani-migrate` (ou *Central > Sistema > Migrar 13.4.1 para 26.12*). Guia em [docs/migracao-26.12.md](docs/migracao-26.12.md).
- **Instalação antiga com `apt update` 404:** rode `curl -fsSL https://raw.githubusercontent.com/floatingskies/kurani/main/scripts/fix-old-repo-url.sh -o /tmp/fix-old-repo-url.sh && sudo bash /tmp/fix-old-repo-url.sh` (o script troca o endereço antigo com sufixo pelo novo e atualiza os índices).

---

## Por que o Kurani

- **Longevidade de hardware:** funciona em máquinas de 10–15 anos, notebooks modestos, desktops atuais e MacBooks Intel/antigos (com ressalvas de T2 e sem alvo nativo em Apple Silicon).
- **Base limpa e auditável:** `debootstrap` do Devuan Excalibur, `SysVinit`, `elogind`, `eudev`, `dbus`, `polkitd`, sem telemetria, Snap ou Flatpak pré-instalados.
- **Memória sob controle:** `zram` com `zstd` (50% da RAM), `vm.swappiness=150`, `nowatchdog` e `zswap.enabled=0`.
- **PT-BR de fábrica:** idioma, teclado, documentação, Calamares e app **Serviços do Brasil** (bancos, Gov.br, INSS, IRPF, MEI, Correios, WhatsApp Web etc.).
- **Sem senha engessada:** instalador aceita qualquer senha (sem mínimo ou máximo).

---

## O que vem na ISO (`kurani-amd64.iso`, ~1 GB)

- **Desktop:** KDE Plasma 6 (`kde-plasma-desktop --no-install-recommends`, Breeze), KScreen, SDDM, Bluedevil, Powerdevil (DDC/CI e KGAMMA), `plasma-firewall` (UFW), KinFocenter, KMenuEdit, Print Manager/CUPS, Firefox ESR e NetworkManager.
- **Utilitários base:** Dolphin, Konsole (perfil *Kurani Low Contrast*), Kate, Okular, Gwenview, Ark, KCalc, KFind, Spectacle, Monitor do Sistema, KWallet e `kurani-brasil`.
- **Loja:** KDE Discover com PackageKit/APT e AppStream via D-Bus (`fwupd` e Snap ficam fora por desenho; Flatpak é opt-in).
- **Kernels:** dois kernels no GRUB (BIOS e UEFI) — mais recente via *backports* por padrão e LTS `6.12` como reserva.
- **Resgate e diagnóstico:** GParted, TestDisk, PhotoRec, `smartmontools`, `ddrescue`, `partclone`, `fsarchiver`, `memtest86+`, Timeshift e `kurani-rescue`.
- **Áudio e drivers:** PipeWire/WirePlumber/PipeWire-Pulse (`kurani-audio`), firmwares Intel/AMD/MediaTek/Realtek/Atheros/Broadcom e drivers Intel, `amdgpu`, `radeon`, `nouveau` e `vesa`.

---

## Instalação e pós-instalação

1. Grave `kurani-amd64.iso` em pendrive ou DVD com Balena Etcher ou `dd` e dê boot em BIOS ou UEFI.
2. Siga o Calamares (`900x600`, tradução `pt_BR` revisada). Ao finalizar, `calamares-postinstall.sh` remove o `sudo` sem senha do Live, habilita serviços SysVinit, regenera o GRUB e oculta *Instalar Kurani* via `/etc/kurani/installed` e `kurani-desktop-sync`.

### Ferramentas do dia a dia

| Ferramenta | Função |
| :--- | :--- |
| `central-kurani` | Central PyQt6 com categorias, `Ctrl+F`, prévia de comando, `--dry-run` (`KURANI_DRY_RUN=1`), `--text` e log em `/var/log/kurani/central-kurani.log` |
| `kurani-update` / `kurani-updates` | Atualização manual e serviço SysVinit de segurança (`excalibur-security`) com aviso no Plasma (`kurani-update-notify`) |
| `kurani-doctor` | Diagnóstico sanitizado (mascara MAC, IPv4, `/home` e e-mails) com sugestão de correção e confirmação |
| `kurani-wallpaper-sync` | Leva o wallpaper do Plasma para o SDDM Breeze; `kurani-wallpaper-watch` acompanha mudanças no login |
| `kurani-kernels` | Lista/limpa kernels antigos e configura entrada de reserva no GRUB |
| `kurani-impressoras` | Detecção via CUPS/Avahi/SANE e atalhos de configuração |
| `kurani-services` / `kurani-help` | Gestão de `/etc/init.d` e ajuda offline em português |
| `kurani-irpf` | Baixa e instala o IRPF oficial para Linux (Receita Federal) e abre o e-CAC |
| `kurani-certificados` | Certificado digital ICP-Brasil: token A3 (pcscd/OpenSC), A1 (.pfx/.p12), navegadores e ITI |
| Timeshift | Snapshots Btrfs (`@` fora de `@home`) ou RSYNC; agendamento diário às 12:15 (`/etc/cron.d/kurani-backup`) e `kurani-backup-now` |

---

## Pacotes e metapacotes opcionais

Instale pela **Central Kurani** ou via `apt install`:

- **Cotidiano e Brasil:** `kurani-trabalho`, `kurani-financas`, `kurani-cidadao`, `kurani-brasil`, `kurani-certificados` (IRPF e certificado digital ICP-Brasil)
- **Criação e mídia:** `kurani-extras`, `kurani-design`, `kurani-multimidia`, `kurani-wallpapers` (42 imagens, incluindo *Kurani Calma*)
- **Jogos:** `kurani-gaming`, `kurani-retrogaming` (Flatpak/Flathub habilitáveis na Central/Discover)
- **Infra e redes:** `kurani-redes`
- **Desenvolvimento:** `kurani-devel`, `kurani-compiladores`, `kurani-rust`, `kurani-node`, `kurani-go`, `kurani-java`, `kurani-python`, `kurani-web`, `kurani-editores`, `kurani-programacao`
- **Editores externos:** `kurani-vscodium`, `kurani-vscode` (repositórios oficiais configurados pelo `kurani-repo`, sem `.deb` > 100 MB no pool)
- **Sistema e resgate:** `kurani-desktop`, `kurani-rescue`

---

## Repositório, guardrails e SysVinit

- Repositório em `https://floatingskies.github.io/kurani/debian` (prioridade `600`; `excalibur-backports` em `100`).
- `kurani-apt-guard` e `verify-repo.sh` bloqueiam `systemd`, `snapd`, suítes de e-mail/agenda e remoção de itens essenciais (override explícito: `KURANI_ALLOW_BREAK=1`).
- Rebuilds `+kurani1` atuais: `nano` e `fastfetch` (critérios em `upstream/README.md`).

| `systemd` | Kurani (`SysVinit` / Devuan) |
| :--- | :--- |
| `systemctl start sddm` | `/etc/init.d/sddm start` |
| `systemctl enable zramswap` | `update-rc.d zramswap defaults` |
| `systemctl status NetworkManager` | `/etc/init.d/network-manager status` |
| `journalctl -xe` | `tail -f /var/log/syslog` ou `dmesg` |
| `systemd-resolved` | Gerenciado pelo NetworkManager |
| `logind` / `udev` | `elogind` / `eudev` |
| `systemctl poweroff` | `poweroff` |

---

## Build e desenvolvimento

Documentação em [docs/README.md](docs/README.md).

```bash
sudo apt-get install -y ca-certificates curl wget xz-utils gpgv dpkg-dev \
    xorriso squashfs-tools zstd mtools dosfstools grub-pc-bin grub-efi-amd64-bin fdisk parted
sudo make build
make verify
