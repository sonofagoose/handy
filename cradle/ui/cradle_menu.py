#!/usr/bin/env python3
"""
Cradle On-Device Controller UI (zero external dependencies: pure Python 3 + Linux evdev + TTY1 ANSI).
Controls (Nintendo diamond silkscreened on R36S):
  D-Pad Up/Down : Move cursor
  A (BTN_EAST)  : Confirm / Run action
  B (BTN_SOUTH) : Back / Exit cleanly to EmulationStation
  Y / SELECT    : Refresh status
"""
import glob
import os
import select
import struct
import subprocess
import sys

# Linux input_event struct on aarch64 (64-bit timeval: sec, usec, type, code, value)
EVENT_FMT = "llHHI"
EVENT_SIZE = struct.calcsize(EVENT_FMT)
EV_KEY = 1
EV_ABS = 3

# R36S / RK3326 evdev button codes (Nintendo diamond: A=east, B=south, X=north, Y=west)
BTN_SOUTH = 304  # B (bottom)
BTN_EAST = 305   # A (right)
BTN_WEST = 308   # Y (left)
BTN_DPAD_UP = 544
BTN_DPAD_DOWN = 545
KEY_UP = 103
KEY_DOWN = 108
KEY_ENTER = 28
KEY_ESC = 1
ABS_HAT0Y = 17

MENU = [
    ("USB Ethernet (Dev / Guest Link)", ["cradle", "eth"]),
    ("5.10 Composite Dock (ETH + TF2 Drive + Serial)", ["cradle", "dock"]),
    ("Leave Composite Dock (Remount TF2 -> ETH)", ["cradle", "dock-stop"]),
    ("Console Link: HOST (1-Cable 5V -> Peer R36S)", ["cradle", "link-host"]),
    ("Console Link: GUEST (Peripheral -> Peer Host)", ["cradle", "link-guest"]),
    ("Phone USB Tether (Android Online / ZeroTier)", ["cradle", "tether"]),
    ("USB-Host MIDI / Audio (5V -> Handy Synth)", ["cradle", "midi-host"]),
    ("RetroArch LAN Netplay: HOST Mode", ["cradle", "netplay", "host"]),
    ("RetroArch LAN Netplay: JOIN Peer", ["cradle", "netplay", "join"]),
    ("Run 1-Cable Link Latency Benchmark", ["cradle", "test-link"]),
    ("Switch Kernel -> Linux 5.10.252 (Reboot req)", ["cradle", "kernel", "5.10"]),
    ("Switch Kernel -> Linux 4.4.189 (Fallback)", ["cradle", "kernel", "4.4"]),
    ("Boot Target -> EmulationStation (Default)", ["cradle", "boot", "set", "es"]),
    ("Boot Target -> Direct-Boot Gameguy", ["cradle", "boot", "set", "gameguy"]),
    ("Boot Target -> Direct-Boot Handy Synth", ["cradle", "boot", "set", "handy"]),
    ("Exit to EmulationStation", None),
]


def run_cmd(cmd):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=120)
        return p.returncode, (p.stdout + p.stderr).strip()
    except Exception as e:
        return 1, str(e)


def open_inputs():
    fds = []
    for path in sorted(glob.glob("/dev/input/event*")):
        try:
            fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
            fds.append(fd)
        except OSError:
            pass
    return fds


def wait_action(fds):
    while True:
        r, _, _ = select.select(fds, [], [], 2.0)
        if not r:
            return "refresh"
        for fd in r:
            try:
                data = os.read(fd, EVENT_SIZE * 16)
            except OSError:
                continue
            for off in range(0, len(data) - EVENT_SIZE + 1, EVENT_SIZE):
                _, _, etype, code, val = struct.unpack_from(EVENT_FMT, data, off)
                val_s = struct.unpack("i", struct.pack("I", val))[0]
                if etype == EV_KEY and val_s == 1:
                    if code in (BTN_DPAD_UP, KEY_UP):
                        return "up"
                    if code in (BTN_DPAD_DOWN, KEY_DOWN):
                        return "down"
                    if code in (BTN_EAST, KEY_ENTER):
                        return "confirm"
                    if code in (BTN_SOUTH, KEY_ESC):
                        return "back"
                    if code == BTN_WEST:
                        return "refresh"
                elif etype == EV_ABS and code == ABS_HAT0Y:
                    if val_s < 0:
                        return "up"
                    if val_s > 0:
                        return "down"


def render(idx, status_text, last_out):
    sys.stdout.write("\033[2J\033[H")
    sys.stdout.write("\033[1;36m================  R36S CRADLE  ================\033[0m\n")
    for line in status_text.splitlines()[:7]:
        sys.stdout.write(f"  {line[:74]}\n")
    sys.stdout.write("\033[1;36m-----------------------------------------------\033[0m\n")
    for i, (label, _) in enumerate(MENU):
        if i == idx:
            sys.stdout.write(f"\033[1;30;46m > {label:<44}\033[0m\n")
        else:
            sys.stdout.write(f"   {label}\n")
    sys.stdout.write("\033[1;36m-----------------------------------------------\033[0m\n")
    sys.stdout.write("  D-PAD Move   A Confirm   B Exit   Y Refresh\n")
    if last_out:
        sys.stdout.write("\033[33m" + "\n".join(last_out.splitlines()[-4:]) + "\033[0m\n")
    sys.stdout.flush()


def main():
    fds = open_inputs()
    idx = 0
    last_out = ""
    _, status_text = run_cmd(["cradle", "status"])
    try:
        while True:
            render(idx, status_text, last_out)
            act = wait_action(fds)
            if act == "up":
                idx = (idx - 1) % len(MENU)
            elif act == "down":
                idx = (idx + 1) % len(MENU)
            elif act == "back":
                break
            elif act == "refresh":
                _, status_text = run_cmd(["cradle", "status"])
            elif act == "confirm":
                label, cmd = MENU[idx]
                if cmd is None:
                    break
                sys.stdout.write(f"\n\033[1;33mRunning: {label} ...\033[0m\n")
                sys.stdout.flush()
                rc, out = run_cmd(cmd)
                last_out = f"[exit {rc}] {out}"
                _, status_text = run_cmd(["cradle", "status"])
    finally:
        for fd in fds:
            try:
                os.close(fd)
            except OSError:
                pass
        sys.stdout.write("\033[2J\033[H")
        sys.stdout.flush()


if __name__ == "__main__":
    main()
