# Pós-instalação detalhado — Void Linux + MangoWM

Complemento do `docs/install-from-scratch.md`: procedimentos de sistema e
periféricos no estilo do `voidlinux-i3`, porém com **runit, elogind, Wayland,
PipeWire e MangoWM** e adaptados ao IdeaPad 1 15AMN7.

## 1) Rede e Wi-Fi (RTL8822CE)

O firmware do Realtek RTL8822CE vem em `linux-firmware`. Confira:

```sh
lspci -k | grep -A3 -i 'network controller'
ip link
```

Escolha **um** gerenciador (rodar `iwd` e `NetworkManager` ao mesmo tempo
causa conflito na interface):

### Opção A — `iwd` + `iwctl` (padrão mais leve)

```sh
sudo ln -s /etc/sv/iwd /var/service/
sudo sv up iwd
iwctl
# dentro do iwctl:
#   device list
#   station wlan0 scan
#   station wlan0 get-networks
#   station wlan0 connect "SSID"
#   exit
```

Para conectar automaticamente a uma rede conhecida, edite
`/var/lib/iwd/<SSID>.psk` (gerado pelo `iwctl` no primeiro connect) ou use
`wpa_passphrase` + `/etc/wpa_supplicant/wpa_supplicant.conf` com o serviço
`wpa_supplicant`.

### Opção B — `NetworkManager` (padrão do `setup-void.sh`)

```sh
sudo ln -s /etc/sv/NetworkManager /var/service/
nmcli device status
nmcli device wifi connect "SSID" password "senha"
nmtui                      # interface texto para redes salvas
```

> O `setup-void.sh` habilita `NetworkManager` por padrão. Se optar por `iwd`,
> desabilite o outro: ` sudo rm /var/service/NetworkManager && sudo sv down NetworkManager`.

Teste: `ping -c 3 1.1.1.1` e `ping -c 3 voidlinux.org`.

### Wi-Fi cai após suspensão

Se o RTL8822CE não voltar depois de `suspend`, reinicie o gerenciador via
elogind/sleep hook ou crie um script em `/etc/elogind/system-sleep/`:

```sh
sudo mkdir -p /etc/elogind/system-sleep
sudo tee /etc/elogind/system-sleep/wifi-resume <<'EOF'
#!/bin/sh
[ "$2" = "post" ] && sv restart NetworkManager
EOF
sudo chmod +x /etc/elogind/system-sleep/wifi-resume
```
(Substitua `NetworkManager` por `iwd` se usar a opção A.)

## 2) VPN

### WireGuard

```sh
sudo xbps-install -S wireguard-tools
sudo cp wg0.conf /etc/wireguard/wg0.conf
sudo chmod 600 /etc/wireguard/wg0.conf
sudo wg-quick up wg0
```

Serviço runit persistente (crie `/etc/sv/wireguard/run`):

```sh
#!/bin/sh
exec wg-quick up wg0
```
```sh
sudo mkdir -p /etc/sv/wireguard
# salve o arquivo acima, chmod +x
sudo ln -s /etc/sv/wireguard /var/service/
```
`down` opcional em `/etc/sv/wireguard/finish`: `wg-quick down wg0`.

### OpenVPN

```sh
sudo xbps-install -S openvpn
sudo mkdir -p /etc/openvpn/client
sudo cp ~/Downloads/*.ovpn /etc/openvpn/client/
```

Com `auth-user-pass` em arquivo separado (`chmod 600`). Serviço por túnel:

```sh
sudo mkdir -p /etc/sv/openvpn-client
sudo tee /etc/sv/openvpn-client/run <<'EOF'
#!/bin/sh
exec openvpn --config /etc/openvpn/client/seu-tunel.ovpn
EOF
sudo chmod +x /etc/sv/openvpn-client/run
sudo ln -s /etc/sv/openvpn-client /var/service/
```

> Não use os antigos `update-resolv-conf` do `voidlinux-i3`: com
> `NetworkManager` ou `iwd`, prefira resolver via DNS do próprio túnel ou
> `resolvconf` configurado explicitamente.

