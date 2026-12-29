#!/bin/sh
# setup-void.sh — pós-instalação do Void Linux (runit + MangoWC)
# Rode como root:  sudo sh setup-void.sh [usuario]
# Idempotente: pode rodar quantas vezes quiser.

set -eu

log()  { printf '[void] %s\n' "$*"; }
warn() { printf '[void] AVISO: %s\n' "$*" >&2; }
die()  { printf '[void] ERRO: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "rode como root (sudo sh $0)"

# ---------------------------------------------------------------- usuário
USER_NAME="${1:-${SUDO_USER:-}}"
if [ -z "$USER_NAME" ] || [ "$USER_NAME" = "root" ]; then
    USER_NAME=$(awk -F: '$3>=1000 && $3<65534 && $7 !~ /nologin|false/ {print $1; exit}' /etc/passwd || true)
fi
[ -n "$USER_NAME" ] || die "não consegui detectar o usuário; passe-o: sudo sh $0 seuuser"
id "$USER_NAME" >/dev/null 2>&1 || die "usuário '$USER_NAME' não existe"
USER_HOME=$(getent passwd "$USER_NAME" | cut -d: -f6)
[ -n "$USER_HOME" ] || USER_HOME="/home/$USER_NAME"
log "usuário alvo: $USER_NAME ($USER_HOME)"

# ---------------------------------------------------------------- pacotes
SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
PKG_LIST="$USER_HOME/void_install_pkgs.txt"
if [ ! -f "$PKG_LIST" ] && [ -f "$SCRIPT_DIR/void_install_pkgs.txt" ]; then
    PKG_LIST="$SCRIPT_DIR/void_install_pkgs.txt"
fi
if [ -f "$PKG_LIST" ] && command -v xbps-install >/dev/null 2>&1; then
    printf '[void] Instalar os pacotes de %s? [s/N] ' "$PKG_LIST"
    read -r PKG_CHOICE || PKG_CHOICE="n"
    case "$PKG_CHOICE" in
        s|S|sim|SIM|Sim|yes|y|Y)
            xargs -n 20 xbps-install -S < "$PKG_LIST"
            log "pacotes instalados"
            ;;
        *) log "instalação de pacotes pulada" ;;
    esac
else
    warn "$PKG_LIST não encontrado — pule esta etapa se já instalou os pacotes"
fi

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
printf '[void] Habilitar elogind (recomendado)? [S/n] '
read -r ELOGIND_CHOICE || ELOGIND_CHOICE="s"
case "$ELOGIND_CHOICE" in
    n|N|nao|NAO|Não|no)
        disable_svc elogind
        warn "elogind não habilitado; sem seat manager você precisará configurar XDG_RUNTIME_DIR manualmente (/run/user/\$(id -u), modo 700)"
        ;;
    *)
        enable_svc elogind
        log "elogind habilitado (XDG_RUNTIME_DIR e power management automáticos)"
        ;;
esac

# ---------------------------------------------------------------- serviços do dia a dia
for SVC in NetworkManager bluetoothd cronie tlp zramen iptables; do
    enable_svc "$SVC"
done
if [ -L /var/service/zramen ] && [ ! -f /etc/sv/zramen/conf ]; then
    warn "conf do zramen ausente em /etc/sv/zramen/conf — ajuste antes de rebootar"
fi

printf '[void] Habilitar SDDM (login gráfico)? [s/N] '
read -r SDDM_CHOICE || SDDM_CHOICE="n"
case "$SDDM_CHOICE" in
    s|S|sim|SIM|Sim|yes|y|Y)
        enable_svc sddm
        mkdir -p /usr/share/wayland-sessions /etc/sddm.conf.d /etc/xbps.d
        cat > /usr/share/wayland-sessions/mango.desktop <<'EOF'
[Desktop Entry]
Encoding=UTF-8
Name=Mango
DesktopNames=mango;wlroots
Comment=mango WM
Exec=dbus-run-session -- mango
Icon=mango
Type=Application
EOF
        # O pacote mangowc traz Exec=mango; sem noextract a atualização remove
        # o dbus-run-session e quebra mako/portais/polkit na sessão.
        printf 'noextract=/usr/share/wayland-sessions/mango.desktop\n' \
            > /etc/xbps.d/10-mango-session.conf
        if [ ! -e /etc/sddm.conf.d/10-local.conf ]; then
            cat > /etc/sddm.conf.d/10-local.conf <<'EOF'
[General]
DisplayServer=x11
InputMethod=
Numlock=on

[Theme]
Current=elarun
EOF
        fi
        log "sessão Mango criada (dbus-run-session -- mango) e protegida contra sobrescrita"
        ;;
    *)
        log "SDDM não habilitado (inicie o mango no tty com: dbus-run-session -- mango)"
        ;;
esac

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
    AUDIO_START="$USER_HOME/.config/scripts/audio-start.sh"
    if [ -f "$AUDIO_START" ]; then
        log "autostart do áudio presente: $AUDIO_START (via exec_once do mango)"
    else
        warn "$AUDIO_START não encontrado — aplique os dotfiles com ./deploy.sh"
    fi
    log "teste na sessão com: wpctl status  /  pactl info"
else
    warn "pipewire não está instalado; rode: xbps-install -S pipewire"
fi

# ---------------------------------------------------------------- multilib
if command -v xbps-query >/dev/null 2>&1 && ! xbps-query -R void-repo-multilib >/dev/null 2>&1; then
    printf '[void] Habilitar repos multilib (32-bit, Wine, mesa-vulkan-*-32bit)? [S/n] '
    read -r ML_CHOICE || ML_CHOICE="s"
    case "$ML_CHOICE" in
        n|N|nao|NAO|Não|no) log "multilib não habilitado" ;;
        *) xbps-install -S void-repo-multilib void-repo-multilib-nonfree && log "multilib habilitado" ;;
    esac
fi

# ---------------------------------------------------------------- mkinitcpio (opcional)
if command -v xbps-query >/dev/null 2>&1; then
    printf '[void] Trocar dracut por mkinitcpio? [s/N] ' 
    read -r MK_CHOICE || MK_CHOICE="n"
    case "$MK_CHOICE" in
        s|S|sim|SIM|Sim|yes|y|Y)
            xbps-install -S mkinitcpio
            xbps-alternatives -s mkinitcpio
            for K in $(xbps-query -m 2>/dev/null | grep -E '^linux[0-9.]+-[0-9]' || true); do
                xbps-reconfigure -f "$K" || warn "falha ao reconfigurar $K"
            done
            log "mkinitcpio ativo (conf: /etc/mkinitcpio.conf)"
            ;;
        *) log "dracut mantido como gerador de initramfs" ;;
    esac
fi

log "PRONTO. Faça logout/login para aplicar grupos."
log "Cheque: sv status /var/service/*  |  wpctl status  |  xbps-query -m"
