#!/usr/bin/env bash
# Flash the pinned dArkOS4Clone base image onto a SPARE TF1 microSD card and pre-install
# console profile (clone type1 panel1), target kernel (5.10 or 4.4), Cradle DTBO overlay,
# SSH key, cradle-usbnet.service, and top-level Cradle ES system OFFLINE so Boot #1 comes up
# with 10.36.<N>.1 USB Ethernet SSH and Cradle ready immediately!
#
# Usage:
#   sudo base/prepare-test-sd.sh /dev/mmcblk0 [5.10|4.4] [otg|peripheral]
set -euo pipefail

[ "$(id -u)" = 0 ] || { echo "Run with sudo: sudo $0 /dev/mmcblkX [5.10|4.4] [otg|peripheral]" >&2; exit 1; }

ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
# shellcheck source=base/pinned-release.env
source "$ROOT/base/pinned-release.env"

DEV="${1:-}"
KERN="${2:-$DEFAULT_KERNEL}"
USB_MODE="${3:-otg}"
IMG="$ROOT/.cache/base/$BASE_TAG/$BASE_IMAGE_NAME"

[ -n "$DEV" ] && [ -b "$DEV" ] || { echo "Missing or invalid block device: '$DEV'" >&2; exit 1; }
[ -f "$IMG" ] || { echo "Missing unpacked image: $IMG (run base/fetch-base.sh first)" >&2; exit 1; }

# Hard safety guard: refuse internal OS drives (SATA/NVMe) or anything holding / or /home
TRAN="$(lsblk -ndo TRAN "$DEV" 2>/dev/null || true)"
case "$DEV" in
  /dev/sda*|/dev/nvme*) echo "REFUSING to write to internal disk $DEV!" >&2; exit 1 ;;
esac
if lsblk -npo MOUNTPOINT "$DEV" | grep -qE '^/(|boot|home|boot/efi)$'; then
  echo "REFUSING to write to mounted system disk $DEV!" >&2; exit 1
fi

SIZE_GB="$(lsblk -ndo SIZE "$DEV")"
echo "================================================================"
echo "  TARGET DEVICE : $DEV ($SIZE_GB, tran=${TRAN:-mmc})"
echo "  BASE IMAGE    : $BASE_IMAGE_NAME ($BASE_TAG)"
echo "  CONSOLE       : $CONSOLE_PROFILE"
echo "  KERNEL        : $KERN"
echo "  INITIAL USB   : $USB_MODE (plus rk3326-emmc.dtbo for eMMC read/install)"
echo "================================================================"
lsblk -o NAME,SIZE,FSTYPE,LABEL,UUID,MOUNTPOINT "$DEV"
echo ""
read -r -p "Type YES_FLASH_${DEV##*/} to erase $DEV and write the spare test card: " CONFIRM
[ "$CONFIRM" = "YES_FLASH_${DEV##*/}" ] || { echo "Aborted."; exit 1; }

for p in "${DEV}"*; do
  [ "$p" = "$DEV" ] && continue
  findmnt -n "$p" >/dev/null 2>&1 && umount "$p" || true
done

echo "==> Writing $IMG -> $DEV ..."
dd if="$IMG" of="$DEV" bs=4M conv=fsync status=progress
sync
partprobe "$DEV" || true
udevadm settle || sleep 2

P1="${DEV}p1"; [ -b "$P1" ] || P1="${DEV}1"
P2="${DEV}p2"; [ -b "$P2" ] || P2="${DEV}2"
MNT_BOOT="$(mktemp -d /tmp/cradle-boot.XXXXXX)"
MNT_ROOT="$(mktemp -d /tmp/cradle-root.XXXXXX)"
trap 'mountpoint -q "$MNT_BOOT" && umount "$MNT_BOOT"; mountpoint -q "$MNT_ROOT" && umount "$MNT_ROOT"; rmdir "$MNT_BOOT" "$MNT_ROOT" 2>/dev/null || true' EXIT

mount "$P1" "$MNT_BOOT"
mount "$P2" "$MNT_ROOT"

C="$MNT_BOOT/consoles"
KDIR=""; [ "$KERN" = "5.10" ] && KDIR="5.10/"
SRC_DTB="$C/$CONSOLE_PROFILE/${KDIR}${DTB_FILENAME}"
SRC_IMG="$C/kernel/${KERN}/Image"
[ "$KERN" = "4.4" ] && SRC_IMG="$C/kernel/arkos4clone_fix/Image"
SRC_BOOT="$C/$CONSOLE_PROFILE/boot.ini"

