# Solução de problemas

## Recuperação do Kurani (`kurani-rescue`)

Abra pela Central Kurani (Diagnóstico > **Recuperação do Kurani**), pelo ícone na Área de Trabalho ou com `kurani-rescue`. A janela tem categorias, busca e cartões que indicam o que já está instalado. Para começar, use **Triagem** (sem internet, sistema lento, disco cheio, tela preta, sem som, impressora, temperatura). Para anexar dados a um chamado, use **Pacote de diagnóstico**, com a opção de anonimizar hostname, usuários, IP e MAC. Sem interface gráfica: `kurani-rescue --text` lista as ações, `--dry-run` mostra os comandos, `--diagnostico` gera o `.tar.gz` em `~/Documentos` (ou `--saida DIR`) e `--relatorio` resume o sistema. Ações que apagam dados (GParted, TestDisk, fsck, clonagem com ddrescue, reset do Plasma) pedem confirmação e rodam no Konsole.

## Dois kernels no GRUB e rollback com Btrfs/Timeshift

O Kurani instala o kernel atual do `excalibur-backports` e mantém o kernel LTS 6.12 da base. O `update-grub` gera uma entrada para cada kernel; se o kernel novo falhar, escolha o LTS no menu do GRUB. Para regenerar o menu, use a ação **Regenerar o GRUB** na Central ou `sudo update-grub`.

Com a raiz em Btrfs (`@` e `@home`), o Kurani já configura o **Timeshift** para snapshots nativos diários (`/etc/cron.d/kurani-backup`), e a ação **Fazer backup agora** na Central cria um ponto na hora. Em disco ext4/xfs, o Timeshift usa o modo RSYNC: o Kurani configura sozinho se houver uma única partição Linux desmontada; se não houver, abra **Backups com Timeshift** e escolha o destino uma vez. Para restaurar, use **Backups com Timeshift** ou o `kurani-rescue`. O `kurani-doctor` informa o sistema de arquivos da raiz e se o backup automático está configurado.

## Migrar da 13.4.1 para a 26.12

| Problema | Motivo provável | O que fazer |
|----------|-----------------|-------------|
| `apt update` dá 404 | A lista ainda aponta para o endereço antigo, com sufixo no caminho | Rode o corrigidor de [repositorio-apt.md](repositorio-apt.md) (`fix-old-repo-url.sh`), corrija conforme [migracao-26.12.md](migracao-26.12.md) ou use a Central > Sistema > Repositório Kurani |
| `kurani-migrate` não existe | Está rodando na 13.4.1 antiga | Atualize primeiro com `sudo apt update && sudo apt full-upgrade -y`; o comando chega no pacote `kurani-magic` 26.12 |
| O sistema ainda mostra 13.4.1 depois de atualizar | O DPkg manteve os arquivos de identidade antigos | Rode `sudo kurani-migrate` de novo; ele aplica `/etc/os-release.dpkg-dist` se existir |
| A tela de login ficou sem fundo | O caminho do `background` não é legível pelo SDDM | `sudo kurani-wallpaper-sync --file /usr/share/wallpapers/Kurani-christian-costa/contents/images/1920x1080.jpg` |

## Desktop, fontes, Konsole e sessão

| Problema | Motivo provável | O que fazer |
|----------|-----------------|-------------|
| Rótulos da Área de Trabalho difíceis de ler em fundo claro | Wallpaper muito claro atrás dos ícones | Escolha um wallpaper com fundo mais escuro em Configurar Área de Trabalho > Papel de parede; o tema Breeze já usa texto branco com sombra e o `plasmarc` tem contraste discreto |
| Texto serrilhado ou tamanhos diferentes entre Qt, GTK e Konsole | Configuração de hinting/DPI divergente ou perfil antigo | Rode `sudo kurani-migrate` (ou `kurani-desktop-sync` no seu usuário) para preencher só as chaves ausentes do `~/.config/kdeglobals` e dos `settings.ini` GTK; depois confira `kurani-doctor --text`, que lê o perfil do usuário ativo |
| Konsole sem margem ou muito brilhante | Perfil antigo do usuário | Em Configurar Perfil do Konsole, escolha **Kurani**; para usuários novos o `konsolerc` já aponta para ele |
| Painel com lançador repetido ou relógio fora do padrão | Perfil antigo do Plasma | O Kurani não traz `appletsrc` customizado; remova o lançador extra pelo próprio Plasma e rode `kurani-doctor --text` |
| Notificações, OSD, bloqueio ou energia falhando | `elogind`, D-Bus ou `pam_elogind` ausente/parado | `/etc/init.d/elogind start`, `/etc/init.d/dbus start`, confira `loginctl` e rode `kurani-doctor --text` |
| Atalho "Instalar Kurani" aparece no sistema instalado | Um upgrade restaurou o arquivo do menu | O `kurani-desktop-sync` roda no login e oculta o item; para aplicar agora rode `kurani-desktop-sync` |

