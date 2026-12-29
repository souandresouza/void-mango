#!/usr/bin/env bash
# =============================================================================
# check.sh -- valida listas de pacotes, sintaxe dos scripts e dependências
# =============================================================================
#
# Uso:
#   ./check.sh               Valida listas de pacotes e sintaxe (sh -n / bash -n)
#   ./check.sh --shellcheck  Também roda shellcheck quando disponível
#   ./check.sh --deps        Verifica os comandos usados pela sessão
#   ./check.sh --all         Listas + sintaxe + shellcheck + dependências

set -u

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PACKAGES_DIR="$REPO_DIR/packages"
EXPECTED_LISTS=(base hardware desktop audio applications development optional)
FAILED=0
USE_SHELLCHECK=0
CHECK_DEPS=0

while (($#)); do
    case "$1" in
        --shellcheck) USE_SHELLCHECK=1 ;;
        --deps)       CHECK_DEPS=1 ;;
        --all)        USE_SHELLCHECK=1; CHECK_DEPS=1 ;;
        --help|-h)
            sed -n '2,9p' "${BASH_SOURCE[0]}" | sed 's/^#//'
            exit 0
            ;;
        *) printf 'Opção desconhecida: %s\n' "$1" >&2; exit 1 ;;
    esac
    shift
done

validate_packages() {
    printf 'Listas de pacotes:\n'
    local -A seen=()
    local rel file line count=0 failed=0
    for rel in "${EXPECTED_LISTS[@]}"; do
        file="$PACKAGES_DIR/$rel.txt"
        if [[ ! -f "$file" ]]; then
            printf '  FALTANDO %s\n' "$file"
            failed=1
            continue
        fi
        count=0
        while IFS= read -r line || [[ -n "$line" ]]; do
            line="${line%%#*}"
            line="${line#"${line%%[![:space:]]*}"}"
            line="${line%"${line##*[![:space:]]}"}"
            [[ -z "$line" ]] && continue
            count=$((count + 1))
            if [[ ! "$line" =~ ^[A-Za-z0-9._+-]+$ ]]; then
                printf '  INVÁLIDO %s: %s\n' "$rel" "$line"
                failed=1
            fi
            if [[ -n "${seen[$line]:-}" ]]; then
                printf '  DUPLICADO %s (%s e %s)\n' "$line" "${seen[$line]}" "$rel"
                failed=1
            else
                seen[$line]="$rel"
            fi
        done < "$file"
        printf '  ok       %-18s %3d pacotes\n' "$rel.txt" "$count"
        if ((count == 0)); then failed=1; fi
    done
    ((failed == 0)) || FAILED=1
}

validate_packages

if [[ "$CHECK_DEPS" -eq 1 ]]; then
    # Comandos exigidos pela sessão (devem estar em packages/*.txt).
    REQUIRED=(
        mmsg waybar mako fuzzel swaybg swayidle swaylock
        grim slurp wl-copy wl-paste cliphist jq wlr-randr rsync notify-send
        kitty wlsunset tuigreet wtype
    )
    # Opcionais (úteis, mas não bloqueiam a sessão).
    OPTIONAL=(wal magick tesseract-ocr)

    printf 'Dependências obrigatórias:\n'
    for cmd in "${REQUIRED[@]}"; do
        if command -v "$cmd" >/dev/null 2>&1; then
            printf '  ok       %s\n' "$cmd"
        else
            printf '  FALTANDO %s\n' "$cmd"
            FAILED=1
        fi
    done

    printf 'Opcionais:\n'
    for cmd in "${OPTIONAL[@]}"; do
        if command -v "$cmd" >/dev/null 2>&1; then
            printf '  ok       %s\n' "$cmd"
        else
            printf '  ausente  %s\n' "$cmd"
        fi
    done
fi

while IFS= read -r -d '' f; do
    if head -1 "$f" | grep -q "/bin/sh"; then
        interpreter="sh"
    else
        interpreter="bash"
    fi

    if ! "$interpreter" -n "$f"; then
        printf 'ERRO (sintaxe): %s\n' "$f"
        FAILED=1
        continue
    fi

    if [[ "$USE_SHELLCHECK" -eq 1 ]] && command -v shellcheck >/dev/null 2>&1; then
        if ! shellcheck "$f"; then
            printf 'ERRO (shellcheck): %s\n' "$f"
            FAILED=1
        fi
    fi
done < <(find "$REPO_DIR" -name "*.sh" -not -path "*/.git/*" -print0 | sort -z)

if [[ "$FAILED" -eq 0 ]]; then
    printf 'OK: scripts válidos.\n'
fi
exit "$FAILED"
