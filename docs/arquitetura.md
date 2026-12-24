# Arquitetura e pacotes

## Estrutura do repositório

```text
.
├── .github/workflows/
│   ├── build-iso.yml                   # verify, build da ISO, smoke em QEMU, release
│   └── build-repo.yml                  # verify, rebuild upstream, publica APT assinado no Pages
├── config/
│   ├── packages.list                   # lista enxuta de pacotes APT (sem systemd/snap/PIM)
│   ├── sources.list                    # Devuan Excalibur + updates + security + non-free-firmware
│   ├── excalibur-backports.list        # backports (equivalente Devuan do trixie-backports)
│   ├── apt-preferences                 # pinning 100 do backports
│   └── devuan-archive-keyring.gpg      # chave do arquivo Devuan (usada com signed-by nos scripts)
├── packaging/
│   ├── kurani-base-config/             # branding, sysctl, zram SysVinit, skel, logos
│   ├── kurani-magic/                   # Central Kurani, doctor, services, help, welcome, install
│   ├── kurani-archive-keyring/         # chave pública do repositório APT
│   ├── kurani-repo/                    # fonte APT assinada + pin 600
│   └── kurani-apt-guard/               # hook APT anti-quebras
├── repo/
│   ├── kurani-archive-keyring.gpg      # chave pública (privada no secret do GitHub)
│   └── kurani.list                     # linha APT para usuários
├── upstream/
│   ├── rebuild.conf                    # pacote|patches|descrição
│   └── patches/nano/kurani-usability.patch
├── scripts/
│   ├── 01-debootstrap.sh               # baixa debootstrap Devuan, minbase, fontes APT
│   ├── 02-chroot-setup.sh              # pacotes APT, .deb locais via dpkg, locales, update-rc.d, limpeza
│   ├── 03-build-iso.sh                 # limpeza final, SquashFS zstd, manifest, policy, ISO híbrida, SHA256SUMS
│   ├── make-local-pkgs.sh              # constrói os .deb locais a partir de packaging/
│   ├── build.sh                        # orquestrador (root, trap de umount seguro)
│   ├── verify-repo.sh                  # lint, empacotamento, políticas, dry-run, ISO e repo APT
│   ├── smoke-iso.sh                    # boot da ISO em QEMU até o marcador SysVinit
│   ├── build-repo.sh                   # monta e assina o repositório APT
│   └── rebuild-upstream.sh             # recompila upstream com patches (+kuraniN)
├── docs/                               # esta documentação
├── Makefile
└── README.md
```

## Pacotes `.deb` locais

Construídos por `scripts/make-local-pkgs.sh` com `dpkg-deb --root-owner-group`, permissões canônicas e `Installed-Size` calculado. São instalados no chroot com `dpkg -i` e publicados no repositório APT.

### `kurani-base-config`

- `DEBIAN/control`, `conffiles`, `preinst`, `postinst`, `postrm`.
- `/etc/os-release`, `/usr/lib/os-release`, `/etc/issue`, `/etc/issue.net`, `/etc/motd` e `/etc/lsb-release`: **conflito inevitável** com `base-files`. O `preinst` usa `dpkg-divert --package kurani-base-config --divert <arquivo>.debian --rename`; o `postrm` remove o divert e restaura os originais. Nada é sobrescrito em silêncio.
- `/etc/default/grub.d/99-kurani-branding.cfg`: `GRUB_DISTRIBUTOR="Kurani"` (o `postinst` roda `update-grub`).
- `/etc/default/zramswap`, `/etc/init.d/zramswap`, `/etc/init.d/kurani-bootcheck`: zram e marcador de boot; `postinst` habilita com `update-rc.d`.
- `/etc/sysctl.d/99-kurani.conf`, `/etc/sudoers.d/kurani-live` (0440), `/etc/live/config.conf.d/10-kurani.conf`, `/etc/sddm.conf.d/10-kurani.conf`, `/etc/xdg/baloofilerc`, `/etc/flatpak/remotes.d/flathub.flatpakrepo`.
- `/etc/skel/`: `.config/kwinrc`, layout do Plasma, autostart das boas-vindas e ícones da Área de Trabalho.
- `/usr/share/pixmaps/`, `/usr/share/icons/hicolor/{256x256,512x512}/apps/` e `usr/share/icons/Kurani/` (só a logo no menu Iniciar). Wallpapers ficam no pacote opcional `kurani-wallpapers`.

### `kurani-magic`

- `/usr/local/bin/`: `central-kurani` (Python 3 + PyQt6/Qt6), `kurani-magic-cmd`, `kurani-services`, `kurani-doctor`, `kurani-rescue`, `kurani-help`, `kurani-welcome`, `kurani-install`.
- `/usr/share/applications/*.desktop`.
- Depende de `kdialog`, `konsole`, `bash`, `python3`, `python3-pyqt6`, `coreutils`, `apt`; recomenda `polkitd`. `python3-pyqt6` também está em `config/packages.list`.

