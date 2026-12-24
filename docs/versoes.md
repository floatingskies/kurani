# Versões do Kurani

A versão atual é a **Kurani 26.12**.

A partir da 26.12 o Kurani usa o ano e o mês no número da versão (estilo Ubuntu e outras distribuições): `26.12` é dezembro de 2026. Não há nome de release: a versão é apenas 26.12.

| Versão | Status | Novidades |
|--------|--------|-----------|
| 26.12 | Atual | Nova numeração por ano e mês. Central Kurani com cartões que não cortam texto, barra lateral sem rolagem desnecessária e logs sem erro de permissão. Calamares 900x600 com contraste melhor na barra lateral e elogind ativado na pós-instalação. Desktop com contraste discreto para legendas legíveis, fastfetch sem espaços sobrando e `kurani-doctor` com relatório sanitizado. Repositório APT com `packages.manifest`, `backports.policy`, `SHA256SUMS`, `Acquire-By-Hash` e assinatura GPG isolada no CI. |
| 13.4.1 | Anterior | KDE Plasma nos padrões do Breeze, com a logo do Kurani no menu Iniciar e o wallpaper kurani-christian-costa.jpg como padrão do Plasma e do SDDM. Pacote kurani-wallpapers instalado por padrão. Base Devuan Excalibur (Debian 13) com microcódigo de CPU, áudio SOF e impressão. Instalador Calamares. Ajustes para PCs antigos e notebooks atuais. |

## Atualizar de 13.4.1 para 26.12

Sistemas 13.4.1 recebem a 26.12 pelo repositório oficial do Kurani, sem reinstalar:

```bash
kurani-update
# ou:
sudo apt update && sudo apt full-upgrade
```

Para o `dpkg`, `26.12` é mais nova que `13.4.1`, então todos os pacotes `kurani-*` sobem de versão e mantêm a prioridade 600 do repositório Kurani. Os arquivos de identidade (`/etc/os-release`, `/etc/issue`, `/etc/motd`, `/etc/lsb-release`) pertencem ao pacote `kurani-base-config` e são atualizados pelo APT.

## Onde a versão aparece

- `/etc/os-release`, `/etc/lsb-release`, `/etc/issue`, `/etc/issue.net` e `/etc/motd`;
- pacotes do repositório: `Version: 26.12`;
- instalador Calamares;
- Central Kurani, Ajuda, boas-vindas e Serviços do Brasil;
- `.disk/info` da ISO.

## Como lançar a próxima versão

1. Atualize `VERSION` com `KURANI_VERSION` (ano.mês, ex.: `27.04`), e `KURANI_RELEASE_NAME`.
2. Atualize a marca em `packaging/kurani-base-config`, no branding do Calamares e no campo `Version:` dos arquivos `packaging/*/DEBIAN/control`.
3. Atualize `APP_VERSION` e `RELEASE` em `central-kurani`, `kurani-help`, `kurani-welcome` e `kurani-brasil`, e também `scripts/03-build-iso.sh`.
4. Rode `scripts/verify-repo.sh` e atualize a documentação.
