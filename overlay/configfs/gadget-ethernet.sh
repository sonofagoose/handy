#!/usr/bin/env bash
# Cradle USB Ethernet gadget (CDC-ECM + DHCP + SSH).
# Works identically on Linux 4.4.189 and Linux 5.10.252; assigns deterministic 10.36.<N>.1/24.
set -euo pipefail

BOOT_MODE="${1:-interactive}"
SELF_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# shellcheck source=overlay/configfs/cradle-common.sh
source "$SELF_DIR/cradle-common.sh"

cradle_detect_unit
LOG=/var/log/cradle-usbnet.log
: > "$LOG" 2>/dev/null || LOG=/tmp/cradle-usbnet.log
save_boot_log() {
  [ -w /boot ] && cp -f "$LOG" /boot/cradle-usbnet.log 2>/dev/null || true
}
trap save_boot_log EXIT

log() { echo "[$(date +%T)] $*" | tee -a "$LOG"; }

log "cradle ethernet: mode=$BOOT_MODE unit=$CRADLE_UNIT_ID ip=$CRADLE_UNIT_IP kernel=$(uname -r) dr=$(cradle_dr_mode)"

# Ensure VBUS boost is OFF before entering peripheral gadget mode
cradle_vbus_off

cradle_sudo modprobe dwc2 2>>"$LOG" || true
cradle_sudo modprobe libcomposite 2>>"$LOG" || true
cradle_sudo modprobe usb_f_ecm 2>>"$LOG" || true

mountpoint -q /sys/kernel/config || cradle_sudo mount -t configfs none /sys/kernel/config

# Wait up to 10s for usb2-phy/usb_role and /sys/class/udc to appear after modular dwc2 probe (5.10)
ROLE=""
for _ in $(seq 1 20); do
  ROLE="$(cradle_role_path 2>/dev/null || true)"
  [ -n "$ROLE" ] && break
  sleep 0.5
done

if [ -n "$ROLE" ]; then
  # A present UDC means we are already in gadget mode; writing the phy role can fail
  # with EIO on peripheral-only DTBs and would abort the guest link for nothing.
  if [ -n "$(ls /sys/class/udc 2>/dev/null)" ]; then
    log "role: UDC present (gadget mode); skipping role write"
  else
    CUR="$(cat "$ROLE" 2>/dev/null || true)"
    if [ "$CUR" != "peripheral" ] && [ "$CUR" != "device" ]; then
      # Re-probe dwc2 after the role change so the gadget UDC comes back from host mode.
      if [ -e /sys/bus/platform/drivers/dwc2/ff300000.usb ]; then
        cradle_write /sys/bus/platform/drivers/dwc2/unbind ff300000.usb || true
      fi
      if [[ "$ROLE" == */usb_role/* ]]; then
        cradle_write "$ROLE" "device" 2>/dev/null || true
      else
        cradle_write "$ROLE" "peripheral" 2>/dev/null || true
      fi
      if [ ! -e /sys/bus/platform/drivers/dwc2/ff300000.usb ]; then
        cradle_write /sys/bus/platform/drivers/dwc2/bind ff300000.usb || true
      fi
      sleep 1
    fi
  fi
  log "role($ROLE)=$(cat "$ROLE" 2>/dev/null || echo UNKNOWN)"
else
  log "role: none found (ok if peripheral-only DTB)"
fi

UDC=""
for _ in $(seq 1 20); do
  UDC="$(ls /sys/class/udc 2>/dev/null | head -n1 || true)"
  [ -n "$UDC" ] && break
  sleep 0.5
done

if [ -z "$UDC" ]; then
  log "ERROR: No UDC found under /sys/class/udc after 10s (dr_mode=$(cradle_dr_mode))."
  dmesg | grep -iE 'dwc2|udc|otg|usb2phy|ff300000' | tail -n 30 >> "$LOG" 2>&1 || true
  exit 1
fi

cradle_sudo systemctl stop cradle-dhcp.service 2>/dev/null || true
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

# Write static DHCP env file & start cradle-dhcp without blocking boot transaction
cradle_sudo mkdir -p /run/cradle
cat <<EOF | cradle_sudo tee /run/cradle/dhcp.env >/dev/null
CRADLE_IF=${IF}
CRADLE_HOST_IP=${CRADLE_HOST_IP}
EOF

if [ ! -f /etc/systemd/system/cradle-dhcp.service ]; then
  cat <<'EOF' | cradle_sudo tee /etc/systemd/system/cradle-dhcp.service >/dev/null
[Unit]
Description=Cradle USB Ethernet DHCP (dnsmasq)
After=cradle-usbnet.service

[Service]
EnvironmentFile=/run/cradle/dhcp.env
ExecStart=/usr/sbin/dnsmasq --keep-in-foreground --conf-file=/dev/null --interface=${CRADLE_IF} --bind-interfaces --port=0 --dhcp-range=${CRADLE_HOST_IP},${CRADLE_HOST_IP},255.255.255.0,12h --dhcp-option=3 --dhcp-option=6 --dhcp-authoritative --log-facility=-
Restart=always
RestartSec=2

[Install]
WantedBy=multi-user.target
EOF
  [ "$BOOT_MODE" != "boot" ] && cradle_sudo systemctl daemon-reload || true
fi

if [ "$BOOT_MODE" = "boot" ]; then
  cradle_sudo systemctl restart --no-block cradle-dhcp.service 2>>"$LOG" || true
  cradle_sudo systemctl start --no-block ssh 2>>"$LOG" || cradle_sudo systemctl start --no-block sshd 2>>"$LOG" || true
else
  cradle_sudo systemctl restart cradle-dhcp.service 2>>"$LOG" || true
  cradle_sudo systemctl start ssh 2>>"$LOG" || cradle_sudo systemctl start sshd 2>>"$LOG" || true
fi

echo "ethernet" | cradle_sudo tee /run/cradle/mode >/dev/null
ip -4 addr show "$IF" >> "$LOG" 2>&1 || true
log "READY: usb=$IF ip=$CRADLE_UNIT_IP udc=$UDC"
echo "=== DMESG USB ===" >> "$LOG"
dmesg | grep -iE 'dwc2|usb2phy|ff300000|otg|extcon|vbus' | tail -n 30 >> "$LOG" 2>&1 || true
