#!/usr/bin/env bash
# Optional Cradle Direct-Boot target switcher.
# Lets an R36S boot normally into EmulationStation (default) OR straight into a dedicated
# native app (Gameguy cartridge mode, Handy pocket synth mode, or Cradle Hub).
# Exiting the direct-booted app drops cleanly into EmulationStation; holding SELECT/B at boot
# also falls back cleanly to EmulationStation / BaRT.
#
# Usage: boot-target.sh status | set <es|gameguy|handy|cradle>
set -euo pipefail

CONF="/etc/cradle/boot-target"
CMD="${1:-status}"

case "$CMD" in
  status)
    if [ -f "$CONF" ]; then
      cat "$CONF"
    else
      echo "es"
    fi
    ;;
  set)
    TARGET="${2:-}"
    case "$TARGET" in
      es|gameguy|handy|cradle)
        sudo mkdir -p /etc/cradle
        echo "$TARGET" | sudo tee "$CONF" >/dev/null
        echo "Boot target set to: $TARGET (takes effect on next boot)"
        ;;
      *)
        echo "Usage: $0 set <es|gameguy|handy|cradle>" >&2
        exit 1
        ;;
    esac
    ;;
  run-pre-es)
    # Invoked before EmulationStation starts if wired into systemd ExecStartPre / wrapper
    TARGET="$(cat "$CONF" 2>/dev/null || echo es)"
    [ "$TARGET" = "es" ] && exit 0
    case "$TARGET" in
      gameguy) APP="/opt/cradle/apps/Gameguy.sh" ;;
      handy)   APP="/opt/cradle/apps/Handy.sh" ;;
      cradle)  APP="/opt/cradle/apps/Cradle.sh" ;;
      *) exit 0 ;;
    esac
    if [ -x "$APP" ]; then
      sudo perfmax performance "$APP" 2>/dev/null || true
      nice -n -19 sudo -u ark "$APP" || true
      sudo perfnorm 2>/dev/null || true
    fi
    ;;
  *)
    echo "Usage: $0 status | set <es|gameguy|handy|cradle>" >&2
    exit 1
    ;;
esac
