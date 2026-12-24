# Build da ISO e testes

## Requisitos

- Debian/Ubuntu (ou derivado) em `amd64`, com acesso root.
- Pacotes do host:

```bash
sudo apt-get install -y ca-certificates curl wget xz-utils gpgv dpkg-dev \
    xorriso squashfs-tools zstd mtools dosfstools \
    grub-pc-bin grub-efi-amd64-bin grub-common fdisk parted
# Smoke test em QEMU (opcional): qemu-system-x86
```

- ~10 GB livres em `/tmp` e internet para `deb.devuan.org`.

O `debootstrap` do Devuan e o `devuan-keyring` são baixados e extraídos automaticamente pela etapa 01 em `/tmp/kurani-build/`. A chave do Devuan é copiada temporariamente para `/usr/share/keyrings` e removida ao final da etapa.

## Comandos

```bash
sudo make build          # verify + build completo + check-size
sudo bash scripts/build.sh
make verify              # verify-repo.sh (lint, .deb, políticas, dry-run, ISO se existir)
make check-size          # limite de 2050 MB + sha256sum -c SHA256SUMS
make smoke-iso           # boot em QEMU até KURANI_BOOT_OK (SysVinit)
make clean               # desmonta o chroot e apaga temporários/artefatos
```

### Variáveis

| Variável | Padrão | Descrição |
|----------|--------|-----------|
| `KURANI_WORK` | `/tmp/kurani-build` | Diretório de trabalho (chroot, logs, `pkgs/`) |
| `KURANI_DIST` | `./dist` | Diretório de saída dos artefatos |
| `KURANI_MAX_ISO_MB` | `2050` | Limite rígido de tamanho da ISO (MB decimal); o ISO padrão fica em torno de 1,0–1,1 GB (900+ MB). Extras pesados (LibreOffice Fresh, GIMP, dev) ficam no metapacote `kurani-extras` |
| `KURANI_SQUASH_COMP` | `zstd` | `zstd` ou `xz` (com BCJ x86) |
| `KURANI_ZSTD_LEVEL` | `19` | Nível de compressão zstd |
| `KURANI_SQUASH_BLOCK` | `1M` | Bloco do SquashFS |
| `KURANI_ISO_NAME` | `kurani-amd64.iso` | Nome da ISO |
| `DEVUAN_MIRROR` | `http://deb.devuan.org/merged` | Espelho Devuan |
| `DEVUAN_SUITE` | `excalibur` | Suíte Devuan |

## Etapas

### `scripts/01-debootstrap.sh`

1. Descobre e baixa `debootstrap` e `devuan-keyring` no índice do Excalibur, extrai em `$KURANI_WORK`.
2. Executa `debootstrap --variant=minbase --arch=amd64 --components=main excalibur` (o script do Devuan inclui `devuan-keyring` e `sysvinit-core`).
3. Instala `config/sources.list`, `config/excalibur-backports.list` e `config/apt-preferences`.

### `scripts/02-chroot-setup.sh`

1. Monta `/proc`, `/sys`, `/dev`, `/dev/pts`, `/run` com *trap* que desmonta em ordem inversa (`/dev/pts` antes de `/dev`), com `umount` e `umount -l`.
2. Instala os pacotes de `config/packages.list` com `--no-install-recommends` (Plasma 6, Calamares, recuperação, `fastfetch`, kernel LTS). LibreOffice Fresh, GIMP, Inkscape e o toolchain de desenvolvimento **não** entram no ISO padrão: ficam no metapacote `kurani-extras` do repositório APT.
3. Sobe o **kernel atual** pelo backports (`-t excalibur-backports`) mantendo o **kernel LTS** da base (valida >= 2 kernels em `/boot`).
4. Constrói os `.deb` locais (`make-local-pkgs.sh`) e instala `kurani-base-config`, `kurani-magic` e `kurani-calamares` com `dpkg -i` (glob expandido dentro do chroot), valida `dpkg --audit` e os pacotes `kurani-*`.
5. Verifica o init: aborta se `systemd` existir ou faltar `sysvinit-core`/`live-config-sysvinit`.
6. Locales apenas `pt_BR.UTF-8` e `en_US.UTF-8`; teclado `br`.
7. `update-rc.d`: `network-manager`, `sddm`, `zramswap`, `kurani-bootcheck`, `live-config`, `cron`; remove `networking`.
8. Limpeza (APT, docs, man, locales extras, `machine-id`).

