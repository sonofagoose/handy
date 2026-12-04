# 32 GB TF2 Library Card Layout & Budget (`~28.8 GiB` Usable)

Target card: Purple `164` TF2 `GAMEGUY` (`exfat`, `UUID FFFF-7485`, `28.8 GiB` usable).
Always populate TF2 via **data-only `rsync` (`library/sync-library.sh`)** — NEVER `dd`/flash a ROM card!

## Recommended Space Budget (Leaves ~5.5 GiB Free for Saves, States & PortMaster)

| Folder on `/roms2` | Format Best Practice | Target Budget | Notes |
|---|---|---:|---|
| `bios/` | Exact RetroArch filenames | `0.3 GiB` | PS1 (`scph5501.bin`, `psxonpsp660.bin`), GBA, NDS, Dreamcast, Sega CD, Saturn |
| `ports/` | Optional 3rd-party PortMaster titles only | `2.0 GiB` | `SpaghettiKart`, `SM64CoopDX`, `Stardew Valley`, PortMaster runtimes. (Our own `Gameguy`, `Handy`, `Cradle` live in top-level `Cradle` carousel `/opt/cradle/apps/` with zero PortMaster dependency!) |
| `n64/` | Uncompressed `.z64` (big-endian) | `2.0 GiB` | Fastest load + byte-identical netplay ROMs (`Mario Kart 64`, `Star Fox 64`, `OoT`, `MM`, `Smash`, `F-Zero X`, `Paper Mario`) |
| `nes/`, `snes/`, `gb/`, `gbc/`, `gba/`, `megadrive/`, `pce/`, `fbneo/` | `.zip` (keep FBNeo non-merged) | `3.5 GiB` | Rock-solid 60 fps 1-cable LAN netplay systems |
| `psx/`, `psp/`, `dreamcast/`, `nds/` | **`.chd`** (`chdman` compressed discs) + `.nds` | `15.5 GiB` | `.chd` cuts disc sizes 40–60% vs `.bin/.cue`/`.iso` with zero load penalty |
| **Free Headroom** | Saves, save states, scraper art, updates | **`~5.5 GiB`** | Never fill exFAT past ~85% |

## Critical SD2 Switch Rules
1. Always verify `/roms2/tools/PortMaster/control.txt` if PortMaster is installed (SD2 mode bind-mounts `/roms2/tools -> /opt/system/Tools`).
2. Never leave legacy dev/toy scripts (`GameguyChords`, `GameguyRoom`, `GameguyAsters`, `GameguyDrip`, `GameguyProbe`, `GameguyUSB*`, `GameguyLink*`) in `/roms2/ports/`. Run `library/verify-sd2.sh` after any sync.
