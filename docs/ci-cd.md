# Integração contínua (GitHub Actions)

## `.github/workflows/build-iso.yml`

Roda quando há envio para a branch `main` ou para tags `v*`, quando um pull request muda `config`, `packaging`, `scripts`, `Makefile` ou o próprio workflow, e também quando você inicia à mão.

Tarefas:

1. **verify:** instala shellcheck, Python YAML e dpkg-dev, e roda `scripts/verify-repo.sh --no-iso`.
2. **build-iso:** instala as ferramentas de build, gera a ISO com limite de 2050 MB, confere o tamanho e `SHA256SUMS`, roda `verify-repo.sh --iso` e guarda a ISO, `SHA256SUMS`, `packages.manifest`, `backports.policy` e os logs. Em tags `v*`, cria uma release do GitHub com esses arquivos.
3. **smoke-iso:** instala o QEMU, baixa a ISO e inicia até aparecer `KURANI_BOOT_OK`.

## `.github/workflows/build-repo.yml`

Roda quando há envio para `main` que muda `packaging`, `repo`, `upstream`, `config`, scripts do repositório ou o workflow, e também manualmente.

Tarefas:

1. **verify:** roda `verify-repo.sh --no-iso`.
2. **upstream:** compila os programas listados em `upstream/rebuild.conf` e guarda os pacotes.
3. **publish:** importa a chave do segredo `KURANI_GPG_PRIVATE_KEY` em um chaveiro GPG temporário e isolado (`$RUNNER_TEMP/kurani-gnupg`, com permissão `700`, exportado em `GNUPGHOME`/`KURANI_GNUPGHOME` e apagado sempre no último passo), gera o repositório assinado com `scripts/build-repo.sh`, valida com `verify-repo.sh --no-iso --repo public` e publica na branch `gh-pages`. O pool do Kurani não inclui os `.deb` grandes do VSCodium e do VS Code; o `kurani-repo` configura os repositórios oficiais deles e os editores são instalados direto do upstream.

O `verify-repo.sh` também confere os dois workflows YAML, testa o `kurani-apt-guard` (bloqueio de `systemd`/`snapd` e de remoção da base, liberação de pacote normal e `KURANI_ALLOW_BREAK=1`) e, no repositório gerado, valida `Acquire-By-Hash`, `by-hash/SHA256`, `packages.manifest`, `backports.policy`, `SHA256SUMS` e os pinos 600/100.

Se já houver uma publicação em andamento, ela não é cancelada. A próxima espera.

## Segredos

| Segredo | Para que serve |
|---------|----------------|
| `KURANI_GPG_PRIVATE_KEY` | Chave privada que assina `InRelease` e `Release.gpg`. É obrigatória para publicar. |

Não há outro segredo. O `GITHUB_TOKEN`, com permissão de escrita, é usado para publicar a branch `gh-pages` e criar a release.

## Trocar a chave

1. Gere uma nova chave RSA 4096 com o nome `Kurani Archive Signing Key <kurani-archive@users.noreply.github.com>`.
2. Exporte a pública para `repo/kurani-archive-keyring.gpg` e para `packaging/kurani-archive-keyring/usr/share/keyrings/kurani-archive-keyring.gpg`. Aumente a versão no `control` do pacote.
3. Atualize o segredo `KURANI_GPG_PRIVATE_KEY`.
4. Envie para `main`. O workflow gera e assina o repositório de novo e confere com a chave pública nova.

## GitHub Pages

A branch `gh-pages` é a pasta publicada pelo GitHub Pages em `/kurani/`. A página inicial é o site do Kurani, copiado de `website/`. A página do repositório fica em `/kurani/debian/`, com as instruções de uso e links para `kurani.list`, a chave e o `Packages`.

## Rodar à mão

```bash
gh workflow run build-iso.yml -f squash_comp=zstd -f zstd_level=19 --repo floatingskies/kurani
gh workflow run build-repo.yml --repo floatingskies/kurani
gh run list --repo floatingskies/kurani
gh run watch <id> --repo floatingskies/kurani
```
