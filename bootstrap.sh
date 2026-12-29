#!/bin/sh
# bootstrap.sh — baixa/atualiza este repo e dispara o instalador
# Uso (usuario normal):  sh bootstrap.sh [-y] [--extras]
# So clonar sem rodar:   sh bootstrap.sh --clone-only
#
# Uso em um comando (máquina nova):
#   sh -c "$(curl -fsSL https://raw.githubusercontent.com/souandresouza/void-mango/main/bootstrap.sh)" -s -- -y

set -eu

REPO_URL="https://github.com/souandresouza/void-mango.git"
DEST="${VOID_MANGO_DIR:-$HOME/.void-mango}"
CLONE_ONLY=0
ARGS=""

while [ "$#" -gt 0 ]; do
    case "$1" in
        --clone-only) CLONE_ONLY=1 ;;
        --) ;;  # separador de argumentos de "sh -c '...' -s -- -y"
        *)
            # repassa as demais opções ao install.sh
            if [ -n "$ARGS" ]; then
                ARGS="$ARGS $1"
            else
                ARGS="$1"
            fi
            ;;
    esac
    shift
done

if ! command -v git >/dev/null 2>&1; then
    printf '[void] git nao encontrado; instalando...\n'
    if [ "$(id -u)" -eq 0 ]; then
        xbps-install -S git
    else
        sudo xbps-install -S git
    fi
fi

if [ -d "$DEST/.git" ]; then
    printf '[void] atualizando %s\n' "$DEST"
    (cd "$DEST" && git pull --ff-only)
else
    printf '[void] clonando para %s\n' "$DEST"
    git clone "$REPO_URL" "$DEST"
fi

if [ "$CLONE_ONLY" -eq 1 ]; then
    printf '[void] clonado. Para instalar: sudo sh %s/install.sh\n' "$DEST"
    exit 0
fi

# install.sh (bash) cuida da escalada para root e da detecção do usuário.
# shellcheck disable=SC2086
exec "$DEST/install.sh" $ARGS
