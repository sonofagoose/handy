# Hardware facts index (measured)

One index of everything measured about the R36S units, so no fact is re-derived or lost when
the software stack changes. Every entry names where it was measured and applies to one of:

- **V** - the vendor stack (dArkOS4Clone, Linux 4.4.189 / 5.10.252)
- **M** - mainline (ROCKNIX, Linux 7.1.2, measured 2026-12-05)
- **B** - both, or hardware that does not depend on the OS

Decision: see `PLAN.md`. Morgan, 2026-12-05: "ROCKNIX IT IS"; later that day he handed the call
to Claude. Mainline by way of ROCKNIX stays the destination, and nothing is written to a unit
until it passes the measures listed there. Arch R is not evaluated further.

Sources:
- `gameguy/docs/hardware-target.md` (measured 2026-11-12 .. 2026-11-20)
- `gameguy/probe/results/` (raw logs per unit and image)
- `r36s-cradle/inventory/units.yaml` and `inventory/changelog.md`
- `r36s-cradle/library/console-link.md`
- the 2026-12-05 ROCKNIX b-image run on Black 134 (recorded here first)

## Identity and the fleet

| Fact | Value | Where | Applies |
|---|---|---|---|
| Board | R36S-V12 2023-08-18 clone, two units, identical | hardware-target | B |
| Kernel hardware name | `R36S Clone Type1 (DT)` | dmesg | V |
| Stock DTB model | `R36S Clone Type1` | original.dtb from base image | V |
| eMMC | 7,818,182,656 B, 15,269,888 sectors, Samsung 8 GB eMCP | hardware-target, build-emmc-image.sh | B |
| Unit number | sum of eMMC CID bytes % 200 + 20: Black 134, Purple 164 | cradle-common.sh | B |
| Addresses | unit `10.36.N.1`, host `10.36.N.2`; MAC `02:36:00:00:<hex>:01` device, `:02` host | cradle-common.sh | B |
| TF2 card | 32 GB SDHC exFAT, label GAMEGUY, SDR104, `ff380000.dwmmc` irq 21 | hardware-target | B |

## Display

| Fact | Value | Where | Applies |
|---|---|---|---|
| Panel | 3.5" IPS 640x480, RGB888, 4-lane MIPI DSI | hardware-target | B |
| Modes | 58.46 Hz default, 60.02 Hz selectable at runtime | hardware-target | V |
| Modes on the system of 2026-12-04 (5.10.252) | thirteen, all named `640x480`; four are near 60: 59.73, 59.94, 60.00 and 60.10 Hz. The game's switch takes the first: 35.92 MHz, 999 by 602 (59.73 Hz), with `dclk_vopb` delivered as asked. At rest the screen is at 30 MHz, 990 by 518 (58.50 Hz) | read on Black 2026-12-05 during a run (`/sys/kernel/debug/dri/0/state`, `clk_summary`, `dmesg`) | V |
| The game's line bench on that system | 19,960 lines drawn in 10.70 ms; 29,996 in 13.68 ms; a frame every 16.74 ms. 39,932 in 16.35 ms, late. 29,996 with 20,000 black triangles in 16.23 ms, late | Black 2026-12-05, `gameguy` `05d2907` | V |
| The scripted evening's opening on that system | a frame every 18.26 ms; 113 of 900 frames ran two steps; 8.60 ms of the processor's work a frame and about 24,000 lines | Black 2026-12-05 | V |
| ROCKNIX's panel overlay holds the 60 Hz mode | `r36s_clone` lists 31.08 MHz, 1000 by 518 (60.00 Hz as asked); its default is 30 MHz, 990 by 518 | decompiled 2026-12-05 | M |
| Vendor panel node | `simple-panel-dsi`; default mode clock 30000, h 640,150,50,150, v 480,20,6,12 | original.dtb | V |
| Matching ROCKNIX overlay | `mipi-panel.dtbo.r36s_clone` has exactly those timings | cache/panel (2026-12-05) | M |
| Panel works on mainline with | ROCKNIX **b** image + `overlays/mipi-panel.dtbo` = `r36s_clone`, DTB auto-selected as `Generic EE clone` | 2026-12-05 | M |
| Panel fails with | a image + clone overlay (black); a or b image + overlay generated from our stock DTB (fade to black) | 2026-12-05 | M |
| Backlight | `/sys/class/backlight/backlight/brightness` 0-255, PWM 40 kHz; >half of idle draw | hardware-target | B |
| Brightness vs menu idle current | 255: 388 mA, 200: 350, 120: 275, 60: 226, 20: 195, 1: 180 | hardware-target | V |

## GPU

| Fact | Value | Where | Applies |
|---|---|---|---|
| GPU | Mali-G31 (driver reports one core) | hardware-target | B |
| Blended fill | ~925-950 Mpix/s, ~50 full-screen layers per 60 Hz frame | hardware-target | V |
| Opaque fill | ~1.55-1.6 Gpix/s | hardware-target | V |
| Shader ALU | fp32 7.2 GFLOPS, fp16 15.8 GFLOPS | hardware-target | V |
| Draw call | ~12.4 us plain, ~0.7 us instanced | hardware-target | V |
| 3D scene fit | 60,000-90,000 triangles per frame at full rate | hardware-target | V |
| Driver on mainline | `mali_kbase` r54p2 out-of-tree (libmali-style) loaded; panfrost optional | 2026-12-05 dmesg | M |
| GPU performance on mainline | not yet measured | - | M |

