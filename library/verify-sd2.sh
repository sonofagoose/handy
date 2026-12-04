#!/usr/bin/env bash
# Verify TF2 (/roms2) health, free headroom, Cradle top-level registration, and clean Ports hygiene on a unit.
# Usage: library/verify-sd2.sh <unit_id>
set -euo pipefail

ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
UNIT="${1:-164}"

"$ROOT/tools/cradle-host" ssh "$UNIT" 'bash -s' <<'EOF'
set -u
echo "=== /roms2 mount & free space ==="
findmnt /roms2 || echo "WARNING: /roms2 NOT mounted!"
df -h /roms2 /roms / 2>/dev/null || true

echo "=== Top-level Cradle apps (/opt/cradle/apps) ==="
ls -la /opt/cradle/apps 2>/dev/null || echo "(not yet installed)"
grep -q '<name>cradle</name>' /etc/emulationstation/es_systems.cfg 2>/dev/null && echo "ES Cradle system: REGISTERED" || echo "ES Cradle system: MISSING"

echo "=== /roms2/ports hygiene check ==="
if [ -d /roms2/ports ]; then
  ls -la /roms2/ports
  STRAY=$(find /roms2/ports -maxdepth 1 \( -name 'GameguyChords*' -o -name 'GameguyRoom*' -o -name 'GameguyProbe*' -o -name 'GameguyUSB*' -o -name 'GameguyLink*' -o -name 'GameguyDump*' -o -name 'GameguySetup*' \))
  if [ -n "$STRAY" ]; then
    echo "WARNING: Stray dev/toy scripts found in /roms2/ports:"
    echo "$STRAY"
  else
    echo "Ports hygiene: CLEAN (zero stray dev toys)"
  fi
fi

echo "=== PortMaster status (optional for 3rd-party ports) ==="
ls -la /opt/system/Tools/PortMaster/control.txt /roms2/tools/PortMaster/control.txt 2>/dev/null || echo "(PortMaster not installed — fine for native Gameguy/Handy/Cradle)"
EOF
