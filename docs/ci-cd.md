# Integração contínua (GitHub Actions)

## `.github/workflows/build-iso.yml`

Roda quando há envio para a branch `main` ou para tags `v*`, quando um pull request muda `config`, `packaging`, `scripts`, `Makefile` ou o próprio workflow, e também quando você inicia à mão.

Tarefas:

1. **verify:** instala shellcheck, Python YAML e dpkg-dev, e roda `scripts/verify-repo.sh --no-iso`.
2. **build-iso:** instala as ferramentas de build, gera a ISO com limite de 2050 MB, confere o tamanho e `SHA256SUMS`, roda `verify-repo.sh --iso` e guarda a ISO, `SHA256SUMS`, `packages.manifest`, `backports.policy` e os logs. Em tags `v*`, cria uma release do GitHub com esses arquivos.
3. **smoke-iso:** instala o QEMU, baixa a ISO e inicia até aparecer `KURANI_BOOT_OK`.

## `.github/workflows/migrate-test.yml`

Roda em `push` na `main`, em pull requests que mudam `packaging/`, `scripts/make-local-pkgs.sh`, `scripts/build-repo.sh`, `repo/` ou o próprio workflow, e também manualmente (`workflow_dispatch`).

Um container `debian:trixie` executa `scripts/test-migrate-ci.sh`:

1. extrai do histórico a árvore da base **13.4.1** (commit `d41d335`) e gera os `.deb` 13.4.1;
2. instala `kurani-archive-keyring`, `kurani-repo`, `kurani-base-config`, `kurani-magic`, `kurani-brasil` e `kurani-apt-guard` na versão 13.4.1;
3. gera o repositório local 26.12 com `scripts/build-repo.sh` e aponta o APT para ele (repositório local do container de teste);
4. roda `kurani-migrate --dry-run` e confere os comandos;
5. roda o `kurani-migrate` de verdade, fazendo o `apt full-upgrade` dos pacotes `kurani-*`, e confere `/etc/os-release` 26.12, versões instaladas, `dpkg-divert`, ausência de `kurani-*` 13.4.1 e os arquivos novos da 26.12.

## `.github/workflows/build-repo.yml`

Roda quando há envio para `main` que muda `packaging`, `repo`, `upstream`, `config`, scripts do repositório ou o workflow, e também manualmente.

Tarefas:

1. **verify:** roda `verify-repo.sh --no-iso`.
2. **upstream:** compila os programas listados em `upstream/rebuild.conf` e guarda os pacotes.
3. **publish:** importa a chave do segredo `KURANI_GPG_PRIVATE_KEY` em um chaveiro GPG temporário e isolado (`$RUNNER_TEMP/kurani-gnupg`, com permissão `700`, exportado em `GNUPGHOME`/`KURANI_GNUPGHOME` e apagado sempre no último passo), gera o repositório assinado com `scripts/build-repo.sh`, valida com `verify-repo.sh --no-iso --repo public` e publica na branch `gh-pages`.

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

A branch `gh-pages` é a pasta publicada pelo GitHub Pages em `/kurani-next/`. A página inicial tem as instruções de uso e links para `kurani.list`, a chave e o `Packages`.

## Rodar à mão

```bash
gh workflow run build-iso.yml -f squash_comp=zstd -f zstd_level=19 --repo floatingskies/kurani-next
gh workflow run build-repo.yml --repo floatingskies/kurani-next
gh workflow run migrate-test.yml --repo floatingskies/kurani-next
gh run list --repo floatingskies/kurani-next
gh run watch <id> --repo floatingskies/kurani-next
```
