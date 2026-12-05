#!/usr/bin/env bash
# Fast 3-second in-place patcher for an ALREADY-flashed dArkOS4Clone TF1 microSD card.
# Reads boot/clone logs for diagnosis, then updates /opt/cradle, systemd units, and
# registers top-level Cradle in es_systems.cfg* without re-flashing 12 GB!
#
# Usage: sudo base/patch-test-sd.sh /dev/mmcblk0
set -euo pipefail

[ "$(id -u)" = 0 ] || { echo "Run with sudo: sudo $0 /dev/mmcblkX" >&2; exit 1; }

ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
DEV="${1:-/dev/mmcblk0}"
P1="${DEV}p1"; [ -b "$P1" ] || P1="${DEV}1"
P2="${DEV}p2"; [ -b "$P2" ] || P2="${DEV}2"
P3="${DEV}p3"; [ -b "$P3" ] || P3="${DEV}3"

[ -b "$P1" ] && [ -b "$P2" ] || { echo "Expected $P1 and $P2 on $DEV" >&2; exit 1; }

MNT_BOOT="$(mktemp -d /tmp/cradle-pboot.XXXXXX)"
MNT_ROOT="$(mktemp -d /tmp/cradle-proot.XXXXXX)"
MNT_ROMS="$(mktemp -d /tmp/cradle-proms.XXXXXX)"
trap 'mountpoint -q "$MNT_BOOT" && umount "$MNT_BOOT"; mountpoint -q "$MNT_ROOT" && umount "$MNT_ROOT"; mountpoint -q "$MNT_ROMS" && umount "$MNT_ROMS"; rmdir "$MNT_BOOT" "$MNT_ROOT" "$MNT_ROMS" 2>/dev/null || true' EXIT

mount "$P1" "$MNT_BOOT"
mount "$P2" "$MNT_ROOT"
[ -b "$P3" ] && mount "$P3" "$MNT_ROMS" 2>/dev/null || true

echo "=== Diagnostics from previous boot ==="
[ -f "$MNT_BOOT/clone_log.txt" ] && { echo "--- /boot/clone_log.txt ---"; tail -n 25 "$MNT_BOOT/clone_log.txt"; }
[ -f "$MNT_BOOT/cradle-usbnet.log" ] && { echo "--- /boot/cradle-usbnet.log ---"; cat "$MNT_BOOT/cradle-usbnet.log"; }
[ -f "$MNT_ROOT/var/log/cradle-usbnet.log" ] && { echo "--- /var/log/cradle-usbnet.log ---"; cat "$MNT_ROOT/var/log/cradle-usbnet.log"; }
echo "--- /boot DTB & Image ---"
ls -la "$MNT_BOOT/Image" "$MNT_BOOT"/rk3326*.dtb "$MNT_BOOT/boot.ini" "$MNT_BOOT/.console" 2>/dev/null || true

echo "=== Patching /opt/cradle + systemd + es_systems.cfg* in place ==="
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

install -m 644 "$ROOT/overlay/systemd/cradle-usbnet.service" "$MNT_ROOT/etc/systemd/system/cradle-usbnet.service"
install -m 644 "$ROOT/overlay/systemd/cradle-dhcp.service" "$MNT_ROOT/etc/systemd/system/cradle-dhcp.service"
install -m 644 "$ROOT/overlay/systemd/cradle-dtb-guard.service" "$MNT_ROOT/etc/systemd/system/cradle-dtb-guard.service"
mkdir -p "$MNT_ROOT/etc/systemd/system/multi-user.target.wants"
ln -sf /etc/systemd/system/cradle-usbnet.service "$MNT_ROOT/etc/systemd/system/multi-user.target.wants/cradle-usbnet.service"
ln -sf /etc/systemd/system/cradle-dhcp.service "$MNT_ROOT/etc/systemd/system/multi-user.target.wants/cradle-dhcp.service"
ln -sf /etc/systemd/system/cradle-dtb-guard.service "$MNT_ROOT/etc/systemd/system/multi-user.target.wants/cradle-dtb-guard.service"

# Also check if sshd service is enabled on dArkOS4Clone; enable ssh.service symlink if unit exists
for s in ssh.service sshd.service; do
  if [ -f "$MNT_ROOT/lib/systemd/system/$s" ] || [ -f "$MNT_ROOT/usr/lib/systemd/system/$s" ]; then
    ln -sf "/lib/systemd/system/$s" "$MNT_ROOT/etc/systemd/system/multi-user.target.wants/$s" 2>/dev/null || true
  fi
done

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
  grep -q '<name>cradle</name>' "$cfg" && { echo "already registered: $cfg"; continue; }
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
else:
    print(f"WARN: <systemList...> not found in {path}")
PY
done

# Also drop a convenience Cradle.sh into /roms/ports/ so Ports shows it too if opened
if mountpoint -q "$MNT_ROMS" && [ -d "$MNT_ROMS/ports" ]; then
  cp -f "$ROOT/cradle/Cradle.sh" "$MNT_ROMS/ports/Cradle.sh"
  echo "copied Cradle.sh into /roms/ports/ as well"
fi

sync
echo "==> Done in seconds! Safely eject $DEV, insert into Black 134 TF1, and boot!"
