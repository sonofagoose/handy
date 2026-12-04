#!/usr/bin/env bash
# Compile r36s-cradle declarative USB DTBO overlays and verify with fdtdump.
set -euo pipefail

DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
OUT="$DIR/build"
mkdir -p "$OUT"

for name in cradle-usb-otg cradle-usb-peripheral; do
  dtc -@ -I dts -O dtb -o "$OUT/${name}.dtbo" "$DIR/${name}.dts"
  fdtdump "$OUT/${name}.dtbo" 2>/dev/null | grep -q 'dr_mode' || {
    echo "ERROR: ${name}.dtbo missing dr_mode after compile" >&2
    exit 1
  }
  echo "built: $OUT/${name}.dtbo ($(stat -c %s "$OUT/${name}.dtbo") bytes)"
done
