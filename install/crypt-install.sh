#!/bin/sh
# =============================================================================
# crypt-install.sh -- particiona (UEFI) + LUKS2 + monta em /mnt
# =============================================================================
# Referência: docs/install-from-scratch.md (etapa 1)
# Uso:  DEVICE=/dev/nvme0n1 sudo sh install/crypt-install.sh
#
# Layout: p1 = EFI 512M (FAT32), p2 = LUKS2 -> / (ext4 ou btrfs)
# NÃO roda automaticamente. Confira DEVICE antes de confirmar: apaga o disco.
# =============================================================================
set -eu

die() { printf '[crypt-install] ERRO: %s\n' "$*" >&2; exit 1; }
log() { printf '[crypt-install] %s\n' "$*"; }

[ "$(id -u)" -eq 0 ] || die "rode como root: DEVICE=/dev/nvme0n1 sudo sh $0"

DEVICE="${DEVICE:-}"
LUKS_NAME="${LUKS_NAME:-cryptroot}"
FS="${FS:-ext4}"

case "$DEVICE" in
    /dev/nvme[0-9]n[0-9]|/dev/sd[a-z]|/dev/vd[a-z]) ;;
    *) die "defina DEVICE com o disco inteiro, ex.: DEVICE=/dev/nvme0n1" ;;
esac
case "$FS" in
    ext4|btrfs) ;;
    *) die "FS deve ser ext4 ou btrfs (atual: $FS)" ;;
esac
[ -b "$DEVICE" ] || die "$DEVICE não é um bloco"
[ -e "/dev/mapper/$LUKS_NAME" ] && die "/dev/mapper/$LUKS_NAME já existe; feche antes"
[ -z "$(ls -A /mnt 2>/dev/null)" ] || die "/mnt não está vazio; desmonte antes"
if mount | grep -q "^$DEVICE"; then
    die "$DEVICE tem partições montadas; desmonte antes"
fi

REQUIRED_CMDS="sgdisk partprobe cryptsetup mkfs.vfat mkfs.$FS blkid"
[ "$FS" = btrfs ] && REQUIRED_CMDS="$REQUIRED_CMDS btrfs"
for cmd in $REQUIRED_CMDS; do
    command -v "$cmd" >/dev/null 2>&1 || die "comando ausente: $cmd"
done

printf '\nDisco alvo: %s\n' "$DEVICE"
lsblk -o NAME,SIZE,MODEL,TYPE,MOUNTPOINT "$DEVICE" || true
printf '\nLayout: 512 MiB EFI (FAT32) + restante LUKS2 (%s)\n' "$FS"
printf 'Digite o nome EXATO do disco (%s) para confirmar: ' "${DEVICE##*/}"
read -r CONFIRM
[ "$CONFIRM" = "${DEVICE##*/}" ] || die "confirmação não confere; nada foi alterado"

log "apagando tabela de partições e criando EFI + Linux"
sgdisk -Z "$DEVICE"
sgdisk -n 1:0:+512M -t 1:ef00 -c 1:EFI "$DEVICE"
sgdisk -n 2:0:0     -t 2:8300 -c 2:VOID "$DEVICE"
partprobe "$DEVICE"
udevadm settle

log "formatando LUKS2 (pbkdf2 para compatibilidade com GRUB cryptodisk)"
cryptsetup luksFormat --type luks2 --pbkdf pbkdf2 "${DEVICE}p2"
cryptsetup luksOpen "${DEVICE}p2" "$LUKS_NAME"

log "formatando EFI e root ($FS)"
mkfs.vfat -F32 -n EFI "${DEVICE}p1"
if [ "$FS" = ext4 ]; then
    mkfs.ext4 -L voidroot "/dev/mapper/$LUKS_NAME"
else
    mkfs.btrfs -L voidroot "/dev/mapper/$LUKS_NAME"
fi

log "montando em /mnt"
if [ "$FS" = btrfs ]; then
    mount "/dev/mapper/$LUKS_NAME" /mnt
    btrfs subvolume create /mnt/@
    umount /mnt
    mount -o subvol=@,noatime "/dev/mapper/$LUKS_NAME" /mnt
else
    mount "/dev/mapper/$LUKS_NAME" /mnt
fi
mkdir -p /mnt/boot/efi
mount "${DEVICE}p1" /mnt/boot/efi

printf '\n'
log "pronto. UUIDs (LUKS_UUID é a do container p/ crypttab/GRUB; FS_UUID é a do /):"
printf 'LUKS_UUID=%s\n' "$(blkid -s UUID -o value "${DEVICE}p2")"
printf 'FS_UUID=%s\n'   "$(blkid -s UUID -o value "/dev/mapper/$LUKS_NAME")"
printf 'EFI_UUID=%s\n'  "$(blkid -s UUID -o value "${DEVICE}p1")"
log "próximo passo: sudo sh install/chroot-install.sh"
