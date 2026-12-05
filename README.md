# r36s-cradle

> **Read `PLAN.md` first.** It holds the decision of 2026-12-05 about where the consoles are going,
> what is measured, and the experiments that come next. Parts of this README describe the vendor
> system as the way forward; since that day it is the system the black runs meanwhile.

Console fleet management, cutting-edge **`dArkOS4Clone`** overlay recipe, full USB-C OTG suite, and the singular on-device **`Cradle`** utility for Morgan & JJ's RK3326 R36S-V12 handhelds.

## Three-Repo Architecture

| Repository | Ownership | On-Device Entry |
|---|---|---|
| **`sonofagoose/r36s-cradle`** (this repo) | Fleet inventory & changelog, pinned `dArkOS4Clone` base + modular overlay recipe, declarative USB OTG `.dtbo` + guard, host CLI (`tools/cradle-host`), LAN netplay presets, TF2 library sync, and top-level native **`Cradle`** app | **`Cradle`** (top-level EmulationStation carousel system + `Cradle` manager) |
| **`sonofagoose/gameguy`** | The Zig game & its design corpus (`design/the-game.md`, `the-depths.md`, `the-wormhole.md`) | **`Gameguy`** (single consolidated native app inside **`Cradle`**) |
| **`sonofagoose/handy`** | Pocket Sonido Synth + Bitwig companion (`handy-device` + `handy-bridge`) | **`Handy`** (native synth inside **`Cradle`**) |

> **Zero PortMaster dependency for our own apps:** `Gameguy`, `Handy`, and `Cradle` are native `aarch64` Linux ELF binaries running directly on KMSDRM + Mali-G31 + ALSA + evdev. They share `/opt/cradle/lib/native-launch.sh` and `dArkOS4Clone`'s built-in `/opt/inttools/gamecontrollerdb.txt`. PortMaster is strictly optional for 3rd-party PC/indie ports (*SpaghettiKart*, *SM64CoopDX*, *Stardew Valley*, etc.).

## Fleet Roles

- **Black `134`** (`unit_id: 8ecf62`, `10.36.134.1`) — **Morgan's Development Console.** All OS upgrades, kernel qualifications (`5.10.252` ↔ `4.4.189`), `.dtbo` / OTG experiments, and active `gameguy` / `handy` builds prove out here first (starting on a spare TF1 SD card before touching internal eMMC).
- _Since 2026-12-05 both units are development units until the consoles are settled (Morgan: "purple
  is dev as well as black until we settle on the ultimate shape of things going forward and each
  console is identical"). What follows was the split before that._
- **Purple `164`** (`unit_id: 9b4d0e`, `10.36.164.1`) — **JJ's Stable Player Console.** Receives only verified, idempotent promotions after Black `134` passes soak testing and after backing up JJ's save data.

## Quickstart (Host ThinkPad)

```bash
# List connected R36S units over USB-C Ethernet
./tools/cradle-host list

# Interactive shell / push / pull / run on Black 134
./tools/cradle-host ssh 134
./tools/cradle-host push 134 local-file /remote/path
./tools/cradle-host verify 134

# Build declarative USB OTG device-tree overlays (.dtbo)
./dtbo/build-dtbo.sh

# Fetch & verify pinned dArkOS4Clone base release (20261126)
./base/fetch-base.sh
```

## Standing Rules

See [docs/PROTOCOL.md](docs/PROTOCOL.md) for non-negotiable development rules (single-change commits, `USB=1` VBUS interlock, strict fact provenance, and human canon sovereignty).
