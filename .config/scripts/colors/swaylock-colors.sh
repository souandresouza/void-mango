#!/bin/sh
# Gera/atualiza a config do swaylock (imagem + cores) baseada no wallpaper atual.
# Fonte da imagem (ordem): argumento $1, $WALLPAPER, 1ª linha do
# ~/.cache/wallpapers/wallpaper_history.txt, ou ~/.cache/current_wallpaper.png.
# As cores vêm da paleta do pywal (~/.cache/wal/colors.css).

exec "$(dirname "$0")/../generate-swaylock-config.sh" "$@"
