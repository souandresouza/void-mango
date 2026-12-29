# Instalação do zero — Void Linux + MangoWM (Lenovo IdeaPad 1 15AMN7)

Guia passo a passo para sair de uma máquina vazia até a sessão Wayland do
MangoWM, no mesmo nível de detalhamento de um `voidlinux-i3`, mas com
**UEFI + LUKS2 + runit + MangoWM** em vez de BIOS/i3/X11.

> Este guia é documentação e scripts de referência. **Nada é executado
> automaticamente.** Revise cada comando antes de rodar, especialmente os de
> particionamento (`DEVICE` errado apaga o disco).

## Máquina alvo

Perfil validado neste notebook (confira na sua máquina com os comandos abaixo):

| Item | Valor |
| --- | --- |
| Modelo | Lenovo IdeaPad 1 15AMN7 (`82X5`) |
| CPU | AMD Ryzen 5 7520U (4 núcleos / 8 threads, Mendocino) |
| GPU | AMD Radeon 610M (integrada, `amdgpu`) |
| Memória | 5,5 GiB RAM (swap via `zramen`) |
| Armazenamento | NVMe `SSSTC CL4-4D256-Q62` (~238 GiB, `/dev/nvme0n1`) |
| Tela interna | eDP-1 `1366x768@60` |
| HDMI | HDMI-A-1 até `1920x1080@100` |
| Wi-Fi | Realtek RTL8822CE 802.11ac PCIe |
| Touchpad | `FTCS0038:00 2808:0101` (libinput) |
| Backlight | `/sys/class/backlight/amdgpu_bl1` (máx. `65535`) |
| Bateria | `BAT1` + `ACAD` |
| Teclado | ABNT2 (`br-abnt2` / `xkb_rules_layout = "br"`) |

Comandos de conferência (no live ou já instalado):

```sh
cat /sys/class/dmi/id/product_name /sys/class/dmi/id/sys_vendor
lscpu | grep -E 'Model name|CPU\(s\)'
lspci | grep -iE 'vga|3d|network|audio'
ls /sys/class/backlight/
cat /sys/class/drm/card*/modes
grep -iE 'Name=|Handlers=' /proc/bus/input/devices | paste - - | grep -i touchpad
lsblk -d -o NAME,SIZE,MODEL,TYPE
free -h
```

### O que NÃO se aplica aqui

Este notebook é **AMD + UEFI + Wayland**, então ignore receitas antigas de
ThinkPad/X11: `intel-ucode`, `xf86-video-intel`, `acpi_call-dkms`,
`/proc/acpi/ibm/bluetooth`, `xcalib`, `compton`, `cgmanager`, `consolekit`,
`i3-gaps`, `polybar`, `sddm` e `wpa_supplicant-wlp3s0` fixo. O login usa
`greetd` + `tuigreet` no VT 1 (sem Xorg); a sessão MangoWM usa `mesa-dri`
direto, e Xwayland atende apps X11.

---

## 0) Preparar o Live USB

1. Baixe a ISO **x86_64 glibc** do Void Linux (não musl: Wine/Steam e alguns
   apps fechados não funcionam bem em musl).
2. Grave no pendrive (substitua `/dev/sdX` pelo seu pendrive — **não** é o NVMe):
   ```sh
   sudo dd if=void-live-x86_64-*.iso of=/dev/sdX bs=4M status=progress conv=fsync
   ```
3. Boot por **UEFI** (menu de boot do IdeaPad: `F12`). No live, logue como
   `root` (senha `voidlinux` nas ISOs oficiais) ou `anon`.
4. Conecte à internet no live (escolha **uma** das opções):
   ```sh
   # iwd (recomendado; substitua wlan0 pelo nome real em "ip link", ex. wlp2s0)
   iwctl device list
   iwctl station wlan0 scan
   iwctl station wlan0 connect "SSID"

   # ou NetworkManager
   nmcli device wifi connect "SSID" password "senha"
   ```
   Se precisar instalar remotamente, `sv up sshd` e configure uma senha de root.

---

## 1) Particionar + LUKS2 (`crypt-install.sh`)

O script `install/crypt-install.sh` executa exatamente os passos abaixo com
confirmação explícita. Layout usado:

| Partição | Tamanho | Tipo | Conteúdo |
| --- | --- | --- | --- |
| `/dev/nvme0n1p1` | 512 MiB | EFI System (`ef00`) | FAT32 montada em `/boot/efi` |
| `/dev/nvme0n1p2` | restante | Linux (`8300`) | LUKS2 → `/` (ext4 ou Btrfs) |

