# .bash_profile

# Get the aliases and functions
[ -f $HOME/.bashrc ] && . $HOME/.bashrc

# Auto-start do Mango Wayland na tty1 (decisão pessoal deste setup: autologin
# no TTY em vez de greetd/tuigreet). Em outras TTYs não faz nada.
if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ] && [ "$(tty)" = "/dev/tty1" ]; then
    dbus-run-session -- mango
fi
