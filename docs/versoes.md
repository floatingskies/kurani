# Versões do Kurani

A versão atual é a **Kurani 13.4.1 - Araçá** (a base 1.0 foi a fase de
desenvolvimento interno do `kurani-next`).

| Versão | Nome | Status | Destaques |
| --- | --- | --- | --- |
| **13.4.1** | **Araçá** | **Atual** | KDE Plasma vanilla (Breeze) só com a logo no menu Iniciar; wallpapers da comunidade como pacote extra `kurani-wallpapers`; base Devuan Excalibur (Debian 13) com microcódigo, SOF e impressão; Calamares via sudo |

## Onde a versão aparece

- `os-release` / `lsb-release` / `issue` / `issue.net` / `motd`: `Kurani 13.4.1 - Araçá`;
- pacotes `.deb` do repositório: `Version: 13.4.1`;
- instalador Calamares: branding `Kurani 13.4.1 - Araçá` e `show.qml`;
- tema GRUB (`Kurani GNU/Linux 13.4.1 - Araçá`), Central Kurani, Ajuda e boas-vindas;
- `/etc/.disk/info` da ISO.

## Como preparar a próxima versão

1. Atualizar `VERSION`: `KURANI_VERSION`, `KURANI_CODENAME` e `KURANI_RELEASE_NAME`.
2. Atualizar a marca em `packaging/kurani-base-config/{etc/{os-release,lsb-release,issue,issue.net,motd},usr/lib/os-release}`, `packaging/kurani-base-config/boot/grub/themes/kurani/theme.txt`, `packaging/kurani-calamares/etc/calamares/branding/kurani/branding.desc` e `Version:` nos `packaging/*/DEBIAN/control`.
3. Atualizar `APP_VERSION`/`RELEASE` em `central-kurani`, `kurani-help` e `kurani-welcome`, e `scripts/03-build-iso.sh` (`.disk/info`).
4. Atualizar `scripts/verify-repo.sh` e a documentação.