## CPU and memory

| Fact | Value | Where | Applies |
|---|---|---|---|
| CPU | 4x Cortex-A35, stock up to 1296 MHz (1248 typical under load) | hardware-target | V |
| RAM visible | 918 MiB | hardware-target | B |
| NEON fp32 FMA | ~1.5 GFLOPS per core, ~5.8 across four | hardware-target | B |
| Synth voices per core | sine ~1080, Karplus-Strong ~1030, polyBLEP+SVF ~800 | hardware-target | V |
| RAM bandwidth | read 2.3 GB/s one core, 3.4-3.8 all; write ~4.8 | hardware-target | B |
| Mainline governor | `ondemand`, 1008 MHz observed, 55.9 C | 2026-12-05 | M |

## Audio

| Fact | Value | Where | Applies |
|---|---|---|---|
| Codec | RK817, ALSA, 48 kHz, 128-frame buffers F32 (S32 on hw:0,0) | hardware-target | V |
| Outputs | one mono speaker + stereo 3.5 mm jack with plug detection | hardware-target | B |
| Jack quirk | kernel switch reads backwards; `Playback Path` control is the truth (HP within 0.5-0.9 s) | hardware-target | V |
| Full-load synth cost | 926 us median per 128-frame buffer, 1500 us slowest | hardware-target | V |
| Mainline b image | both sound nodes `disabled` in the EE-clone DTB -> no sound cards; `snd-soc-rk817.ko` ships | 2026-12-05 | M |
| Mainline r36s DTB | `rk817-sound` node is `okay` | rnix-r36s.dtb | M |
| Mainline fix | patched EE-clone DTB with `rk817-sound-simple` enabled gives card 0 `rk817ext`; a 440 Hz tone was heard by Morgan | 2026-12-05 | M |
| Handy on mainline | opens `default` at 48 kHz, 256 frames (5.33 ms), finds `r36s_Gamepad`, exits cleanly | 2026-12-05 | M |

## Controls

| Fact | Value | Where | Applies |
|---|---|---|---|
| Joystick | `GO-Super Gamepad`, 4 axes, 17 buttons, zero-resting sticks | hardware-probe | V |
| Mainline input | `r36s_Gamepad` present | 2026-12-05 | M |
| Face buttons | printed Nintendo layout: A right, B bottom, X top, Y left; SDL numbers positionally (bottom 0, right 1, top 2, left 3) | hardware-target | B |
| Stick update | ~56-58 changes per second (ADC polled ~60 Hz) | hardware-target | V |
| Rumble motor | none on the board (GPIO 102 drivable, nothing attached) | hardware-target | B |
| Microphone | none on the board | hardware-target | B |

## Storage

| Fact | Value | Where | Applies |
|---|---|---|---|
| eMMC speed | read ~46 MB/s, write ~14-28 MB/s | hardware-target | B |
| TF2 speed | read 42.7 MB/s, write 31.1 MB/s | hardware-target | B |
| Storage IRQ storm | `dw-mci` ff390000 irq 22 raises 1,100-5,000 irqs per 256 KB (about 70,000/s) on core 0; stalls frames up to 243 ms and drops audio up to 84 ms | hardware-target | V |
| Cure | pin `dw-mci` irqs to core 3, game on cores 0-2 (`cradle/lib/native-launch.sh`) | hardware-target | V |
| TF2 slot | only detected at boot (controller rebind needed otherwise) | hardware-target | B |
| Mainline `/storage/roms` | is a mount of the TF2 card (`mmcblk2p1`), not a directory on the system card; Ports files put there land on TF2 | 2026-12-05 | M |
| Mainline storage IRQ behavior | not yet measured | - | M |

## USB, OTG and the two-console link

| Fact | Value | Where | Applies |
|---|---|---|---|
| Vendor OTG | `dr_mode=otg` via `cradle-usb-otg.dtbo`; phy role at `.../usb2-phy@100/otg_mode`; requires `otg-port status=okay` | original.dtb, console-link.md | V |
| VBUS interlock | never assert 5 V while `extcon0` reports `USB=1` | cradle-common.sh | B |
| VBUS drive | `gpio-100` (5 V boost), `vbus_host` regulator; dwc2 is its consumer | 2026-12-05 | V |
| Link numbers | 0.47 ms avg RTT (32 B), 0.49 ms (1,400 B), 0% loss | hardware-target 2026-11-13 | V |
| HNP limit | an OTG guest advertises HNP and 5.10's dwc2 host (always `otg_port=1`) ping-pongs roles; guest duty needs `dr_mode=peripheral` | 2026-12-05 | V |
| Mainline OTG | `dr_mode=otg` on 7.1.2; no `/sys/class/usb_role` node; `OTG_SWITCH` regulator present, disabled; extcon `USB=0 CDP=1` when cabled to laptop | 2026-12-05 | M |
| Mainline gadget network | works: `169.254.170.2` on device, `169.254.170.1` on laptop, mDNS hostname `linux`, SSH root (default password `rocknix`) | 2026-12-05 | M |
| Mainline host mode | with `dr_mode=host` DTB Black enumerated Purple (`R36S Cradle unit 164`) and pinged it: 10/10, 0% loss, RTT min/avg/max 0.825/0.985/1.317 ms. No HNP loop | 2026-12-05 | M |
| Mainline role switch | none exposed (empty `/sys/class/usb_role`, no `otg_mode`); host needs a host-mode DTB or a `usb-role-switch` property | 2026-12-05 | M |

