#!/usr/bin/env bash
# Configure RetroArch static LAN Netplay for 1-cable R36S-to-R36S sessions (10.36.X.1 <-> 10.36.X.2).
# Usage: apply-netplay.sh status | host | join [peer_ip] | off
set -euo pipefail

RA_CFG="/home/ark/.config/retroarch/retroarch.cfg"
[ -f "$RA_CFG" ] || { echo "RetroArch config not found at $RA_CFG" >&2; exit 1; }

set_kv() {
  local key="$1" val="$2"
  if grep -q "^${key} =" "$RA_CFG"; then
    sed -i "s|^${key} =.*|${key} = \"${val}\"|" "$RA_CFG"
  else
    printf '%s = "%s"\n' "$key" "$val" >> "$RA_CFG"
  fi
  chown ark:ark "$RA_CFG" 2>/dev/null || true
}

CMD="${1:-status}"
case "$CMD" in
  status)
    grep -E '^netplay_(mode|ip_address|ip_port|use_mitm_server|public_announce|delay_frames|input_latency_frames)' "$RA_CFG" || true
    ;;
  host)
    set_kv netplay_mode "false"
    set_kv netplay_ip_port "55435"
    set_kv netplay_use_mitm_server "false"
    set_kv netplay_public_announce "false"
    set_kv netplay_delay_frames "1"
    set_kv netplay_input_latency_frames_min "1"
    set_kv netplay_input_latency_frames_range "1"
    set_kv netplay_start_as_spectator "false"
    echo "RetroArch LAN Netplay configured as HOST (port 55435, relay OFF, delay=1 frame)."
    ;;
  join)
    PEER="${2:-}"
    if [ -z "$PEER" ]; then
      PEER="$(ip -4 route | awk '/10\.36\.[0-9]+\.0\/24/ {gsub(/\.0\/24/, ".1", $1); print $1; exit}')"
    fi
    [ -n "$PEER" ] || PEER="10.36.134.1"
    set_kv netplay_mode "true"
    set_kv netplay_ip_address "$PEER"
    set_kv netplay_ip_port "55435"
    set_kv netplay_use_mitm_server "false"
    set_kv netplay_public_announce "false"
    set_kv netplay_delay_frames "1"
    set_kv netplay_input_latency_frames_min "1"
    set_kv netplay_input_latency_frames_range "1"
    set_kv netplay_start_as_spectator "false"
    echo "RetroArch LAN Netplay configured as CLIENT -> ${PEER}:55435 (direct USB-C LAN)."
    ;;
  off)
    set_kv netplay_mode "false"
    echo "RetroArch Netplay client mode disabled."
    ;;
  *)
    echo "Usage: $0 status | host | join [peer_ip] | off" >&2
    exit 1
    ;;
esac
