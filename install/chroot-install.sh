#!/bin/sh
# =============================================================================
# chroot-install.sh -- base Void + kernel/firmware + usuário + GRUB UEFI
# =============================================================================
# Referência: docs/install-from-scratch.md (etapas 2 e 3)
# Pré-requisito: /mnt e /mnt/boot/efi montados (install/disk-install.sh)
# Uso:  sudo sh install/chroot-install.sh
# Detecta automaticamente se / está em LUKS2 (cryptroot) e ajusta crypttab/GRUB.
# NÃO roda automaticamente; revise os comandos antes de executar.
# =============================================================================
set -eu

die() { printf '[chroot-install] ERRO: %s\n' "$*" >&2; exit 1; }
log() { printf '[chroot-install] %s\n' "$*"; }

[ "$(id -u)" -eq 0 ] || die "rode como root: sudo sh $0"
mountpoint -q /mnt || die "/mnt não é ponto de montagem"
mountpoint -q /mnt/boot/efi || die "/mnt/boot/efi não está montado"
command -v xbps-install >/dev/null 2>&1 || die "xbps-install ausente (rode no live do Void)"

ROOT_DEV="$(findmnt -n -o SOURCE /mnt)"
EFI_DEV="$(findmnt -n -o SOURCE /mnt/boot/efi)"
ROOT_FS="$(findmnt -n -o FSTYPE /mnt)"
ROOT_UUID="$(blkid -s UUID -o value "$ROOT_DEV")"   # UUID do filesystem (/)
EFI_UUID="$(blkid -s UUID -o value "$EFI_DEV")"

# Criptografia é opcional: só configuramos crypttab/GRUB se cryptroot existir.
LUKS_UUID=""
if [ -e /dev/mapper/cryptroot ]; then
    LUKS_DEV="$(cryptsetup status cryptroot 2>/dev/null | awk '/^[ \t]*source:/ {print $2}')"
    [ -b "$LUKS_DEV" ] || die "não consegui identificar o device LUKS de cryptroot"
    LUKS_UUID="$(blkid -s UUID -o value "$LUKS_DEV")"
    [ -n "$LUKS_UUID" ] || die "não consegui ler a UUID do container LUKS"
fi
[ -n "$ROOT_UUID" ] && [ -n "$EFI_UUID" ] || die "não consegui ler os UUIDs"

printf 'Root: %s (%s, FS_UUID=%s)\n' "$ROOT_DEV" "$ROOT_FS" "$ROOT_UUID"
if [ -n "$LUKS_UUID" ]; then
    printf 'LUKS: %s (UUID=%s)\n' "$LUKS_DEV" "$LUKS_UUID"
else
    printf 'LUKS: desabilitado (root sem criptografia)\n'
fi
printf 'EFI:  %s (UUID=%s)\n' "$EFI_DEV" "$EFI_UUID"

log "instalando base + kernel + firmware + bootloader no chroot"
xbps-install -S -r /mnt \
    xbps base-system linux linux-firmware dracut \
    cryptsetup lvm2 dosfstools e2fsprogs gptfdisk \
    grub-x86_64-efi iwd NetworkManager sudo git

cp /etc/resolv.conf /mnt/etc/resolv.conf
for d in dev proc sys; do
    mount --rbind "/$d" "/mnt/$d"
done
cleanup() {
    for d in sys proc dev; do
        umount "/mnt/$d" 2>/dev/null || true
    done
}
trap cleanup EXIT INT TERM

log "configurando fstab, crypttab, locale e rc.conf"
ROOT_OPTS="defaults,noatime"
[ "$ROOT_FS" = btrfs ] && ROOT_OPTS="defaults,noatime,subvol=@"
cat > /mnt/etc/fstab <<EOF
UUID=$ROOT_UUID  /          $ROOT_FS  $ROOT_OPTS  0 1
UUID=$EFI_UUID   /boot/efi  vfat      defaults,noatime  0 2
EOF

if [ -n "$LUKS_UUID" ]; then
    printf 'cryptroot UUID=%s none luks,discard\n' "$LUKS_UUID" > /mnt/etc/crypttab
    GRUB_CMDLINE="rd.luks.uuid=$LUKS_UUID rd.luks.allow-discards"
    GRUB_CRYPTODISK=y
else
    : > /mnt/etc/crypttab
    GRUB_CMDLINE=""
    GRUB_CRYPTODISK=n
fi

cat > /mnt/etc/rc.conf <<'EOF'
KEYMAP=br-abnt2
TIMEZONE=America/Sao_Paulo
LANG=pt_BR.UTF-8
HOSTNAME=ideapad-void
EOF

printf 'pt_BR.UTF-8 UTF-8\n' >> /mnt/etc/default/libc-locales
ln -sf /usr/share/zoneinfo/America/Sao_Paulo /mnt/etc/localtime

log "configurando GRUB UEFI + dracut"
cat > /mnt/etc/default/grub <<EOF
GRUB_CMDLINE_LINUX="$GRUB_CMDLINE"
GRUB_ENABLE_CRYPTODISK=$GRUB_CRYPTODISK
GRUB_CMDLINE_LINUX_DEFAULT="loglevel=4 quiet"
GRUB_TIMEOUT=3
EOF

if [ "$ROOT_FS" = btrfs ]; then
    printf 'add_drivers+=" amdgpu btrfs "\n' > /mnt/etc/dracut.conf.d/10-drivers.conf
else
    printf 'add_drivers+=" amdgpu "\n' > /mnt/etc/dracut.conf.d/10-drivers.conf
fi

log "entrando no chroot para passwd/usuário/xbps-reconfigure"
chroot /mnt /bin/sh -c '
    set -eu
    xbps-reconfigure -f glibc-locales
    echo "Defina a senha de root:"
    passwd root
    printf "Nome do usuário [andre]: "
    read -r USER_NAME || USER_NAME="andre"
    USER_NAME="${USER_NAME:-andre}"
    useradd -m -G wheel,audio,video,input,network,storage,plugdev,dialout,usbmon,cdrom,optical,scanner,kvm "$USER_NAME"
    echo "Defina a senha de $USER_NAME:"
    passwd "$USER_NAME"
    grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=Void --disable-nls
    grub-mkconfig -o /boot/grub/grub.cfg
    xbps-reconfigure -fa
'

log "pronto. Saia com 'exit', desmonte /mnt e reinicie:"
if [ -n "$LUKS_UUID" ]; then
    log "  umount -R /mnt && cryptsetup luksClose cryptroot && reboot"
else
    log "  umount -R /mnt && reboot"
fi
