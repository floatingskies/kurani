# Gerar a ISO e testar

## O que precisa no computador

- Debian, Ubuntu ou derivado, em `amd64`, com acesso root.
- Cerca de 10 GB livres em `/tmp` e internet para acessar `deb.devuan.org`.
- Pacotes do sistema:

```bash
sudo apt-get install -y ca-certificates curl wget xz-utils gpgv dpkg-dev \
    xorriso squashfs-tools zstd mtools dosfstools \
    grub-pc-bin grub-efi-amd64-bin grub-common fdisk parted
# Opcional, para testar o boot em QEMU:
sudo apt-get install -y qemu-system-x86
```

O build baixa o `debootstrap` do Devuan e o `devuan-keyring` sozinho, na etapa 01, dentro de `/tmp/kurani-build/`.

## Comandos

```bash
sudo make build          # verifica, gera a ISO e confere o tamanho
sudo bash scripts/build.sh
make verify              # lint, pacotes, políticas e testes rápidos
make check-size          # tamanho máximo e SHA256SUMS
make smoke-iso           # inicia a ISO em QEMU até aparecer KURANI_BOOT_OK
make clean               # desmonta e apaga temporários e arquivos gerados
```

## Variáveis

| Variável | Padrão | Para que serve |
|----------|--------|----------------|
| `KURANI_WORK` | `/tmp/kurani-build` | Pasta de trabalho, com o sistema em construção e os logs |
| `KURANI_DIST` | `./dist` | Onde os arquivos finais são gravados |
| `KURANI_MAX_ISO_MB` | `2050` | Tamanho máximo da ISO em MB |
| `KURANI_SQUASH_COMP` | `zstd` | Compressão do SquashFS: `zstd` ou `xz` |
| `KURANI_ZSTD_LEVEL` | `19` | Nível de compressão do zstd |
| `KURANI_SQUASH_BLOCK` | `1M` | Tamanho do bloco do SquashFS |
| `KURANI_ISO_NAME` | `kurani-amd64.iso` | Nome do arquivo da ISO |
| `DEVUAN_MIRROR` | `http://deb.devuan.org/merged` | Espelho do Devuan |
| `DEVUAN_SUITE` | `excalibur` | Versão do Devuan |

A ISO padrão fica perto de 1 GB. Programas pesados como LibreOffice, GIMP e ferramentas de desenvolvimento ficam no pacote `kurani-extras`.

## Etapas do build

### `scripts/01-debootstrap.sh`

1. Baixa o `debootstrap` e o `devuan-keyring` do Excalibur e extrai em `$KURANI_WORK`.
2. Cria o sistema mínimo com `debootstrap --variant=minbase --arch=amd64 --components=main excalibur`.
3. Copia para dentro dele as fontes do Devuan, o backports e o pinning.

### `scripts/02-chroot-setup.sh`

1. Monta `/proc`, `/sys`, `/dev`, `/dev/pts` e `/run`. Se algo falhar, desmonta tudo na ordem inversa.
2. Instala os pacotes de `config/packages.list` com `--no-install-recommends`.
3. Instala o kernel atual vem do backports e mantém o kernel LTS 6.12 da base. O script confere que existem pelo menos dois kernels em `/boot`.
4. Gera os `.deb` locais, instala `kurani-base-config`, `kurani-magic` e `kurani-calamares`, e confere com `dpkg --audit`.
5. Para se o systemd estiver instalado ou se faltar `sysvinit-core` ou `live-config-sysvinit`.
6. Configura os idiomas `pt_BR.UTF-8` e `en_US.UTF-8` e o teclado `br`.
7. Ativa no boot `network-manager`, `sddm`, `zramswap`, `kurani-bootcheck`, `live-config` e `cron`, e remove `networking`.
8. Faz a limpeza final.

### `scripts/03-build-iso.sh`

1. Recusa rodar se ainda houver montagem ativa no sistema em construção. Faz a limpeza final.
2. Gera `packages.manifest` e `backports.policy`.
3. Cria o SquashFS com `zstd -19`.
4. Copia kernel e initrd para `/live` e escreve o `grub.cfg` com a entrada normal, `nomodeset` e diagnóstico pelo console serial.
5. Gera a ISO que inicia em BIOS e UEFI com `grub-mkrescue` e `xorriso`, com o volume `KURANI_NEXT`.
6. Gera `SHA256SUMS` e confere o tamanho máximo.

### `scripts/build.sh`

Roda as três etapas em sequência. Se algo falhar ou for interrompido, desmonta tudo com segurança, tenta até três vezes e usa `umount -l` se precisar. Cada etapa grava um log em `$KURANI_WORK/logs/`.

## Verificação

```bash
bash scripts/verify-repo.sh                 # tudo, incluindo a ISO se existir
bash scripts/verify-repo.sh --no-iso
bash scripts/verify-repo.sh --iso dist/kurani-amd64.iso
bash scripts/verify-repo.sh --no-iso --repo public
```

O que ele confere:

1. **Sintaxe:** `bash -n`, `sh -n`, shellcheck e o YAML dos workflows.
2. **Pacotes:** campos do `DEBIAN/control`, `conffiles`, permissões e a geração real dos `.deb` com `dpkg-deb`.
3. **Regras:** fontes corretas, backports em 100, sem fontes inseguras, sem `curl | sh`, sem `apt-mark hold`, sem `systemctl`, pacotes proibidos fora da lista, `os-release` correto, `dpkg-divert` presente, sem cópia de `overlay/`, arquivos visuais presentes e versão correta.
4. **Testes sem interface:** `central-kurani --dry-run`, `kurani-magic-cmd --dry-run`, `kurani-doctor --text` e `zramswap status`.
5. **ISO:** tamanho, inicialização em BIOS e UEFI, kernel, initrd, SquashFS, `grub.cfg`, manifesto, política e `sha256sum -c`.
6. **Repositório:** assinatura, índices e pacotes obrigatórios.

## Teste de boot em QEMU

O `scripts/smoke-iso.sh` extrai o kernel e o initrd da ISO, inicia em QEMU com `console=ttyS0` e espera o serviço `kurani-bootcheck` escrever `KURANI_BOOT_OK`. Falha se aparecer `Kernel panic` ou se passar do tempo.

```bash
bash scripts/smoke-iso.sh dist/kurani-amd64.iso 300
```

## Teste manual

```bash
sha256sum -c dist/SHA256SUMS
qemu-system-x86_64 -m 2048 -smp 2 -enable-kvm \
  -device virtio-vga,xres=1600,yres=900 \
  -display gtk,zoom-to-fit=on \
  -cdrom dist/kurani-amd64.iso -boot d
# Dentro do sistema ao vivo:
ps -p 1 -o comm=          # deve mostrar init
kurani-doctor --text
```

A tela do guest fica em 1600x900 (16:9), igual à janela do QEMU, com zoom para caber. Assim não sobram barras pretas nas laterais e o papel de parede não aparece cortado ou esticado. Se o computador não tiver KVM, tire `-enable-kvm`.

Para gravar em um pendrive:

```bash
sudo dd if=dist/kurani-amd64.iso of=/dev/sdX bs=4M status=progress oflag=sync
```
