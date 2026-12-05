#!/usr/bin/env bash
# Unified USB OTG role manager (4.4.189 & 5.10.252) with HARD extcon USB=1 VBUS interlock.
#
# Usage: role-switch.sh <mode>
#   ethernet    - USB peripheral Ethernet gadget (default dev/deploy & Guest link mode)
#   dock        - 5.10 Composite Dock (Ethernet + TF2 Mass Storage + Serial ACM)
#   dock-stop   - Cleanly leave Composite Dock, remount /roms2, return to Ethernet
#   link-host   - 1-cable Console-to-Console Host (checks USB=0 -> gpio-100 5V -> Host -> find peer)
#   tether      - Phone USB Tethering Host (Android rndis_host/cdc_ether -> DHCP -> internet)
#   midi-host   - USB-Host MIDI/Audio Host (checks USB=0 -> gpio-100 5V -> Host -> ALSA/MIDI)
set -euo pipefail

SELF_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# shellcheck source=overlay/configfs/cradle-common.sh
source "$SELF_DIR/cradle-common.sh"

MODE="${1:-}"
[ -n "$MODE" ] || { sed -n '2,10p' "$0"; exit 1; }

require_otg() {
  local dr
  dr="$(cradle_dr_mode)"
  if [ "$dr" != "otg" ]; then
    echo "ERROR: OTG dual-role required for '$MODE' (current dr_mode=$dr)." >&2
    exit 1
  fi
}

enter_host_role() {
  cradle_sudo systemctl stop cradle-dhcp.service 2>/dev/null || true
  cradle_teardown_gadgets
  local role
  role="$(cradle_role_path)" || { echo "ERROR: No USB role-switch sysfs node found." >&2; exit 1; }
  cradle_write "$role" "host"
  sleep 1
}

case "$MODE" in
  ethernet|link-guest)
    exec "$SELF_DIR/gadget-ethernet.sh"
    ;;
  dock)
    exec "$SELF_DIR/gadget-composite.sh" start
    ;;
  dock-stop)
    exec "$SELF_DIR/gadget-composite.sh" stop
    ;;
  link-host)
    require_otg
    if cradle_vbus_fed; then
      echo "SAFETY REFUSAL: Unplug laptop/charger from OTG port first (extcon reports USB=1)!" >&2
      exit 2
    fi
    cradle_sudo modprobe cdc_ether 2>/dev/null || true
    cradle_sudo modprobe cdc_ncm 2>/dev/null || true
    enter_host_role
    cradle_vbus_on
    mkdir -p /run/cradle
    echo "link-host" | cradle_sudo tee /run/cradle/mode >/dev/null
    echo "Host link active (5V VBUS ON). Waiting up to 45s for peer R36S (02:36:00:00:NN:02)..."
    LIF=""
    PEER_N=""
    for _ in $(seq 1 90); do
      for d in /sys/class/net/*; do
        m="$(cat "$d/address" 2>/dev/null || true)"
        if [[ "$m" =~ ^02:36:00:00:([0-9a-f]{2}):02$ ]]; then
          LIF="$(basename "$d")"
          PEER_N="$((16#${BASH_REMATCH[1]}))"
          break
        fi
      done
      [ -n "$LIF" ] && break
      sleep 0.5
    done
    if [ -z "$LIF" ]; then
      echo "No peer R36S appeared within 45s. Leaving host active or run 'cradle eth' to revert." >&2
      exit 1
    fi
    cradle_sudo ip addr flush dev "$LIF" || true
    cradle_sudo ip addr add "10.36.${PEER_N}.2/24" dev "$LIF"
    cradle_sudo ip link set "$LIF" up
    echo "LINKED: peer=unit_${PEER_N} remote=10.36.${PEER_N}.1 local=10.36.${PEER_N}.2 iface=${LIF}"
    ping -c 3 -W 1 "10.36.${PEER_N}.1" || true
    ;;
  tether)
    require_otg
    cradle_sudo modprobe rndis_host 2>/dev/null || true
    cradle_sudo modprobe cdc_ether 2>/dev/null || true
    cradle_sudo modprobe cdc_eem 2>/dev/null || true
    # Do NOT force 5V VBUS onto a phone that is already supplying USB VBUS
    cradle_vbus_off
    enter_host_role
    mkdir -p /run/cradle
    echo "tether" | cradle_sudo tee /run/cradle/mode >/dev/null
    echo "Waiting up to 30s for Android USB tether interface (usb0/eth0/enx*)..."
    TIF=""
    for _ in $(seq 1 60); do
      for d in /sys/class/net/*; do
        bn="$(basename "$d")"
        [ "$bn" = "lo" ] && continue
        if [ -e "$d/device/uevent" ] && grep -qiE 'rndis_host|cdc_ether|cdc_ncm|cdc_eem' "$d/device/uevent" 2>/dev/null; then
          TIF="$bn"
          break
        fi
      done
      [ -n "$TIF" ] && break
      sleep 0.5
    done
    [ -n "$TIF" ] || { echo "No USB tethering interface detected. Enable 'USB Tethering' on phone." >&2; exit 1; }
    cradle_sudo ip link set "$TIF" up
    if command -v nmcli >/dev/null 2>&1; then
      cradle_sudo nmcli dev set "$TIF" managed yes 2>/dev/null || true
      cradle_sudo nmcli dev connect "$TIF" || true
      sleep 2
    elif command -v dhclient >/dev/null 2>&1; then
      cradle_sudo dhclient -v "$TIF"
    elif command -v udhcpc >/dev/null 2>&1; then
      cradle_sudo udhcpc -i "$TIF" -n -q
    else
      echo "ERROR: No DHCP client (nmcli/dhclient/udhcpc) found." >&2
      exit 1
    fi
    cradle_sudo timedatectl set-ntp 1 2>/dev/null || true
    echo "TETHER UP on $TIF:"
    ip -4 addr show "$TIF"
    ping -c 2 -W 2 1.1.1.1 || true
    ;;
  midi-host)
    require_otg
    if cradle_vbus_fed; then
      echo "SAFETY REFUSAL: Unplug laptop/charger from OTG port first (extcon reports USB=1)!" >&2
      exit 2
    fi
    cradle_sudo modprobe snd_usb_audio 2>/dev/null || true
    cradle_sudo modprobe snd_seq_midi 2>/dev/null || true
    enter_host_role
    cradle_vbus_on
    mkdir -p /run/cradle
    echo "midi-host" | cradle_sudo tee /run/cradle/mode >/dev/null
    sleep 2
    echo "USB-Host MIDI/Audio active (5V VBUS ON):"
    amidi -l 2>/dev/null || true
    aplay -l 2>/dev/null || true
    ;;
  *)
    echo "Unknown mode: $MODE" >&2
    exit 1
    ;;
esac
