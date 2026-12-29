#!/usr/bin/env bash
# audio-start.sh — garante a stack de áudio (PipeWire) na sessão.
#
# Chamado no exec_once do mango. É idempotente: se o PipeWire já estiver
# rodando, não faz nada. Não depende de systemd (Void usa runit).
# WirePlumber e PipeWire-Pulse são iniciados pelo próprio PipeWire via
# /etc/pipewire/pipewire.conf.d/ (symlinks criados pelo setup-void.sh);
# iniciá-los também aqui causaria dois WirePlumber concorrentes e deixaria
# o áudio sem dispositivos (apenas "Saída de falsa"/auto_null).
set -u

export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

start() {
    local name="$1"
    shift

    pgrep -x "$name" >/dev/null 2>&1 && return 0
    setsid -f "$@" >/dev/null 2>&1 || true
}

start pipewire pipewire

# Espera o socket principal do PipeWire aparecer antes de checar o resto.
for _ in $(seq 1 50); do
    [ -S "$XDG_RUNTIME_DIR/pipewire-0" ] && break
    sleep 0.1
done

# Fallback apenas se o setup-void.sh não tiver criado os symlinks de exec.
PW_CONF_DIRS=("/etc/pipewire/pipewire.conf.d" "${XDG_CONFIG_HOME:-$HOME/.config}/pipewire/pipewire.conf.d")
has_pw_exec() {
    local d f
    for d in "${PW_CONF_DIRS[@]}"; do
        for f in "$d"/*; do
            [ -f "$f" ] || continue
            grep -q "context.exec" "$f" && grep -q "$1" "$f" && return 0
        done
    done
    return 1
}

has_pw_exec wireplumber || start wireplumber wireplumber
has_pw_exec pipewire-pulse || start pipewire-pulse pipewire-pulse

exit 0
