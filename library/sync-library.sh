#!/usr/bin/env bash
# Data-only rsync library sync onto a mounted TF2 microSD card (NEVER formats/flashes or deletes saves!).
# Usage: library/sync-library.sh <SOURCE_DIR> <TF2_MOUNTPOINT> [--dry-run]
set -euo pipefail

SRC="${1:-}"
DST="${2:-}"
DRY="${3:-}"

[ -d "$SRC" ] || { echo "Missing source directory: $SRC" >&2; exit 1; }
[ -d "$DST" ] || { echo "Missing target TF2 mountpoint: $DST" >&2; exit 1; }
mountpoint -q "$DST" || { echo "SAFETY REFUSAL: $DST is not a mountpoint!" >&2; exit 1; }

OPTS=(-rtv --modify-window=2 --info=progress2 --no-owner --no-group --no-perms)
[ "$DRY" = "--dry-run" ] && OPTS+=(--dry-run)

# Never overwrite existing player saves, states, or gameguy/keep
EXCLUDES=(
  --exclude='*.srm'
  --exclude='*.sav'
  --exclude='*.state*'
  --exclude='*.rtc'
  --exclude='keep/'
  --exclude='System Volume Information'
  --exclude='EUMONBMP.SYS'
  --exclude='*.CBM'
  --exclude='GameguyChords*'
  --exclude='GameguyRoom*'
  --exclude='GameguyAsters*'
  --exclude='GameguyDrip*'
  --exclude='GameguyProbe*'
  --exclude='GameguyTune*'
  --exclude='GameguyWalk*'
  --exclude='GameguyUSB*'
  --exclude='GameguyLink*'
  --exclude='GameguyDump*'
  --exclude='GameguySetup*'
)

echo "==> Syncing $SRC -> $DST (preserving existing saves & excluding legacy dev toys)..."
rsync "${OPTS[@]}" "${EXCLUDES[@]}" "$SRC/" "$DST/"
sync
df -h "$DST"
