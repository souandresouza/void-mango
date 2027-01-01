#!/usr/bin/env bash
# Persiste o layout atual (wlr-randr) no monitor.toml do Mango e recarrega.
# Usado pelo kanshi (hotplug) e pode ser chamado manualmente.
set -euo pipefail
/home/andre/.config/scripts/detect-monitors.sh --write
/usr/bin/mmsg dispatch reload_config >/dev/null 2>&1 || true