### `scripts/03-build-iso.sh`

1. Recusa rodar com mount ativo no chroot; limpeza final.
2. Gera `packages.manifest` e `backports.policy` (em `dist/` e `/.disk/`).
3. SquashFS com `-comp zstd -Xcompression-level 19`.
4. Kernel/initrd para `/live`; `grub.cfg` com Live normal, `nomodeset` e diagnóstico serial (`console=ttyS0`).
5. ISO híbrida com `grub-mkrescue` + `xorriso` (`-volid KURANI_NEXT`; não passar `-rock`, já embutido).
6. `SHA256SUMS` (ISO + manifest + policy) e verificação de `KURANI_MAX_ISO_MB`.

### `scripts/build.sh`

`set -Eeuo pipefail`; traps em `EXIT`, `INT`, `TERM` e `ERR`; desmontagem segura com até 3 tentativas e `umount -l`; log de cada etapa em `$KURANI_WORK/logs/`.

## Validação (`scripts/verify-repo.sh`)

```bash
bash scripts/verify-repo.sh                 # tudo (inclui smoke da ISO se existir)
bash scripts/verify-repo.sh --no-iso
bash scripts/verify-repo.sh --iso dist/kurani-amd64.iso
bash scripts/verify-repo.sh --no-iso --repo public
```

Seções:

1. **Lint:** `bash -n`, `sh -n` (init scripts e maintainer scripts), `shellcheck` (falha em erros), YAML dos workflows.
2. **Empacotamento:** `DEBIAN/control` (campos e nome), `conffiles` existentes, permissões (executáveis, ícones da Área de Trabalho, maintainer scripts), builds reais com `dpkg-deb` e inspeção (world-writable, caminhos permitidos, executáveis, metadados).
3. **Políticas:** sem `testing/sid`/Debian puro, fontes Excalibur corretas, backports pin 100, sem `trusted=yes`/insecure, sem `curl | sh`, sem `apt-mark hold`, sem `systemctl`, pacotes proibidos fora (`systemd*`, `snapd`, `flatpak`, PIM), `os-release` com `ID=kurani`/`INIT=sysvinit`, `dpkg-divert` presente, sem cópia de `overlay/`, assets visuais presentes (logos no pacote base; wallpapers no extra `kurani-wallpapers`).
4. **Dry-run/smoke local:** `central-kurani --dry-run` (todas as ações, sem `systemctl`), `kurani-magic-cmd --dry-run` (não executa), `kurani-doctor --text`, `init.d/zramswap status`.
5. **ISO:** tamanho <= 2050 MB, ISO híbrida BIOS+UEFI (`xorriso -report_el_torito`), kernel/initrd/squashfs/grub.cfg/manifest/policy, `boot=live` + `username=kurani`, `sha256sum -c SHA256SUMS`.
6. **Repositório APT (`--repo`):** `Release`/`InRelease`/`Release.gpg`, assinatura verificável com `repo/kurani-archive-keyring.gpg`, `Packages(.gz)`, pacotes obrigatórios (inclui `kurani-extras` e rebuild `+kuraniN`, como `fastfetch`), caminhos de `.deb`.

## Smoke de boot em QEMU (`scripts/smoke-iso.sh`)

Extrai kernel e initrd da ISO, boota com `boot=live components username=kurani console=ttyS0,115200n8 nosplash` e espera o serviço SysVinit `kurani-bootcheck` gravar `KURANI_BOOT_OK init=init ...` no serial. Falha em `Kernel panic`, `KURANI_FAIL` ou timeout. Usa KVM quando `/dev/kvm` está disponível.

```bash
bash scripts/smoke-iso.sh dist/kurani-amd64.iso 300
```

## Verificação manual

```bash
sha256sum -c dist/SHA256SUMS
qemu-system-x86_64 -m 2048 -enable-kvm -cdrom dist/kurani-amd64.iso -boot d
# no sistema live:
ps -p 1 -o comm=          # deve mostrar "init"
kurani-doctor --text
```

Gravar em pendrive:

```bash
sudo dd if=dist/kurani-amd64.iso of=/dev/sdX bs=4M status=progress oflag=sync
```
