# Solução de problemas

Problemas comuns ao instalar/rodar o void-mango (Void Linux + MangoWC), e como
resolver cada um. Antes de abrir issue, rode:

```sh
./check.sh --all
mango -p -c ~/.config/mango/config.toml
```

## Instalação

**`xbps-install` não encontra um pacote.**
Confirme que o sistema está atualizado (`sudo xbps-install -Su`) e que os
repositórios certos estão habilitados. Para pacotes 32-bit/Wine/Steam, ative o
multilib:

```sh
sudo xbps-install -S void-repo-multilib void-repo-multilib-nonfree
sudo xbps-install -S
```

**`setup-void.sh` avisa que um serviço não existe.**
O pacote correspondente não está instalado. Instale o pacote e rode o setup de
novo (é idempotente).

**Serviço habilitado mas não sobe.**
Confira o estado e o log:

```sh
sudo sv status /var/service/<nome>
sudo sv status /var/service/<nome>/log   # se houver log
```

## Sessão e tela

**Waybar/notificações não aparecem depois do primeiro deploy.**
Recarregue a sessão: `mmsg dispatch reload_config`. Se persistir, confira se o
`mako` e o `waybar` estão vivos (`pgrep -a 'mako|waybar'`) e se o greetd está
de pé (`sudo sv status greetd`). Para ver a saída do compositor, entre num tty
e rode `dbus-run-session -- mango`.

**Thunar não mostra pendrives / dispositivos removíveis.**
Sintoma de sessão sem barramento D-Bus de sessão: cada app cria um
`dbus-daemon` próprio (autolaunch em `/tmp/dbus-*`), então o Thunar e o
`gvfs-udisks2-volume-monitor` caem em buses diferentes. Verifique:

```sh
echo "$DBUS_SESSION_BUS_ADDRESS"        # deve apontar para um bus único
ls /tmp/dbus-*                          # vários = buses duplicados
pgrep -a dbus-daemon
```

A causa é a sessão ter sido iniciada sem `dbus-run-session` (por exemplo,
`mango` digitado direto no tty, ou `/etc/greetd/config.toml` sem o prefixo).
Confira também `echo "$XDG_RUNTIME_DIR"` e `loginctl` (elogind ativo).
Rode `sudo ~/.config/scripts/setup-root-void.sh`, que reescreve
`/etc/greetd/config.toml` com
`tuigreet --time --remember --cmd 'dbus-run-session -- <Exec= do mangowc>'`.
Depois reinicie — todos os apps precisam nascer no mesmo bus.
O `exec_once` do Mango também roda
`dbus-update-activation-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP` para
que portais e apps ativados via D-Bus recebam as variáveis da sessão.

**MangoWM fecha ao logar com "couldn't create a backend".**
Acontece quando se loga antes de reiniciar após habilitar `dbus`/`greetd` pela
primeira vez. O `setup-void.sh` mantém o `greetd` com `/etc/sv/greetd/down`
até o próximo boot justamente para evitar isso; reinicie com `sudo reboot` e
tente de novo.

**Tela de login não aparece / greetd não sobe.**
Confira `sudo sv status greetd` e se `agetty-tty1`, `sddm`, `gdm`, `lightdm`
ou outro display manager ainda estão habilitados em `/var/service/`
(disputam VT/seat). O `vt = 1` do `/etc/greetd/config.toml` exige
`agetty-tty1` desabilitado; o `setup-void.sh` remove `sddm` automaticamente
e avisa sobre os demais.

**Login gráfico travou e não consigo nem trocar de console.**
No `tuigreet`, pressione `F2` para editar o comando da sessão, troque por
`bash` e entre normalmente. Já dentro do shell da sessão, desabilite o greetd
com `sudo rm -f /var/service/greetd` e reinicie para voltar ao console de
texto. Para desfazer a configuração do greetd feita pelo setup, restaure o
backup: `sudo cp /etc/greetd/config.toml.orig /etc/greetd/config.toml`.

