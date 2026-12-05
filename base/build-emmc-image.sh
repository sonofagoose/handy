#!/usr/bin/env bash
# Build an exact 7,818,182,656-byte (7.28 GiB, 15,269,888 sectors) eMMC image on the host ThinkPad
# from the pinned dArkOS4Clone base image + r36s-cradle Overlay v3.
#
# Uses mkfs.btrfs -m single -d single -O ^free-space-tree with compress=zlib (compatible with BOTH
# Linux 5.10.252 and 4.4.189, avoiding DUP metadata bloat so >1 GiB stays free on 8 GB eMMC!).
# Zero TF1 SD card or finger-holding required — flash straight via base/flash-emmc-usb.sh!
#
# Usage: sudo base/build-emmc-image.sh [5.10|4.4] [otg|peripheral]
set -euo pipefail

[ "$(id -u)" = 0 ] || { echo "Run with sudo: sudo $0 [5.10|4.4] [otg|peripheral]" >&2; exit 1; }

ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
# shellcheck source=base/pinned-release.env
source "$ROOT/base/pinned-release.env"

KERN="${1:-$DEFAULT_KERNEL}"
USB_MODE="${2:-otg}"
SRC_IMG="$ROOT/.cache/base/$BASE_TAG/$BASE_IMAGE_NAME"
OUT_DIR="$ROOT/.cache/emmc"
OUT_IMG="$OUT_DIR/r36s-cradle-${BASE_TAG}-${KERN}-${USB_MODE}-emmc.img"

EMMC_BYTES=7818182656   # 15,269,888 sectors (both Black 134 & Purple 164 Samsung 8GB eMCP)
ROMS_MIB=1024
EMMC_MIB=$((EMMC_BYTES / 1048576))   # 7456 MiB
ROOT_MIB=$((EMMC_MIB - 16 - 256 - ROMS_MIB)) # 6160 MiB

[ -f "$SRC_IMG" ] || { echo "Missing base image: $SRC_IMG (run base/fetch-base.sh first)" >&2; exit 1; }
mkdir -p "$OUT_DIR"

"$ROOT/dtbo/build-dtbo.sh"

# Build temporary work directories and clean loop/mounts on exit
WORK="$(mktemp -d /tmp/cradle-emmc-build.XXXXXX)"
SRC_LOOP=""
DST_LOOP=""
cleanup() {
  set +e
  for d in "$WORK"/src_boot "$WORK"/src_root "$WORK"/dst_boot "$WORK"/dst_root "$WORK"/dst_roms; do
    mountpoint -q "$d" && umount "$d"
  done
  [ -n "$SRC_LOOP" ] && losetup -d "$SRC_LOOP" 2>/dev/null || true
  [ -n "$DST_LOOP" ] && losetup -d "$DST_LOOP" 2>/dev/null || true
  rm -rf "$WORK"
}
trap cleanup EXIT
mkdir -p "$WORK"/{src_boot,src_root,dst_boot,dst_root,dst_roms}

echo "==> Creating exact ${EMMC_BYTES}-byte eMMC image: $OUT_IMG ..."
rm -f "$OUT_IMG" "$OUT_IMG.sha256"
truncate -s "$EMMC_BYTES" "$OUT_IMG"

echo "==> Copying U-Boot bootloader (sectors 64..32767) from $BASE_IMAGE_NAME ..."
dd if="$SRC_IMG" of="$OUT_IMG" bs=512 skip=64 seek=64 count=32704 conv=notrunc status=none

echo "==> Partitioning eMMC image (p1=256M FAT32, p2=${ROOT_MIB}M btrfs, p3=${ROMS_MIB}M exFAT)..."
sfdisk -q "$OUT_IMG" <<PART
label: dos
start=32768, size=256MiB, type=c, bootable
start=557056, size=${ROOT_MIB}MiB, type=83
start=$((557056 + ROOT_MIB * 2048)), type=7
PART

SRC_LOOP="$(losetup --find --show -P --read-only "$SRC_IMG")"
DST_LOOP="$(losetup --find --show -P "$OUT_IMG")"
udevadm settle || sleep 2

echo "==> Formatting eMMC partitions (single metadata btrfs, no DUP bloat)..."
mkfs.vfat -F 32 -n BOOT_EMMC "${DST_LOOP}p1" >/dev/null
mkfs.btrfs -q -f -L ROOTFS_EMMC -m single -d single -O ^free-space-tree "${DST_LOOP}p2"
mkfs.exfat -L ROMS_EMMC "${DST_LOOP}p3" >/dev/null

mount -o ro "${SRC_LOOP}p1" "$WORK/src_boot"
mount -o ro "${SRC_LOOP}p2" "$WORK/src_root"
mount "${DST_LOOP}p1" "$WORK/dst_boot"
mount -o compress=zlib "${DST_LOOP}p2" "$WORK/dst_root"
mount "${DST_LOOP}p3" "$WORK/dst_roms"

