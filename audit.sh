#!/usr/bin/env bash
# =============================================================================
# audit.sh -- avisa sobre configurações em ~/.config que não estão no backup
# =============================================================================
#
# Uso:
#   ./audit.sh               Lista o que não está em deploy.sh (TARGETS)
#   ./audit.sh --all         Inclui também os itens ignorados por padrão
#   ./audit.sh --help        Ajuda
#
# Somente relata: não copia, não cria nem altera nenhum arquivo.
# A lista gerenciada é lida de deploy.sh (TARGETS), então nunca diverge do backup.
# Para silenciar entradas de runtime/dados locais, use AUDIT_IGNORE="nome1 nome2"
# ou adicione o nome em IGNORE abaixo.
# =============================================================================

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
DEPLOY="$REPO_DIR/deploy.sh"

# Runtime/cache ou arquivos gerados pelo tema/XDG (não são dotfiles para backup).
IGNORE=(
    dconf gtk-3.0 gtk-4.0 xsettingsd mimeapps.list
    pulse user-dirs.dirs user-dirs.locale wal
)

SHOW_ALL=0

usage() { sed -n '2,13p' "${BASH_SOURCE[0]}" | sed 's/^#//'; exit 0; }

while (($#)); do
    case "$1" in
        --all)      SHOW_ALL=1 ;;
        --help|-h)  usage ;;
        *)          printf '[audit.sh] Opção desconhecida: %s (use --help)\n' "$1" >&2; exit 1 ;;
    esac
    shift
done

[[ -f "$DEPLOY" ]] || { printf '[audit.sh] ERRO: deploy.sh não encontrado: %s\n' "$DEPLOY" >&2; exit 1; }

# Lê o bloco TARGETS=(...) de deploy.sh sem executá-lo.
mapfile -t TARGETS < <(
    awk '/^TARGETS=\(/{inside=1; next} inside && /^\)/{exit} inside {print}' "$DEPLOY" |
    tr '[:space:]' '\n' | sed '/^$/d'
)
(( ${#TARGETS[@]} > 0 )) || { printf '[audit.sh] ERRO: TARGETS vazio em %s\n' "$DEPLOY" >&2; exit 1; }

if [[ -n "${AUDIT_IGNORE:-}" ]]; then
    read -r -a EXTRA_IGNORE <<< "$AUDIT_IGNORE"
    IGNORE+=("${EXTRA_IGNORE[@]}")
fi

declare -A managed=() ignored=()
for name in "${TARGETS[@]}"; do managed["$name"]=1; done
for name in "${IGNORE[@]}"; do ignored["$name"]=1; done

[[ -d "$CONFIG_DIR" ]] || { printf '[audit.sh] AVISO: %s não existe\n' "$CONFIG_DIR" >&2; exit 0; }

unmanaged=()
while IFS= read -r -d '' path; do
    name="$(basename -- "$path")"
    [[ -z "${managed[$name]:-}" ]] || continue
    (( SHOW_ALL == 1 )) || [[ -z "${ignored[$name]:-}" ]] || continue
    unmanaged+=("$name")
done < <(find "$CONFIG_DIR" -mindepth 1 -maxdepth 1 -print0 | sort -z)

printf '[audit.sh] Gerenciados pelo deploy.sh (%d): %s\n' "${#TARGETS[@]}" "${TARGETS[*]}"
if (( ${#unmanaged[@]} == 0 )); then
    printf '[audit.sh] OK: nenhuma configuração nova fora do backup.\n'
    exit 0
fi

printf '[audit.sh] AVISO: %d item(ns) em %s não estão no backup (deploy.sh TARGETS):\n' \
    "${#unmanaged[@]}" "$CONFIG_DIR"
for name in "${unmanaged[@]}"; do
    printf '  - %s\n' "$name"
done
printf '[audit.sh] Para incluir, adicione o nome a TARGETS em %s e rode ./deploy.sh --pull.\n' "$DEPLOY"
