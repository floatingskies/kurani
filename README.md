# Kurani

O Kurani é uma distribuição Linux brasileira, leve e sem complicação, feita para quem quer um computador que funciona sem precisar de hardware novo.

Ele nasce do Devuan Excalibur (base do Debian 13, sem systemd) e usa SysVinit, KDE Plasma 6 enxuto e um repositório de programas próprio, já configurado de fábrica.

Versão atual: **26.12**. Quem está na 13.4.1 atualiza sem reinstalar: veja [docs/migracao-26.12.md](docs/migracao-26.12.md).

## O que você encontra no Kurani

- Um sistema leve, que roda bem em computadores de 10 a 15 anos e em notebooks modestos, e também em notebooks e MacBooks atuais.
- KDE Plasma 6 nos padrões do Breeze, sem temas e efeitos extras pesando na máquina.
- Instalador gráfico simples (Calamares), que particiona o disco, instala o sistema e configura o GRUB para BIOS ou UEFI.
- Dois kernels: o mais recente como padrão, para reconhecer hardware novo, e o 6.12 como opção de reserva no menu de inicialização.
- Tudo em português do Brasil desde o primeiro boot.
- Programas essenciais já instalados: navegador Firefox, Dolphin, Konsole, Kate, Okular, Gwenview, Ark, calculadora, captura de tela, impressão e Bluetooth.
- Loja de aplicativos do KDE (Discover), com PackageKit/APT e catálogo AppStream, para procurar, instalar e atualizar programas com interface gráfica.
- App **Serviços do Brasil** já instalado, com atalhos para Caixa, Banco do Brasil, FGTS, Meu INSS, Bolsa Família, Gov.br, Receita Federal (IRPF), Carteira de Trabalho, CNH, TSE, Correios, MEI, Simples Nacional, eSocial, Consumidor.gov.br e WhatsApp Web.
- Recuperação e diagnóstico: GParted, TestDisk, PhotoRec, smartmontools, ddrescue, Timeshift, memtest86+ e uma central de recuperação.
- Qualquer senha é aceita na instalação. Sem tamanho mínimo obrigatório e sem limite de caracteres.
- Drivers e firmwares para placas de vídeo, Wi-Fi, áudio e microcódigo de processador da Intel e da AMD.
- Compressão de memória (zram) ativada por padrão, para o sistema continuar usável com pouca memória RAM.

## O que dá para instalar depois

Pela Central Kurani, com um clique, você instala o que quiser sem deixar o sistema pesado:

- Para trabalhar: Thunderbird em português, LibreOffice, scanner, acesso remoto, FileZilla, KDE Connect e PDF Arranger (pacote `kurani-trabalho`).
- Para pagar contas e cuidar do dinheiro: HomeBank, GnuCash, KMyMoney, Calc e Java para o IRPF (pacote `kurani-financas`).
- Para documentos e benefícios: app Serviços do Brasil, Chromium e Java (pacote `kurani-cidadao`).
- Programas de escritório, imagem, vídeo e desenvolvimento (pacote `kurani-extras`).
- Programação: VSCodium (`kurani-vscodium`), Visual Studio Code (`kurani-vscode`), compiladores GCC/Clang (`kurani-compiladores`), Rust (`kurani-rust`), Node.js com TypeScript (`kurani-node`), Go (`kurani-go`), Java (`kurani-java`), Python completo (`kurani-python`), editores (`kurani-editores`) e o conjunto completo (`kurani-programacao`). O VSCodium e o VS Code vêm dos repositórios oficiais configurados pelo `kurani-repo`, sem os `.deb` grandes no repositório do Kurani.
- Desenvolvimento web (`kurani-web`): Node.js, PHP 8 + Composer, Nginx, Python (Django/Flask), SQLite e ferramentas de API.
- Redes e infraestrutura (`kurani-redes`): Wireshark, nmap, tcpdump, Ansible, OpenSSH, UFW e diagnósticos de rede.
- Multimídia (`kurani-multimidia`): mpv, VLC, FFmpeg, Audacity, OpenShot, Kdenlive, OBS Studio, HandBrake e yt-dlp.
- Jogos (`kurani-gaming`) e retrogaming (`kurani-retrogaming`): GameMode, MangoHud, Vulkan/Wine e emuladores RetroArch, Mednafen, ScummVM, DOSBox e MAME.
- Flatpak e Flathub, com a aba Flatpak dentro da Loja (Discover) quando você quiser.
- Driver NVIDIA e Wi-Fi Broadcom.
- Codecs de mídia, LibreOffice, TRIM de SSD, wallpapers da comunidade (incluindo a coleção nova) e mais. O pacote `kurani-wallpapers` já vem instalado, com o wallpaper padrão do Kurani e os novos wallpapers no seletor do Plasma.

