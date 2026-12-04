# Fleet Changelog (Append-Only)

Every software, DTB, OS, or storage change to Black `134` or Purple `164` is recorded here with date, unit, action/script, and verification result.

| Date | Unit | Action / Script | Result & Notes |
|---|---|---|---|
| 2026-11-12 | 134, 164 | Stock eMMC backups & golden v2 (`dArkOS4Clone-20261008`) baseline | Verified SHA-256 dual-read backups recorded in `inventory/backups.yaml`. |
| 2026-12-04 | 164 | Read-only live hardware audit (`4.4.189`, `dr_mode=peripheral`, USB gadget module check, `/roms` & TF2 `GAMEGUY` check) | Confirmed `4.4.189` ships Ethernet-only gadget functions (`ecm/rndis/ncm/eem`), zero ROMs on eMMC, `33M` in `/roms/ports/gameguy/keep`. |
| 2026-12-04 | 164 | Backup `/roms/ports/gameguy/keep` (`33,396,292 B`) to ThinkPad `.tools/backups/purple-keep-20261204/keep` | Verified clean `rsync` backup before any changes. |
| 2026-12-04 | 164 | Deployed `gameguy` Option A Gate 0 build (`393aec7`: Leg 1 Garden `2e289db` + `89ce857` R2 free right-stick look + `393aec7` Pause A/B swap) | Deployed via USB Ethernet (`10.36.164.1`); awaiting `same-take-aarch64` confirmation and Morgan's Option A playtest. |
| 2026-12-04 | Fleet | Created `sonofagoose/r36s-cradle` repository and fetched `dArkOS4Clone-20261126` (`5.10.252` + `4.4.189` dual-kernel) | Spare 32 GB SanDisk `SL32G` card in ThinkPad verified to hold only duplicate Black stock eMMC backup (`ae460044...`) and empty `DCIM`. |