**Usando autologin no TTY (alternativa pessoal, fora do padrão do repo).**
O autologin precisa estar restrito à `tty1` (condicione `GETTY_ARGS` a
`"${tty}" = "tty1"` no `/etc/sv/agetty-tty1/conf`, pois o conf é compartilhado
pelas outras TTYs) e o arquivo `/etc/sv/agetty-tty1/down` não pode existir.
O `~/.bash_profile` deve iniciar o Mango só na `tty1` com
`dbus-run-session -- mango`. Se a tty1 ficar com mensagens de boot e sem
login, verifique se `agetty-tty1` está habilitado em `/var/service/` e sem o
arquivo `down`.

**Monitor errado, resolução errada ou tela desligada.**
As regras de monitor **não** ficam no git: `~/.config/mango/monitor.toml` é
gerado por máquina. Rode `~/.config/scripts/detect-monitors.sh --write` e
aplique com `mmsg dispatch reload_config`.

**Texto estranho ou com "quadradinhos".**
O tema usa `FONT_FAMILY` (padrão `JetBrainsMono Nerd Font`) de
`~/.local/state/cadrocspace/state/state.env`. Instale a fonte e reaplique o
tema com `~/.config/scripts/run-scripts.sh`, ou troque a família no arquivo de
estado.

**Tema não mudou depois de trocar o wallpaper.**
Os arquivos de cor são gerados, não versionados. Rode `./deploy.sh --generate`
(ou `~/.config/scripts/run-scripts.sh`) para reaplicar a paleta a partir do
wallpaper atual.

## Áudio / PipeWire

**Sem áudio.**
O `audio-start.sh` sobe `pipewire`/`wireplumber`/`pipewire-pulse` na sessão
(idempotente). Confira:

```sh
pgrep -a pipewire
wpctl status
pactl info
```

Se o socket PulseAudio não aparecer, confira também a integração de sessão
(symlinks em `/etc/pipewire/pipewire.conf.d/`) — o `setup-void.sh` cria isso.

## Reprodução

**`mpv` fecha ao passar o mouse na janela.**
É um segfault do `libvulkan_radeon` (RADV) no caminho Vulkan do `gpu-next`
(mpv#18588). O repo já força `gpu-api=opengl` em `~/.config/mpv/mpv.conf`;
rode `./deploy.sh` para restaurar a config se ela foi removida. Para confirmar
a causa: `ls -lt ~/.local/state/*coredump* 2>/dev/null` ou `dmesg | tail`.

## Navegador e compartilhamento

**Seletor de tela não abre, ou a captura fica preta.**
O seletor vem do `xdg-desktop-portal-gtk`; a captura, do
`xdg-desktop-portal-wlr` (roteado por
`/usr/share/xdg-desktop-portal/mango-portals.conf`). Confira se
`pipewire`/`wireplumber` estão rodando e se os portais estão instalados.

**Atalho do navegador não abre.**
O `SUPER+B` chama `firefox`. Instale com `sudo xbps-install -S firefox` ou
ajuste o bind em `~/.config/mango/bind.toml`. Para restaurar o Firefox como
padrão do sistema: `xdg-mime default firefox.desktop x-scheme-handler/https`.

**Flatpak pede senha e não aparece prompt gráfico.**
Sem um agente de autenticação polkit visível, prefira instalação por usuário
(`flatpak remote-add --user ...` e `flatpak install --user ...`), que não
exige autorização do sistema.

## Diagnóstico rápido

```sh
./check.sh --all                          # scripts e dependências
mango -p -c ~/.config/mango/config.toml   # config do compositor (exit 0 = ok)
mmsg get all-monitors                     # monitores vistos pelo compositor
sudo sv status /var/service/*             # serviços runit
xbps-query -l | wc -l                     # pacotes instalados
```
