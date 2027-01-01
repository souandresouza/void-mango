#!/usr/bin/env bash
# =============================================================================
# detect-monitors.sh -- gera regras monitor_rule para o mango a partir da
# sessão atual (wlr-randr).
# =============================================================================
#
# Uso:
#   detect-monitors.sh            Mostra as regras na saída padrão
#   detect-monitors.sh --write    Grava em ~/.config/mango/monitor.toml
#   detect-monitors.sh --write -   Grava em outro arquivo (MONITOR_CONF=...)
#
# Depois de gravar, aplique com: mmsg dispatch reload_config
#
# Só monitores habilitados entram nas regras. Para cada monitor, escolhe a
# maior taxa de atualização (Hz) disponível na resolução preferida (ou atual),
# preservando posição e escala; a saída vira uma regra por monitor.
# =============================================================================

set -euo pipefail

MONITOR_CONF="${MONITOR_CONF:-$HOME/.config/mango/monitor.toml}"

WRITE=0
case "${1:-}" in
    --write) WRITE=1 ;;
    --help|-h)
        sed -n '2,15p' "${BASH_SOURCE[0]}" | sed 's/^#//'
        exit 0
        ;;
    "") ;;
    *) echo "Opção desconhecida: $1 (use --help)" >&2; exit 1 ;;
esac

command -v wlr-randr >/dev/null 2>&1 || {
    echo "erro: wlr-randr não encontrado (xbps-install -S wlr-randr)" >&2
    exit 1
}

rules="$(
    wlr-randr 2>/dev/null | awk '
        function best_for_output(    i, bw, bh, br, pw, ph, cw, ch) {
            # Prioridade: resolução "preferred" da saída (a nativa/segura que ela
            # anuncia — TVs/HDMI costumam marcar o modo sem overscan), senão a
            # resolução atual, senão maior Hz absoluto. Dentro da resolução
            # escolhida, usa a maior taxa de atualização disponível.
            bw=""; bh=""; br=""; pw=""; ph=""; cw=""; ch=""
            for (i = 1; i <= nmode; i++) {
                if (mpref[i] == 1) { pw = mw[i]; ph = mh[i]; break }
            }
            if (pw == "") {
                for (i = 1; i <= nmode; i++) {
                    if (mcur[i] == 1) { cw = mw[i]; ch = mh[i]; break }
                }
            }
            for (i = 1; i <= nmode; i++) {
                if (pw != "" && (mw[i] != pw || mh[i] != ph)) continue
                if (pw == "" && cw != "" && (mw[i] != cw || mh[i] != ch)) continue
                if (br == "" || mr[i] + 0 > br + 0) { bw = mw[i]; bh = mh[i]; br = mr[i] }
            }
            # fallback: maior Hz absoluto
            if (br == "") {
                for (i = 1; i <= nmode; i++) {
                    if (br == "" || mr[i] + 0 > br + 0) { bw = mw[i]; bh = mh[i]; br = mr[i] }
                }
            }
            w = bw; h = bh; r = br
        }
        function flush(    i) {
            if (name != "" && enabled && nmode > 0) {
                best_for_output()
                if (w != "" && r != "") {
                    printf "[[rule.monitor_rule]]\nname = \"^%s$\"\nwidth = %d\nheight = %d\nrefresh = %d\nx = %d\ny = %d\nscale = %s\nvrr = 0\nrr = 0\n\n",
                           name, w, h, r + 0, x + 0, y + 0, scale
                }
            }
            name = ""; enabled = 0; w = ""; h = ""; r = ""; x = ""; y = ""; nmode = 0
            delete mw; delete mh; delete mr; delete mpref; delete mcur
        }
        # Início de um novo output: "NOME "..."
        /^[^[:space:]]/ {
            flush()
            name = $1
            gsub(/"/, "", name)
            enabled = 0; scale = "1"; x = "0"; y = "0"; nmode = 0
            next
        }
        /^[[:space:]]+Enabled: yes/ { enabled = 1; next }
        /^[[:space:]]+Position: / {
            split($2, p, ",")
            x = p[1]; y = p[2]
            next
        }
        /^[[:space:]]+Scale: / { scale = $2 + 0; next }
        # Modo: "1920x1080 px, 100.000000 Hz (preferred, current)"
        /^[[:space:]]+[0-9]+x[0-9]+ px,/ {
            nmode++
            split($1, dim, "x")
            mw[nmode] = dim[1]; mh[nmode] = dim[2]
            mr[nmode] = $3 + 0
            mpref[nmode] = ($0 ~ /preferred/) ? 1 : 0
            mcur[nmode]  = ($0 ~ /current/) ? 1 : 0
            next
        }
        END { flush() }
    '
)"

if [[ -z "$rules" ]]; then
    echo "erro: nenhum monitor habilitado encontrado pelo wlr-randr" >&2
    exit 1
fi

if [[ "$WRITE" -eq 0 ]]; then
    printf '%s\n' "$rules"
    exit 0
fi

# Escreve em arquivo temporário no mesmo diretório e substitui por mv atômico:
# se a geração falhar, o monitor.toml anterior permanece intacto (nunca vazio).
mkdir -p -- "$(dirname -- "$MONITOR_CONF")"
tmp="$(mktemp "${MONITOR_CONF}.tmp.XXXXXX")"
cleanup() { rm -f -- "$tmp" 2>/dev/null || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

{
    printf '# monitor.toml -- regras de monitor DESTA máquina (não versionado).\n'
    printf '# Gerado por detect-monitors.sh em %s.\n' "$(date '+%Y-%m-%d %H:%M')"
    printf '# Aplique com: mmsg dispatch reload_config\n\n'
    printf '%s\n' "$rules"
} > "$tmp"

[[ ! -e "$MONITOR_CONF" ]] || chmod --reference="$MONITOR_CONF" "$tmp" 2>/dev/null || true
mv -f -- "$tmp" "$MONITOR_CONF"

echo "Regras gravadas em $MONITOR_CONF" >&2
echo "Aplique com: mmsg dispatch reload_config" >&2
