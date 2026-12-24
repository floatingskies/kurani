# Propósito do Kurani

## O que é
O Kurani é uma distribuição Linux brasileira, leve e sem *systemd*. Ela usa o **Devuan Excalibur** (base do Debian 13) com **SysVinit**, **KDE Plasma 6** enxuto e um repositório de programas próprio.

A ideia é simples: continuar usando os pacotes oficiais do Devuan e do Debian, com atualizações de segurança e programas atuais, e acrescentar por cima o que o Kurani precisa para funcionar bem em português e em máquinas modestas.

Para isso, o Kurani mantém:
* pacotes próprios de identidade, programas de uso diário e proteção do sistema;
* um repositório assinado com esses pacotes;
* algumas versões recompiladas de programas do Devuan com melhorias pequenas, como `nano` e `fastfetch`.

## Por que Devuan
O Debian 13 depende do *systemd*. Para ter um sistema sem *systemd* e com SysVinit, a base certa é o Devuan Excalibur, que reúne os pacotes do Debian 13 sem essa dependência.

O *backports* usado é o `excalibur-backports`, o repositório de *backports* do Devuan.

## Como o Kurani trabalha
* **Fontes controladas:** usa apenas fontes oficiais do Devuan, `excalibur-backports` e o repositório próprio assinado. Não mistura `testing` ou `sid` e não depende de scripts baixados da internet.
* **Respeito ao `dpkg`:** toda mudança no sistema vai em pacote `.deb`. Nada é copiado por cima de arquivos do Devuan/Debian sem registro no gerenciador de pacotes.
* **Simplicidade operacional:** mantém SysVinit, scripts em `/etc/init.d` e comandos auditáveis.
* **Enxuto e sem telemetria:** sem *snap*, sem *flatpak* pré-instalado e sem suítes de e-mail ou agenda que ninguém pediu.
* **Longevidade de hardware:** usa `zram`, ajustes de memória e drivers/firmwares para placas antigas e atuais.
* **Português nativo:** inicia em `pt_BR`, com ajuda e tela de boas-vindas no primeiro login.

## O que o Kurani é
* Uma ISO híbrida (BIOS/UEFI) que roda no modo Live e instala no disco.
* Um repositório de programas no GitHub Pages, assinado com chave própria.
* Um conjunto de pacotes que entrega a Central Kurani, o instalador configurado, guardas contra quebras e ajustes do sistema.
* Um fluxo documentado para recompilar pacotes do Devuan com *patches* do Kurani.

## O que o Kurani não é
* Não é um *fork* independente do Debian ou do Devuan: o núcleo continua vindo do upstream.
* Não é *rolling release*: segue o Excalibur estável e o `excalibur-backports`.
* Não expõe chave privada no repositório: a assinatura dos pacotes fica isolada no ambiente de CI do GitHub Actions.

## Para quem é
Para quem quer um desktop Linux direto ao ponto, em português, que rode bem em computadores antigos e notebooks modestos, com SysVinit e sem coleta de dados.