[ -f "$SRC_DTB" ] || { echo "Missing DTB in image: $SRC_DTB" >&2; exit 1; }
[ -f "$SRC_IMG" ] || { echo "Missing kernel Image in image: $SRC_IMG" >&2; exit 1; }
[ -f "$SRC_BOOT" ] || { echo "Missing boot.ini in image: $SRC_BOOT" >&2; exit 1; }

echo "==> Selecting $CONSOLE_PROFILE ($KERN) on BOOT partition..."
cp -f "$SRC_IMG" "$MNT_BOOT/Image"
cp -f "$SRC_BOOT" "$MNT_BOOT/boot.ini"
cp -f "$SRC_DTB" "$MNT_BOOT/${DTB_FILENAME}.stock"

"$ROOT/dtbo/build-dtbo.sh"
DTBO="$ROOT/dtbo/build/cradle-usb-${USB_MODE}.dtbo"
EMMC_DTBO="$C/dtbo/rk3326-emmc.dtbo"
mkdir -p "$MNT_BOOT/consoles/dtbo"
cp -f "$ROOT/dtbo/build/cradle-usb-otg.dtbo" "$MNT_BOOT/consoles/dtbo/"
cp -f "$ROOT/dtbo/build/cradle-usb-peripheral.dtbo" "$MNT_BOOT/consoles/dtbo/"

if [ -f "$EMMC_DTBO" ]; then
  echo "==> Applying rk3326-emmc.dtbo + $(basename "$DTBO") via fdtoverlay..."
  fdtoverlay -i "$SRC_DTB" -o "$MNT_BOOT/$DTB_FILENAME" "$EMMC_DTBO" "$DTBO"
else
  echo "==> Applying $(basename "$DTBO") via fdtoverlay..."
  fdtoverlay -i "$SRC_DTB" -o "$MNT_BOOT/$DTB_FILENAME" "$DTBO"
fi
fdtput -d "$MNT_BOOT/$DTB_FILENAME" /vbus_host regulator-always-on 2>/dev/null || true

