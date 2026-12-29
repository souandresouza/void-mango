#!/bin/sh
# Seletor de emoji via fuzzel --dmenu.
# Mostra "emoji  descrição" a partir de ~/.config/mango/emoji-list.txt e
# digita o emoji escolhido na janela ativa com wtype.

set -eu

LIST="$HOME/.config/mango/emoji-list.txt"
[ -f "$LIST" ] || exit 0

chosen=$(fuzzel --dmenu --with-nth='{1}  {2}' --prompt='Emoji > ' \
    --lines 12 < "$LIST") || exit 0
[ -n "$chosen" ] || exit 0

# fuzzel --dmenu devolve a linha completa (emoji<TAB>descrição), ou o texto
# digitado caso nada case; só inserimos quando há um emoji da lista.
emoji=$(printf '%s\n' "$chosen" | cut -f1)
[ -n "$emoji" ] || exit 0
[ "$emoji" != "$chosen" ] || exit 0

wtype -- "$emoji"