Read on Black's vendor 5.10.252 system on 2026-12-05, later the same day:

| Fact | Value | Where | Applies |
|---|---|---|---|
| The gadget says it is an OTG device | `/sys/class/udc/ff300000.usb/is_otg` = 1 with `dr_mode = "otg"` | sysfs | V |
| The tree cannot be changed while running | `CONFIG_OF_OVERLAY` is not set | `/proc/config.gz` | V |
| The driver holds the role-switch code | `dwc2.ko` contains "usb-role-switch" and "failed to register role switch"; `CONFIG_USB_ROLE_SWITCH=y`; `/sys/class/usb_role/` is empty because the tree does not ask for it | module strings, config | V |
| No MIDI or audio gadget | `CONFIG_USB_CONFIGFS_F_MIDI`, `F_UAC1`, `F_UAC2` are not set | `/proc/config.gz` | V |
| Module versions are not checked | `CONFIG_MODVERSIONS` is not set; `CONFIG_USB_DWC2=m` | `/proc/config.gz` | V |

From the kernel's source (read 2026-12-05, not run): with `usb-role-switch` on its node, dwc2
registers itself as a role switch that userspace may write (`none`, `host`, `device`) and sets the
session signals in software; this is in v5.10 and in current mainline. Handling of
`role-switch-default-mode` is in mainline and not in v5.10. The gadget's OTG descriptor drops its
host-negotiation bit only when `otg-rev` is set and `hnp-disable` is given, which v5.10 does not
read.

## Application runs on mainline (2026-12-05)

| App | Result |
|---|---|
| Gameguy | Runs inside the Sway session env (`XDG_RUNTIME_DIR=/var/run/0-runtime-dir`, `WAYLAND_DISPLAY=wayland-1`). Headless run: frame work mostly under 16 ms (141 of 224 under 16, 19 over), average "waiting for the screen" 51.15 ms (headless only). Visible run: screen updated every 17.09 ms, drawing 12.79 ms average of the 17.1 ms budget, 1223 of 1277 frames over 16 ms - thin margin, to investigate. |
| Gameguy 10-min stress (`--stress 600`) | Peak 62.1 C, settles ~60-61 C, CPU alternating 1296/1008 MHz, GPU 560 MHz steady, sound via PulseAudio 48 kHz 128-frame buffer, correct face mapping, take written to `keep/takes/`. Vendor reference for the probe stress: 81.5 C peak / ~78 C settle. |
| Handy | Runs: ALSA `default` 48 kHz 256 frames, gamepad found, clean exit. |
| Gameguy over bare SSH | Fails: no usable SDL video driver outside the session (offscreen lacks EGL device enumeration, no kmsdrm). |

Safety rules (both stacks):
- Never assert 5 V on the OTG port while a computer or charger is feeding it (`USB=1`).
- The host unit keeps 5 V on while linked; return to USB Ethernet (or power-cycle) before
  plugging it into a computer.
- 5 V also powers whatever is plugged in (a phone charges, a drive runs).

## Power, thermal and charging

| Fact | Value | Where | Applies |
|---|---|---|---|
| Peak SoC temp, 10 min full load | Black 81.5 C, Purple 83.5 C; both settle ~78 C | hardware-target | V |
| Sustained CPU clock | Black ~1190 MHz avg, Purple ~1010 MHz (82% at 1008) | hardware-target | V |
| Sustained GPU clock | ~495-505 MHz both | hardware-target | V |
| Design target | plan on CPU ~1000 MHz and GPU 520 MHz under full load (Purple is the worst) | hardware-target | B |
| Full-load draw | ~770-850 mA, ~5% battery per 10 min | hardware-target | B |
| Charging | LEFT port only, 1.5 A input limit, 5 V, no PD; some chargers do not charge (CC resistors suspected) | hardware-target | B |
| Battery | label 3500 mAh, gauge assumes 2808 mAh, not measured | hardware-target | B |

## Not yet measured

- Mainline: a role changed by a write with no reboot; a guest that can also host; the panel
  started in its 60 Hz mode; the game outside the compositor; the purple on mainline at all.
  `PLAN.md` lists these as experiments.
- Vendor (from hardware-target's caveats): overclocking, ASTC with real content, battery
  capacity, button-to-sound and button-to-picture latency, the purple's left stick.
- Panel identification by eye: our panel's ROCKNIX name is only known to be `r36s_clone` by
  matching timing numbers and a working boot.
