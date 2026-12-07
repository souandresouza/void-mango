#!/usr/bin/env bash
# Menu de saída/bloqueio. Funciona em mangowm (e em Sway, como fallback).

set -euo pipefail

lock_cmd="$HOME/.config/scripts/lock.sh"

# Opções do fuzzel
conf=(-dmenu -i -no-sort -only-match)
options="🔒  Bloquear
⏸  Suspender
⏏  Sair
🔄  Reiniciar
⏻  Desligar"

sel_option=$(printf '%s\n' "$options" | fuzzel "${conf[@]}" -lines 5 -p "Seleciona uma opção:")

if [[ -n ${sel_option:-} ]]; then
    action=$(echo "$sel_option" | awk '{print $NF}')

    confirm=$(printf '%s\n' "Não - cancelar" "Sim - confirmar" | \
        fuzzel "${conf[@]}" -lines 2 -p "Confirmar $action ?" | awk '{print $1}')

    if [[ ${confirm:-} == "Sim" ]]; then
        case $action in
            "Bloquear")
                "$lock_cmd"
                ;;
            "Suspender")
                loginctl suspend
                ;;
            "Sair")
                # Encerra o compositor atual de forma limpa.
                if command -v mmsg >/dev/null 2>&1 && pgrep -x mango >/dev/null 2>&1; then
                    mmsg dispatch quit
                elif [[ -n ${SWAYSOCK:-} ]]; then
                    swaymsg exit
                else
                    loginctl terminate-session "${XDG_SESSION_ID:-}"
                fi
                ;;
            "Reiniciar")
                loginctl reboot
                ;;
            "Desligar")
                loginctl poweroff
                ;;
        esac
    fi
fi

exit 0
