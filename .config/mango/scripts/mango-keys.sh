#!/bin/sh

# Lista os atalhos de teclado de ~/.config/mango/bind.toml para busca no rofi.
awk '
    /^\[/ { inbind = ($0 ~ /^\[bind\./) }
    inbind && /^"/ {
        line = $0
        sub(/^"/, "", line)
        sub(/"[[:space:]]*=[[:space:]]*"/, "  ->  ", line)
        sub(/"[[:space:]]*$/, "", line)
        print line
    }
' "$HOME/.config/mango/bind.toml" |\
 rofi -dmenu -i -no-sort -only-match -lines 30 -p " Buscar :> "
