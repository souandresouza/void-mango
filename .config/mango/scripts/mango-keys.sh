#!/bin/sh

# Lista os atalhos de ~/.config/mango/bind.toml para busca no fuzzel.
# Mostra seções (bind/mousebind/axisbind) e normaliza o formato "tecla -> ação".
awk '
    /^\[/ {
        section = $0
        gsub(/[\[\]]/, "", section)
        in_section = (section ~ /^(bind\.|mousebind\.|axisbind\.)/)
        next
    }
    in_section && /^"/ {
        line = $0
        sub(/^"/, "", line)
        sub(/"[[:space:]]*=[[:space:]]*"/, "  ->  ", line)
        sub(/"[[:space:]]*$/, "", line)
        if (line != "") print "[" section "]  " line
    }
' "$HOME/.config/mango/bind.toml" | fuzzel --dmenu --no-sort --prompt='Atalhos > ' --lines 30
