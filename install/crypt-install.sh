#!/bin/sh
# =============================================================================
# crypt-install.sh -- atalho compatível: NVMe + Btrfs + LUKS2 (ENCRYPT=1)
# =============================================================================
# Equivale a: ENCRYPT=1 sh install/disk-install.sh
# Para instalar sem criptografia (padrão) use install/disk-install.sh.
# =============================================================================
set -eu

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
exec env ENCRYPT=1 sh "$SCRIPT_DIR/disk-install.sh" "$@"
