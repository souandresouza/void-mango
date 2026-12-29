#!/bin/sh
# setup-void.sh — pós-instalação do Void Linux (runit + MangoWC)
# Rode como root:  sudo sh setup-void.sh [opções]
# Idempotente: pode rodar quantas vezes quiser.
#
# Uso:
#   sudo sh setup-void.sh [--yes] [--user USUARIO] [--no-elogind]
#                         [--no-greetd] [--no-multilib] [--mkinitcpio]
#
# Os pacotes são instalados separadamente por packages/*.txt via
# ./maintain.sh install (ou ./install.sh, que orquestra tudo).
#
# Sem opções, as perguntas usam os padrões deste setup; --yes aceita os
# padrões sem perguntar e também é usado quando a entrada não é interativa.

set -eu

log()  { printf '[void] %s\n' "$*"; }
warn() { printf '[void] AVISO: %s\n' "$*" >&2; }
die()  { printf '[void] ERRO: %s\n' "$*" >&2; exit 1; }

ASSUME_YES=0
USER_NAME="${SUDO_USER:-}"
ELOGIND="ask"
GREETD="ask"
MULTILIB="ask"
MKINITCPIO="ask"

while [ "$#" -gt 0 ]; do
    case "$1" in
        -y|--yes)      ASSUME_YES=1; shift ;;
        --user)
            [ "$#" -ge 2 ] || die "--user requer um nome de usuário"
            USER_NAME="$2"; shift 2
            ;;
        --no-elogind)  ELOGIND=no; shift ;;
        --no-greetd)   GREETD=no; shift ;;
        --no-multilib) MULTILIB=no; shift ;;
        --mkinitcpio)  MKINITCPIO=yes; shift ;;
        -h|--help)     sed -n '2,15p' "$0" | sed 's/^#//'; exit 0 ;;
        *) die "opção desconhecida: $1 (use --help)" ;;
    esac
done

[ "$(id -u)" -eq 0 ] || die "rode como root (sudo sh $0)"

# Pergunta com padrão; DEV_ASK=yes|no força a resposta sem interação.
ask_default() {
    prompt="$1"
    default="$2"
    if [ "$ASSUME_YES" -eq 1 ] || [ ! -t 0 ]; then
        [ "$default" = yes ]
        return $?
    fi
    if [ "$default" = yes ]; then
        printf '[void] %s [S/n] ' "$prompt"
    else
        printf '[void] %s [s/N] ' "$prompt"
    fi
    read -r choice || choice=""
    case "$choice" in
        s|S|sim|SIM|Sim|y|Y|yes|YES) return 0 ;;
        n|N|nao|NAO|Não|no|NO) return 1 ;;
        *) [ "$default" = yes ] ;;
    esac
}

want() {
    # $1 = DEV_ASK (ask|yes|no), $2 = prompt, $3 = padrão (yes|no)
    case "$1" in
        yes) return 0 ;;
        no)  return 1 ;;
        *)   ask_default "$2" "$3" ;;
    esac
}

# ---------------------------------------------------------------- usuário
if [ -z "$USER_NAME" ] || [ "$USER_NAME" = "root" ]; then
    USER_NAME=$(awk -F: '$3>=1000 && $3<65534 && $7 !~ /nologin|false/ {print $1; exit}' /etc/passwd || true)
fi
[ -n "$USER_NAME" ] || die "não consegui detectar o usuário; passe-o: sudo sh $0 --user seuuser"
id "$USER_NAME" >/dev/null 2>&1 || die "usuário '$USER_NAME' não existe"
USER_HOME=$(getent passwd "$USER_NAME" | cut -d: -f6)
[ -n "$USER_HOME" ] || USER_HOME="/home/$USER_NAME"
log "usuário alvo: $USER_NAME ($USER_HOME)"

# ---------------------------------------------------------------- serviços
enable_svc() {
    if [ -e "/etc/sv/$1" ]; then
        if [ -e "/var/service/$1" ]; then
            log "serviço $1 já habilitado"
        else
            ln -s "/etc/sv/$1" /var/service/ && log "serviço $1 habilitado"
        fi
    else
        warn "/etc/sv/$1 não existe — instale o pacote correspondente"
    fi
}

disable_svc() {
    if [ -L "/var/service/$1" ]; then
        rm -f "/var/service/$1" && log "serviço $1 desabilitado"
    fi
}

# ---------------------------------------------------------------- seat/session
# Padrão deste setup: elogind.
enable_svc dbus
if want "$ELOGIND" "Habilitar elogind (recomendado)?" yes; then
    enable_svc elogind
    log "elogind habilitado (XDG_RUNTIME_DIR e power management automáticos)"
else
    disable_svc elogind
    warn "elogind não habilitado; sem seat manager você precisará configurar XDG_RUNTIME_DIR manualmente (/run/user/\$(id -u), modo 700)"
fi

# ---------------------------------------------------------------- serviços do dia a dia
for SVC in NetworkManager bluetoothd cronie tlp zramen iptables; do
    enable_svc "$SVC"
done
if [ -L /var/service/zramen ] && [ ! -f /etc/sv/zramen/conf ]; then
    warn "conf do zramen ausente em /etc/sv/zramen/conf — ajuste antes de rebootar"
