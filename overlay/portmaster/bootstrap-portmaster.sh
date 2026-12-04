#!/usr/bin/env bash
# OPTIONAL PortMaster bootstrap for dArkOS4Clone-20261126+.
# Note: Gameguy, Handy, and Cradle have ZERO PortMaster dependency (they use native
# /opt/inttools/gamecontrollerdb.txt + /opt/cradle/lib/native-launch.sh).
# Run this script ONLY if you want 3rd-party PC/indie native ports (SpaghettiKart,
# SM64CoopDX, Stardew Valley, Celeste, etc.) via PortMaster.
# Requires internet (e.g. via `cradle tether`).
set -euo pipefail

PM_DIR="/roms2/tools/PortMaster"
[ -d /roms2/tools ] || PM_DIR="/roms/tools/PortMaster"
mkdir -p "$PM_DIR"

echo "==> Installing PortMaster into $PM_DIR ..."
TMP="$(mktemp -d /tmp/pm-install.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT

wget -q --show-progress -O "$TMP/Install.PortMaster.sh" \
  "https://github.com/PortsMaster/PortMaster-GUI/releases/latest/download/Install.PortMaster.sh"
chmod +x "$TMP/Install.PortMaster.sh"
bash "$TMP/Install.PortMaster.sh"

echo "==> PortMaster installed. Verify control.txt:"
ls -la /opt/system/Tools/PortMaster/control.txt "$PM_DIR/control.txt" 2>/dev/null || true
