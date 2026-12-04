#!/usr/bin/env bash
# Cradle USB Ethernet gadget (CDC-ECM + DHCP + SSH).
# Works identically on Linux 4.4.189 and Linux 5.10.252; assigns deterministic 10.36.<N>.1/24.
set -euo pipefail

SELF_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# shellcheck source=overlay/configfs/cradle-common.sh
source "$SELF_DIR/cradle-common.sh"

cradle_detect_unit
LOG=/tmp/cradle-usbnet.log
: > "$LOG" 2>/dev/null || LOG=/dev/null

log() { echo "[$(date +%T)] $*" | tee -a "$LOG"; }

log "cradle ethernet: unit=$CRADLE_UNIT_ID ip=$CRADLE_UNIT_IP kernel=$(uname -r) dr=$(cradle_dr_mode)"

# Ensure VBUS boost is OFF before entering peripheral gadget mode
cradle_vbus_off

cradle_sudo modprobe dwc2 2>>"$LOG" || true
cradle_sudo modprobe libcomposite 2>>"$LOG" || true
cradle_sudo modprobe usb_f_ecm 2>>"$LOG" || true

mountpoint -q /sys/kernel/config || cradle_sudo mount -t configfs none /sys/kernel/config

# If dual-role, switch controller back to peripheral cleanly
if ROLE="$(cradle_role_path 2>/dev/null)"; then
  CUR="$(cat "$ROLE" 2>/dev/null || true)"
  if [ "$CUR" != "peripheral" ] && [ "$CUR" != "device" ]; then
    # 5.10 usb_role uses "device"; 4.4 otg_mode uses "peripheral"
    if [[ "$ROLE" == */usb_role/* ]]; then
      cradle_write "$ROLE" "device"
    else
      cradle_write "$ROLE" "peripheral"
    fi
    sleep 1
  fi
  log "role($ROLE)=$(cat "$ROLE" 2>/dev/null || true)"
fi

UDC="$(ls /sys/class/udc 2>/dev/null | head -n1 || true)"
if [ -z "$UDC" ]; then
  log "ERROR: No UDC found under /sys/class/udc (dr_mode=$(cradle_dr_mode))."
  exit 1
fi

cradle_teardown_gadgets

G=/sys/kernel/config/usb_gadget/cradle
cradle_sudo mkdir -p "$G/strings/0x409" "$G/configs/c.1/strings/0x409" "$G/functions/ecm.usb0"
cradle_write "$G/idVendor" "0x1d6b"
cradle_write "$G/idProduct" "0x0104"
cradle_write "$G/bcdDevice" "0x0200"
cradle_write "$G/bcdUSB" "0x0200"
cradle_write "$G/strings/0x409/manufacturer" "sonofagoose"
cradle_write "$G/strings/0x409/product" "R36S Cradle unit $CRADLE_UNIT_ID"
cradle_write "$G/strings/0x409/serialnumber" "cradle-$CRADLE_UNIT_ID"
cradle_write "$G/configs/c.1/strings/0x409/configuration" "Cradle-ECM"
cradle_write "$G/configs/c.1/MaxPower" "100"
cradle_write "$G/functions/ecm.usb0/dev_addr" "$CRADLE_DEV_MAC"
cradle_write "$G/functions/ecm.usb0/host_addr" "$CRADLE_HOST_MAC"
cradle_sudo ln -s "$G/functions/ecm.usb0" "$G/configs/c.1/"
cradle_write "$G/UDC" "$UDC"
sleep 1

IF="$(cat "$G/functions/ecm.usb0/ifname" 2>/dev/null || echo usb0)"
# Flush IPv4 ONLY so IPv6 link-local fallback stays intact
cradle_sudo ip -4 addr flush dev "$IF" || true
cradle_sudo ip addr add "${CRADLE_UNIT_IP}/24" dev "$IF"
cradle_sudo ip link set "$IF" up

# Managed systemd DHCP unit (never inside ES cgroup, logs to journal, no /tmp nobody permission bug)
cat <<EOF | cradle_sudo tee /etc/systemd/system/cradle-dhcp.service >/dev/null
[Unit]
Description=Cradle USB Ethernet DHCP (dnsmasq)
After=network-pre.target

[Service]
ExecStart=/usr/sbin/dnsmasq --keep-in-foreground --conf-file=/dev/null --interface=${IF} --bind-interfaces --port=0 --dhcp-range=${CRADLE_HOST_IP},${CRADLE_HOST_IP},255.255.255.0,12h --dhcp-option=3 --dhcp-option=6 --dhcp-authoritative --log-facility=-
Restart=always
RestartSec=2

[Install]
WantedBy=multi-user.target
EOF

cradle_sudo systemctl daemon-reload
cradle_sudo systemctl restart cradle-dhcp.service
cradle_sudo systemctl start ssh 2>/dev/null || cradle_sudo systemctl start sshd 2>/dev/null || true

mkdir -p /run/cradle
echo "ethernet" | cradle_sudo tee /run/cradle/mode >/dev/null
log "READY: usb=$IF ip=$CRADLE_UNIT_IP udc=$UDC"
