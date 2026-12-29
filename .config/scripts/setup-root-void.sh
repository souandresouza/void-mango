#!/bin/sh
# =============================================================================
# setup-root-void.sh — passos do ajuste que exigem root (Void + runit)
# =============================================================================
# Rode UMA vez com:  sudo ~/.config/scripts/setup-root-void.sh
#
# O que faz:
#   1. troca o jogo "tesseract" pelo OCR de verdade + dados pt-BR/en
#   2. instala o swaylock (bloqueio de tela)
#   3. configura o greetd + tuigreet para iniciar MangoWM com D-Bus de sessão
#   4. desabilita agetty-tty1 / SDDM (conflito de VT/sessão) e habilita greetd
#
# É idempotente: pode rodar de novo sem problema.
# =============================================================================
set -eu

echo "==> 1/4  pacotes"
# O pacote "tesseract" do Void é um JOGO e instala /usr/bin/tesseract, que
# conflita com o OCR. Remove antes de instalar tesseract-ocr.
if xbps-query -l | grep -q '^ii tesseract-[0-9]'; then
    xbps-remove -Ry tesseract
fi
xbps-install -Sy swaylock greetd tuigreet tesseract-ocr tesseract-ocr-por tesseract-ocr-eng

echo "==> 2/4  config do greetd + tuigreet"
# Sem dbus-run-session o mango sobe sem barramento de sessão e
# mako/portais/polkit/Thunar não funcionam. O greetd inicia a sessão do
# usuário diretamente (sem .desktop nem display manager X11).
mkdir -p /etc/greetd /etc/sv/agetty-tty1
cat > /etc/greetd/config.toml <<'EOF'
[terminal]
vt = 1

[default_session]
command = "tuigreet --time --remember --cmd 'dbus-run-session -- mango'"
user = "_greeter"
EOF

# agetty-tty1 usa o mesmo VT 1; SDDM disputa VT/seat com o greetd.
if [ -e /var/service/agetty-tty1 ]; then
    rm -f /var/service/agetty-tty1
fi
: > /etc/sv/agetty-tty1/down
if [ -e /var/service/sddm ]; then
    rm -f /var/service/sddm
fi

echo "==> 3/4  habilita o greetd no runit"
if [ ! -e /var/service/greetd ]; then
    ln -s /etc/sv/greetd /var/service/greetd
fi

echo "==> 4/4  conferindo"
sv check dbus >/dev/null 2>&1 || echo "AVISO: serviço dbus não está de pé" >&2
sv check greetd >/dev/null 2>&1 || echo "AVISO: greetd ainda não subiu; reinicie" >&2
command -v tuigreet >/dev/null && echo "tuigreet: $(tuigreet --version 2>&1 | head -1)"
command -v tesseract >/dev/null && tesseract --version 2>&1 | head -1
command -v swaylock >/dev/null && echo "swaylock: $(swaylock --version 2>&1 | head -1)"

echo
echo "Pronto. Reinicie para entrar pelo greetd/tuigreet no VT 1."
echo "Entre com seu usuário e senha; o MangoWM sobe com D-Bus de sessão."
