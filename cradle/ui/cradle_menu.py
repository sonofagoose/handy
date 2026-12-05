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
        r, _, _ = select.select(fds, [], [], 5.0)
        if not r:
            return "poll"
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


def compact_status(status_text):
    keep = []
    for raw in status_text.splitlines():
        line = raw.strip()
        if not line or line.startswith("==="):
            continue
        if line.startswith(("Unit", "Kernel", "DTB mode", "VBUS", "Battery")):
            keep.append(line[:76])
        if len(keep) >= 5:
            break
    while len(keep) < 5:
        keep.append("")
    return keep


def render(idx, status_text, last_out, running_msg=""):
    # Strictly <= 29 rows on 80x30 fbcon, single atomic write with \033[H + \033[K (no \033[2J clear flash).
    lines = []
    lines.append("\033[1;36m================  R36S CRADLE  ================\033[0m")
    for s in compact_status(status_text):
        lines.append(f"  {s}")
    lines.append("\033[1;36m-----------------------------------------------\033[0m")
    for i, (label, _) in enumerate(MENU):
        if i == idx:
            lines.append(f"\033[1;30;46m > {label:<46}\033[0m")
        else:
            lines.append(f"   {label:<46}")
    lines.append("\033[1;36m-----------------------------------------------\033[0m")
    lines.append("  D-PAD Move   A Confirm   B Exit   Y Refresh")
    if running_msg:
        lines.append(f"\033[1;33m  {running_msg[:76]}\033[0m")
        lines.append("")
    elif last_out:
        out_lines = [l.strip()[:76] for l in last_out.splitlines() if l.strip()][-2:]
        for l in out_lines:
            lines.append(f"\033[33m  {l}\033[0m")
        while len(out_lines) < 2:
            lines.append("")
            out_lines.append("")
    else:
        lines.append("")
        lines.append("")

    # Exactly 27 rows (well inside 30-row 640x480 fbcon), no trailing newline to prevent scroll.
    buf = "\033[H" + "\n".join(f"{l}\033[K" for l in lines[:29]) + "\033[J"
    os.write(sys.stdout.fileno(), buf.encode("utf-8", "replace"))


def main():
    fds = open_inputs()
    idx = 0
    last_out = ""
    _, status_text = run_cmd(["cradle", "status"])
    # Hide cursor + one initial clear only.
    os.write(sys.stdout.fileno(), b"\033[?25l\033[2J\033[H")
    dirty = True
    try:
        while True:
            if dirty:
                render(idx, status_text, last_out)
                dirty = False
            act = wait_action(fds)
            if act == "up":
                idx = (idx - 1) % len(MENU)
                dirty = True
            elif act == "down":
                idx = (idx + 1) % len(MENU)
                dirty = True
            elif act == "back":
                break
            elif act == "refresh":
                _, status_text = run_cmd(["cradle", "status"])
                dirty = True
            elif act == "poll":
                _, new_status = run_cmd(["cradle", "status"])
                if new_status != status_text:
                    status_text = new_status
                    dirty = True
            elif act == "confirm":
                label, cmd = MENU[idx]
                if cmd is None:
                    break
                render(idx, status_text, last_out, running_msg=f"Running: {label} ...")
                rc, out = run_cmd(cmd)
                last_out = f"[exit {rc}] {out}"
                _, status_text = run_cmd(["cradle", "status"])
                dirty = True
    finally:
        for fd in fds:
            try:
                os.close(fd)
            except OSError:
                pass
        os.write(sys.stdout.fileno(), b"\033[2J\033[H\033[?25h")


if __name__ == "__main__":
    main()
