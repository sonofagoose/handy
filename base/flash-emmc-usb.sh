#!/usr/bin/env bash
# Write a whole-eMMC image (7,818,182,656 B) straight to an R36S (RK3326) over the RIGHT OTG USB-C
# cable using Rockchip MaskROM / rkdeveloptool — ZERO TF1 SD card required!
#
# Usage:
#   1. Power handheld OFF, remove TF1 SD card, plug USB-C into RIGHT (OTG) port.
#   2. Hold VOL+ and press Power (enters Rockchip Loader/MaskROM mode).
#   3. base/flash-emmc-usb.sh <IMAGE.img> [--parts 1,3]
set -euo pipefail

ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
LOADER="${CRADLE_RK_LOADER:-$ROOT/../gameguy/.tools/rkbin/rk3326_loader_v2.12.140.bin}"
SRC="${1:?usage: flash-emmc-usb.sh IMAGE.img [--parts 1,3]}"
PARTS=""
[ "${2:-}" = "--parts" ] && PARTS="${3:?--parts needs a list like 1,3}"
EMMC_SECTORS=15269888

[ -f "$LOADER" ] || { echo "ERROR: RK3326 loader missing: $LOADER (set CRADLE_RK_LOADER)" >&2; exit 1; }
[ -f "$SRC" ] || { echo "ERROR: Image missing: $SRC" >&2; exit 1; }
command -v rkdeveloptool >/dev/null 2>&1 || { echo "ERROR: rkdeveloptool not installed" >&2; exit 1; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cradle-flashemmc.XXXX")"
trap 'rm -rf "$TMP"' EXIT

SZ="$(stat -c %s "$SRC")"
[ $((SZ % 512)) -eq 0 ] || { echo "ERROR: image size not a multiple of 512"; exit 1; }
[ $((SZ / 512)) -le $EMMC_SECTORS ] || { echo "ERROR: image larger than eMMC ($EMMC_SECTORS sectors)"; exit 1; }

echo "Image  : $SRC ($((SZ / 1000000)) MB)"
if [ -f "$SRC.sha256" ]; then
  echo "Verifying SHA-256 against $(basename "$SRC.sha256")..."
  (cd "$(dirname "$SRC")" && sha256sum -c "$(basename "$SRC").sha256")
fi

echo "==> Waiting for Rockchip device in Loader/MaskROM mode (OFF -> hold VOL+ -> Power ON, USB-C in RIGHT OTG port)..."
until rkdeveloptool ld 2>/dev/null | grep -q -E 'Loader|Maskrom'; do sleep 0.3; done
rkdeveloptool ld

if rkdeveloptool ld | grep -q Loader; then
  rkdeveloptool rd 3 >/dev/null
  until rkdeveloptool ld 2>/dev/null | grep -q Maskrom; do sleep 0.3; done
fi
rkdeveloptool db "$LOADER" | tail -1
sleep 1

FS="$(rkdeveloptool rfi | awk '/Flash Size:.*Sectors/ {print $3}')"
echo "Device eMMC sectors: $FS"
[ "$FS" = "$EMMC_SECTORS" ] || { echo "ERROR: unexpected eMMC size ($FS != $EMMC_SECTORS); refusing to write"; exit 1; }

if [ -n "$PARTS" ]; then
  rkdeveloptool rl 0 1 "$TMP/mbr.bin" >/dev/null
  if ! cmp -s -n 512 <(dd if="$SRC" bs=512 count=1 status=none) "$TMP/mbr.bin"; then
    echo "ERROR: device partition table differs from image; flash full image instead"
    rkdeveloptool rd >/dev/null; exit 1
  fi
  declare -A STARTS
  for n in ${PARTS//,/ }; do
    read -r st sz < <(sfdisk -d "$SRC" 2>/dev/null | awk -v n="$n" -F'[=,: ]+' '$0 ~ "img"n" :" {for(i=1;i<=NF;i++){if($i=="start")s=$(i+1); if($i=="size")z=$(i+1)}; print s, z}')
    [ -n "$st" ] || { echo "ERROR: partition $n not found"; rkdeveloptool rd >/dev/null; exit 1; }
    dd if="$SRC" of="$TMP/p$n.img" bs=512 skip="$st" count="$sz" status=none
    STARTS[$n]="$st"
    echo "Partition $n: start $st, $((sz / 2048)) MiB"
  done
  read -r -p "Type WRITE to overwrite partitions $PARTS on the handheld's eMMC: " ans
  [ "$ans" = WRITE ] || { echo "Cancelled."; rkdeveloptool rd >/dev/null; exit 1; }
  for n in ${PARTS//,/ }; do
    echo "Writing partition $n ..."
    time rkdeveloptool wl "${STARTS[$n]}" "$TMP/p$n.img"
  done
else
  read -r -p "Type WRITE to overwrite the handheld's ENTIRE internal eMMC: " ans
  [ "$ans" = WRITE ] || { echo "Cancelled."; rkdeveloptool rd >/dev/null; exit 1; }
  time rkdeveloptool wl 0 "$SRC"
fi

echo "==> Verifying first 32 MiB read-back..."
rkdeveloptool rl 0 65536 "$TMP/check.bin" >/dev/null
if cmp -n $((65536 * 512)) "$SRC" "$TMP/check.bin"; then
  echo "FIRST 32 MiB VERIFIED: BYTE-FOR-BYTE MATCH!"
else
  echo "WARNING: first 32 MiB differ!" >&2
  exit 1
fi
rkdeveloptool rd
echo "==> Done! Handheld is rebooting straight off internal eMMC!"
