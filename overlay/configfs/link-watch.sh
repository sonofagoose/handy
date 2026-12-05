#!/usr/bin/env bash
# Cradle console-link disconnect watcher, run as a transient systemd service.
# When the peer interface disappears (cable pulled), return the host unit to USB Ethernet.
set -u

LOG=/var/log/cradle-link.log
[ -w /var/log ] || LOG=/tmp/cradle-link.log
log() { echo "[$(date +%T)] link-watch: $*" >> "$LOG"; }

IFACE="${1:-$(cat /run/cradle/link-iface 2>/dev/null || true)}"
[ -n "$IFACE" ] || { log "no interface; exiting"; exit 0; }

log "watching $IFACE"
while [ "$(cat /run/cradle/mode 2>/dev/null)" = link-host ]; do
  if [ ! -e "/sys/class/net/$IFACE" ]; then
    log "peer $IFACE gone; returning to USB Ethernet"
    exec /opt/cradle/configfs/role-switch.sh ethernet
  fi
  # Event-driven: wait for DELLINK, at most 5s, then re-check existence.
  timeout 5 ip monitor link 2>/dev/null | grep -m1 -E "Deleted [0-9]+: $IFACE:" >/dev/null
done
log "mode changed; exiting"
