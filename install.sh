#!/usr/bin/env bash
# =============================================================================
# install.sh -- instalador único do void-mango (pacotes + configuração do Void)
# =============================================================================
#
# Uso:
#   sudo ./install.sh [opções]
#   ./install.sh -y              # sobe para root via sudo automaticamente
#
# Dois níveis de instalação:
#   obrigatórias (padrão)  base + hardware + desktop + audio
#   --extras               obrigatórias + aplicações + development + optional
#
# Opções:
#   -y, --yes            Aceita os padrões sem perguntar (instalação não interativa)
#   --extras             Instala também o nível opcional (todas as 7 listas)
#   --packages LISTA     Categorias específicas separadas por vírgula (ex.: base,audio)
#   --user USUARIO       Usuário alvo (padrão: SUDO_USER ou primeiro UID >= 1000)
#   -h, --help           Ajuda
#
# O que faz:
#   1. instala os pacotes das categorias selecionadas via maintain.sh
#   2. configura serviços runit, grupos, sudo, greetd e PipeWire via setup-void.sh
#   3. mostra os próximos passos (deploy.sh / check.sh)
#
# Não copia arquivos para $HOME nem altera ~/.config: os dotfiles são aplicados
# separadamente com ./deploy.sh. Para ajustar opções finas do sistema, rode
# setup-void.sh --help depois.
# =============================================================================

set -Eeuo pipefail
trap 'printf "[void] ERRO: linha %d falhou (código %d)\n" "$LINENO" "$?" >&2' ERR

log()  { printf '[void] %s\n' "$*"; }
warn() { printf '[void] AVISO: %s\n' "$*" >&2; }
err()  { printf '[void] ERRO: %s\n' "$*" >&2; exit 1; }

usage() {
    sed -n '2,28p' "${BASH_SOURCE[0]}" | sed 's/^#//'
    exit 0
}

case "${1:-}" in
    -h|--help|help) usage ;;
esac

[ "$(id -u)" -eq 0 ] || exec sudo bash "$0" "$@"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
YES=0
PKG_ARGS=()
USER_NAME="${SUDO_USER:-}"

while (($#)); do
    case "$1" in
        -y|--yes) YES=1; shift ;;
        --extras) PKG_ARGS=(all); shift ;;
        --packages)
            [[ $# -ge 2 ]] || err "--packages requer uma lista (ex.: base,audio)"
            PKG_ARGS=("$2")
            shift 2
            ;;
        --user)
            [[ $# -ge 2 ]] || err "--user requer um nome de usuário"
            USER_NAME="$2"
            shift 2
            ;;
        -h|--help|help) usage ;;
        *) err "opção desconhecida: $1 (use --help)" ;;
    esac
done

if [[ -z "$USER_NAME" || "$USER_NAME" == "root" ]]; then
    USER_NAME="$(awk -F: '$3>=1000 && $3<65534 && $7 !~ /nologin|false/ {print $1; exit}' /etc/passwd || true)"
fi
[[ -n "$USER_NAME" ]] || err "usuário não detectado; passe: sudo ./install.sh --user seuuser"
id "$USER_NAME" >/dev/null 2>&1 || err "usuário '$USER_NAME' não existe"

# Pré-flight: outro display manager impede o setup-void.sh de configurar o
# greetd. Avisa ANTES de instalar pacotes, sem abortar (o SDDM é removido
# automaticamente pelo setup e não entra nesta lista).
OTHER_DM=""
for dm in gdm lightdm lxdm slim ly xdm; do
    if [[ -e "/var/service/$dm" ]]; then
        OTHER_DM="$dm"
        break
    fi
done
if [[ -n "$OTHER_DM" ]]; then
    warn "'$OTHER_DM' está habilitado e disputa o seat; o greetd não será configurado."
    warn "Para usar greetd: sudo rm -f /var/service/$OTHER_DM  e rode install.sh de novo."
fi

if [[ "$YES" -eq 0 ]]; then
    printf '[void] Instalar void-mango para %s com os padrões? [S/n] ' "$USER_NAME"
    read -r ans || ans="s"
    case "$ans" in
        n|N|nao|NAO|Não|no|NO) log "instalação cancelada"; exit 0 ;;
    esac
fi

log "etapa 1/2: pacotes (${PKG_ARGS[*]:-obrigatórias})"
bash "$SCRIPT_DIR/maintain.sh" -y install "${PKG_ARGS[@]}"

log "etapa 2/2: serviços, grupos, sudo, greetd e PipeWire"
bash "$SCRIPT_DIR/setup-void.sh" --yes --user "$USER_NAME"

cat <<'EOF'

[void] PRONTO. Próximos passos (como seu usuário, dentro do repo):
  ./deploy.sh --generate     # aplica os dotfiles e gera as cores do tema
  ./check.sh --all           # valida scripts, dependências e listas de pacotes
  ./maintain.sh missing      # confere se faltou algum pacote das listas
EOF
