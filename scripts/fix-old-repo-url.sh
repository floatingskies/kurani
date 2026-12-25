#!/usr/bin/env bash
# Kurani - fix-old-repo-url.sh
# Corrige fontes APT que ainda apontam para o endereco antigo do repositorio
# Kurani (com sufixo no caminho, ex.: .../kurani-old/debian) para o endereco
# oficial https://floatingskies.github.io/kurani/debian e atualiza os indices.
#
# Uso:
#   sudo bash fix-old-repo-url.sh [--dry-run] [--no-update]
#   KURANI_REPO_LIST=/caminho/lista bash fix-old-repo-url.sh --no-update
# ---------------------------------------------------------------------------
set -uo pipefail

DRY=0
UPDATE=1
while [ $# -gt 0 ]; do
    case "$1" in
        --dry-run)   DRY=1; shift ;;
        --no-update) UPDATE=0; shift ;;
        -h|--help)   sed -n '2,13p' "$0"; exit 0 ;;
        *) echo "ERRO: opcao desconhecida: $1" >&2; exit 2 ;;
    esac
done

if [ "$DRY" -eq 0 ] && [ "$(id -u)" -ne 0 ] && [ -z "${KURANI_REPO_LIST:-}" ]; then
    echo "ERRO: execute como root (sudo bash $0)." >&2
    exit 1
fi

if [ -n "${KURANI_REPO_LIST:-}" ]; then
    FILES=("$KURANI_REPO_LIST")
else
    FILES=(/etc/apt/sources.list.d/kurani.list)
    for f in /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
        [ -f "$f" ] || continue
        case " ${FILES[*]} " in *" $f "*) continue ;; esac
        FILES+=("$f")
    done
fi

PAT='floatingskies\.github\.io/kurani-.*/debian'
REPL='floatingskies.github.io/kurani/debian'
changed=0

for f in "${FILES[@]}"; do
    [ -f "$f" ] || continue
    if grep -q "$PAT" "$f" 2>/dev/null; then
        if [ "$DRY" -eq 1 ]; then
            echo "corrigiria: $f"
        else
            sed -i "s#$PAT#$REPL#g" "$f"
            echo "corrigido: $f"
        fi
        changed=1
    fi
done

if [ "$DRY" -eq 1 ]; then
    [ "$changed" -eq 0 ] && echo "Nenhuma URL antiga encontrada."
    exit 0
fi
if [ "$changed" -eq 0 ]; then
    echo "Nenhuma URL antiga encontrada."
fi
if [ "$UPDATE" -eq 1 ]; then
    exec apt-get update
fi
exit 0
