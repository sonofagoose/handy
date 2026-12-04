#!/usr/bin/env bash
# Fetch, verify, and unpack the pinned dArkOS4Clone base release into .cache/base/<tag>/
set -euo pipefail

ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
# shellcheck source=base/pinned-release.env
source "$ROOT/base/pinned-release.env"

OUT="$ROOT/.cache/base/$BASE_TAG"
mkdir -p "$OUT"

if ! ls "$OUT"/$BASE_ARCHIVE_GLOB >/dev/null 2>&1; then
  echo "==> Downloading $UPSTREAM_REPO@$BASE_TAG ($BASE_ARCHIVE_GLOB)..."
  gh release download "$BASE_TAG" -R "$UPSTREAM_REPO" -p "$BASE_ARCHIVE_GLOB" -D "$OUT" --clobber
else
  echo "==> Archives already present in $OUT"
fi

if [ ! -f "$OUT/SHA256SUMS" ]; then
  (cd "$OUT" && sha256sum $BASE_ARCHIVE_GLOB > SHA256SUMS)
fi
echo "==> Verifying archive checksums..."
(cd "$OUT" && sha256sum -c SHA256SUMS)

XZ_FILE="$OUT/${BASE_IMAGE_NAME}.xz"
IMG_FILE="$OUT/${BASE_IMAGE_NAME}"

if [ ! -f "$IMG_FILE" ]; then
  if [ ! -f "$XZ_FILE" ]; then
    PART1="$(ls "$OUT"/*.7z.001 | head -n1)"
    echo "==> Extracting 7z multi-volume archive ($PART1)..."
    7z x -y "-o$OUT" "$PART1"
  fi
  if [ -f "$XZ_FILE" ]; then
    echo "==> Decompressing $XZ_FILE (parallel xz)..."
    xz -dk -T0 "$XZ_FILE"
  fi
fi

ls -lh "$IMG_FILE"
echo "==> Partition table:"
/sbin/fdisk -l "$IMG_FILE" | sed -n '1,20p'
