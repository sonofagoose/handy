# Fleet Changelog (Append-Only)

Every software, DTB, OS, or storage change to Black `134` or Purple `164` is recorded here with date, unit, action/script, and verification result.

| Date | Unit | Action / Script | Result & Notes |
|---|---|---|---|
| 2026-11-12 | 134, 164 | Stock eMMC backups & golden v2 (`dArkOS4Clone-20261008`) baseline | Verified SHA-256 dual-read backups recorded in `inventory/backups.yaml`. |
| 2026-12-04 | 164 | Read-only live hardware audit (`4.4.189`, `dr_mode=peripheral`, USB gadget module check, `/roms` & TF2 `GAMEGUY` check) | Confirmed `4.4.189` ships Ethernet-only gadget functions (`ecm/rndis/ncm/eem`), zero ROMs on eMMC, `33M` in `/roms/ports/gameguy/keep`. |
| 2026-12-04 | 164 | Backup `/roms/ports/gameguy/keep` (`33,396,292 B`) to ThinkPad `.tools/backups/purple-keep-20261204/keep` | Verified clean `rsync` backup before any changes. |
| 2026-12-04 | 164 | Deployed `gameguy` Option A Gate 0 build (`393aec7`: Leg 1 Garden `2e289db` + `89ce857` R2 free right-stick look + `393aec7` Pause A/B swap) | Deployed via USB Ethernet (`10.36.164.1`); awaiting `same-take-aarch64` confirmation and Morgan's Option A playtest. |
| 2026-12-04 | Fleet | Created `sonofagoose/r36s-cradle` repository and fetched `dArkOS4Clone-20261126` (`5.10.252` + `4.4.189` dual-kernel) | Spare 32 GB SanDisk `SL32G` card in ThinkPad verified to hold only duplicate Black stock eMMC backup (`ae460044...`) and empty `DCIM`. |
| 2026-12-04 | 134 | Qualified `dArkOS4Clone-20261126` (`5.10.252-arkos4clone`) on spare 32 GB TF1 SD card | Passed all 7 checks: Mali `g29p1` ES 3.2 + Vulkan, 60 Hz, `Gameguy` (`393aec7`) 180/180 frames `0` late (`8.15 ms` avg, zero PortMaster), `rk817-codec`, `GO-Super Gamepad`, all USB gadget/host modules, 6 N64 cores (`armn64`, `mupen64plus_next`, `km_ludicrousn64`), `/dev/mmcblk2` (`7456 MiB`) visible. |
| 2026-12-05 | 134 | Built host-side single-metadata btrfs eMMC image (`base/build-emmc-image.sh`), streamed via `zstd` over SSH into `/dev/mmcblk2`, and verified full `7,818,182,656`-byte SHA-256 read-back (`b92db674...`) | Cold booted straight off internal eMMC with zero TF1 SD (`618M` free on `/`, `144M` on `/boot`, `796M` on `/roms`). Confirmed `5.10.252` `dr_mode=otg` + `otg-port=okay` + `extcon0 USB=1` + `gpio-100=lo` via `cradle-dtb-guard`. |
| 2026-12-05 | 134 | Verified Phase 3 C1 & C3 on Black `134` internal eMMC | VBUS interlock refused `link-host` & `midi-host` (`exit=2`) under `USB=1`; 5.10 Composite Dock exposed simultaneous SSH (`10.36.134.1`) + Serial (`/dev/ttyACM0`) + TF2 `GAMEGUY` Mass Storage (`/dev/sdb`) with clean `dock-stop` (`fsck.exfat -n` clean); dual-kernel switch `5.10.252 -> 4.4.189 -> 5.10.252` preserved `dr_mode=otg`, `extcon0 USB=1`, and `gpio-100=lo` both ways. |