### `kurani-calamares`

- Depende de `calamares`, `bash`, `rsync`; conflita/substitui `calamares-settings-debian`.
- `/etc/calamares/settings.conf` + módulos (`welcome`, `partition`, `unpackfs`, `mount`, `machineid`, `fstab`, `displaymanager`, `bootloader`, `users`, `packages`, `finished`, `shellprocess@kurani-postinstall`) + branding em `/etc/calamares/branding/kurani/`.
- `/usr/lib/kurani/calamares-postinstall.sh`: limpeza pós-instalação para SysVinit (remove resíduos do live, autologin, sudoers do live, reativa serviços com `update-rc.d`, regenera o GRUB).

### Metapacotes

- `kurani-desktop`, `kurani-devel`, `kurani-design`, `kurani-rescue`: só declaram `Depends`; publicados no repositório APT.

### `kurani-archive-keyring`

- Instala `/usr/share/keyrings/kurani-archive-keyring.gpg` (chave pública do repositório).

### `kurani-repo`

- `/etc/apt/sources.list.d/kurani.list` com `signed-by=/usr/share/keyrings/kurani-archive-keyring.gpg`.
- `/etc/apt/preferences.d/99-kurani-repo`: `Pin: origin floatingskies.github.io`, `Pin-Priority: 600`.

### `kurani-apt-guard`

- `/etc/apt/apt.conf.d/99kurani-guard` (`DPkg::Pre-Install-Pkgs`).
- `/usr/lib/kurani/apt-guard`: bloqueia instalar/atualizar `systemd`, `systemd-sysv`, `systemd-resolved`, `libpam-systemd`, `snapd`, `kde-full`; bloqueia remover/purgar `sysvinit-core`, `initscripts`, `sysv-rc`, `eudev`, `elogind`, `libpam-elogind`, `live-config-sysvinit`, `kurani-base-config`, `kurani-magic`, `kurani-archive-keyring`. Override consciente: `KURANI_ALLOW_BREAK=1`.

## Por que não há `overlay/` copiado por cima

Antigamente um `overlay/` era copiado direto para o chroot. Isso sobrescreve arquivos de pacotes sem registro no dpkg (o erro clássico de derivadas). Hoje:

- todas as customizações pertencem a um pacote;
- o build só copia fontes APT na etapa 01 e instala `.deb` na etapa 02;
- `verify-repo.sh` falha se algum script voltar a copiar `overlay/` para o chroot.

## Contrato Debian/Devuan

- Fontes: apenas `http://deb.devuan.org/merged` (`excalibur`, `excalibur-updates`, `excalibur-security`, `excalibur-backports`). Sem `testing`, `sid`, `unstable` ou mistura com Debian puro.
- Backports: `Pin: release n=excalibur-backports`, `Pin-Priority: 100`.
- `deb-src` só em lista temporária nos scripts (rebuild upstream), com `signed-by` da chave Devuan versionada em `config/`.
- Sem `curl | sh`, sem `apt-mark hold`, sem `trusted=yes` / `AllowInsecure`.
- `verify-repo.sh` valida todos esses pontos no CI.

## Limpeza da imagem

Antes do `mksquashfs` (etapas 02 e 03):

- `apt autoremove --purge`, `apt clean`, listas e caches do APT;
- `/usr/share/doc`: mantém apenas `copyright`;
- remove `man`, `info`, `groff`, `lintian`, completions;
- locales de mensagens: só `pt_BR`, `pt`, `en`, `en_US`, `C`;
- limpa `/tmp`, `/var/tmp`, logs, `machine-id`, `resolv.conf`.

## Artefatos gerados

| Artefato | Onde | Conteúdo |
|----------|------|----------|
| `kurani-amd64.iso` | `dist/` | ISO híbrida BIOS+UEFI |
| `SHA256SUMS` | `dist/` | ISO + `packages.manifest` + `backports.policy` |
| `packages.manifest` | `dist/` e `/.disk/` na ISO | pacotes instalados, versões, arquitetura |
| `backports.policy` | `dist/` e `/.disk/` na ISO | fontes, pinning 100 e regras |
| repositório APT | branch `gh-pages` | `debian/dists/excalibur`, `debian/pool/main`, chave, `kurani.list`, `index.html` |

## Identidade visual

- Marca principal ("K"): ícone `kurani-logo` (pixmaps + hicolor 256/512) e `distributor-logo.png`.
- Tux + Kurani: ícone `kurani-tux` (instalador e boas-vindas).
- Assinatura "Kurani": `kurani-wordmark.png`.
- Wallpaper padrão: `/usr/share/backgrounds/kurani/gato-preto-1.jpeg`.
- 19 wallpapers extras do Unsplash (1920x1080, crédito no nome) no pacote opcional `kurani-wallpapers`.
