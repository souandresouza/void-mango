#!/bin/sh
# =============================================================================
# crypt-install.sh -- atalho: NVMe + LUKS2 (ENCRYPT=1, FS padrão = ext4)
# =============================================================================
# Equivale a: ENCRYPT=1 sh install/disk-install.sh
# Para instalar sem criptografia (padrão) use install/disk-install.sh.
# Para Btrfs + LUKS2: DEVICE=/dev/nvme0n1 FS=btrfs ENCRYPT=1 sh install/disk-install.sh
# =============================================================================
set -eu

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
exec env ENCRYPT=1 sh "$SCRIPT_DIR/disk-install.sh" "$@"