echo "==> Populating BOOT_EMMC ($CONSOLE_PROFILE, kernel $KERN, usb=$USB_MODE)..."
rsync -rt "$WORK/src_boot/" "$WORK/dst_boot/" \
  --exclude='/dtb_selector_*' --exclude='/*.log' --exclude='/*.txt' \
  --exclude='/firstboot.sh' --exclude='/expandtoexfat.sh' \
  --exclude='/boot.ini' --exclude='/*.dtb' --exclude='/Image' --exclude='/logo.bmp'
touch "$WORK/dst_boot/doneit"

C="$WORK/dst_boot/consoles"
KDIR=""; [ "$KERN" = "5.10" ] && KDIR="5.10/"
SRC_DTB="$C/$CONSOLE_PROFILE/${KDIR}${DTB_FILENAME}"
KNAME="$KERN"; [ "$KERN" = "4.4" ] && KNAME="arkos4clone_fix"
SRC_KIMG="$C/kernel/${KNAME}/Image"
SRC_BOOTINI="$C/$CONSOLE_PROFILE/boot.ini"

[ -f "$SRC_DTB" ] || { echo "Missing DTB: $SRC_DTB" >&2; exit 1; }
[ -f "$SRC_KIMG" ] || { echo "Missing kernel Image: $SRC_KIMG" >&2; exit 1; }

cp -f "$SRC_KIMG" "$WORK/dst_boot/Image"
sed -e 's|mmc 1:1|mmc 0:1|' -e 's|/dev/mmcblk0p|/dev/mmcblk2p|' "$SRC_BOOTINI" > "$WORK/dst_boot/boot.ini"
OC="$(grep -oE '(max|boot)_(cpu|gpu|ddr)freq=[0-9]+' "$SRC_BOOTINI" | xargs || true)"
printf 'CONSOLE="%s"\nKERNEL="%s"\nGAUGE=""\nLOGO=""\nOC="%s"\nVOLTAGE=""\n' \
  "$CONSOLE_PROFILE" "$KNAME" "$OC" > "$WORK/dst_boot/emmc.conf"

mkdir -p "$C/dtbo"
cp -f "$ROOT/dtbo/build/cradle-usb-otg.dtbo" "$C/dtbo/"
cp -f "$ROOT/dtbo/build/cradle-usb-peripheral.dtbo" "$C/dtbo/"
fdtoverlay -i "$SRC_DTB" -o "$WORK/dst_boot/$DTB_FILENAME" \
  "$C/dtbo/rk3326-emmc.dtbo" "$C/dtbo/cradle-usb-${USB_MODE}.dtbo"
fdtput -d "$WORK/dst_boot/$DTB_FILENAME" /vbus_host regulator-always-on 2>/dev/null || true

echo "==> Populating ROOTFS_EMMC (btrfs single+zlib; skipping /roms.tar, doc, man)..."
rsync -aAHx --numeric-ids --info=progress2 "$WORK/src_root/" "$WORK/dst_root/" \
  --exclude='/roms.tar' --exclude='/tmp/*' --exclude='/var/log/journal/*' \
  --exclude='/var/cache/apt/archives/*.deb' \
  --exclude='/usr/share/doc/*' --exclude='/usr/share/man/*'

# Write eMMC fstab (keep compress=lzo at runtime; works on both 4.4 and 5.10)
cat <<'FSTAB' > "$WORK/dst_root/etc/fstab"
/dev/mmcblk2p2 / btrfs defaults,noatime,compress=lzo 0 0
/dev/mmcblk2p1 /boot vfat defaults 0 2
/dev/mmcblk2p3 /roms exfat defaults,auto,umask=000,uid=1000,gid=1000,noatime 0 0
/roms/tools /opt/system/Tools none nofail,x-systemd.device-timeout=7,bind
FSTAB

# Disable firstboot partition-expansion service since eMMC partitions & /roms are pre-built
rm -f "$WORK/dst_root/etc/systemd/system/multi-user.target.wants/firstboot.service" \
      "$WORK/dst_root/etc/systemd/system/firstboot.service" 2>/dev/null || true

echo "==> Installing r36s-cradle Overlay v3 offline into ROOTFS_EMMC..."
MNT_ROOT="$WORK/dst_root"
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

