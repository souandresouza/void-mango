#!/usr/bin/env bash
# user-dirs-ptbr.sh — garante nomes pt_BR para as pastas XDG do usuário.
#
# No Void, /usr/bin/xdg-user-dirs-update procura os .mo de tradução em
# /usr/local/share/locale, mas o pacote xdg-user-dirs os instala em
# /usr/share/locale. Por isso o update cai no inglês mesmo com LANG=pt_BR.UTF-8.
# Sem root para corrigir o prefixo do pacote, mantemos user-dirs.dirs e
# user-dirs.locale em pt_BR e criamos as pastas correspondentes.
#
# Chamado no exec_once do mango ANTES de /usr/bin/xdg-user-dirs-update:
# sem --force, o update preserva os caminhos já configurados cujas pastas
# existem (e completa eventuais chaves novas).
set -u

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
DIRS_FILE="$CONFIG_DIR/user-dirs.dirs"
LOCALE_FILE="$CONFIG_DIR/user-dirs.locale"

mkdir -p "$CONFIG_DIR"
printf 'pt_BR' > "$LOCALE_FILE"

if [[ -f "$DIRS_FILE" ]] && grep -Fq 'HOME/Documentos"' "$DIRS_FILE"; then
    :
else
    cat > "$DIRS_FILE" << 'EOF'
# This file is written by xdg-user-dirs-update
# If you want to change or add directories, just edit the line you're
# interested in. All local changes will be retained on the next run.
# Format is XDG_xxx_DIR="$HOME/yyy", where yyy is a shell-escaped
# homedir-relative path, or XDG_xxx_DIR="/yyy", where /yyy is an
# absolute path. No other format is supported.
#
XDG_DESKTOP_DIR="$HOME/Área de trabalho"
XDG_DOWNLOAD_DIR="$HOME/Downloads"
XDG_TEMPLATES_DIR="$HOME/Modelos"
XDG_PUBLICSHARE_DIR="$HOME/Público"
XDG_DOCUMENTS_DIR="$HOME/Documentos"
XDG_MUSIC_DIR="$HOME/Músicas"
XDG_PICTURES_DIR="$HOME/Imagens"
XDG_VIDEOS_DIR="$HOME/Vídeos"
XDG_PROJECTS_DIR="$HOME/Projetos"
EOF
fi

# Cria as pastas pt_BR e remove as equivalentes em inglês deixadas pelo
# fallback anterior apenas se estiverem vazias (nunca apaga arquivos).
entries=(
    "Área de trabalho:Desktop"
    "Downloads:Downloads"
    "Modelos:Templates"
    "Público:Public"
    "Documentos:Documents"
    "Músicas:Music"
    "Imagens:Pictures"
    "Vídeos:Videos"
    "Projetos:Projects"
)

for entry in "${entries[@]}"; do
    pt="${entry%%:*}"
    en="${entry##*:}"
    mkdir -p "$HOME/$pt"
    if [[ "$en" != "$pt" && -d "$HOME/$en" ]]; then
        if rmdir "$HOME/$en" 2>/dev/null; then
            :
        else
            printf 'user-dirs-ptbr: %s não está vazia, mantida (mova o conteúdo para %s)\n' \
                "$HOME/$en" "$HOME/$pt" >&2
        fi
    fi
done

exit 0
