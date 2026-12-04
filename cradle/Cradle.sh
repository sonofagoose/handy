#!/usr/bin/env bash
# Cradle: singular on-device USB/OTG, Dock, Tether, Console Link, Netplay & System Manager.
# Zero PortMaster dependency — runs natively on TTY1 with direct evdev gamepad input.
set -u

export PATH="/usr/local/sbin:/usr/sbin:/sbin:/usr/local/bin:/usr/bin:/bin:$PATH"
UI="/opt/cradle/ui/cradle_menu.py"
[ -f "$UI" ] || UI="$(dirname "$(readlink -f "$0")")/ui/cradle_menu.py"

if [ -t 0 ]; then
  python3 "$UI"
else
  sudo -n openvt -c 1 -w -f -- python3 "$UI" 2>/dev/null || python3 "$UI" </dev/tty1 >/dev/tty1 2>&1
fi
