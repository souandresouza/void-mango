#!/usr/bin/env bash
# =============================================================================
# maintain.sh -- manutenção do void-mango (pacotes por categoria + rotina XBPS)
# =============================================================================
#
# Uso:
#   ./maintain.sh [opções] <comando> [argumentos]
#
# Comandos:
#   list [nível|categorias...]     Mostra os pacotes selecionados (padrão: required)
#   install [nível|categorias...]  Instala os pacotes com xbps-install (exige root)
#   missing [nível|categorias...]  Mostra pacotes das listas que não estão instalados
#   update                         Atualiza o sistema, remove órfãos e kernels antigos
#   services                       Mostra o estado dos serviços runit habilitados
#   check [flags...]               Valida listas e scripts (repassa flags ao check.sh)
#   help                           Mostra esta ajuda
#
# Dois níveis de instalação (packages/*.txt):
#   required  (padrão)  base, hardware, desktop, audio
#   extras              applications, development, optional (utilitários extras)
#   all                 required + extras
# Também aceita categorias individuais ou separadas por vírgula: base,audio
#
# Opções:
#   -y, --yes    Não perguntar confirmação
#   -h, --help   Ajuda
#
# Exemplos:
#   sudo ./maintain.sh -y install          # obrigatórias
#   sudo ./maintain.sh -y install all      # obrigatórias + opcionais
#   sudo ./maintain.sh install extras      # só opcionais
#   sudo ./maintain.sh install base,audio  # categorias específicas
#   ./maintain.sh missing
#   sudo ./maintain.sh update
# =============================================================================

set -Eeuo pipefail
trap 'printf "[manter] ERRO: linha %d falhou (código %d)\n" "$LINENO" "$?" >&2' ERR

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PACKAGES_DIR="$REPO_DIR/packages"
CATEGORIES=(base hardware desktop audio applications development optional)
REQUIRED=(base hardware desktop audio)
EXTRAS=(applications development optional)
DEFAULT=("${REQUIRED[@]}")

ASSUME_YES=0
COMMAND=""
ARGS=()

log()  { printf '[manter] %s\n' "$*"; }
warn() { printf '[manter] AVISO: %s\n' "$*" >&2; }
err()  { printf '[manter] ERRO: %s\n' "$*" >&2; exit 1; }

usage() {
    sed -n '2,34p' "${BASH_SOURCE[0]}" | sed 's/^#//'
    exit 0
}

confirm() {
    [[ "$ASSUME_YES" -eq 1 ]] && return 0
    local ans
    printf '[manter] %s [S/n] ' "$*"
    read -r ans || ans="s"
    case "$ans" in
        n|N|nao|NAO|Não|no|NO) return 1 ;;
        *) return 0 ;;
    esac
}

require_root() {
    [[ "$(id -u)" -eq 0 ]] || err "rode como root: sudo ./maintain.sh $*"
}

require_xbps() {
    command -v xbps-install >/dev/null 2>&1 || err "xbps-install ausente (este comando roda no Void Linux)"
    command -v xbps-query >/dev/null 2>&1 || err "xbps-query ausente (instale xbps)"
}

contains() {
    local needle="$1" item
    shift
    for item in "$@"; do
        [[ "$item" == "$needle" ]] && return 0
    done
    return 1
}

# Resolve os arquivos de lista efetivos a partir dos argumentos de categoria.
resolve_categories() {
    local -n out="$1"
    shift
    local -a chosen=() parts=()
    local arg part
    if (($# == 0)); then
        chosen=("${DEFAULT[@]}")
    else
        for arg in "$@"; do
            case "$arg" in
                required) chosen+=("${REQUIRED[@]}") ;;
                extras)   chosen+=("${EXTRAS[@]}") ;;
                all)      chosen+=("${CATEGORIES[@]}") ;;
                *)
                    IFS=',' read -r -a parts <<< "$arg"
                    for part in "${parts[@]}"; do
                        if contains "$part" "${CATEGORIES[@]}"; then
                            chosen+=("$part")
                        else
                            err "categoria desconhecida: '$part' (use: ${CATEGORIES[*]}, required, extras, all)"
                        fi
                    done
                    ;;
            esac
        done
    fi
    out=()
    for arg in "${chosen[@]}"; do
        contains "$arg" "${out[@]}" || out+=("$arg")
    done
}

# Lê um arquivo de lista e devolve os pacotes (sem comentários/linhas vazias).
read_packages() {
    local file="$1" line
    [[ -f "$file" ]] || { echo "Lista não encontrada: $file" >&2; return 1; }
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%%#*}"
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        [[ -z "$line" ]] && continue
        printf '%s\n' "$line"
    done < "$file"
}

