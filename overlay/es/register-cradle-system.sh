#!/usr/bin/env bash
# Register top-level "Cradle" native system in EmulationStation across all es_systems.cfg variants
# (.cfg, .sd1, .sd2, .dual) so Gameguy, Handy, and Cradle live front-and-center with ZERO
# PortMaster dependency and survive SD1 <-> SD2 ROM card switching intact.
set -euo pipefail

[ "$(id -u)" = 0 ] || exec sudo "$0" "$@"

APPS_DIR="/opt/cradle/apps"
mkdir -p "$APPS_DIR"
chown ark:ark "$APPS_DIR" 2>/dev/null || true

BLOCK='	<system>
		<name>cradle</name>
		<fullname>Cradle</fullname>
		<path>/opt/cradle/apps/</path>
		<extension>.sh .SH</extension>
		<command>sudo perfmax %GOVERNOR% %ROM%; nice -n -19 %ROM%; sudo perfnorm</command>
		<platform>pc</platform>
		<theme>ports</theme>
		<manufacturer>sonofagoose</manufacturer>
		<release>2026</release>
		<hardware>native</hardware>
	</system>'

for cfg in /etc/emulationstation/es_systems.cfg \
           /etc/emulationstation/es_systems.cfg.sd1 \
           /etc/emulationstation/es_systems.cfg.sd2 \
           /etc/emulationstation/es_systems.cfg.dual; do
  [ -f "$cfg" ] || continue
  if grep -q '<name>cradle</name>' "$cfg"; then
    echo "already registered: $cfg"
    continue
  fi
  cp -n "$cfg" "${cfg}.cradle-bak" 2>/dev/null || true
  python3 - "$cfg" "$BLOCK" <<'PY'
import sys
path, block = sys.argv[1], sys.argv[2]
text = open(path, "r", encoding="utf-8").read()
marker = "<systemList>"
idx = text.find(marker)
if idx == -1:
    sys.exit(f"ERROR: {marker} not found in {path}")
pos = idx + len(marker)
out = text[:pos] + "\n" + block + text[pos:]
open(path, "w", encoding="utf-8").write(out)
print(f"registered top-level Cradle system in {path}")
PY
done
