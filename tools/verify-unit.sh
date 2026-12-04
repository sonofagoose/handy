#!/usr/bin/env bash
# Run a comprehensive read-only hardware, kernel, USB OTG, Mali, audio, and Cradle health probe on a unit.
# Usage: tools/verify-unit.sh [unit_id]
set -euo pipefail

ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
UNIT="${1:-}"

"$ROOT/tools/cradle-host" ssh $UNIT 'bash -s' <<'EOF'
set -u
echo "================ CRADLE UNIT VERIFICATION ================"
echo "Hostname : $(hostname)"
echo "Kernel   : $(uname -a)"
echo "Root FS  : $(findmnt -no SOURCE,FSTYPE,OPTIONS /)"
echo "Boot     : $(findmnt -no SOURCE,FSTYPE /boot)"
echo "DR Mode  : $(tr -d "\0" </proc/device-tree/usb@ff300000/dr_mode 2>/dev/null || echo unknown)"
echo "USB Role : $(cat /sys/class/usb_role/*/role /sys/devices/platform/*/*usb2-phy*/otg_mode 2>/dev/null | tr "\n" " ")"
echo "Extcon   : $(for e in /sys/class/extcon/extcon*/state; do [ -r "$e" ] && printf "%s:[%s] " "$(basename "$(dirname "$e")")" "$(tr "\n" " " <"$e")"; done)"
echo "UDC      : $(ls /sys/class/udc 2>/dev/null | tr "\n" " ")"
echo "Battery  : $(cat /sys/class/power_supply/battery/capacity 2>/dev/null)% ($(cat /sys/class/power_supply/battery/status 2>/dev/null)) | Temp: $(( $(cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null || echo 0) / 1000 ))C"
echo "--- USB Gadget Modules ---"
KVER="$(uname -r)"
ls "/lib/modules/$KVER/kernel/drivers/usb/gadget/function/" 2>/dev/null || echo "(no separate gadget function .ko dir — check built-in)"
grep -E 'usb_f_|libcomposite|dwc2|rndis_host|cdc_ether|snd-usb-audio' "/lib/modules/$KVER/modules.builtin" 2>/dev/null || true
echo "--- Audio & GPU ---"
aplay -l 2>/dev/null | head -n 10 || true
ls -la /dev/dri/card* /dev/mali* 2>/dev/null || true
command -v vulkaninfo >/dev/null 2>&1 && echo "vulkaninfo: present" || echo "vulkaninfo: not installed"
echo "--- Cradle Services & ES ---"
systemctl is-enabled cradle-usbnet.service cradle-dtb-guard.service cradle-dhcp.service gameguy-usbnet.service 2>/dev/null || true
ls -la /boot/cradle-dtb-trial /boot/consoles/dtbo/cradle-*.dtbo 2>/dev/null || true
grep -q '<name>cradle</name>' /etc/emulationstation/es_systems.cfg 2>/dev/null && echo "ES Cradle system: REGISTERED" || echo "ES Cradle system: not registered"
echo "--- Storage ---"
lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINT
echo "=========================================================="
EOF