Sem partição swap dedicada: em 5,5 GiB de RAM e SSD, o `zramen` comprime o
swap em RAM e evita desgaste do NVMe. Com `FS=btrfs`, o script cria o subvolume
`@` e monta com `subvol=@` (fstab gerado de acordo), permitindo snapshots.

```sh
export DEVICE=/dev/nvme0n1
export LUKS_NAME=cryptroot
sudo sh install/crypt-install.sh
```

Ou manualmente:

```sh
DEVICE=/dev/nvme0n1
sgdisk -Z "$DEVICE"
sgdisk -n 1:0:+512M -t 1:ef00 -c 1:EFI "$DEVICE"
sgdisk -n 2:0:0     -t 2:8300 -c 2:VOID "$DEVICE"
partprobe "$DEVICE"

cryptsetup luksFormat --type luks2 --pbkdf pbkdf2 "${DEVICE}p2"
cryptsetup luksOpen "${DEVICE}p2" cryptroot

mkfs.vfat -F32 -n EFI "${DEVICE}p1"
mkfs.ext4 -L voidroot /dev/mapper/cryptroot

mount /dev/mapper/cryptroot /mnt
mkdir -p /mnt/boot/efi
mount "${DEVICE}p1" /mnt/boot/efi
```

> **Por que `--pbkdf pbkdf2`?** O GRUB (quando usa `GRUB_ENABLE_CRYPTODISK=y`
> para ler kernel/initramfs dentro do LUKS) nem sempre suporta ARGON2 do LUKS2.
> Com PBKDF2 o GRUB abre a partição sem erro "no cryptodisk module can unlock".
> Se preferir manter `/boot` descriptografado fora do LUKS, pode usar ARGON2id
> e deixar `GRUB_ENABLE_CRYPTODISK=n`.

### Keyfile opcional (estilo `voidlinux-i3`)

Para não digitar a passphrase duas vezes (GRUB + dracut), o repo de referência
usa um keyfile dentro do initramfs:

```sh
sudo dd bs=512 count=4 if=/dev/urandom of=/crypto_keyfile.bin
sudo cryptsetup luksAddKey "${DEVICE}p2" /crypto_keyfile.bin
sudo chmod 000 /crypto_keyfile.bin
```

No dracut, inclua o arquivo com `/etc/dracut.conf.d/10-crypto-keyfile.conf`:

```sh
install_items+=" /crypto_keyfile.bin "
```

E adicione `rd.luks.key=/crypto_keyfile.bin` ao cmdline do kernel, mantendo
`/boot` e `/boot/efi` com permissões restritas (`chmod -R g-rwx,o-rwx /boot`).
**Atenção:** o keyfile no initramfs protege contra disco roubado, mas não contra
quem tem acesso físico ao notebook e ao initramfs sem proteção de bootloader.
Se preferir, mantenha só a passphrase.

---

## 2) Instalar a base no chroot (`chroot-install.sh`)

O script `install/chroot-install.sh` automatiza esta etapa assumindo `/mnt`
montado. Equivalente moderno ao `chroot-install` + `step-1` do `voidlinux-i3`.

```sh
sudo sh install/chroot-install.sh
```

Passo a passo manual:

```sh
sudo xbps-install -S -r /mnt \
    xbps base-system linux linux-firmware dracut \
    cryptsetup lvm2 dosfstools e2fsprogs gptfdisk \
    grub-x86_64-efi iwd NetworkManager sudo git

sudo cp /etc/resolv.conf /mnt/etc/resolv.conf
for d in dev proc sys; do sudo mount --rbind "/$d" "/mnt/$d"; done
sudo chroot /mnt /bin/bash
```

Dentro do chroot:

```sh
# por UUID (não use /dev/nvme0n1p2 fixo); atenção: são UUIDs diferentes
ROOT_UUID=$(blkid -s UUID -o value /dev/mapper/cryptroot)  # filesystem de /
LUKS_UUID=$(blkid -s UUID -o value /dev/nvme0n1p2)        # container LUKS2
EFI_UUID=$(blkid -s UUID -o value /dev/nvme0n1p1)

cat > /etc/fstab <<EOF
UUID=$ROOT_UUID  /          ext4  defaults,noatime  0 1
UUID=$EFI_UUID   /boot/efi  vfat  defaults,noatime  0 2
EOF

echo "cryptroot UUID=$LUKS_UUID none luks,discard" > /etc/crypttab

cat > /etc/rc.conf <<EOF
KEYMAP=br-abnt2
TIMEZONE=America/Sao_Paulo
LANG=pt_BR.UTF-8
HOSTNAME=ideapad-void
EOF

echo "pt_BR.UTF-8 UTF-8" >> /etc/default/libc-locales
xbps-reconfigure -f glibc-locales
ln -sf /usr/share/zoneinfo/America/Sao_Paulo /etc/localtime

passwd root
useradd -m -G wheel,audio,video,input,network,storage,plugdev,dialout,usbmon,cdrom,optical,scanner,kvm andre
passwd andre
```

