# Instalação do zero — Void Linux + MangoWM (Lenovo IdeaPad 1 15AMN7)

Guia passo a passo para sair de uma máquina vazia até a sessão Wayland do
MangoWM, no mesmo nível de detalhamento de um `voidlinux-i3`, mas com
**UEFI + NVMe + ext4 (Btrfs/LUKS2 opcionais) + runit + MangoWM** em vez de BIOS/i3/X11.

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
| Armazenamento | NVMe `SSSTC CL4-4D256-Q62` (~238 GiB, `/dev/nvme0n1`), ext4 em `/` (Btrfs/LUKS2 opcionais) |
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

## 1) Particionar NVMe + ext4 (`disk-install.sh`)

O script `install/disk-install.sh` executa exatamente os passos abaixo com
confirmação explícita. **Padrão (este setup):** NVMe único detectado, `FS=ext4`,
sem criptografia (`ENCRYPT=0`). Layout usado:

| Partição | Tamanho | Tipo | Conteúdo |
| --- | --- | --- | --- |
| `/dev/nvme0n1p1` | 512 MiB | EFI System (`ef00`) | FAT32 montada em `/boot/efi` |
| `/dev/nvme0n1p2` | restante | Linux (`8300`) | ext4 montada em `/` (ou Btrfs `@` / LUKS2, se você optar) |

Sem partição swap dedicada: em 5,5 GiB de RAM e SSD, o `zramen` comprime o
swap em RAM e evita desgaste do NVMe. O `chroot-install.sh` gera o fstab
correspondente ao filesystem detectado.

```sh
# Padrão: NVMe + ext4, sem criptografia
DEVICE=/dev/nvme0n1 sudo sh install/disk-install.sh

# Btrfs (subvolume @) + LUKS2 opcional
DEVICE=/dev/nvme0n1 FS=btrfs ENCRYPT=1 sudo sh install/disk-install.sh
# (atalho para LUKS2 mantendo o FS padrão ext4: install/crypt-install.sh)
```

Ou manualmente (sem criptografia, ext4 — este setup):

```sh
DEVICE=/dev/nvme0n1
sgdisk -Z "$DEVICE"
sgdisk -n 1:0:+512M -t 1:ef00 -c 1:EFI "$DEVICE"
sgdisk -n 2:0:0     -t 2:8300 -c 2:VOID "$DEVICE"
partprobe "$DEVICE"

mkfs.vfat -F32 -n EFI "${DEVICE}p1"
mkfs.ext4 -L voidroot "${DEVICE}p2"
mount "${DEVICE}p2" /mnt
mkdir -p /mnt/boot/efi
mount "${DEVICE}p1" /mnt/boot/efi
```

Variante Btrfs (opcional, com subvolume `@` para snapshots):

```sh
mkfs.btrfs -L voidroot "${DEVICE}p2"
mount "${DEVICE}p2" /mnt
btrfs subvolume create /mnt/@
umount /mnt
mount -o subvol=@,noatime "${DEVICE}p2" /mnt
mkdir -p /mnt/boot/efi
mount "${DEVICE}p1" /mnt/boot/efi
```

Para habilitar LUKS2 manualmente, antes do `mkfs.*`:

```sh
cryptsetup luksFormat --type luks2 --pbkdf pbkdf2 "${DEVICE}p2"
cryptsetup luksOpen "${DEVICE}p2" cryptroot
# use /dev/mapper/cryptroot no lugar de "${DEVICE}p2" nos comandos seguintes
```

> **Por que `--pbkdf pbkdf2`?** Só se aplica quando `ENCRYPT=1`: o GRUB (quando
> usa `GRUB_ENABLE_CRYPTODISK=y` para ler kernel/initramfs dentro do LUKS) nem
> sempre suporta ARGON2 do LUKS2. Com PBKDF2 o GRUB abre a partição sem erro
> "no cryptodisk module can unlock". Se preferir manter `/boot` descriptografado
> fora do LUKS, pode usar ARGON2id e deixar `GRUB_ENABLE_CRYPTODISK=n`.

### Keyfile opcional (somente com `ENCRYPT=1`)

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
montado, e detecta sozinho se `/` está em LUKS2 (`/dev/mapper/cryptroot`) para
gerar `/etc/crypttab` e a linha do kernel do GRUB. Equivalente moderno ao
`chroot-install` + `step-1` do `voidlinux-i3`.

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

Dentro do chroot (exemplo com ext4, este setup; se `ENCRYPT=1`, use
`/dev/mapper/cryptroot` como `ROOT_DEV` e configure `/etc/crypttab` + GRUB
conforme a etapa 3):

