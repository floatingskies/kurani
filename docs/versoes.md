# Versões do Kurani

A versão atual é a **Kurani 26.12**.

A partir da 26.12 o Kurani usa o ano e o mês no número da versão (estilo Ubuntu e outras distribuições): `26.12` é dezembro de 2026. Não há nome de release: a versão é apenas 26.12.

| Versão | Status | Novidades |
|--------|--------|-----------|
| 26.12 | Atual | Nova numeração por ano e mês. Central Kurani com cartões que não cortam texto, barra lateral sem rolagem desnecessária, rodapé sem repetição e logs sem erro de permissão. Calamares 900x600 com contraste melhor na barra lateral, item ativo reforçado e elogind/dbus ativados na pós-instalação. Desktop com contraste discreto para legendas legíveis, tipografia/hinting/DPI alinhados entre Qt6, GTK3/4 e Konsole, perfil do Konsole de baixo brilho com margem interna, fastfetch compacto e `kurani-doctor` com relatório sanitizado. 47 wallpapers (com os do MIUI 12.5 em alta resolução e recortados para desktop) no seletor nativo do KDE, com um único pacote por imagem (sem duplicatas). O `kurani-rescue` virou uma janela PyQt6 com categorias, busca e 61 ações, mantendo os modos `--text`, `--dry-run`, `--check-scripts`, `--diagnostico`, `--relatorio` e `--version`. `kurani-wallpaper-sync` leva o wallpaper atual do Plasma para a tela de login (SDDM, tema Breeze), sozinho no login e ao trocar o papel de parede pelo `kurani-wallpaper-watch`; `kurani-doctor` sugere e confirma correções; `kurani-kernels` gerencia kernels antigos e entrada de reserva no GRUB; `kurani-impressoras` reúne impressoras e scanners na Central; tema minimalista do GRUB2 com o wallpaper padrão escurecido, letreiro Kurani, fonte DejaVu e destaque dourado, usado também no menu da ISO ao vivo (com `GRUB_GFXMODE`, `GRUB_GFXPAYLOAD_LINUX=keep` e detecção de outros sistemas); `kurani-migrate` atualiza instalações 13.4.1 sem reinstalar e o serviço `kurani-updates` instala atualizações de segurança automaticamente e avisa no Plasma quando há atualizações disponíveis, e o Timeshift já vem configurado com backup diário do sistema e o botão **Fazer backup agora** na Central. Repositório APT com `packages.manifest`, `backports.policy`, `SHA256SUMS`, `Acquire-By-Hash` e assinatura GPG isolada no CI. Metapacotes `kurani-web` (Node, PHP/Composer, Python, Nginx e SQLite), `kurani-redes` (Wireshark, nmap, Ansible, OpenSSH, UFW e outras ferramentas de rede), `kurani-retrogaming` (RetroArch e núcleos libretro, Mednafen, ScummVM, DOSBox e MAME) e `kurani-multimidia` (mpv, VLC, FFmpeg, Audacity, Kdenlive, OBS, HandBrake e mais), com ações na Central. A Central busca em todas as categorias, limpa a busca ao trocar de categoria e mostra **Abrir** nos cartões de ferramentas. VSCodium e VS Code vêm dos repositórios oficiais (repo.vscodium.dev e packages.microsoft.com/repos/code). Logo ASCII nova com 19 linhas e prefixo `$1` para a cor azul-marinho. |
| 13.4.1 | Anterior | KDE Plasma nos padrões do Breeze, com a logo do Kurani no menu Iniciar e o wallpaper kurani-christian-costa.jpg como padrão do Plasma e do SDDM. Pacote kurani-wallpapers instalado por padrão. Base Devuan Excalibur (Debian 13) com microcódigo de CPU, áudio SOF e impressão. Instalador Calamares. Ajustes para PCs antigos e notebooks atuais. |

## Releases da série 26.12

As releases `v26.12.x` mantêm o número de versão `26.12` nos pacotes e trazem os ajustes acumulados desde a primeira publicação da série.

