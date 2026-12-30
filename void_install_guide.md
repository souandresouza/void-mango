# Guia de instalação/adaptação — Void Linux + MangoWC

Guia de referência para instalar o Void Linux (glibc, runit) com o ambiente
MangoWC deste repositório. As listas em `packages/` contêm os pacotes XBPS
validados para este setup, separados em **dois níveis**: obrigatórias
(`base`, `hardware`, `desktop`, `audio`) e opcionais (`applications`,
`development`, `optional`).

> Use ISO **x86_64 glibc** do Void Linux (não musl).

Para o procedimento completo, no mesmo nível de detalhe de um `voidlinux-i3`,
veja:

- [`docs/install-from-scratch.md`](docs/install-from-scratch.md) — live USB,
  particionamento NVMe + ext4 (Btrfs/LUKS2 opcionais) (`install/disk-install.sh`),
  chroot (`install/chroot-install.sh`), GRUB/dracut, primeiro boot, checklist.
- [`docs/post-install.md`](docs/post-install.md) — Wi-Fi RTL8822CE, VPN,
  Bluetooth, PipeWire, energia/brilho/touchpad, Flatpak, ISO customizada,
  serviços runit e manutenção.
- [`services/runit-services.txt`](services/runit-services.txt) — catálogo dos
  serviços do setup.
- [`docs/troubleshooting.md`](docs/troubleshooting.md) — solução de problemas.

## 1) O que este repo contém

- `packages/*.txt`: 7 listas XBPS em dois níveis (obrigatórias/opcionais).
- `install.sh` + `setup-void.sh`: instalador único e pós-instalação idempotente (serviços runit, grupos, sudo, greetd, PipeWire, multilib, mkinitcpio opcional).
- `maintain.sh`: manutenção de pacotes (`install`, `list`, `missing`, `update`, `services`, `check`).
- `install/`: scripts de instalação do zero (UEFI + LUKS2 + chroot, não executados automaticamente).
- `.config/` + `defaults/` + `deploy.sh`: dotfiles do MangoWC/Wayland.

## 2) Instalação base (resumo)

1. Instale o Void com `void-installer` (glibc).
2. No primeiro boot, conecte à internet e atualize:
   ```sh
   sudo xbps-install -Su
   ```
3. Rode o instalador deste repo (pacotes obrigatórias + configuração do sistema):
   ```sh
   git clone https://github.com/souandresouza/void-mango.git
   cd void-mango
   sudo ./install.sh -y
   ```
4. Aplique os dotfiles: `./deploy.sh --generate`.

O `install.sh` não copia arquivos para `$HOME` nem altera `~/.config`.

## 3) Pacotes (dois níveis)

- **Obrigatórias** (padrão): `base.txt`, `hardware.txt`, `desktop.txt`, `audio.txt`.
- **Opcionais** (`--extras` ou `maintain.sh install extras`): `applications.txt`,
  `development.txt`, `optional.txt` (utilitários extras).

Instalação manual das obrigatórias (se não usar o script):

```sh
sudo xbps-install -S $(./maintain.sh list)
```

Com `--extras`: `sudo ./install.sh -y --extras` ou
`sudo ./maintain.sh -y install all`. Detalhes em
[`packages/README.md`](packages/README.md).

Notas:
- **Multilib (32-bit/Wine/Steam/vulkan 32-bit):**
  ```sh
  sudo xbps-install -S void-repo-multilib void-repo-multilib-nonfree
  sudo xbps-install -S
  ```
- **Microcode:** no Void o microcode vem via `linux-firmware` (pacotes
  `linux-firmware-amd`/`linux-firmware-intel` já incluídos na lista).

## 4) Serviços (runit)

No Void, habilitar serviço = symlink em `/var/service` (o `setup-void.sh` faz isso):

```sh
sudo ln -s /etc/sv/dbus /var/service/
sudo ln -s /etc/sv/elogind /var/service/      # seat/session (recomendado)
sudo ln -s /etc/sv/NetworkManager /var/service/
sudo ln -s /etc/sv/bluetoothd /var/service/
sudo ln -s /etc/sv/cronie /var/service/
sudo ln -s /etc/sv/tlp /var/service/
sudo ln -s /etc/sv/zramen /var/service/
sudo ln -s /etc/sv/greetd /var/service/   # login TUI (tuigreet) no VT 1
```

O `greetd` substitui o `agetty-tty1` no VT 1 e inicia o MangoWM com
`dbus-run-session -- mango` (ver `/etc/greetd/config.toml` e a seção "Login" do
README). Não habilite `sddm` junto: disputam seat/VT.

Conferir:
```sh
sudo sv status /var/service/*
```

Este setup usa runit (`sv`, `/var/service/`). Energia/sessão via `loginctl` (elogind).

## 5) PipeWire / áudio

Pacotes já contemplados: `pipewire`, `wireplumber`, `alsa-pipewire`, `libjack-pipewire`, `libpulseaudio`.

Ativar integração de sessão (feito pelo `setup-void.sh`, ou manual):
```sh
sudo mkdir -p /etc/pipewire/pipewire.conf.d
sudo ln -s /usr/share/examples/wireplumber/10-wireplumber.conf /etc/pipewire/pipewire.conf.d/
sudo ln -s /usr/share/examples/pipewire/20-pipewire-pulse.conf /etc/pipewire/pipewire.conf.d/
```

Na sessão, o PipeWire é subido por `~/.config/scripts/audio-start.sh`, chamado
no `exec_once` de `.config/mango/config.toml` (idempotente; sem systemd).

Teste:
```sh
wpctl status
pactl info
```

## 6) Seat/session (importante no Wayland)

Este setup usa **`elogind`** como padrão (recomendado para desktop Wayland):
- gerencia `XDG_RUNTIME_DIR`, sessão/seat e power management automaticamente.

O `setup-void.sh` habilita `dbus` + `elogind`.

## 7) Apps via Flatpak (opcional, quando não há no repo)

O Flatpak não é instalado por padrão. Para usar:

```sh
sudo xbps-install -S flatpak
flatpak install -y flathub com.brave.Browser
flatpak install -y flathub org.localsend.localsend_app
```

## 8) Dotfiles (MangoWC)

Depois do `setup-void.sh`, aplique os dotfiles:

```sh
./deploy.sh --generate
```

Isso copia `.config/` e semeia/gera os arquivos de tema. Veja o `README.md` para
detalhes (monitores, `--pull`, backups).