```sh
# por UUID (não use /dev/nvme0n1p2 fixo)
ROOT_DEV=/dev/nvme0n1p2                       # ou /dev/mapper/cryptroot
ROOT_UUID=$(blkid -s UUID -o value "$ROOT_DEV")  # filesystem ext4 de /
EFI_UUID=$(blkid -s UUID -o value /dev/nvme0n1p1)

cat > /etc/fstab <<EOF
UUID=$ROOT_UUID  /          ext4   defaults,noatime           0 1
UUID=$EFI_UUID   /boot/efi  vfat   defaults,noatime           0 2
EOF

# variante Btrfs: btrfs  defaults,noatime,subvol=@  0 1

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

## 3) Bootloader + initramfs

GRUB UEFI — sem criptografia (padrão) ou com `/boot` dentro do LUKS
(`ENCRYPT=1`):

```sh
# padrão (sem criptografia): GRUB_CMDLINE_LINUX="" e GRUB_ENABLE_CRYPTODISK=n
# com LUKS2:
LUKS_UUID=$(blkid -s UUID -o value /dev/nvme0n1p2)
echo "cryptroot UUID=$LUKS_UUID none luks,discard" > /etc/crypttab
GRUB_CMDLINE_LINUX="rd.luks.uuid=$LUKS_UUID rd.luks.allow-discards"
GRUB_ENABLE_CRYPTODISK=y

cat > /etc/default/grub <<EOF
GRUB_CMDLINE_LINUX="$GRUB_CMDLINE_LINUX"
GRUB_ENABLE_CRYPTODISK=$GRUB_ENABLE_CRYPTODISK
GRUB_CMDLINE_LINUX_DEFAULT="loglevel=4 quiet"
GRUB_TIMEOUT=3
EOF

grub-install --target=x86_64-efi --efi-directory=/boot/efi \
    --bootloader-id=Void --disable-nls
grub-mkconfig -o /boot/grub/grub.cfg
```

Regenere o initramfs com os drivers da máquina (AMDGPU; inclua `btrfs` só se
usar Btrfs):

```sh
echo 'add_drivers+=" amdgpu "' > /etc/dracut.conf.d/10-drivers.conf   # + btrfs se Btrfs
xbps-reconfigure -fa
```

> Alternativa **somente com `ENCRYPT=1`**: **Limine** (`xbps-install -S limine`)
> com UKI/EFI direto evita a limitação do GRUB com LUKS2+ARGON2 e a digitação
> dupla de passphrase. Ajuste `/etc/limine-entry-tool.sh` / `limine.cfg`
> conforme a documentação do Void.

Saia do chroot, desmonte e reinicie (pule `luksClose` se não usou criptografia):

```sh
exit
sudo umount -R /mnt
sudo cryptsetup luksClose cryptroot   # somente se ENCRYPT=1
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
3. Clone e rode o instalador do repo — nível **obrigatório** (`base`,
   `hardware`, `desktop`, `audio`) + serviços runit, grupos, greetd e PipeWire:
   ```sh
   git clone https://github.com/souandresouza/void-mango.git
   cd void-mango
   sudo ./install.sh -y
   ```
   Para incluir também o nível **opcional** (`applications`, `development`,
   `optional`): `sudo ./install.sh -y --extras`.
   O `install.sh` já configura `/etc/greetd/config.toml` com
   `command = "tuigreet --time --remember --cmd 'dbus-run-session -- mango'"`,
   desabilita `agetty-tty1`/`sddm` e habilita `greetd` — não é preciso rodar
   `setup-root-void.sh`.
4. Aplique os dotfiles:
   ```sh
   ./deploy.sh --generate
   ```
5. Reinicie e entre pelo `tuigreet` no VT 1; o MangoWM sobe automaticamente.

> **Alternativa pessoal (não é o padrão do repo):** por preferência pessoal,
> este setup pode usar autologin no TTY1 + auto-start do Mango (sem greeter).
> Veja a nota em [`README.md`](../README.md#login-padrão-greetd--tuigreet) e o
> `.bash_profile` do repo. Não é recomendado como padrão geral (acesso físico à
> `tty1` entra sem senha).
>
> Sem greeter/autologin, inicie no tty com `dbus-run-session -- mango` (o
> barramento de sessão é obrigatório para mako, portais, polkit e Thunar
> enxergar pendrives).

---

## 5) Checklist de verificação

```sh
# hardware, disco e firmware
lspci -k | grep -A3 -iE 'vga|network'
findmnt -no FSTYPE,OPTIONS /             # ext4, defaults,noatime (ou btrfs,subvol=@)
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
./maintain.sh missing
```

Se algo falhar, veja `docs/post-install.md` (rede, áudio, Bluetooth, energia,
teclado, Flatpak, ISO customizada) e `docs/troubleshooting.md`.