## Programas extras, web, redes e jogos

| Problema | Motivo provável | O que fazer |
|----------|-----------------|-------------|
| O RetroArch não acha jogos ou BIOS | O `kurani-retrogaming` não inclui ROMs nem BIOS | Coloque ROMs e BIOS nas pastas do RetroArch (`~/.config/retroarch/`) ou configure o diretório de ROMs; use a Central > Aplicativos > **Jogos retrô** |
| O Wireshark não lista interfaces para capturar | O usuário não está no grupo `wireshark` | `sudo usermod -aG wireshark $USER`, saia da sessão e entre de novo |
| O Nginx não responde | O serviço SysVinit está parado | `/etc/init.d/nginx start` e `update-rc.d nginx defaults` |
| Falta um programa de web, redes ou multimídia | O metapacote não foi instalado | Central > Aplicativos > **Desenvolvimento web**, **Multimídia** ou **Jogos retrô**; ou Central > Rede > **Redes e infraestrutura** |
| Vídeo sem som ou sem imagem em um app novo | Faltam plugins GStreamer/codecs | Instale `kurani-multimidia` pela Central > Aplicativos > **Multimídia** |

## Wi-Fi Broadcom

| Problema | Motivo provável | O que fazer |
|----------|-----------------|-------------|
| Wi-Fi Broadcom não funciona ou o DKMS falha no Debian 13 | O pacote `broadcom-sta-dkms` do repositório base está quebrado no Debian 13 | Use Central > Hardware > **Wi-Fi Broadcom**: ela baixa e instala `broadcom-sta-dkms_6.30.223.271-33_amd64.deb` do pool oficial (`http://ftp.de.debian.org/debian/pool/non-free/b/broadcom-sta/`), instala os headers/DKMS e regenera o initramfs; depois reinicie. Se a placa for antiga, a ação usa `firmware-b43-installer` como alternativa |

Comando manual (como root):

```bash
curl -fsSL "http://ftp.de.debian.org/debian/pool/non-free/b/broadcom-sta/broadcom-sta-dkms_6.30.223.271-33_amd64.deb" -o /tmp/broadcom-sta-dkms.deb
apt-get update && apt-get install -y firmware-brcm80211 dkms /tmp/broadcom-sta-dkms.deb
update-initramfs -u
```

## Wallpaper do Plasma no SDDM

O comando `kurani-wallpaper-sync` lê o papel de parede atual do Plasma e grava `/usr/share/sddm/themes/breeze/theme.conf.user`, mantendo a logo do Kurani. Também está na Central > Comunidade > Wallpaper do Plasma no SDDM. O novo fundo só aparece na próxima tela de login, porque o SDDM não é reiniciado durante a sessão. Para testar sem alterar nada, use `kurani-wallpaper-sync --dry-run`. Para escolher uma imagem específica, use `kurani-wallpaper-sync --file ~/Imagens/wallpaper.jpg` (JPG, JPEG ou PNG).

## Logs da Central sem erro de permissão

O `kurani-magic` cria `/var/log/kurani/central-kurani.log` com escrita para `root` e para o grupo `adm`. Se o usuário não tiver permissão, o log vai para `~/.local/state/kurani/central-kurani.log` sem mostrar erro.

## Gerar a ISO

