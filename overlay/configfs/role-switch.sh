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

LOG=/var/log/cradle-link.log
[ -w /var/log ] || LOG=/tmp/cradle-link.log
: >> "$LOG"
link_log() { echo "[$(date +%T)] $*" | tee -a "$LOG" 2>/dev/null || echo "[$(date +%T)] $*"; }

require_otg() {
  local dr
  dr="$(cradle_dr_mode)"
  if [ "$dr" != "otg" ]; then
    echo "ERROR: OTG dual-role required for '$MODE' (current dr_mode=$dr)." >&2
    exit 1
  fi
}

dwc2_unbind() {
  if [ -e /sys/bus/platform/drivers/dwc2/ff300000.usb ]; then
    link_log "unbinding dwc2"
    cradle_write /sys/bus/platform/drivers/dwc2/unbind ff300000.usb || true
  fi
}

dwc2_bind() {
  if [ ! -e /sys/bus/platform/drivers/dwc2/ff300000.usb ]; then
    link_log "binding dwc2"
    cradle_write /sys/bus/platform/drivers/dwc2/bind ff300000.usb || true
  fi
}

enter_host_role() {
  link_log "entering host role"
  cradle_sudo systemctl stop cradle-dhcp.service 2>/dev/null || true
  cradle_teardown_gadgets
  local role
  role="$(cradle_role_path)" || { link_log "ERROR: No USB role-switch sysfs node found."; return 1; }
  # dwc2 must re-probe AFTER the role change or the port stays a gadget with no host bus.
  dwc2_unbind
  link_log "writing host to $role"
  cradle_write "$role" "host" || { link_log "ERROR: role write failed"; return 1; }
  sleep 0.5
  link_log "role readback: $(cat "$role" 2>/dev/null || echo unknown)"
  dwc2_bind
  sleep 1
  link_log "dwc2 bound=$([ -e /sys/bus/platform/drivers/dwc2/ff300000.usb ] && echo yes || echo no) extcon=$(cradle_extcon_summary)"
  cradle_sudo dmesg 2>/dev/null | grep -iE 'dwc2|usb2phy|otg' | tail -10 >> "$LOG" 2>&1 || true
}

start_disconnect_watch() {
  local iface="$1" runner=""
  echo "$iface" > /run/cradle/link-iface 2>/dev/null || true
  link_log "watching $iface for peer disconnect"
  if command -v systemd-run >/dev/null 2>&1; then
    cradle_sudo systemctl stop cradle-link-watch.service 2>/dev/null || true
    if cradle_sudo systemd-run --unit=cradle-link-watch --collect --quiet --no-block \
         "$SELF_DIR/link-watch.sh" "$iface" >/dev/null 2>&1; then
      link_log "link-watch service started"
      return 0
    fi
  fi
  # Fallback for systems without systemd: detached netlink watcher.
  link_log "systemd-run unavailable; using detached watcher"
  command -v setsid >/dev/null 2>&1 && runner="setsid"
  $runner nohup bash -c '
    [ -e "/sys/class/net/$1" ] && ip monitor link | grep -m1 -E "Deleted [0-9]+: $1:"
    [ "$(cat /run/cradle/mode 2>/dev/null)" = link-host ] || exit 0
    exec "$2" ethernet
  ' _ "$iface" "$SELF_DIR/role-switch.sh" >/dev/null 2>&1 &
}

link_abort() {
  link_log "ABORT: $*"
  cradle_vbus_off || true
  local role
  role="$(cradle_role_path 2>/dev/null || true)"
  dwc2_unbind
  if [ -n "$role" ]; then
    cradle_write "$role" "peripheral" || true
  fi
  dwc2_bind
  if systemctl list-unit-files cradle-usbnet.service >/dev/null 2>&1; then
    cradle_sudo systemctl restart cradle-usbnet.service 2>/dev/null || true
  else
    "$SELF_DIR/gadget-ethernet.sh" interactive >> "$LOG" 2>&1 || true
  fi
  echo "Link failed: $* (returned to USB Ethernet; log $LOG)" >&2
  exit 1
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
    cradle_detect_unit
    link_log "link-host requested (unit $CRADLE_UNIT_ID)"
    if cradle_vbus_fed; then
      link_log "SAFETY REFUSAL: external 5V on OTG port (extcon USB=1)"
      echo "SAFETY REFUSAL: Unplug laptop/charger from OTG port first (extcon reports USB=1)!" >&2
      exit 2
    fi
    cradle_sudo modprobe cdc_ether 2>/dev/null || true
    cradle_sudo modprobe cdc_ncm 2>/dev/null || true
    enter_host_role || link_abort "host role bring-up failed"
    if ! cradle_vbus_on; then
      link_abort "could not enable 5V VBUS"
    fi
    mkdir -p /run/cradle
    echo "link-host" | cradle_sudo tee /run/cradle/mode >/dev/null
    link_log "host link active (5V on); waiting 45s for peer MAC 02:36:00:00:NN:02"
    LIF=""
    PEER_N=""
    for _ in $(seq 1 90); do
      for d in /sys/class/net/*; do
        bn="$(basename "$d")"
        [ "$bn" = "lo" ] && continue
        m="$(cat "$d/address" 2>/dev/null || true)"
        # Never match our own gadget MACs (they also end in :02).
        [ "$m" = "$CRADLE_HOST_MAC" ] && continue
        [ "$m" = "$CRADLE_DEV_MAC" ] && continue
        [[ "$m" =~ ^02:36:00:00:([0-9a-f]{2}):02$ ]] || continue
        drv="$(basename "$(readlink -f "$d/device/driver" 2>/dev/null || true)")"
        case "$drv" in
          cdc_ether|cdc_ncm|rndis_host|"") ;;
          *) link_log "skip $bn ($m): driver $drv"; continue ;;
        esac
        LIF="$bn"
        PEER_N="$((16#${BASH_REMATCH[1]}))"
        break
      done
      [ -n "$LIF" ] && break
      sleep 0.5
    done
    if [ -z "$LIF" ]; then
      link_log "timeout: no peer interface appeared"
      link_log "extcon: $(cradle_extcon_summary)"
      cradle_sudo dmesg 2>/dev/null | grep -iE 'dwc2|usb2phy|otg|cdc_ether' | tail -15 >> "$LOG" 2>&1 || true
      link_abort "no peer R36S appeared within 45s"
    fi
    cradle_sudo ip addr flush dev "$LIF" || true
    cradle_sudo ip addr replace "10.36.${PEER_N}.2/24" dev "$LIF" || link_abort "could not assign 10.36.${PEER_N}.2 on $LIF"
    cradle_sudo ip link set "$LIF" up || link_abort "could not bring $LIF up"
    link_log "LINKED: peer=unit_${PEER_N} remote=10.36.${PEER_N}.1 local=10.36.${PEER_N}.2 iface=${LIF}"
    echo "LINKED: peer=unit_${PEER_N} remote=10.36.${PEER_N}.1 local=10.36.${PEER_N}.2 iface=${LIF}"
    if ping -c 3 -W 1 "10.36.${PEER_N}.1"; then
      link_log "peer responds to ping"
    else
      link_log "WARNING: peer interface found but no ping reply"
    fi
    start_disconnect_watch "$LIF"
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