## 3) Bluetooth

```sh
sudo xbps-install -S bluez blueman
sudo ln -s /etc/sv/bluetoothd /var/service/
sudo sv up bluetoothd
bluetoothctl power on
bluetoothctl devices
```

Desligar no boot (o `rc.local` do `voidlinux-i3` fazia isso para ThinkPad):

```sh
sudo tee /etc/rc.local <<'EOF'
#!/bin/sh
rfkill block bluetooth
EOF
sudo chmod +x /etc/rc.local
```

`bluetoothd` ainda precisa estar habilitado se você usar o toggle do Waybar.

## 4) Áudio (PipeWire + AMD Ryzen HD Audio)

O `void-mango` já instala `pipewire`, `wireplumber`, subpacotes `alsa-pipewire`
e `libspa-bluetooth`, e sobe a stack via `.config/scripts/audio-start.sh`
(chamado no `exec_once` do MangoWM). O `setup-void.sh` também cria os symlinks de
integração em `/etc/pipewire/pipewire.conf.d/`.

Conferência:

```sh
pgrep -a 'pipewire|wireplumber'
wpctl status
wpctl set-volume @DEFAULT_AUDIO_SINK@ 50%+
wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
pactl info                 # Server Name: PulseAudio (on PipeWire ...)
alsamixer                  # ou pavucontrol
```

Neste notebook há **dois dispositivos AMD de áudio** (HDMI/DP via Radeon e
Ryzen HD Audio analógico). Se o som sair no HDMI quando você quer os alto-
falantes (ou vice-versa), escolha o sink padrão:

```sh
wpctl status                       # veja os sinks e seus números
wpctl set-default <ID_DO_SINK>
```

Persista a escolha em WirePlumber se necessário (`~/.config/wireplumber/...`)
ou use `pavucontrol` → guia **Saída**.

## 5) Energia, bateria e brilho

```sh
sudo sv status tlp power-profiles-daemon zramen
tlp-stat -s
powerprofilesctl list
powerprofilesctl set balanced       # ou power-saver / performance
```

- **Backlight:** `amdgpu_bl1`, máximo `65535`. O script
  `~/.config/scripts/brightness.sh` persiste o nível entre logins e atende às
  teclas `XF86MonBrightnessUp/Down` nos binds do MangoWM:
  ```sh
  brightnessctl info
  brightnessctl set 70%
  ```
- **Swap:** `zramen` (sem swapfile em SSD). Ajuste em `/etc/sv/zramen/conf`
  (arquivo real do serviço no Void, **não** `/etc/zramen.conf`):
  ```sh
  export ZRAM_COMP_ALGORITHM=zstd
  export ZRAM_SIZE=25
  export ZRAM_MAX_SIZE=4096
  ```
  Depois: `sudo sv restart zramen` e `swapon --show`.
- **Idle/lock:** `swayidle` + `swaylock` via `~/.config/scripts/idle_start.sh`
  no `exec_once`. `elogind` cuida do lid-close e do botão de energia.

## 6) Teclado, touchpad e monitores

- **ABNT2:** `xkb_rules_layout = "br"` em `.config/mango/config.toml`, e
  `KEYMAP=br-abnt2` em `/etc/rc.conf` (console/tty).
- **Teclado virtual:** `wvkbd` (`SUPER+SHIFT+O`); para tecla `ç` dedicada,
  rode `.config/scripts/wvkbd/build-ptbr.sh`.
- **Touchpad** `FTCS0038:00 2808:0101`: `tap_to_click = 1`,
  `trackpad_disable_while_typing = 1` etc. em `.config/mango/config.toml`
  (libinput via wlroots; não há Xorg nem `xf86-input-libinput` no login, que é
  `greetd` + `tuigreet` no VT 1).
- **Monitores:** as regras são por máquina e ficam fora do git em
  `~/.config/mango/monitor.toml`. Gere com:
  ```sh
  ~/.config/scripts/detect-monitors.sh --write
  mmsg dispatch reload_config
  ```
  Neste notebook: `eDP-1 1366x768@60` e `HDMI-A-1 1920x1080@100`.

