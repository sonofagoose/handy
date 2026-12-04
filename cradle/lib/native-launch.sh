#!/usr/bin/env bash
# Shared zero-PortMaster native launcher helper for Gameguy, Handy, and Cradle.
# Source this from /opt/cradle/apps/<App>.sh and call:
#   cradle_native_exec <binary_or_cmd> [args...]
#
# Provides:
#   1. Native SDL controller database (/opt/inttools/gamecontrollerdb.txt) — zero PortMaster dep
#   2. Storage IRQ pinning (dw-mci -> core 3) so app runs jitter-free on cores 0-2
#   3. Real-time audio priority (prlimit --rtprio=40:40)
#   4. Performance clocks (CPU/GPU/DMC) and backlight save/restore on exit

export PATH="/usr/local/sbin:/usr/sbin:/sbin:/usr/local/bin:/usr/bin:/bin:$PATH"

cradle_native_setup_env() {
  if [ -r /opt/inttools/gamecontrollerdb.txt ]; then
    export SDL_GAMECONTROLLERCONFIG_FILE="${SDL_GAMECONTROLLERCONFIG_FILE:-/opt/inttools/gamecontrollerdb.txt}"
  fi
  export SDL_VIDEODRIVER="${SDL_VIDEODRIVER:-kmsdrm}"
}

cradle_native_exec() {
  cradle_native_setup_env
  local pin=""
  local sdirqs
  sdirqs="$(grep -a dw-mci /proc/interrupts 2>/dev/null | cut -d: -f1 | tr -d ' ' || true)"
  for i in $sdirqs; do
    echo 3 | sudo -n tee "/proc/irq/$i/smp_affinity_list" >/dev/null 2>&1 && pin="taskset -c 0-2"
  done
  command -v taskset >/dev/null 2>&1 || pin=""

  local g_cpu=/sys/devices/system/cpu/cpufreq/policy0/scaling_governor
  local g_gpu=/sys/devices/platform/ff400000.gpu/devfreq/ff400000.gpu/governor
  local g_mem=/sys/devices/platform/dmc/devfreq/dmc/governor
  for g in "$g_cpu" "$g_gpu" "$g_mem"; do
    [ -e "$g" ] && echo performance | sudo -n tee "$g" >/dev/null 2>&1 || true
  done

  sudo -n prlimit --pid $$ --rtprio=40:40 >/dev/null 2>&1 || true

  local bl=/sys/class/backlight/backlight/brightness
  local bl_was=""
  if [ -r "$bl" ]; then
    bl_was="$(cat "$bl" 2>/dev/null || true)"
    sudo -n chmod a+w "$bl" 2>/dev/null || true
  fi

  local rc=0
  $pin "$@" || rc=$?

  if [ -n "$bl_was" ]; then
    echo "$bl_was" > "$bl" 2>/dev/null || true
    sudo -n chmod 644 "$bl" 2>/dev/null || true
  fi
  for i in $sdirqs; do
    echo 0-3 | sudo -n tee "/proc/irq/$i/smp_affinity_list" >/dev/null 2>&1 || true
  done
  sync
  return "$rc"
}
