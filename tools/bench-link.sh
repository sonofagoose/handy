#!/usr/bin/env bash
# Helper to verify and log a 1-cable Console-to-Console link benchmark between two units.
# Run while the HOST unit is linked to the GUEST unit (or inspect the saved log after reconnecting).
# Usage: tools/bench-link.sh <host_unit> <guest_unit>
set -euo pipefail

ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
HOST_U="${1:-134}"
GUEST_U="${2:-164}"

cat <<EOF
=== 1-Cable Console Link Benchmark Protocol (Host: $HOST_U <-> Guest: $GUEST_U) ===
1. Ensure Guest unit ($GUEST_U) is running Cradle Ethernet / Guest mode (dr_mode peripheral or otg in device role).
2. Unplug Host unit ($HOST_U) from the ThinkPad (so extcon reports USB=0 — VBUS safety interlock).
3. On Host unit ($HOST_U), open Cradle -> "Console Link: HOST", then plug ONE plain USB-C-to-C cable
   between the RIGHT (OTG) ports of unit $HOST_U and unit $GUEST_U.
4. Once Cradle reports "LINKED: peer=unit_${GUEST_U}", select "Run 1-Cable Link Latency Benchmark"
   (3000x32B @ 100Hz + 2000x1400B @ 200Hz).
5. Unplug the console-to-console cable, select "USB Ethernet (Dev / Guest Link)" on unit $HOST_U,
   plug unit $HOST_U back into the ThinkPad, and confirm:
     ./tools/cradle-host list
   reconnects with ZERO reboot!
EOF