---

## 3) Bootloader + initramfs (`step-3` / `step-4`)

GRUB UEFI com `/boot` dentro do LUKS:

```sh
cat > /etc/default/grub <<EOF
GRUB_CMDLINE_LINUX="rd.luks.uuid=$LUKS_UUID rd.luks.allow-discards"
GRUB_ENABLE_CRYPTODISK=y
GRUB_CMDLINE_LINUX_DEFAULT="loglevel=4 quiet"
GRUB_TIMEOUT=3
EOF

grub-install --target=x86_64-efi --efi-directory=/boot/efi \
    --bootloader-id=Void --disable-nls
grub-mkconfig -o /boot/grub/grub.cfg
```

Regenere o initramfs para o kernel instalado (e configure o dracut para
incluir o módulo de criptografia se necessário):

```sh
echo 'add_drivers+=" amdgpu "' > /etc/dracut.conf.d/10-amdgpu.conf
xbps-reconfigure -fa
```

> Alternativa: **Limine** (`xbps-install -S limine`) com UKI/EFI direto evita a
> limitação do GRUB com LUKS2+ARGON2 e a digitação dupla de passphrase. Se
> usar Limine, ajuste `/etc/limine-entry-tool.sh` / `limine.cfg` conforme a
> documentação do Void.

Saia do chroot, desmonte e reinicie:

```sh
exit
sudo umount -R /mnt
sudo cryptsetup luksClose cryptroot
sudo reboot
```

---

## 4) Primeiro boot e instalação do `void-mango`

1. Conecte à rede (o `iwd` ou `NetworkManager` já estão instalados).
2. Atualize o sistema **antes** de instalar pacotes novos:
   ```sh
   sudo xbps-install -Su
   ```
   Se `xbps` foi atualizado, rode de novo até não restar nada.
3. Clone e rode o instalador do repo (pacotes XBPS + serviços runit + grupos +
   Pipewire):
   ```sh
   git clone https://github.com/souandresouza/void-mango.git
   cd void-mango
   sudo sh install.sh
   ```
4. Configure o login `greetd` + `tuigreet` com D-Bus de sessão
   (`setup-root-void.sh`):
   ```sh
   sudo ~/.config/scripts/setup-root-void.sh
   ```
   Esse script escreve `/etc/greetd/config.toml` com
   `command = "tuigreet --time --remember --cmd 'dbus-run-session -- mango'"`,
   desabilita `agetty-tty1` (VT 1) e habilita `greetd`.
5. Aplique os dotfiles:
   ```sh
   ./deploy.sh
   ./deploy.sh --generate
   ```
6. Reinicie e entre pelo `tuigreet` no VT 1; o MangoWM sobe automaticamente.

> Sem greetd, inicie no tty com `dbus-run-session -- mango` (o barramento de
> sessão é obrigatório para mako, portais, polkit e Thunar enxergar pendrives).

---

## 5) Checklist de verificação

```sh
# hardware e firmware
lspci -k | grep -A3 -iE 'vga|network'
brightnessctl info                       # Device amdgpu_bl1, 65535
cat /sys/class/backlight/amdgpu_bl1/max_brightness

# sessão / compositor
echo "$DBUS_SESSION_BUS_ADDRESS"         # não pode estar vazio
echo "$XDG_RUNTIME_DIR"                  # /run/user/<uid>
mango -p -c ~/.config/mango/config.toml  # exit 0 = config válida
mmsg get all-monitors
~/.config/scripts/detect-monitors.sh     # gera regras para monitor.toml

# áudio, energia e serviços
wpctl status
pactl info
tlp-stat -s
sudo sv status /var/service/*
swapon --show                            # /dev/zram0 criado pelo zramen

# repo
./check.sh --all
```

Se algo falhar, veja `docs/post-install.md` (rede, áudio, Bluetooth, energia,
teclado, Flatpak, ISO customizada) e `docs/troubleshooting.md`.
