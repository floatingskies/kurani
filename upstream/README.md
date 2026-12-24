# Upstream

O Kurani trabalha em cima do upstream, sem reescrever o que já existe:

- **Base:** Devuan Excalibur (Debian 13 Trixie sem systemd), com os pacotes
  oficiais do Devuan/Debian. O backports entra com pin 100 (opt-in).
- **KDE Plasma:** vanilla Breeze, sem temas, paletas, ícones, efeitos ou
  layouts próprios. A única mudança é a logo do Kurani no menu Iniciar
  (tema de ícones `Kurani`, que herda `breeze`).
- **Pacotes recompilados com patch:** `upstream/rebuild.conf` lista o que é
  baixado do fonte do Devuan, recebe patch em `upstream/patches/<pacote>/` e
  vira `<versão>+kurani1` no repositório APT do Kurani.

## Pacotes com patch hoje

| Pacote | Patch | O que muda |
| --- | --- | --- |
| `fastfetch` | `upstream/patches/fastfetch/kurani-logo.patch` | logo ASCII do Kurani (azul-marinho) e suporte a `ID=kurani` |
| `nano` | `upstream/patches/nano/kurani-usability.patch` | padrões amigáveis (número de linha, mouse, softwrap, barra de status) |

## Como adicionar um patch

1. Adicione uma linha em `upstream/rebuild.conf`:
   `pacote|upstream/patches/pacote|descrição|build_deps|extra_src`
2. Crie `upstream/patches/pacote/*.patch` (formato `diff -u`, aplicável com
   `patch -p1` na raiz da fonte).
3. Gere o pacote com `make upstream-rebuild PKG=pacote` (precisa de root) ou
   deixe o CI gerar com `scripts/build-repo.sh` (que chama
   `scripts/rebuild-upstream.sh` para cada linha do `rebuild.conf`).
4. O pacote entra no repositório APT assinado com a versão `+kurani1`.

## Quando voltar para o upstream

Todo rebuild `+kurani1` precisa continuar justificado. Remova o pacote da lista
(`upstream/rebuild.conf` e `upstream/patches/<pacote>/`) quando:

- o patch foi aceito no upstream ou a mudança virou padrão; ou
- a mudança é só configuração de usuário (arquivo em `etc/skel`), sem precisar recompilar; ou
- o patch não aplica mais sem conflito por duas versões seguidas.

Mantenha só patches pequenos e reversíveis. O `nano` precisa apenas de padrões
amigáveis no `nanorc`; o `fastfetch` precisa da logo e de `ID=kurani`.

## Regras

- Não empacote configs do KDE/Plasma no `kurani-base-config`. Ajustes visuais
  do KDE não entram; só a logo no menu e, como extra opcional, o pacote
  `kurani-wallpapers` (comunidade).
- Prefira patch pequeno e reversível em vez de fork.
- Nada de `systemd*`, `snapd`, `flatpak` ou suíte PIM.