# Função reutilizável: instala todos os pacotes de um arquivo de lista.
install_packages() {
    local package_file="$1"

    if [[ ! -f "$package_file" ]]; then
        echo "Lista não encontrada: $package_file" >&2
        return 1
    fi

    local packages=()
    local line

    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%%#*}"
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        [[ -z "$line" ]] && continue
        packages+=("$line")
    done < "$package_file"

    if ((${#packages[@]})); then
        xbps-install -S -y "${packages[@]}"
    fi
}

cmd_list() {
    local -a cats
    resolve_categories cats "$@"
    local cat
    for cat in "${cats[@]}"; do
        read_packages "$PACKAGES_DIR/$cat.txt"
    done | LC_ALL=C sort -u
}

cmd_install() {
    require_root "install${ARGS[*]:+ ${ARGS[*]}}"
    require_xbps

    local -a cats
    resolve_categories cats "$@"
    local all_pkgs cat count
    all_pkgs="$(cmd_list "$@")"
    count="$(printf '%s\n' "$all_pkgs" | grep -c . || true)"

    log "categorias: ${cats[*]} ($count pacotes)"
    confirm "Instalar estes pacotes?" || { log "instalação cancelada"; return 0; }

    # Sincroniza o índice e valida TODOS os pacotes antes de alterar o sistema,
    # para não instalar metade da lista e falhar no meio por um nome inválido.
    log "sincronizando índice XBPS e validando pacotes..."
    xbps-install -S
    local -a unavailable=()
    local pkg
    while IFS= read -r pkg; do
        [[ -n "$pkg" ]] || continue
        xbps-query -R "$pkg" >/dev/null 2>&1 || unavailable+=("$pkg")
    done <<< "$all_pkgs"
    if ((${#unavailable[@]})); then
        err "pacotes não encontrados nos repositórios XBPS: ${unavailable[*]}"
    fi

    # No Void, 'tesseract' é um jogo que conflita com o binário do tesseract-ocr.
    if grep -qx 'tesseract-ocr' <<< "$all_pkgs" \
        && grep -q '^ii tesseract-[0-9]' < <(xbps-query -l); then
        log "removendo 'tesseract' (jogo) antes de instalar o OCR"
        xbps-remove -Ry tesseract
    fi

    for cat in "${cats[@]}"; do
        log "instalando $cat.txt"
        install_packages "$PACKAGES_DIR/$cat.txt"
    done
    log "pacotes instalados. Para conferir: ./maintain.sh missing ${cats[*]}"
}

cmd_missing() {
    require_xbps
    local -a cats
    resolve_categories cats "$@"

    local -A installed=()
    local entry name pkgver
    while IFS= read -r entry; do
        read -r _ pkgver _ <<< "$entry"
        name="${pkgver%-*}"
        [[ -n "$name" ]] && installed["$name"]=1
    done < <(xbps-query -l)

    local wanted missing=0
    while IFS= read -r wanted; do
        if [[ -z "${installed[$wanted]:-}" ]]; then
            printf '%s\n' "$wanted"
            missing=$((missing + 1))
        fi
    done < <(cmd_list "$@")

    log "faltam $missing pacote(s) das categorias: ${cats[*]}"
}

cmd_update() {
    require_root "update"
    require_xbps

    if confirm "Atualizar o sistema (xbps-install -Syu)?"; then
        xbps-install -Syu
    fi
    if confirm "Remover órfãos e limpar cache (xbps-remove -Oo)?"; then
        xbps-remove -Oo
    fi
    if command -v vkpurge >/dev/null 2>&1; then
        if confirm "Remover kernels antigos (vkpurge rm all)?"; then
            vkpurge rm all
        fi
    else
        warn "vkpurge não encontrado; pule a limpeza de kernels"
    fi
    if confirm "Reconfigurar pacotes e regenerar initramfs (xbps-reconfigure -fa)?"; then
        xbps-reconfigure -fa
    fi
    log "manutenção concluída"
}

cmd_services() {
    if [[ ! -d /var/service ]] || ! command -v sv >/dev/null 2>&1; then
        warn "runit (/var/service) não encontrado; rode no Void Linux"
        return 0
    fi
    sv status /var/service/*
}

cmd_check() {
    exec bash "$REPO_DIR/check.sh" "$@"
}

while (($#)); do
    case "$1" in
        -y|--yes) ASSUME_YES=1; shift ;;
        -h|--help|help) usage ;;
        -*) err "opção desconhecida: $1 (use --help)" ;;
        *)
            COMMAND="$1"
            shift
            ARGS=("$@")
            break
            ;;
    esac
done

[[ -n "$COMMAND" ]] || usage

case "$COMMAND" in
    list)     cmd_list "${ARGS[@]}" ;;
    install)  cmd_install "${ARGS[@]}" ;;
    missing)  cmd_missing "${ARGS[@]}" ;;
    update)   cmd_update ;;
    services) cmd_services ;;
    check)    cmd_check "${ARGS[@]}" ;;
    *)        err "comando desconhecido: '$COMMAND' (use --help)" ;;
esac
