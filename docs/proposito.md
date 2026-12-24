# Propósito do Kurani

## O que é

O Kurani é uma distribuição Linux brasileira, leve e sem systemd. Ela usa o Devuan Excalibur (base do Debian 13) com SysVinit, KDE Plasma 6 enxuto e um repositório de programas próprio.

A ideia é simples: continuar usando os pacotes oficiais do Devuan e do Debian, com atualizações de segurança e programas atuais, e acrescentar por cima o que o Kurani precisa para funcionar bem em português e em máquinas modestas.

Para isso, o Kurani mantém:

- pacotes próprios de identidade, programas de uso diário e proteção do sistema;
- um repositório assinado com esses pacotes;
- algumas versões recompiladas de programas do Devuan com melhorias pequenas, como o nano e o fastfetch.

## Por que Devuan

O Debian 13 depende do systemd. Para ter um sistema sem systemd e com SysVinit, a base certa é o Devuan Excalibur, que usa os mesmos pacotes do Debian 13 sem systemd.

O backports usado é o `excalibur-backports`, que é o backports do Devuan.

## Como o Kurani trabalha

1. Usa apenas fontes oficiais do Devuan, o backports e o repositório próprio assinado. Não mistura testing ou sid e não usa scripts baixados da internet.
2. Toda mudança no sistema vai em pacote `.deb`. Nada é copiado por cima de arquivos do Debian sem registro no dpkg.
3. Mantém o sistema simples de entender: SysVinit, scripts em `/etc/init.d` e comandos que qualquer um pode ver.
4. É leve e não coleta dados. Não tem systemd, snap, flatpak pré-instalado nem programas de e-mail e agenda que ninguém pediu.
5. Cuida de hardware antigo. Usa zram, ajustes de memória e drivers para placas antigas e atuais.
6. Fala português. O sistema já inicia em português do Brasil, com ajuda e tela de boas-vindas no primeiro login.

## O que o Kurani é

- Uma ISO que roda direto do pendrive e também instala no disco, em computadores com BIOS ou UEFI.
- Um repositório de programas no GitHub Pages, assinado com chave própria.
- Pacotes que adicionam a Central Kurani, o instalador configurado, a proteção contra quebras e os ajustes do sistema.
- Um jeito de recompilar programas do Devuan com patches do Kurani.

## O que o Kurani não é

- Não é um fork do Debian. Os programas continuam vindo do Devuan e do Debian.
- Não é rolling release. Ele segue o Excalibur estável e o backports.
- Não tem chave privada dentro do repositório. A chave que assina os pacotes fica guardada no GitHub Actions.

## Para quem é

Para quem quer um Linux de mesa fácil de usar, em português, que funcione bem em computadores antigos e em notebooks modestos, sem systemd e sem coleta de dados.
