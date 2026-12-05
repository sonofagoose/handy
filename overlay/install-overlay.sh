#!/usr/bin/env bash
# Idempotent single-run installer applying r36s-cradle Overlay v3 onto any fresh dArkOS4Clone
# release (TF1 SD card or internal eMMC, Linux 4.4.189 or 5.10.252).
#
# Usage: sudo overlay/install-overlay.sh [--usb-mode otg|peripheral] [--arm-guard] [--ssh-keys FILE]
set -euo pipefail

[ "$(id -u)" = 0 ] || exec sudo "$0" "$@"

ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
USB_MODE="otg"
ARM_GUARD=""
SSH_KEYS=""

while [ $# -gt 0 ]; do
  case "$1" in
    --usb-mode) USB_MODE="$2"; shift 2 ;;
    --arm-guard) ARM_GUARD="--arm-guard"; shift ;;
    --ssh-keys) SSH_KEYS="$2"; shift 2 ;;
    *) echo "Unknown arg: $1" >&2; exit 1 ;;
  esac
done

echo "==> Installing r36s-cradle Overlay v3 (usb-mode=$USB_MODE) ..."

# 1. Install Cradle runtime tree under /opt/cradle
mkdir -p /opt/cradle/{apps,bin,configfs,es,hooks,lib,netplay,portmaster,ui}
cp -f "$ROOT"/overlay/configfs/*.sh /opt/cradle/configfs/
cp -f "$ROOT"/overlay/es/*.sh /opt/cradle/es/
cp -f "$ROOT"/overlay/hooks/*.sh /opt/cradle/hooks/
cp -f "$ROOT"/overlay/portmaster/*.sh /opt/cradle/portmaster/
cp -f "$ROOT"/cradle/lib/native-launch.sh /opt/cradle/lib/
cp -f "$ROOT"/cradle/bin/cradle /opt/cradle/bin/cradle
cp -f "$ROOT"/cradle/Cradle.sh /opt/cradle/apps/Cradle.sh
cp -f "$ROOT"/cradle/ui/cradle_menu.py /opt/cradle/ui/cradle_menu.py
cp -rf "$ROOT"/netplay/* /opt/cradle/netplay/

chmod +x /opt/cradle/configfs/*.sh /opt/cradle/es/*.sh /opt/cradle/hooks/*.sh \
         /opt/cradle/portmaster/*.sh /opt/cradle/lib/native-launch.sh \
         /opt/cradle/bin/cradle /opt/cradle/apps/Cradle.sh /opt/cradle/ui/cradle_menu.py \
         /opt/cradle/netplay/*.sh
ln -sf /opt/cradle/bin/cradle /usr/local/bin/cradle

# 2. Install cradle-dtb-guard & DTBO overlays
install -m 755 "$ROOT/dtbo/cradle-dtb-guard" /usr/local/sbin/cradle-dtb-guard
mkdir -p /boot/consoles/dtbo
if [ -d "$ROOT/dtbo/build" ] && [ -f "$ROOT/dtbo/build/cradle-usb-otg.dtbo" ]; then
  cp -f "$ROOT"/dtbo/build/cradle-usb-*.dtbo /boot/consoles/dtbo/
elif command -v dtc >/dev/null 2>&1; then
  "$ROOT/dtbo/build-dtbo.sh"
  cp -f "$ROOT"/dtbo/build/cradle-usb-*.dtbo /boot/consoles/dtbo/
fi

# 3. Install SSH authorized keys (with StrictModes no for dArkOS 777 /etc + /home/ark)
if [ -z "$SSH_KEYS" ] && [ -f /boot/cradle-stage/authorized_keys ]; then
  SSH_KEYS="/boot/cradle-stage/authorized_keys"
fi
if [ -n "$SSH_KEYS" ] && [ -f "$SSH_KEYS" ]; then
  install -m 644 -o root -g root "$SSH_KEYS" /etc/ssh/cradle_authorized_keys
  CONF=$'AuthorizedKeysFile .ssh/authorized_keys /etc/ssh/cradle_authorized_keys /etc/ssh/gameguy_authorized_keys\nStrictModes no'
  if grep -q '^Include /etc/ssh/sshd_config.d' /etc/ssh/sshd_config 2>/dev/null; then
    mkdir -p /etc/ssh/sshd_config.d
    printf '%s\n' "$CONF" > /etc/ssh/sshd_config.d/cradle.conf
  elif ! grep -q cradle_authorized_keys /etc/ssh/sshd_config 2>/dev/null; then
    printf '\n%s\n' "$CONF" >> /etc/ssh/sshd_config
  fi
  systemctl restart ssh 2>/dev/null || systemctl restart sshd 2>/dev/null || true
fi

# 4. Install systemd services (disable legacy gameguy-usbnet if present to avoid UDC race)
install -m 644 "$ROOT/overlay/systemd/cradle-usbnet.service" /etc/systemd/system/cradle-usbnet.service
install -m 644 "$ROOT/overlay/systemd/cradle-dhcp.service" /etc/systemd/system/cradle-dhcp.service
install -m 644 "$ROOT/overlay/systemd/cradle-dtb-guard.service" /etc/systemd/system/cradle-dtb-guard.service
systemctl disable gameguy-usbnet.service 2>/dev/null || true
systemctl disable gameguy-dhcp.service 2>/dev/null || true
systemctl daemon-reload
systemctl enable cradle-usbnet.service cradle-dhcp.service cradle-dtb-guard.service

# 5. Register top-level "Cradle" EmulationStation carousel system (zero PortMaster dep)
/opt/cradle/es/register-cradle-system.sh

# 6. Apply declarative USB DTBO overlay if DTBO is present
if [ -f "/boot/consoles/dtbo/cradle-usb-${USB_MODE}.dtbo" ] && [ -f /boot/rk3326-r36s-type1-panel1-linux.dtb ]; then
  /opt/cradle/hooks/emmc-boot-files-cradle.sh /boot "$USB_MODE" $ARM_GUARD
fi

# 7. Bring up USB Ethernet right away if UDC is available
/opt/cradle/configfs/gadget-ethernet.sh || true

echo "==> r36s-cradle Overlay v3 installed cleanly!"
cradle status || true