Também há os metapacotes `kurani-desktop`, `kurani-devel`, `kurani-design`, `kurani-rescue`, `kurani-trabalho`, `kurani-financas`, `kurani-cidadao`, `kurani-compiladores`, `kurani-rust`, `kurani-node`, `kurani-go`, `kurani-java`, `kurani-python`, `kurani-vscodium`, `kurani-vscode`, `kurani-programacao`, `kurani-editores`, `kurani-web`, `kurani-redes`, `kurani-retrogaming`, `kurani-multimidia` e o app `kurani-brasil` no repositório.

## Download e instalação

A imagem `kurani-amd64.iso` inicia no modo Live, direto do pendrive ou DVD, e também instala no disco. Ela funciona em computadores antigos com BIOS e nos atuais com UEFI.

Para gravar em um pendrive, use o Balena Etcher ou o comando `dd`. Depois é só dar boot pelo pendrive e seguir o instalador.

## O sistema depois de instalado

- **Central Kurani:** instale programas, drivers e extras, atualize o sistema e faça reparos.
- **Atualizar o sistema:** um clique na tela de boas-vindas ou o comando `kurani-update`.
- **Atualizações de segurança automáticas:** o serviço SysVinit `kurani-updates` instala sozinho as atualizações de segurança e mostra uma notificação no Plasma quando há outras atualizações disponíveis. Configuração em `/etc/default/kurani-updates`.
- **Backup fácil do sistema:** o Timeshift já vem configurado (snapshots diários no Btrfs; modo RSYNC quando há uma partição de backup) e a Central Kurani tem o botão **Fazer backup agora**. Para restaurar, use **Backups com Timeshift**.
- **Migrar da 13.4.1 para a 26.12:** `sudo kurani-migrate` ou Central > Sistema > Migrar 13.4.1 para 26.12. Atualiza sem reinstalar, garante os wallpapers novos e leva o wallpaper do Plasma para o SDDM.
- **Tela de login com o seu wallpaper:** o `kurani-wallpaper-sync` copia o papel de parede atual do Plasma para o SDDM (tema Breeze), mantendo a logo do Kurani. Isso é automático no login e quando você troca o papel de parede (`kurani-wallpaper-watch`), sem comando nem botão.
- **Diagnóstico com correção:** o `kurani-doctor` mostra o relatório e sugere o comando para cada problema; você confirma antes de executar.
- **Kernels e boot:** na Central, **Kernels e recuperação de boot** lista os kernels, remove versões antigas com segurança e cria uma entrada de reserva no GRUB para o kernel anterior. O GRUB usa o tema minimalista Kurani, com o wallpaper padrão escurecido e destaque dourado.
- **Impressoras e scanners:** na Central, **Impressoras e scanners** detecta impressoras de rede e scanners e reúne Print Manager, painel do CUPS, Simple Scan e a instalação das ferramentas.
- **Ajuda:** tópicos em português sobre o sistema.

O repositório de programas do Kurani já vem configurado. Para atualizar ou consertar, use a Central ou o comando `kurani-update`.

## Para quem quer mexer no projeto

O projeto está em [`docs/`](docs/README.md): propósito, recursos, versões, arquitetura, build da ISO, repositório de pacotes, CI e solução de problemas.

Para gerar a ISO a partir do código:

```bash
sudo apt-get install -y ca-certificates curl wget xz-utils gpgv dpkg-dev \
    xorriso squashfs-tools zstd mtools dosfstools grub-pc-bin grub-efi-amd64-bin fdisk parted
sudo make build
make verify
```

## Licença e créditos

Projeto comunitário inspirado no Kurumin, de Carlos E. Morimoto. Base Devuan GNU+Linux, derivada do Debian. Respeite as licenças dos pacotes distribuídos. Os wallpapers da comunidade vêm do pacote `kurani-wallpapers`, instalado por padrão, com créditos no nome de cada arquivo, incluindo extras do Unsplash sob a Unsplash License.
