#!/usr/bin/env bash
# Re-apply Cradle's declarative USB DTBO overlay after upstream emmc-boot-files.sh or switch-kernel.
# Keeps usb@ff300000 dr_mode ("otg" or "peripheral") intact across 4.4 <-> 5.10 kernel switches
# and arms cradle-dtb-guard for safe automatic rollback if boot fails.
#
# Usage: sudo emmc-boot-files-cradle.sh [boot_dir] [otg|peripheral] [--arm-guard]
set -euo pipefail

[ "$(id -u)" = 0 ] || exec sudo "$0" "$@"

B="${1:-/boot}"
MODE="${2:-$(cat /etc/cradle/usb-dr-mode 2>/dev/null || echo otg)}"
ARM_GUARD="${3:-}"
DTB="$B/rk3326-r36s-type1-panel1-linux.dtb"
DTBO="$B/consoles/dtbo/cradle-usb-${MODE}.dtbo"

[ -f "$DTB" ] || { echo "ERROR: Missing active DTB at $DTB" >&2; exit 1; }
[ -f "$DTBO" ] || { echo "ERROR: Missing Cradle DTBO at $DTBO" >&2; exit 1; }

BACKUP="rk3326-r36s-type1-panel1-linux.dtb.pre-cradle"
cp -f "$DTB" "$B/$BACKUP"

TMP="$B/.cradle-dtb.tmp"
fdtoverlay -i "$B/$BACKUP" -o "$TMP" "$DTBO"
if command -v fdtput >/dev/null 2>&1; then
  fdtput -d "$TMP" /vbus_host regulator-always-on 2>/dev/null || true
fi
mv -f "$TMP" "$DTB"

mkdir -p /etc/cradle
echo "$MODE" > /etc/cradle/usb-dr-mode

if [ "$ARM_GUARD" = "--arm-guard" ]; then
  echo "$BACKUP" > "$B/cradle-dtb-trial"
  echo "Armed cradle-dtb-guard (trial backup: $BACKUP). Confirm after reboot with: cradle-host confirm-dtb"
fi

sync
echo "Applied $(basename "$DTBO") -> $DTB (mode=$MODE)"
