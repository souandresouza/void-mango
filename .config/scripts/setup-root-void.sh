#!/bin/sh
# =============================================================================
# setup-root-void.sh — passos do ajuste que exigem root (Void + runit)
# =============================================================================
# Rode UMA vez com:  sudo ~/.config/scripts/setup-root-void.sh
#
# O que faz:
#   1. troca o jogo "tesseract" pelo OCR de verdade + dados pt-BR/en
#   2. instala o swaylock (bloqueio de tela)
#   3. configura o greetd + tuigreet para iniciar MangoWM com D-Bus de sessão
#   4. desabilita agetty-tty1 / SDDM (conflito de VT/sessão) e habilita greetd
#
# É idempotente: pode rodar de novo sem problema.
# =============================================================================
set -eu

warn() { printf 'AVISO: %s\n' "$*" >&2; }

wait_for_supervisor() {
    wait_svc="$1"
    wait_tries=0
    until [ -p "/var/service/$wait_svc/supervise/ok" ]; do
        wait_tries=$((wait_tries + 1))
        [ "$wait_tries" -gt 30 ] && return 1
        sleep 0.5
    done
}

resolve_mango_command() {
    MANGO_CMD="mango"
    if command -v xbps-query >/dev/null 2>&1; then
        mango_session="$(xbps-query -f mangowc 2>/dev/null | grep -m1 -o '/[^ ]*/wayland-sessions/[^ ]*\.desktop' || true)"
        if [ -n "$mango_session" ] && [ -r "$mango_session" ]; then
            mango_exec="$(awk -F= '/^Exec=/ { sub(/^Exec=/, ""); print; exit }' "$mango_session")"
            case "$mango_exec" in
                ""|*\"*|*\'*|*\\*|*%*)
                    warn "Exec= inválido em $mango_session; usando 'mango'"
                    ;;
                *)
                    MANGO_CMD="$mango_exec"
                    echo "comando de sessão do mangowc: $MANGO_CMD"
                    ;;
            esac
        fi
    fi
}

detect_other_display_manager() {
    OTHER_DM=""
    for other in gdm lightdm lxdm slim ly xdm; do
        if [ -e "/var/service/$other" ]; then
            OTHER_DM="$other"
            return 0
        fi
    done
}

echo "==> 1/4  pacotes"
# O pacote "tesseract" do Void é um JOGO e instala /usr/bin/tesseract, que
# conflita com o OCR. Remove antes de instalar tesseract-ocr.
if xbps-query -l | grep -q '^ii tesseract-[0-9]'; then
    xbps-remove -Ry tesseract
fi
xbps-install -Sy swaylock greetd tuigreet tesseract-ocr tesseract-ocr-por tesseract-ocr-eng

echo "==> 2/4  config do greetd + tuigreet"
# Sem dbus-run-session o mango sobe sem barramento de sessão e
# mako/portais/polkit/Thunar não funcionam. O greetd inicia a sessão do
# usuário diretamente (sem .desktop nem display manager X11).
detect_other_display_manager
resolve_mango_command
if [ -n "$OTHER_DM" ]; then
    warn "$OTHER_DM está habilitado e disputa o seat; greetd não foi configurado."
    warn "Desabilite com: sudo rm -f /var/service/$OTHER_DM  e rode este script de novo."
else
    mkdir -p /etc/greetd /etc/sv/agetty-tty1
    if [ -f /etc/greetd/config.toml ] && [ ! -e /etc/greetd/config.toml.orig ]; then
        cp -p /etc/greetd/config.toml /etc/greetd/config.toml.orig
        echo "backup salvo em /etc/greetd/config.toml.orig"
    fi
    greetd_tmp="$(mktemp)"
    cat > "$greetd_tmp" <<EOF
[terminal]
vt = 1

[default_session]
command = "tuigreet --time --remember --cmd 'dbus-run-session -- $MANGO_CMD'"
user = "_greeter"
EOF
    if cmp -s "$greetd_tmp" /etc/greetd/config.toml; then
        echo "/etc/greetd/config.toml já está atualizado"
    else
        install -m 644 "$greetd_tmp" /etc/greetd/config.toml
    fi
    rm -f "$greetd_tmp"

    # agetty-tty1 usa o mesmo VT 1; SDDM disputa VT/seat com o greetd.
    if [ -e /var/service/agetty-tty1 ]; then
        rm -f /var/service/agetty-tty1
    fi
    : > /etc/sv/agetty-tty1/down
    if [ -e /var/service/sddm ]; then
        rm -f /var/service/sddm
    fi

    echo "==> 3/4  habilita o greetd no runit"
    if [ ! -e /var/service/greetd ]; then
        # O "down" impede o greetd de subir antes do reboot (erro
        # "couldn't create a backend"); é removido assim que o runsv o adota.
        : > /etc/sv/greetd/down
        if ! ln -s /etc/sv/greetd /var/service/greetd; then
            rm -f /etc/sv/greetd/down
            warn "não foi possível habilitar o greetd"
        elif wait_for_supervisor greetd; then
            rm -f /etc/sv/greetd/down
        else
            rm -f /var/service/greetd /etc/sv/greetd/down
            warn "runit não detectou greetd a tempo; link desfeito — rode o script novamente"
        fi
    fi
fi

echo "==> 4/4  conferindo"
sv check dbus >/dev/null 2>&1 || echo "AVISO: serviço dbus não está de pé" >&2
if [ -e /var/service/greetd ]; then
    echo "greetd: habilitado (sobe no próximo boot)"
else
    echo "AVISO: greetd não está habilitado" >&2
fi
command -v tuigreet >/dev/null && echo "tuigreet: $(tuigreet --version 2>&1 | head -1)"
command -v tesseract >/dev/null && tesseract --version 2>&1 | head -1
command -v swaylock >/dev/null && echo "swaylock: $(swaylock --version 2>&1 | head -1)"

echo
echo "Pronto. Reinicie para entrar pelo greetd/tuigreet no VT 1."
echo "Entre com seu usuário e senha; o MangoWM sobe com D-Bus de sessão."