## 7) Flatpak e apps ausentes do repositório

O Flatpak não faz parte da instalação padrão:

```sh
sudo xbps-install -S flatpak
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install -y flathub org.localsend.localsend_app
flatpak install -y flathub com.brave.Browser
```

Alternativas sem Flatpak: `xbps-src` (void-packages) ou binário manual em
`~/.local/bin`.

## 8) ISO customizada (equivalente ao `vl-mklive.sh`)

Para gerar uma live ISO do Void já com seus pacotes (útil para reinstalar),
use o repo `void-linux/void-mklive` (separado de `void-packages`):

```sh
git clone --depth=1 https://github.com/void-linux/void-mklive.git
cd void-mklive
sudo ./mklive.sh -a x86_64 -k br-abnt2 \
    -p "$(~/void-mango/maintain.sh list)" \
    -o ~/void-mango-custom.iso
```
Consulte `./mklive.sh -h` para opções de idioma, teclado, usuário e
inicialização. Para uma ISO idêntica às oficiais (com `void-installer`), use
`./mkiso.sh`. ISO de live não substitui o guia de instalação: ela só acelera o
primeiro boot.

## 9) Login, serviços runit e manutenção

### Padrão do repo: greetd + tuigreet

O login **padrão do repo** é `greetd` + `tuigreet` no VT 1, sem Xorg.
Configuração em `/etc/greetd/config.toml` (`user = "_greeter"`):

```toml
[terminal]
vt = 1

[default_session]
command = "tuigreet --time --remember --cmd 'dbus-run-session -- mango'"
user = "_greeter"
```

Não habilite `sddm` ou `agetty-tty1` junto com `greetd` (conflito de VT/seat).
Para depurar o login: `sudo sv status greetd`, `sudo tail -f /var/log/messages`
(se usar socklog) ou entre num tty e rode `dbus-run-session -- mango`.

### Alternativa pessoal (autologin no TTY, sem greeter)

> **Decisão pessoal (não é o padrão do repo).** Por preferência pessoal, este
> setup também pode usar **autologin no TTY1 + auto-start do Mango** em vez do
> `greetd`/`tuigreet`. É mais simples, mas **não** é recomendado como padrão
> geral: quem tiver acesso físico ao teclado na `tty1` entra na sessão sem
> senha.

Resumo (runit): configurar `/etc/sv/agetty-tty1/conf` com
`GETTY_ARGS="--autologin <usuario> --noclear"` **somente** quando
`"${tty}" = "tty1"`, remover `/etc/sv/agetty-tty1/down`, habilitar
`agetty-tty1` e desabilitar `greetd`. No `~/.bash_profile` (exemplo no repo em
`.bash_profile`), iniciar só na `tty1`:

```sh
if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ] && [ "$(tty)" = "/dev/tty1" ]; then
    dbus-run-session -- mango
fi
```

A lista comentada de serviços está em `services/runit-services.txt`.
Para rotina de pacotes e atualizações, veja [`docs/maintenance.md`](maintenance.md).
Regras básicas:

```sh
sudo ln -s /etc/sv/<servico> /var/service/   # habilitar
sudo rm /var/service/<servico>              # desabilitar (symlink)
sudo sv up|down|restart|status <servico>
sudo sv status /var/service/*
```

Atualização e limpeza:

```sh
sudo xbps-install -Syu
sudo xbps-remove -Oo                        # órfãos e cache antigo
sudo vkpurge rm all                         # kernels antigos
sudo xbps-reconfigure -fa                   # regenera initramfs/configs
```

Backups/rollback: este setup usa ext4 (sem snapshots nativos). Antes de
atualizações grandes, faça um snapshot do sistema com `timeshift` em modo
**RSYNC** (ou backup externo dos dados). Se você optar por Btrfs, prefira
snapshots do subvolume `@` (`snapper` ou `btrfs subvolume snapshot`) e mantenha
o EFI separado. Backup externo não é substituído por snapshot.
