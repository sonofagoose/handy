#!/usr/bin/env bash
# Cradle Composite USB-C Dock Mode (Linux 5.10.252 unlocked!).
# Exposes THREE USB functions simultaneously over one USB-C cable:
#   1. CDC-ECM Ethernet (10.36.<N>.1 SSH/rsync deploy)
#   2. USB Mass Storage (TF2 library card /dev/mmcblk1p1 — cleanly unmounted first, remounted on exit)
#   3. CDC-ACM Serial Rescue Console (/dev/ttyGS0 -> getty)
#
# Usage: gadget-composite.sh start|stop
set -euo pipefail

SELF_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# shellcheck source=overlay/configfs/cradle-common.sh
source "$SELF_DIR/cradle-common.sh"

ACTION="${1:-start}"
TF2_DEV="/dev/mmcblk1p1"
TF2_MNT="/roms2"

if [ "$ACTION" = "stop" ]; then
  cradle_sudo systemctl stop serial-getty@ttyGS0.service 2>/dev/null || true
  cradle_teardown_gadgets
  sleep 1
  if [ -b "$TF2_DEV" ] && [ -d "$TF2_MNT" ] && ! mountpoint -q "$TF2_MNT"; then
    cradle_sudo mount "$TF2_DEV" "$TF2_MNT" 2>/dev/null || cradle_sudo mount -a 2>/dev/null || true
  fi
  exec "$SELF_DIR/gadget-ethernet.sh"
fi

cradle_detect_unit

# Verify kernel supports mass_storage + acm (5.10.252 built-in; 4.4.189 lacks them)
KMM="$(cradle_kernel_mm)"
if [ "$KMM" = "4.4" ]; then
  echo "ERROR: Composite Dock requires Linux 5.10 (mass_storage + acm are absent on 4.4.189)." >&2
  echo "Switch kernels first via: cradle kernel 5.10" >&2
  exit 1
fi

cradle_vbus_off
cradle_sudo systemctl stop cradle-dhcp.service 2>/dev/null || true
cradle_sudo modprobe dwc2 2>/dev/null || true
cradle_sudo modprobe libcomposite 2>/dev/null || true
cradle_sudo modprobe usb_f_ecm 2>/dev/null || true
cradle_sudo modprobe usb_f_acm 2>/dev/null || true
cradle_sudo modprobe usb_f_mass_storage 2>/dev/null || true
mountpoint -q /sys/kernel/config || cradle_sudo mount -t configfs none /sys/kernel/config

if ROLE="$(cradle_role_path 2>/dev/null)"; then
  # A present UDC means we are already in gadget mode; the phy role write can fail on
  # peripheral-only DTBs, so only touch it when there is no UDC at all.
  if [ -z "$(ls /sys/class/udc 2>/dev/null)" ]; then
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
fi

UDC="$(ls /sys/class/udc 2>/dev/null | head -n1 || true)"
[ -n "$UDC" ] || { echo "ERROR: No UDC available." >&2; exit 1; }

# Safely unmount TF2 before exposing block device over USB Mass Storage (refuse if busy!)
EXPOSE_TF2=0
if [ -b "$TF2_DEV" ]; then
  if mountpoint -q "$TF2_MNT"; then
    if ! cradle_sudo umount "$TF2_MNT"; then
      echo "ERROR: Cannot unmount $TF2_MNT (busy — close running games/files first). Refusing corrupt dual-mount!" >&2
      exit 1
    fi
  fi
  EXPOSE_TF2=1
fi

cradle_teardown_gadgets

G=/sys/kernel/config/usb_gadget/cradle
cradle_sudo mkdir -p "$G/strings/0x409" "$G/configs/c.1/strings/0x409"
cradle_write "$G/idVendor" "0x1d6b"
cradle_write "$G/idProduct" "0x0105"
cradle_write "$G/bcdDevice" "0x0200"
cradle_write "$G/bcdUSB" "0x0200"
cradle_write "$G/bDeviceClass" "0xef"
cradle_write "$G/bDeviceSubClass" "0x02"
cradle_write "$G/bDeviceProtocol" "0x01"
cradle_write "$G/strings/0x409/manufacturer" "sonofagoose"
cradle_write "$G/strings/0x409/product" "R36S Cradle Dock unit $CRADLE_UNIT_ID"
cradle_write "$G/strings/0x409/serialnumber" "cradle-dock-$CRADLE_UNIT_ID"
cradle_write "$G/configs/c.1/strings/0x409/configuration" "ECM+UMS+ACM"
cradle_write "$G/configs/c.1/MaxPower" "250"

# Function 1: CDC-ECM Ethernet
cradle_sudo mkdir -p "$G/functions/ecm.usb0"
cradle_write "$G/functions/ecm.usb0/dev_addr" "$CRADLE_DEV_MAC"
cradle_write "$G/functions/ecm.usb0/host_addr" "$CRADLE_HOST_MAC"
cradle_sudo ln -s "$G/functions/ecm.usb0" "$G/configs/c.1/"

# Function 2: CDC-ACM Serial Rescue Console
cradle_sudo mkdir -p "$G/functions/acm.GS0"
cradle_sudo ln -s "$G/functions/acm.GS0" "$G/configs/c.1/"

# Function 3: USB Mass Storage exposing TF2 card (if inserted & cleanly unmounted)
if [ "$EXPOSE_TF2" = 1 ]; then
  cradle_sudo mkdir -p "$G/functions/mass_storage.tf2"
  cradle_write "$G/functions/mass_storage.tf2/stall" "0"
  cradle_write "$G/functions/mass_storage.tf2/lun.0/removable" "1"
  cradle_write "$G/functions/mass_storage.tf2/lun.0/ro" "0"
  cradle_write "$G/functions/mass_storage.tf2/lun.0/file" "$TF2_DEV"
  cradle_sudo ln -s "$G/functions/mass_storage.tf2" "$G/configs/c.1/"
fi

cradle_write "$G/UDC" "$UDC"
sleep 1

IF="$(cat "$G/functions/ecm.usb0/ifname" 2>/dev/null || echo usb0)"
cradle_sudo ip -4 addr flush dev "$IF" || true
cradle_sudo ip addr add "${CRADLE_UNIT_IP}/24" dev "$IF"
cradle_sudo ip link set "$IF" up
cradle_sudo systemctl restart cradle-dhcp.service || true
cradle_sudo systemctl start serial-getty@ttyGS0.service 2>/dev/null || true

mkdir -p /run/cradle
echo "composite-dock" | cradle_sudo tee /run/cradle/mode >/dev/null
echo "Composite Dock active: SSH=${CRADLE_UNIT_IP}, Serial=/dev/ttyGS0, TF2_UMS=${EXPOSE_TF2}"
