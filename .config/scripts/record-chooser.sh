#!/usr/bin/env bash
# record-chooser.sh — seletor de fonte do ScreenCast restrito a monitores.
#
# O xdg-desktop-portal-wlr manda no stdin uma linha por fonte disponível
# ("Monitor: ..." e "Window: ..."). Se o usuário grava uma janela, o vídeo sai
# maior que a janela, com ela centralizada e bordas pretas ao redor. Aqui só os
# monitores são listados, então a gravação é sempre do monitor inteiro.
#
# Configurado em ~/.config/xdg-desktop-portal-wlr/config.
set -u

grep '^Monitor: ' | fuzzel --dmenu --no-sort --prompt='Monitor para gravar: '
