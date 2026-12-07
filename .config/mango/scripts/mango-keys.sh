#!/bin/sh

# Lista os atalhos de teclado de ~/.config/mango/bind.toml para busca no fuzzel.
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
 fuzzel --dmenu --prompt " Buscar :>   " --match-mode=exact --no-sort --no-icons -l 30 -w 110 # for version >= 1.11.0-1
