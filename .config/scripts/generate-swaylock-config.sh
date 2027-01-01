#!/bin/sh
# Gera ~/.config/swaylock/config usando o wallpaper atual.
#
# Uso:
#   generate-swaylock-config.sh              # detecta o wallpaper automaticamente
#   generate-swaylock-config.sh /caminho/img # usa a imagem informada
#
# Fonte da imagem (ordem de prioridade):
#   1) argumento $1
#   2) variável de ambiente $WALLPAPER
#   3) 1ª linha de ~/.cache/wallpapers/wallpaper_history.txt
#   4) ~/.cache/current_wallpaper.png
#
# Cores: lidas de ~/.cache/wal/colors.css (pywal) quando disponível.
# Se a paleta não existir, a config é gerada/atualizada com a imagem e as
# cores atuais são mantidas.

set -eu

HISTORY_FILE="$HOME/.cache/wallpapers/wallpaper_history.txt"
CURRENT_WALLPAPER="$HOME/.cache/current_wallpaper.png"
COLORS_FILE="$HOME/.cache/wal/colors.css"
SWAYLOCK_FILE="${SWAYLOCK_CONFIG:-$HOME/.config/swaylock/config}"

# --- resolve o wallpaper ---------------------------------------------------
wallpaper="${1:-${WALLPAPER:-}}"
if [ -z "$wallpaper" ] && [ -f "$HISTORY_FILE" ]; then
    wallpaper="$(head -n 1 "$HISTORY_FILE" 2>/dev/null || true)"
fi
if [ -z "$wallpaper" ] || [ ! -f "$wallpaper" ]; then
    wallpaper="$CURRENT_WALLPAPER"
fi

mkdir -p "$(dirname "$SWAYLOCK_FILE")"

# --- base da config (cria se não existir) ----------------------------------
if [ ! -f "$SWAYLOCK_FILE" ]; then
    cat > "$SWAYLOCK_FILE" <<'CFG'
ignore-empty-password
font=Ubuntu
scaling=fill

indicator-radius=100
indicator-thickness=7
indicator-caps-lock

separator-color=00000000

inside-color=00000000
inside-clear-color=ffd20400
inside-caps-lock-color=009ddc00
inside-ver-color=d9d8d800
inside-wrong-color=ee2e2400

line-clear-color=ffd204FF
line-caps-lock-color=009ddcFF
line-ver-color=d9d8d8FF
line-wrong-color=ee2e24FF

text-clear-color=ffd20400
text-ver-color=d9d8d800
text-wrong-color=ee2e2400

caps-lock-key-hl-color=ffd204FF
caps-lock-bs-hl-color=ee2e24FF
disable-caps-lock-text
text-caps-lock-color=009ddc
CFG
fi

set_kv() {
    key="$1"; val="$2"
    if grep -q "^${key}=" "$SWAYLOCK_FILE" 2>/dev/null; then
        sed -i "s|^${key}=.*|${key}=${val}|" "$SWAYLOCK_FILE"
    else
        printf '%s=%s\n' "$key" "$val" >> "$SWAYLOCK_FILE"
    fi
}

# --- imagem ----------------------------------------------------------------
esc_wallpaper=$(printf '%s' "$wallpaper" | sed 's/[|&\\]/\\&/g')
if grep -q '^image=' "$SWAYLOCK_FILE"; then
    sed -i "s|^image=.*|image=$esc_wallpaper|" "$SWAYLOCK_FILE"
else
    # insere logo após 'font=' para manter o cabeçalho legível
    if grep -q '^font=' "$SWAYLOCK_FILE"; then
        sed -i "/^font=/a image=$esc_wallpaper" "$SWAYLOCK_FILE"
    else
        tmp="$SWAYLOCK_FILE.tmp.$$"
        { printf 'image=%s\n' "$wallpaper"; cat "$SWAYLOCK_FILE"; } > "$tmp" && mv "$tmp" "$SWAYLOCK_FILE"
    fi
fi

# --- cores (pywal) ---------------------------------------------------------
if [ ! -f "$COLORS_FILE" ]; then
    echo "swaylock: imagem definida; paleta ausente ($COLORS_FILE), cores mantidas." >&2
    exit 0
fi

extract_color() {
    grep -- "--color$1:" "$COLORS_FILE" | head -1 | awk -F': ' '{print $2}' | tr -d ';# '
}

fg=$(grep -- "--foreground:" "$COLORS_FILE" | head -1 | awk -F': ' '{print $2}' | tr -d ';# ')
c1=$(extract_color 1)
c3=$(extract_color 3)
c6=$(extract_color 6)

# Só aplica se extraiu o essencial.
if [ -z "$fg" ] || [ -z "$c1" ] || [ -z "$c3" ] || [ -z "$c6" ]; then
    echo "swaylock: paleta incompleta, cores mantidas." >&2
    exit 0
fi

set_kv key-hl-color "${c6}"
set_kv ring-color "${c1}D9"
set_kv ring-clear-color "${c6}D9"
set_kv ring-caps-lock-color "${c3}D9"
set_kv ring-ver-color "${c3}D9"
set_kv ring-wrong-color "${c1}D9"
set_kv line-color "${c6}"
set_kv inside-color "00000000"
set_kv text-color "${fg}"
set_kv bs-hl-color "${c1}FF"

echo "swaylock: config atualizada (imagem: $wallpaper)"