echo "==> Pre-installing r36s-cradle Overlay v3 offline into rootfs ($P2)..."
mkdir -p "$MNT_ROOT/opt/cradle"/{apps,bin,configfs,es,hooks,lib,netplay,portmaster,ui} "$MNT_ROOT/etc/cradle"
cp -f "$ROOT"/overlay/configfs/*.sh "$MNT_ROOT/opt/cradle/configfs/"
cp -f "$ROOT"/overlay/es/*.sh "$MNT_ROOT/opt/cradle/es/"
cp -f "$ROOT"/overlay/hooks/*.sh "$MNT_ROOT/opt/cradle/hooks/"
cp -f "$ROOT"/overlay/portmaster/*.sh "$MNT_ROOT/opt/cradle/portmaster/"
cp -f "$ROOT"/cradle/lib/native-launch.sh "$MNT_ROOT/opt/cradle/lib/"
cp -f "$ROOT"/cradle/bin/cradle "$MNT_ROOT/opt/cradle/bin/cradle"
cp -f "$ROOT"/cradle/Cradle.sh "$MNT_ROOT/opt/cradle/apps/Cradle.sh"
cp -f "$ROOT"/cradle/ui/cradle_menu.py "$MNT_ROOT/opt/cradle/ui/cradle_menu.py"
cp -rf "$ROOT"/netplay/* "$MNT_ROOT/opt/cradle/netplay/"
chmod +x "$MNT_ROOT"/opt/cradle/configfs/*.sh "$MNT_ROOT"/opt/cradle/es/*.sh \
         "$MNT_ROOT"/opt/cradle/hooks/*.sh "$MNT_ROOT"/opt/cradle/portmaster/*.sh \
         "$MNT_ROOT"/opt/cradle/lib/native-launch.sh "$MNT_ROOT"/opt/cradle/bin/cradle \
         "$MNT_ROOT"/opt/cradle/apps/Cradle.sh "$MNT_ROOT"/opt/cradle/ui/cradle_menu.py \
         "$MNT_ROOT"/opt/cradle/netplay/*.sh
ln -sf /opt/cradle/bin/cradle "$MNT_ROOT/usr/local/bin/cradle"
install -m 755 "$ROOT/dtbo/cradle-dtb-guard" "$MNT_ROOT/usr/local/sbin/cradle-dtb-guard"
echo "$USB_MODE" > "$MNT_ROOT/etc/cradle/usb-dr-mode"

# Enable cradle-usbnet + cradle-dhcp + cradle-dtb-guard on Boot #1 via systemd wants symlinks
install -m 644 "$ROOT/overlay/systemd/cradle-usbnet.service" "$MNT_ROOT/etc/systemd/system/cradle-usbnet.service"
install -m 644 "$ROOT/overlay/systemd/cradle-dhcp.service" "$MNT_ROOT/etc/systemd/system/cradle-dhcp.service"
install -m 644 "$ROOT/overlay/systemd/cradle-dtb-guard.service" "$MNT_ROOT/etc/systemd/system/cradle-dtb-guard.service"
mkdir -p "$MNT_ROOT/etc/systemd/system/multi-user.target.wants"
ln -sf /etc/systemd/system/cradle-usbnet.service "$MNT_ROOT/etc/systemd/system/multi-user.target.wants/cradle-usbnet.service"
ln -sf /etc/systemd/system/cradle-dhcp.service "$MNT_ROOT/etc/systemd/system/multi-user.target.wants/cradle-dhcp.service"
ln -sf /etc/systemd/system/cradle-dtb-guard.service "$MNT_ROOT/etc/systemd/system/multi-user.target.wants/cradle-dtb-guard.service"

# Pre-install SSH public key & StrictModes no so Boot #1 accepts SSH over 10.36.<N>.1 immediately
PUB_KEY="${CRADLE_SSH_PUB:-/home/moth/Projects/gameguy/.tools/ssh/gameguy_r36s.pub}"
if [ -f "$PUB_KEY" ]; then
  install -m 644 -o root -g root "$PUB_KEY" "$MNT_ROOT/etc/ssh/cradle_authorized_keys"
  CONF=$'AuthorizedKeysFile .ssh/authorized_keys /etc/ssh/cradle_authorized_keys /etc/ssh/gameguy_authorized_keys\nStrictModes no'
  if grep -q '^Include /etc/ssh/sshd_config.d' "$MNT_ROOT/etc/ssh/sshd_config" 2>/dev/null; then
    mkdir -p "$MNT_ROOT/etc/ssh/sshd_config.d"
    printf '%s\n' "$CONF" > "$MNT_ROOT/etc/ssh/sshd_config.d/cradle.conf"
  elif ! grep -q cradle_authorized_keys "$MNT_ROOT/etc/ssh/sshd_config" 2>/dev/null; then
    printf '\n%s\n' "$CONF" >> "$MNT_ROOT/etc/ssh/sshd_config"
  fi
  echo "==> Pre-installed SSH authorized key from $PUB_KEY"
fi

# Register top-level Cradle EmulationStation carousel offline across all es_systems.cfg variants
BLOCK='	<system>
		<name>cradle</name>
		<fullname>Cradle</fullname>
		<path>/opt/cradle/apps/</path>
		<extension>.sh .SH</extension>
		<command>sudo perfmax %GOVERNOR% %ROM%; nice -n -19 %ROM%; sudo perfnorm</command>
		<platform>pc</platform>
		<theme>ports</theme>
		<manufacturer>sonofagoose</manufacturer>
		<release>2026</release>
		<hardware>native</hardware>
	</system>'

for cfg in "$MNT_ROOT"/etc/emulationstation/es_systems.cfg \
           "$MNT_ROOT"/etc/emulationstation/es_systems.cfg.sd1 \
           "$MNT_ROOT"/etc/emulationstation/es_systems.cfg.sd2 \
           "$MNT_ROOT"/etc/emulationstation/es_systems.cfg.dual; do
  [ -f "$cfg" ] || continue
  grep -q '<name>cradle</name>' "$cfg" && continue
  cp -n "$cfg" "${cfg}.cradle-bak" 2>/dev/null || true
  python3 - "$cfg" "$BLOCK" <<'PY'
import re, sys
path, block = sys.argv[1], sys.argv[2]
text = open(path, "r", encoding="utf-8").read()
m = re.search(r"<systemList\b[^>]*>", text)
if m:
    pos = m.end()
    open(path, "w", encoding="utf-8").write(text[:pos] + "\n" + block + text[pos:])
    print(f"registered top-level Cradle in {path}")
PY
done

sync
echo "==> Boot & rootfs pre-configuration complete!"
df -h "$MNT_BOOT" "$MNT_ROOT"
echo "==> Safely eject $DEV, insert into Black 134 TF1 slot, power on, and plug USB-C into RIGHT OTG port!"
