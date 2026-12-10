#!/usr/bin/env bash
# brightness.sh — controla o brilho do painel via light (fallback: brightnessctl).
#
# Uso:
#   brightness.sh init    # login: fixa em BRIGHTNESS_INIT (padrão 70%)
#   brightness.sh up      # +10% (ou BRIGHTNESS_STEP)
#   brightness.sh down    # -10%
#   brightness.sh max     # 100%
#   brightness.sh get     # imprime o brilho atual em %
#
# O "init" é chamado no exec_once do mango e só roda uma vez por login; o
# brilho pode ser ajustado normalmente durante a sessão pelas teclas de mídia.
set -u

STEP="${BRIGHTNESS_STEP:-10}"
INIT="${BRIGHTNESS_INIT:-70}"

have_light() { command -v light >/dev/null 2>&1; }
have_brightnessctl() { command -v brightnessctl >/dev/null 2>&1; }

set_pct() {
    if have_light && light -S "$1" >/dev/null 2>&1; then
        return 0
    fi
    have_brightnessctl && brightnessctl -q set "$1%" >/dev/null 2>&1
}

case "${1:-get}" in
    init) set_pct "$INIT" ;;
    up)
        if have_light && light -A "$STEP" >/dev/null 2>&1; then
            :
        else
            have_brightnessctl && brightnessctl -q set "${STEP}%+" >/dev/null 2>&1
        fi
        ;;
    down)
        if have_light && light -U "$STEP" >/dev/null 2>&1; then
            :
        else
            have_brightnessctl && brightnessctl -q set "${STEP}%-" >/dev/null 2>&1
        fi
        ;;
    max) set_pct 100 ;;
    get)
        if have_light; then
            light -G 2>/dev/null | cut -d. -f1
        elif have_brightnessctl; then
            brightnessctl -m 2>/dev/null | cut -d, -f4 | tr -d '%'
        fi
        ;;
    *)
        echo "uso: $0 {init|up|down|max|get}" >&2
        exit 1
        ;;
esac
