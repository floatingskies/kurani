# Versões do Kurani

A versão atual é a **Kurani 13.4.1 - Araçá**.

| Versão | Nome | Status | Novidades |
|--------|------|--------|-----------|
| 13.4.1 | Araçá | Atual | KDE Plasma nos padrões do Breeze, com a logo do Kurani no menu Iniciar e o wallpaper kurani-christian-costa.jpg como padrão do Plasma e do SDDM. Pacote kurani-wallpapers instalado por padrão. Base Devuan Excalibur (Debian 13) com microcódigo de CPU, áudio SOF e impressão. Instalador Calamares. Ajustes para PCs antigos e notebooks atuais. |

## Onde a versão aparece

- `/etc/os-release`, `/etc/lsb-release`, `/etc/issue`, `/etc/issue.net` e `/etc/motd`;
- pacotes do repositório: `Version: 13.4.1`;
- instalador Calamares;
- Central Kurani, Ajuda e tela de boas-vindas;
- `/etc/.disk/info` da ISO.

## Como lançar a próxima versão

1. Atualize `VERSION` com `KURANI_VERSION`, `KURANI_CODENAME` e `KURANI_RELEASE_NAME`.
2. Atualize a marca em `packaging/kurani-base-config`, no branding do Calamares e no campo `Version:` dos arquivos `packaging/*/DEBIAN/control`.
3. Atualize `APP_VERSION` e `RELEASE` em `central-kurani`, `kurani-help` e `kurani-welcome`, e também `scripts/03-build-iso.sh`.
4. Rode `scripts/verify-repo.sh` e atualize a documentação.
