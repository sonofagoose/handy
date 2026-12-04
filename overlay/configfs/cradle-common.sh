#!/usr/bin/env bash
# Shared hardware helpers for r36s-cradle (supports both Linux 4.4.189 and 5.10.252 on RK3326).
# Sourced by gadget-ethernet.sh, gadget-composite.sh, role-switch.sh, and cradle CLI.

export PATH="/usr/local/sbin:/usr/sbin:/sbin:/usr/local/bin:/usr/bin:/bin:$PATH"

cradle_sudo() {
  if [ "$(id -u)" = 0 ]; then "$@"; else sudo "$@"; fi
}

cradle_write() {
  printf '%s' "$2" | cradle_sudo tee "$1" >/dev/null
}

cradle_kernel_mm() {
  uname -r | awk -F. '{printf "%d.%d", $1, $2}'
}

# Derive deterministic unit number N (134=Black, 164=Purple) from internal eMMC CID
cradle_detect_unit() {
  local cid="" b sum=0 i
  for b in /sys/block/mmcblk*; do
    if [ "$(cat "$b/device/type" 2>/dev/null || true)" = "MMC" ]; then
      cid="$(cat "$b/device/cid" 2>/dev/null || true)"
      break
    fi
  done
  if [ -n "$cid" ]; then
    for ((i = 0; i <= ${#cid} - 2; i += 2)); do
      sum=$((sum + 16#${cid:$i:2}))
    done
    CRADLE_UNIT_ID=$((sum % 200 + 20))
    CRADLE_CID="$cid"
  else
    # Fallback if booted without eMMC node enabled yet
    CRADLE_UNIT_ID="${CRADLE_UNIT_FALLBACK:-134}"
    CRADLE_CID="no-emmc"
  fi
  CRADLE_UNIT_HEX="$(printf '%02x' "$CRADLE_UNIT_ID")"
  CRADLE_UNIT_IP="10.36.${CRADLE_UNIT_ID}.1"
  CRADLE_HOST_IP="10.36.${CRADLE_UNIT_ID}.2"
  CRADLE_DEV_MAC="02:36:00:00:${CRADLE_UNIT_HEX}:01"
  CRADLE_HOST_MAC="02:36:00:00:${CRADLE_UNIT_HEX}:02"
  export CRADLE_UNIT_ID CRADLE_UNIT_HEX CRADLE_UNIT_IP CRADLE_HOST_IP CRADLE_DEV_MAC CRADLE_HOST_MAC CRADLE_CID
}

# TRUE external 5V VBUS detection on the right OTG port (never trust power_supply/usb/online!).
# Returns 0 if external host/charger is feeding 5V into OTG port (USB=1), 1 if unpowered (safe).
cradle_vbus_fed() {
  local ext
  for ext in /sys/class/extcon/extcon*/state; do
    [ -r "$ext" ] || continue
    if grep -q '^USB=1' "$ext" 2>/dev/null; then
      return 0
    fi
  done
  return 1
}

cradle_extcon_summary() {
  local ext
  for ext in /sys/class/extcon/extcon*/state; do
    [ -r "$ext" ] || continue
    printf '%s:[%s] ' "$(basename "$(dirname "$ext")")" "$(tr '\n' ' ' < "$ext" | sed 's/ $//')"
  done
}

# Locate USB OTG role control path across Linux 4.4 (usb2-phy/otg_mode) and 5.10 (usb_role or otg_mode)
cradle_role_path() {
  local p
  for p in \
    /sys/class/usb_role/*/role \
    /sys/devices/platform/*/*usb2-phy*/otg_mode \
    /sys/devices/platform/*/*phy*/otg_mode \
    /sys/kernel/debug/usb/ff300000.usb/mode; do
    [ -e "$p" ] && { echo "$p"; return 0; }
  done
  return 1
}

cradle_dr_mode() {
  tr -d '\0' < /proc/device-tree/usb@ff300000/dr_mode 2>/dev/null || echo "unknown"
}

cradle_vbus_users() {
  local r
  for r in /sys/class/regulator/regulator.*; do
    [ "$(cat "$r/name" 2>/dev/null || true)" = "vbus_host" ] && {
      cat "$r/num_users" 2>/dev/null || echo "0"
      return 0
    }
  done
  echo "0"
}

cradle_vbus_gpio_state() {
  cradle_sudo awk '$1=="gpio-100" {print $NF; exit}' /sys/kernel/debug/gpio 2>/dev/null || echo "unknown"
}

# Safe 5V OTG VBUS boost control (gpio3 pin 4 = Linux gpio-100).
# HARD INTERLOCK: refuses to assert 5V if extcon reports USB=1 or vbus_host has active users!
cradle_vbus_on() {
  if cradle_vbus_fed; then
    echo "SAFETY REFUSAL: External 5V VBUS detected on OTG port (extcon USB=1). Unplug PC/charger first!" >&2
    return 2
  fi
  local users
  users="$(cradle_vbus_users)"
  if [ "$users" != "0" ]; then
    echo "NOTE: vbus_host regulator already has $users user(s); leaving regulator in control." >&2
    return 0
  fi
  if [ -e /sys/bus/platform/drivers/reg-fixed-voltage/vbus_host ]; then
    cradle_write /sys/bus/platform/drivers/reg-fixed-voltage/unbind "vbus_host" || true
  fi
  if [ -d /sys/class/gpio ]; then
    [ -d /sys/class/gpio/gpio100 ] || cradle_write /sys/class/gpio/export 100
    cradle_write /sys/class/gpio/gpio100/direction "high"
  elif command -v gpioset >/dev/null 2>&1; then
    cradle_sudo gpioset --mode=exit gpiochip3 4=1
  else
    echo "ERROR: Neither sysfs gpio nor gpioset available to drive VBUS (gpio3 pin 4 / gpio-100)." >&2
    return 1
  fi
  mkdir -p /run/cradle
  echo "1" | cradle_sudo tee /run/cradle/vbus_forced >/dev/null
}

cradle_vbus_off() {
  if [ -f /run/cradle/vbus_forced ]; then
    if [ -d /sys/class/gpio/gpio100 ]; then
      cradle_write /sys/class/gpio/gpio100/value 0 || true
      cradle_write /sys/class/gpio/unexport 100 || true
    elif command -v gpioset >/dev/null 2>&1; then
      cradle_sudo gpioset --mode=exit gpiochip3 4=0 || true
    fi
    if [ -e /sys/bus/platform/drivers/reg-fixed-voltage/bind ]; then
      cradle_write /sys/bus/platform/drivers/reg-fixed-voltage/bind "vbus_host" 2>/dev/null || true
    fi
    cradle_sudo rm -f /run/cradle/vbus_forced
  fi
}

cradle_teardown_gadgets() {
  local g
  for g in /sys/kernel/config/usb_gadget/cradle /sys/kernel/config/usb_gadget/gameguy; do
    [ -d "$g" ] || continue
    [ -w "$g/UDC" ] || true
    cradle_write "$g/UDC" "" 2>/dev/null || true
    # Remove symlinks from configs before rmdir
    cradle_sudo find "$g/configs" -maxdepth 2 -type l -delete 2>/dev/null || true
    cradle_sudo find "$g/configs" -mindepth 2 -type d -exec rmdir {} + 2>/dev/null || true
    cradle_sudo find "$g/configs" -mindepth 1 -maxdepth 1 -type d -exec rmdir {} + 2>/dev/null || true
    cradle_sudo find "$g/functions" -mindepth 1 -maxdepth 1 -type d -exec rmdir {} + 2>/dev/null || true
    cradle_sudo find "$g/strings" -mindepth 1 -maxdepth 1 -type d -exec rmdir {} + 2>/dev/null || true
    cradle_sudo rmdir "$g" 2>/dev/null || true
  done
}
