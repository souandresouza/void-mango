#!/bin/sh
# =============================================================================
# disk-install.sh -- particiona NVMe (UEFI) + ext4 (padrão) + LUKS2 opcional
# =============================================================================
# Referência: docs/install-from-scratch.md (etapa 1)
# Uso:
#   DEVICE=/dev/nvme0n1 sudo sh install/disk-install.sh               # ext4 sem cripto
#   DEVICE=/dev/nvme0n1 ENCRYPT=1 sudo sh install/disk-install.sh      # ext4 + LUKS2
#   DEVICE=/dev/nvme0n1 FS=btrfs sudo sh install/disk-install.sh      # Btrfs (subvol @)
#
# Padrões: DEVICE = único NVMe detectado, FS = ext4, ENCRYPT = 0.
# Variáveis: DEVICE, FS (ext4|btrfs), ENCRYPT (0|1), LUKS_NAME (cryptroot).
# Layout: p1 = EFI 512 MiB (FAT32), p2 = root (ext4 por padrão; Btrfs usa @),
#         opcionalmente em LUKS2 (pbkdf2 para compatibilidade com GRUB cryptodisk).
# NÃO roda automaticamente. Confira DEVICE antes de confirmar: apaga o disco.
# =============================================================================
set -eu

die() { printf '[disk-install] ERRO: %s\n' "$*" >&2; exit 1; }
log() { printf '[disk-install] %s\n' "$*"; }

[ "$(id -u)" -eq 0 ] || die "rode como root: sudo sh $0"

DEVICE="${DEVICE:-}"
if [ -z "$DEVICE" ]; then
    NVME_LIST="$(ls -1 /dev/nvme[0-9]n[0-9] 2>/dev/null || true)"
    NVME_COUNT="$(printf '%s\n' "$NVME_LIST" | grep -c . || true)"
    [ "$NVME_COUNT" -eq 1 ] || die "informe o NVMe: DEVICE=/dev/nvme0n1 sudo sh $0"
    DEVICE="$NVME_LIST"
    log "NVMe único detectado: $DEVICE"
fi
LUKS_NAME="${LUKS_NAME:-cryptroot}"
FS="${FS:-ext4}"
ENCRYPT="${ENCRYPT:-0}"

case "$DEVICE" in
    /dev/nvme[0-9]n[0-9]) ;;
    *) die "alvo deve ser um disco NVMe (/dev/nvmeXnY): $DEVICE" ;;
esac
case "$FS" in
    btrfs|ext4) ;;
    *) die "FS deve ser ext4 (padrão) ou btrfs; atual: $FS" ;;
esac
case "$ENCRYPT" in
    0|1) ;;
    *) die "ENCRYPT deve ser 0 ou 1; atual: $ENCRYPT" ;;
esac
[ -b "$DEVICE" ] || die "$DEVICE não é um dispositivo de bloco"
[ -e "/dev/mapper/$LUKS_NAME" ] && die "/dev/mapper/$LUKS_NAME já existe; feche antes"
[ -z "$(ls -A /mnt 2>/dev/null)" ] || die "/mnt não está vazio; desmonte antes"
if mount | grep -q "^$DEVICE"; then
    die "$DEVICE tem partições montadas; desmonte antes"
fi

REQUIRED_CMDS="sgdisk partprobe cryptsetup mkfs.vfat blkid"
[ "$FS" = btrfs ] && REQUIRED_CMDS="$REQUIRED_CMDS btrfs"
[ "$FS" = ext4 ] && REQUIRED_CMDS="$REQUIRED_CMDS mkfs.ext4"
for cmd in $REQUIRED_CMDS; do
    command -v "$cmd" >/dev/null 2>&1 || die "comando ausente: $cmd"
done

printf '\nDisco alvo: %s\n' "$DEVICE"
lsblk -o NAME,SIZE,MODEL,TYPE,MOUNTPOINT "$DEVICE" || true
printf '\nLayout: 512 MiB EFI (FAT32) + restante %s' "$FS"
[ "$ENCRYPT" = 1 ] && printf ' dentro de LUKS2' || printf ' (sem criptografia)'
printf '\nDigite o nome EXATO do disco (%s) para confirmar: ' "${DEVICE##*/}"
read -r CONFIRM
[ "$CONFIRM" = "${DEVICE##*/}" ] || die "confirmação não confere; nada foi alterado"

log "apagando tabela de partições e criando EFI + Linux"
sgdisk -Z "$DEVICE"
sgdisk -n 1:0:+512M -t 1:ef00 -c 1:EFI "$DEVICE"
sgdisk -n 2:0:0     -t 2:8300 -c 2:VOID "$DEVICE"
partprobe "$DEVICE"
udevadm settle

log "formatando EFI"
mkfs.vfat -F32 -n EFI "${DEVICE}p1"

ROOT_DEV="${DEVICE}p2"
LUKS_UUID=""
if [ "$ENCRYPT" = 1 ]; then
    log "formatando LUKS2 (pbkdf2 para compatibilidade com GRUB cryptodisk)"
    cryptsetup luksFormat --type luks2 --pbkdf pbkdf2 "$ROOT_DEV"
    cryptsetup luksOpen "$ROOT_DEV" "$LUKS_NAME"
    LUKS_UUID="$(blkid -s UUID -o value "$ROOT_DEV")"
    ROOT_DEV="/dev/mapper/$LUKS_NAME"
fi

log "formatando root ($FS) e montando em /mnt"
if [ "$FS" = btrfs ]; then
    mkfs.btrfs -L voidroot "$ROOT_DEV"
    mount "$ROOT_DEV" /mnt
    btrfs subvolume create /mnt/@
    umount /mnt
    mount -o subvol=@,noatime "$ROOT_DEV" /mnt
else
    mkfs.ext4 -L voidroot "$ROOT_DEV"
    mount "$ROOT_DEV" /mnt
fi
mkdir -p /mnt/boot/efi
mount "${DEVICE}p1" /mnt/boot/efi

printf '\n'
log "pronto. UUIDs (LUKS_UUID é a do container p/ crypttab/GRUB; FS_UUID é a do /):"
printf 'FS_UUID=%s\n'   "$(blkid -s UUID -o value "$ROOT_DEV")"
printf 'EFI_UUID=%s\n'  "$(blkid -s UUID -o value "${DEVICE}p1")"
[ -n "$LUKS_UUID" ] && printf 'LUKS_UUID=%s\n' "$LUKS_UUID"
log "próximo passo: sudo sh install/chroot-install.sh"