| Problema | Motivo provável | O que fazer |
|----------|-----------------|-------------|
| Não baixa o debootstrap ou o keyring | O espelho do Devuan está fora do ar ou bloqueado | Tente de novo com `DEVUAN_MIRROR=http://deb.devuan.org/merged` |
| O debootstrap reclama da chave | Falta `gpgv` no computador | Instale `gpgv` |
| `dpkg -i` dos pacotes locais falha | Algum arquivo entra em conflito com outro pacote | Veja o log da etapa 02. O arquivo deve usar `dpkg-divert` ou sair da lista de pacotes |
| O build para com "systemd foi instalado" | Algum pacote puxou o systemd | Tire esse pacote de `config/packages.list` |
| `grub-mkrescue: unknown mode '-rock'` | A opção `-rock` foi passada ao xorriso | Já corrigido em `03-build-iso.sh` |
| A ISO não inicia em UEFI | Falta `grub-efi-amd64-bin` ou `mtools` | Instale os dois e gere de novo |
| A ISO passa de 2050 MB | Docs ou idiomas não foram limpos, ou entrou um pacote grande | Veja o log da etapa 03 e rode `make clean` |
| Erro "target is busy" ao desmontar | Algum processo está usando o chroot | Rode `make clean` e tente de novo |
| O build ficou preso em um ponto de montagem | Uma execução anterior foi interrompida | `make clean` desmonta tudo e apaga `/tmp/kurani-build` |

## Sistema ao vivo

| Problema | Motivo provável | O que fazer |
|----------|-----------------|-------------|
| Sem internet | O `network-manager` está parado | `/etc/init.d/network-manager start` |
| A tela de login não aparece | O `sddm` está parado | `/etc/init.d/sddm start` e veja `tail -f /var/log/syslog` |
| O login automático não entra no Plasma | A sessão está em Wayland em vez de X11 | Ajuste `Session=` em `/etc/sddm.conf.d/10-kurani.conf` |
| A Central Kurani não abre pelo atalho | O arquivo `.desktop` está sem permissão de execução | `chmod +x ~/Desktop/central-kurani.desktop` |
| O zram não está ativo | O serviço está parado ou o kernel não tem zram | `/etc/init.d/zramswap start` e rode `kurani-doctor --text` |
| Dúvida sobre algum comando ou serviço | | Abra `kurani-help` ou `kurani-doctor` |

## Instalação no disco

| Problema | Motivo provável | O que fazer |
|----------|-----------------|-------------|
| O instalador recusa o disco | Você escolheu o próprio pendrive do sistema ao vivo | Escolha outro disco com `lsblk` |
| O GRUB não foi instalado em UEFI | Falta a partição EFI ou o computador está em modo BIOS | Confira `/sys/firmware/efi` |
| O sistema pede a senha do usuário `kurani` | É o normal | A senha foi definida na instalação |

## Repositório e GitHub Actions

| Problema | Motivo provável | O que fazer |
|----------|-----------------|-------------|
| `NO_PUBKEY` ao recompilar um pacote | A chave do Devuan não foi aplicada na lista de fontes | Já corrigido. O `rebuild-upstream.sh` usa a chave em `config/devuan-archive-keyring.gpg` |
| `is not signed` no `apt update` do CI | Fonte sem `signed-by` ou sem keyring | Confira `config/devuan-archive-keyring.gpg` e a lista gerada |
| `GPG error` ao assinar ou publicar | Falta o segredo `KURANI_GPG_PRIVATE_KEY` ou a chave é outra | Coloque a chave privada que combina com `repo/kurani-archive-keyring.gpg` |
| O job de publicação diz "assinatura inválida" | A chave privada não é a mesma da pública | Troque a chave conforme [ci-cd.md](ci-cd.md) |
| `apt update` reclama da assinatura | A chave pública não está em `/usr/share/keyrings/` | Baixe `kurani-archive-keyring.gpg` ou instale o pacote `kurani-archive-keyring` |
| O `kurani-apt-guard` bloqueou uma instalação | A proteção impediu instalar systemd ou snap, ou remover a base | Leia a mensagem. Se for de propósito, use `KURANI_ALLOW_BREAK=1 apt ...` |
| O apt puxa a versão do repositório Kurani em vez da base | O pin de origem 600 faz isso de propósito | É o comportamento esperado para pacotes do Kurani e versões `+kuraniN` |
| A recompilação demora ou falha no `build-dep` | Dependência grande ou fonte indisponível | Veja `$KURANI_WORK/upstream/<pacote>/build.log` |
| `make verify` diz que não há nenhum `+kuraniN` | O repositório local ainda não tem uma versão recompilada | Rode `make upstream-rebuild PKG=nano` e use `--pool-extra upstream-pool` |

## Comandos úteis

```bash
make verify
bash scripts/verify-repo.sh --no-iso --repo repo-out
kurani-doctor --text
ps -p 1 -o comm=
/etc/init.d/zramswap status
free -h
tail -f /var/log/kurani/central-kurani.log
```