| Release | O que mudou |
|---------|-------------|
| v26.12.6 | `kurani-rescue` reescrito em Python 3 + PyQt6: janela com 8 categorias (Triagem, Discos e arquivos, Sistema e boot, Pacotes e atualizações, Rede e acesso remoto, Usuários e sessão, Backup e clonagem, Suporte T.I), busca, 6 indicadores de estado (sistema, disco, memória, carga, backup e sessão) e 61 ações em cartões que pedem confirmação e rodam no Konsole. Inclui triagens (rede, lentidão, disco, Plasma, áudio, impressora, temperatura), GParted/TestDisk/PhotoRec, `smartctl`, `fsck`, GRUB/initramfs/kernels, serviços SysVinit, APT, Wi-Fi/SSH/firewall, senha e perfil, backup com Timeshift e assistente de rsync, clone com ddrescue, relatório rápido e pacote de diagnóstico com opção de anonimizar. Modos `--text`, `--dry-run`, `--check-scripts`, `--diagnostico [--anonimo] [--saida DIR]`, `--relatorio` e `--version`; atalhos e Central abrem a janela direto. Wallpapers do MIUI 12.5 em alta resolução (3692 px) e recortados para desktop: `Kurani-islands` e `Kurani-matterhorn-2` entram, `Kurani-mountains-1` e `Kurani-stock-1` substituem `Kurani-mountain-miui` e `Kurani-miui-stock-5`; o seletor do KDE fica sem duplicatas (imagens só nos pacotes `Kurani-*`, sem `/usr/share/backgrounds/kurani`), total de 47. `verify-repo.sh` sem falhas. |
| v26.12.5 | Tema do GRUB mais leve: menu sem a caixa de painel atrás de todos os itens (só o item selecionado fica dourado), mais estreito e com mais espaço entre as linhas, barra de contagem menor e alinhada ao menu, frase de apresentação movida para o rodapé. Site do Kurani na página inicial do GitHub Pages (`/kurani/`), com a página do repositório APT em `/kurani/debian/`. Textos em PT-BR no `kurani-doctor`, `kurani-migrate`, `kurani-typography-sync` e perfil do Konsole (`usuário` no lugar de `utilizador`). Ajuda offline cita o site e o repositório, README atualizado e verificação mais estável (sem falhas intermitentes em testes com pipes). |
| v26.12.4 | `kurani-doctor` mais preciso no modo Live e como usuário comum (APT sem root, chaveiro, swap/zram sem avisos repetidos, Timeshift no Live). Central Kurani sem a seção de ferramentas redundante e sem o cartão isolado do LibreOffice. Ícones do Breeze com reservas na Central e no Serviços do Brasil. Catálogo AppStream da Loja (Discover) baixado e preparado no build da ISO, para a Loja listar os aplicativos no Live e no sistema instalado. |
| v26.12.3 | Autologin do SDDM corrigido no modo Live: o `live-config` não grava mais a sessão Wayland inexistente, e o Plasma abre direto na sessão X11. |
| v26.12.2 | IRPF oficial para Linux (`kurani-irpf`, com atalho para o e-CAC) e certificado digital ICP-Brasil (`kurani-certificados`, token A3 com pcscd/OpenSC e certificado A1). |
| v26.12.1 | Melhorias na Central Kurani, na Ajuda, no Recuperação do Kurani e na seleção de pacotes dos metapacotes. |

## Atualizar de 13.4.1 para 26.12

Sistemas 13.4.1 recebem a 26.12 pelo repositório oficial do Kurani, sem reinstalar. O passo a passo completo está em [migracao-26.12.md](migracao-26.12.md).

Resumo:

```bash
sudo apt update
sudo apt full-upgrade -y
sudo kurani-migrate
```

Se o repositório ainda apontar para o endereço antigo (com sufixo no caminho, que dá 404), o `kurani-update` ou o próprio `kurani-migrate` corrigem a lista, ou use a Central > Sistema > Repositório Kurani. Também dá para abrir a Central > Sistema > **Migrar 13.4.1 para 26.12**.

Para o `dpkg`, `26.12` é mais nova que `13.4.1`, então todos os pacotes `kurani-*` sobem de versão e mantêm a prioridade 600 do repositório Kurani. O `kurani-migrate` garante os wallpapers novos, sincroniza o wallpaper do Plasma com o SDDM e confere a versão. Os arquivos de identidade (`/etc/os-release`, `/etc/issue`, `/etc/motd`, `/etc/lsb-release`) pertencem ao pacote `kurani-base-config`; se o DPkg mantiver os antigos, o script aplica os novos (`*.dpkg-dist`).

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