fi

if want "$GREETD" "Habilitar greetd + tuigreet (login Wayland/TUI)?" yes; then
    if [ -L /var/service/sddm ]; then
        rm -f /var/service/sddm && log "SDDM desabilitado (conflita com greetd)"
    fi
    disable_svc agetty-tty1
    mkdir -p /etc/sv/agetty-tty1 /etc/greetd
    : > /etc/sv/agetty-tty1/down   # evita que agetty retome o VT 1
    cat > /etc/greetd/config.toml <<'EOF'
[terminal]
vt = 1

[default_session]
command = "tuigreet --time --remember --cmd 'dbus-run-session -- mango'"
user = "_greeter"
EOF
    enable_svc greetd
    log "greetd + tuigreet configurados (VT 1); reinicie para entrar no login"
else
    log "greetd não habilitado (inicie o mango no tty com: dbus-run-session -- mango)"
fi

# ---------------------------------------------------------------- grupos
log "ajustando grupos de $USER_NAME"
for GRP in wheel audio video input network storage plugdev dialout usbmon cdrom optical scanner kvm; do
    if getent group "$GRP" >/dev/null 2>&1; then
        usermod -aG "$GRP" "$USER_NAME" || warn "falha ao adicionar $USER_NAME em $GRP"
    fi
done
log "grupos aplicados (faça logout/login para valer): $(id -nG "$USER_NAME")"

# ---------------------------------------------------------------- sudo
if ! grep -Rqs '^[[:space:]]*%wheel' /etc/sudoers /etc/sudoers.d 2>/dev/null; then
    SUDO_FILE=/etc/sudoers.d/10-wheel-void
    printf '%%wheel ALL=(ALL:ALL) ALL\n' > "$SUDO_FILE"
    chmod 0440 "$SUDO_FILE"
    if visudo -c >/dev/null 2>&1; then
        log "sudo habilitado para o grupo wheel"
    else
        rm -f "$SUDO_FILE"
        warn "sudoers inválido; arquivo removido — configure com visudo"
    fi
else
    log "sudo para wheel já configurado"
fi

# ---------------------------------------------------------------- PipeWire
if command -v xbps-query >/dev/null 2>&1 && xbps-query -R pipewire >/dev/null 2>&1; then
    PW_DIR=/etc/pipewire/pipewire.conf.d
    mkdir -p "$PW_DIR"
    link_cfg() {
        if [ -e "$1" ]; then
            if [ -e "$2" ]; then
                log "config $(basename "$2") já existe"
            else
                ln -s "$1" "$2" && log "config $(basename "$2") criada"
            fi
        else
            warn "$1 não encontrado (pipewire desatualizado?)"
        fi
    }
    link_cfg /usr/share/examples/wireplumber/10-wireplumber.conf "$PW_DIR/10-wireplumber.conf"
    link_cfg /usr/share/examples/pipewire/20-pipewire-pulse.conf "$PW_DIR/20-pipewire-pulse.conf"

    # No Void (sem systemd) o PipeWire sobe na sessão via exec_once do mango:
    # ~/.config/scripts/audio-start.sh (idempotente; não depende de serviço runit).
    # WirePlumber e pipewire-pulse já são lançados pelo próprio PipeWire através
    # dos symlinks acima; o audio-start.sh não deve iniciá-los novamente.
    AUDIO_START="$USER_HOME/.config/scripts/audio-start.sh"
    if [ -f "$AUDIO_START" ]; then
        log "autostart do áudio presente: $AUDIO_START (via exec_once do mango)"
    else
        warn "$AUDIO_START não encontrado — aplique os dotfiles com ./deploy.sh"
    fi
    log "teste na sessão com: wpctl status  /  pactl info"
else
    warn "pipewire não está instalado; rode: ./maintain.sh install audio"
fi

# ---------------------------------------------------------------- multilib
if command -v xbps-query >/dev/null 2>&1 && ! xbps-query -R void-repo-multilib >/dev/null 2>&1; then
    if want "$MULTILIB" "Habilitar repos multilib (32-bit, Wine, mesa-vulkan-*-32bit)?" yes; then
        xbps-install -S void-repo-multilib void-repo-multilib-nonfree && log "multilib habilitado"
    else
        log "multilib não habilitado"
    fi
fi

# ---------------------------------------------------------------- mkinitcpio (opcional)
if command -v xbps-query >/dev/null 2>&1; then
    if want "$MKINITCPIO" "Trocar dracut por mkinitcpio?" no; then
        xbps-install -S mkinitcpio
        xbps-alternatives -s mkinitcpio
        for K in $(xbps-query -m 2>/dev/null | grep -E '^linux[0-9.]+-[0-9]' || true); do
            xbps-reconfigure -f "$K" || warn "falha ao reconfigurar $K"
        done
        log "mkinitcpio ativo (conf: /etc/mkinitcpio.conf)"
    else
        log "dracut mantido como gerador de initramfs"
    fi
fi

log "PRONTO. Faça logout/login para aplicar grupos."
log "Cheque: sv status /var/service/*  |  wpctl status  |  xbps-query -m"