install -m 644 "$ROOT/overlay/systemd/cradle-usbnet.service" "$MNT_ROOT/etc/systemd/system/cradle-usbnet.service"
install -m 644 "$ROOT/overlay/systemd/cradle-dhcp.service" "$MNT_ROOT/etc/systemd/system/cradle-dhcp.service"
install -m 644 "$ROOT/overlay/systemd/cradle-dtb-guard.service" "$MNT_ROOT/etc/systemd/system/cradle-dtb-guard.service"
mkdir -p "$MNT_ROOT/etc/systemd/system/multi-user.target.wants"
ln -sf /etc/systemd/system/cradle-usbnet.service "$MNT_ROOT/etc/systemd/system/multi-user.target.wants/cradle-usbnet.service"
ln -sf /etc/systemd/system/cradle-dhcp.service "$MNT_ROOT/etc/systemd/system/multi-user.target.wants/cradle-dhcp.service"
ln -sf /etc/systemd/system/cradle-dtb-guard.service "$MNT_ROOT/etc/systemd/system/multi-user.target.wants/cradle-dtb-guard.service"
for s in ssh.service sshd.service; do
  if [ -f "$MNT_ROOT/lib/systemd/system/$s" ] || [ -f "$MNT_ROOT/usr/lib/systemd/system/$s" ]; then
    ln -sf "/lib/systemd/system/$s" "$MNT_ROOT/etc/systemd/system/multi-user.target.wants/$s" 2>/dev/null || true
  fi
done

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
fi

BLOCK='	<system>
		<name>cradle</name>
		<fullname>Cradle</fullname>
		<path>/opt/cradle/apps/</path>
		<extension>.sh .SH</extension>
		<command>sudo perfmax %GOVERNOR% %ROM%; nice -n -19 %ROM%; sudo perfnorm</command>
		<platform>pc</platform>
		<theme>cradle</theme>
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
PY
done

echo "==> Populating ROMS_EMMC (tools, bios, themes, ports/Cradle.sh from /roms.tar)..."
if [ -f "$WORK/src_root/roms.tar" ]; then
  tar --warning=no-timestamp --no-same-permissions --no-same-owner \
      --strip-components=1 --exclude='*.squashfs' \
      -xf "$WORK/src_root/roms.tar" -C "$WORK/dst_roms" \
      roms/tools roms/bios roms/themes roms/launchimages roms/shutdownimages roms/bgmusic roms/ports 2>/dev/null || \
  tar --warning=no-timestamp --no-same-permissions --no-same-owner \
      --strip-components=1 --exclude='*.squashfs' \
      -xf "$WORK/src_root/roms.tar" -C "$WORK/dst_roms" 2>/dev/null || true
fi
# Seed clone-r36s console profile, ES input, audio, RetroArch, and /roms/themes so boot 1 skips gamepad wizard
printf 'clone-r36s\n' > "$WORK/dst_boot/.console"
if [ -f "$MNT_ROOT/home/ark/.quirks/es_input.cfg" ]; then
  cp -f "$MNT_ROOT/home/ark/.quirks/es_input.cfg" "$MNT_ROOT/etc/emulationstation/es_input.cfg"
  chown 1000:1000 "$MNT_ROOT/etc/emulationstation/es_input.cfg" 2>/dev/null || true
fi
if [ -f "$MNT_ROOT/home/ark/.quirks/asoundrc" ]; then
  cp -f "$MNT_ROOT/home/ark/.quirks/asoundrc" "$MNT_ROOT/home/ark/.asoundrc"
  chown 1000:1000 "$MNT_ROOT/home/ark/.asoundrc" 2>/dev/null || true
fi
[ -f "$MNT_ROOT/home/ark/.quirks/retroarch64.cfg" ] && cp -f "$MNT_ROOT/home/ark/.quirks/retroarch64.cfg" "$MNT_ROOT/home/ark/.config/retroarch/retroarch.cfg" 2>/dev/null || true
[ -f "$MNT_ROOT/home/ark/.quirks/retroarch32.cfg" ] && cp -f "$MNT_ROOT/home/ark/.quirks/retroarch32.cfg" "$MNT_ROOT/home/ark/.config/retroarch32/retroarch.cfg" 2>/dev/null || true
ln -sfn /roms/themes/ "$MNT_ROOT/home/ark/.emulationstation/themes"
chown -h 1000:1000 "$MNT_ROOT/home/ark/.emulationstation/themes" 2>/dev/null || true

mkdir -p "$WORK/dst_roms/ports" "$WORK/dst_roms/bios" "$WORK/dst_roms/tools"

echo "==> eMMC image usage summary:"
df -h "$WORK/dst_boot" "$WORK/dst_root" "$WORK/dst_roms"
sync

cleanup
trap - EXIT

if [ -n "${SUDO_USER:-}" ]; then
  chown "$SUDO_USER:$SUDO_USER" "$OUT_IMG"
fi

echo "==> Computing SHA-256 of $OUT_IMG ..."
(cd "$OUT_DIR" && sha256sum "$(basename "$OUT_IMG")" | tee "$(basename "$OUT_IMG").sha256")
if [ -n "${SUDO_USER:-}" ]; then
  chown "$SUDO_USER:$SUDO_USER" "$OUT_IMG.sha256"
fi
echo "==> DONE! Flash over USB-C (NO SD card needed) with:"
echo "    $ROOT/base/flash-emmc-usb.sh $OUT_IMG"
