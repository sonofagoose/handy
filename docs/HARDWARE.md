# R36S-V12 Hardware & Kernel Reference

## Board & SoC (Both Units: Black `134` & Purple `164`)

- **Board silkscreen:** `R36S-V12 2023-08-18` (`[measured on hardware]`)
- **SoC:** Genuine Rockchip RK3326 (quad Cortex-A35 up to 1296 MHz, Mali-G31 MP2 Bifrost GPU)
- **Display:** 640×480 IPS, `dArkOS4Clone` console profile **`clone type1 panel1`** (`rk3326-r36s-type1-panel1-linux.dtb`)
- **Audio:** Single mono speaker (`rk817_codec`), 3.5 mm stereo headphone jack
- **Wireless:** None built-in (no Wi-Fi, no Bluetooth)
- **Internal Storage:** 8 GB internal eMMC (`7,818,182,656` bytes = `7.28 GiB`, `/dev/mmcblk2` when booted with `rk3326-emmc.dtbo`)
- **microSD Slots:**
  - `TF1` (`/dev/mmcblk0`) — OS boot slot (overrides internal eMMC when bootable card inserted; used for non-destructive OS/kernel qualification)
  - `TF2` (`/dev/mmcblk1`, mounted `/roms2` in SD2 mode) — game library / ROMs / saves card

## USB-C Ports (Measured — Do Not Re-Derive)

- **Left port (`DC`):** Charging only, no USB data lines. Many USB-C PD chargers deliver 0V; use USB-A-to-C cables and basic 5V bricks.
- **Right port (`OTG`):** The **only** data door (`usb@ff300000`, Synopsys `dwc2`). Supports both USB Device (gadget) and USB Host (with 5V VBUS boost via `gpio-100` / `gpio3` pin 4). Neither port outputs video.
- **VBUS safety sensor:** `/sys/class/extcon/extcon0/state` (`USB=1` indicates external 5V VBUS present on the OTG port). Do **not** rely on `/sys/class/power_supply/usb/online` (reads `0` when a charger is plugged into the left DC port).

## Unit Addressing (Deterministic from Internal eMMC CID)

Each unit derives its unique subnet `10.36.<N>.1/24` and gadget MAC `02:36:00:00:<hex(N)>:01` (host side `:02`) from the byte sum of its internal eMMC CID (`SUM % 200 + 20`), so two units plugged into one laptop or into each other never collide:

| Unit | Color | Owner | eMMC CID Prefix | Derived `N` | Gadget IP | Host/Peer IP | Channel |
|---|---|---|---|---|---|---|---|
| **`134`** | Black | Morgan | `150100513732...` | `134` (`0x86`) | `10.36.134.1` | `10.36.134.2` | Dev |
| **`164`** | Purple | JJ | `...` (`unit_id 9b4d0e`) | `164` (`0xa4`) | `10.36.164.1` | `10.36.164.2` | Stable |

## Kernel Capability Matrix (`4.4.189` vs. `5.10.252`)

| Capability | Stock `4.4.189` (`20261008`) `[measured on hardware]` | `5.10.252` (`dArkOS4Clone-20261126`) `[read in code: jokubasver/rockchip-kernel@arkos4clone-5.10]` |
|---|---|---|
| USB Ethernet Gadget (`ECM` / `RNDIS` / `NCM`) | `usb_f_ecm.ko`, `usb_f_rndis.ko`, `usb_f_ncm.ko` | `CONFIG_USB_CONFIGFS_ECM=y`, `CONFIG_USB_CONFIGFS_RNDIS=y`, `CONFIG_USB_G_NCM=m` |
| USB Mass Storage Gadget (`mass_storage`) | **Absent** | **`CONFIG_USB_CONFIGFS_MASS_STORAGE=y`** |
| USB Serial Console Gadget (`acm`) | **Absent** | **`CONFIG_USB_CONFIGFS_ACM=y`** |
| USB FunctionFS (`f_fs`) | **Absent** | **`CONFIG_USB_CONFIGFS_F_FS=y`** |
| USB Role Switch & Modular `dwc2` | `dwc2` built-in (`otg_mode` sysfs) | **`CONFIG_USB_DWC2=m`, `CONFIG_USB_ROLE_SWITCH=y`, `CONFIG_EXTCON=y`** |
| Android USB Tethering (`rndis_host` / `cdc_ether`) | `rndis_host.ko`, `cdc_ether.ko` | **`CONFIG_USB_NET_RNDIS_HOST=y`**, `CDC_EEM=m`, `CDC_MBIM=m` |
| USB-Host MIDI & Audio (`snd_usb_audio`, `snd_seq`) | Present | **`CONFIG_SND_USB_AUDIO=y`, `CONFIG_SND_SEQUENCER=y`** |
| Vulkan + SDL2/3 + BTRFS eMMC + `ARMN64` + ZeroTier | Absent | **Shipped in `dArkOS4Clone-20261126`** |
| Gadget-Mode USB-MIDI / UAC2 (`usb_f_midi` / `uac2`) | Absent | Absent from `clone_defconfig` (use `handy-bridge` over `usb0` IP; optional out-of-tree `.ko` later) |
| iPhone USB Tethering (`ipheth` + `usbmuxd`) | Absent | Absent from `clone_defconfig` (optional out-of-tree `.ko` + `usbmuxd` later) |

## Overlay Recipe vs. OS Fork

`r36s-cradle` intentionally maintains a **pinned base release + modular overlay** rather than forking `dArkOS4Clone`:
- Upstream `lcdyk0517/arkos4clone` moves rapidly (e.g. `20261008` → `20261124` → `20261126` adding dual-kernel `5.10.252`, Vulkan, `btrfs` eMMC install, `ARMN64`, SDL3, ZeroTier netplay).
- Maintaining a fork would require rebasing massive binary rootfs trees (`~3.2 GB` compressed) and debugging upstream screen/audio regressions alone.
- A modular overlay (`dtbo/` + `overlay/` + `cradle/` + `netplay/`) applies cleanly in one idempotent run onto any new upstream release, with zero upstream rebase debt and easy rollback via `cradle-dtb-guard`.
