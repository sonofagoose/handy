# The plan for the consoles

_Written 2026-12-05 by Claude. That day Morgan handed over the call: "I just want the most powerful
and maintainable and empowering option possible and I do not mind how much work it takes from us. if
it makes it better for us and makes the world a better place, do it. I trust you." And: "purple is
dev as well as black until we settle on the ultimate shape of things going forward and each console
is identical." What follows is my decision under that, with its reasons. It is his to change._

## What this is for

His own sentences, from 2026-12-04 and 05. Every step below is judged by them.

- "console-to-console connection as multiplayer, enabling internet by phone USB-tethering, and of
  course flashing/debugging/dev stuff via USB-C connection", and Mario Kart 64 with JJ.
- One card: "I want to be able to use it to easily and reliably get black and purple (and any r36s)
  on the same page and easily connectable!"
- The link: "shouldn't the default behavior be 'cable unplugged' => safe Voltage mode always, 'cable
  plugged in' => detect current host and if none found then become host? could it be that simple
  and elegant? that a user never has to actually explicitly decide?"
- "it's all about the UX, man."
- "the whole point was to avoid the need for a reboot".
- "why does acting as a host ... even need to supply 5V?"

## The decision

Three layers, so that the bottom one can be changed without redoing the top two.

1. **The game stands on its own.** It gets its own way of reaching the screen, the speaker and the
   buttons (the kernel's display interface, ALSA and the input devices, with no SDL between), and it
   sets the screen's mode itself, by its timing. Then it runs from a folder on any R36S system, and
   it gets exactly the mode it asks for: today it takes the first of four modes the black's system
   lists near 60, which is 59.73 Hz (see "What is measured"). This work is in `gameguy`: it is step
   0.19 of its road, a Rust crate that Handy shares, and it comes once the game's move from Zig to
   Rust has been proved on SDL, so that one thing changes at a time (`gameguy/docs/engine.md`, "The
   language", 2026-12-05). On 2026-12-06 Morgan asked where this repository fits. It is the bottom
   layer of three: the console here, Sonido for the sound, and what is played (Handy, the game) on
   top. So that crate's home is here, where the hardware is known once (`gameguy/docs/engine.md`,
   "Sonido is the sound").
2. **Cradle is a thin layer on a stock system.** One device-tree overlay, one small service that
   keeps the link, and the menu, with one backend for each family of system. It is installed onto
   an image as released. It is never a fork of one.
3. **The base is mainline, by way of ROCKNIX, once it passes.** Morgan's "ROCKNIX IT IS" stands as
   where this is going. Nothing is written to either unit's built-in storage until a mainline
   system passes three measures on both units:
   - the game's line bench and its frame pacing at 60 are no worse than on the vendor system;
   - its sound buffer and the time from a press to its sound are no worse;
   - either unit can host or join the other, with no reboot and nobody choosing.

   Until then the black stays on the system it runs, which works for development, and the purple's
   built-in storage stays as it is.

**Why mainline is the destination.** Its kernel is maintained and the vendor's is frozen. On it the
things we need are settings in the device tree: the panel's timing, the sound card, the USB role and
what the port says about itself. On the vendor kernel the last of those needs a patched driver. Its
base cannot be changed while running, so two consoles with the same image and the same `/storage`
are the same console. And what we fix there (sound on this clone, a 60 Hz start, both USB roles) can
be offered upstream, which helps everyone with one of these.

**Why not today.** By the earlier session's own numbers the game draws about 20,000 lines in
13.29 ms there against 8.8 ms on the vendor system, because it ran inside a compositor. Sound needed
a changed tree. Only the black was tried. And the two conclusions that ended that night do not hold
(below).

## What is measured

| what | value | when, where |
|---|---|---|
| vendor 5.10: the black hosts, the purple (device-only tree) joins; pulling the cable returns the host to the laptop link | linked, peer answered; 5 V released | 2026-12-05, the black's link log (earlier session) |
| vendor 5.10: a unit booted with both roles cannot join | the host loops handing the host role over | 2026-12-05 (earlier session) |
| vendor 5.10: the gadget says it is an OTG device | `/sys/class/udc/ff300000.usb/is_otg` is 1 | 2026-12-05, read on the black |
| vendor 5.10: the tree cannot be changed while running | `CONFIG_OF_OVERLAY` is not set | 2026-12-05, `/proc/config.gz` on the black |
| vendor 5.10: the role-switch code is in the driver | `dwc2.ko` holds "usb-role-switch" and "failed to register role switch"; `CONFIG_USB_ROLE_SWITCH=y` | 2026-12-05, read on the black |
| vendor 5.10 on the black: the game's mode | its switch takes, to 35.92 MHz, 999 by 602: 59.73 Hz, with the clock delivered as asked. The system lists 59.73, 59.94, 60.00 and 60.10 under one name | 2026-12-05, the kernel's display state and clock tree read during a run |
| vendor 5.10 on the black: the line bench | 19,960 lines drawn in 10.70 ms and 29,996 in 13.68 ms, a frame every 16.74 ms; 39,932 in 16.35 ms, late | 2026-12-05, `gameguy` commit `05d2907` |
| vendor 5.10 on the black: the scripted evening's opening | a frame every 18.26 ms, 113 of 900 frames ran two steps: 8.60 ms of the processor's work and about 24,000 lines are over a frame's budget together. The commit before is the same | 2026-12-05 |
| vendor 5.10 on the black: the same take as the laptop | 77 lines the same | 2026-12-05 |
| mainline 7.1.2 (ROCKNIX "b" image, from a card, the black): panel, laptop link, both apps | work, with the `r36s_clone` panel overlay | 2026-12-05 (earlier session) |
| mainline: sound | none until the plain sound card is switched on in the tree; then a tone was heard | 2026-12-05 (earlier session; Morgan's ears) |
| mainline: the black hosts with a host-only tree, the purple (vendor, device-only) joins | 10 of 10 answered, 0.985 ms on average | 2026-12-05 (earlier session) |
| mainline: the game inside the compositor | a frame every 17.09 ms; about 20,000 lines in 13.29 ms | 2026-12-05 (earlier session) |
| mainline: ten minutes of the game | 62.1 °C at most | 2026-12-05 (earlier session) |

## What was concluded too early

- **"Mainline has no role switch at run time."** The driver has one. With `usb-role-switch` on its
  node, dwc2 registers itself as a role switch that software may write
  (`/sys/class/usb_role/…-role-switch/role`: `none`, `host`, `device`), and it sets the session
  signals itself, so that path does not wait for 5 V on the wire
  (`drivers/usb/dwc2/drd.c`, `drivers/usb/roles/class.c`, read 2026-12-05). With no default mode it
  starts with no session until something writes a role. The one try that night had no way to log
  in, showed no gadget, and was dropped without a look at why.
- **"On mainline the guest problem is gone."** That run had a guest that could only ever be a
  guest, which also works on the vendor system. A guest that can host was never tried on mainline.
  What should settle it there is in the tree: `otg-rev` with `hnp-disable` makes the gadget say
  nothing about handing roles over (`drivers/usb/gadget/config.c`). On the vendor's 5.10 that code
  is absent, and the fix is one line in the driver.

## The experiments, in order

Each is small, runs from a card, and writes nothing to a unit's built-in storage. Each needs Morgan
at the desk for the card and the cable. Any that turns 5 V on waits for his word at that moment.

1. **The game's own way to the screen, on the vendor system.** In `gameguy`: set the mode by its
   timing through the kernel's display interface, so it gets the 60.00 Hz mode and not the first one
   near it. Passes when the line bench's log says a frame every 16.67 ms. (Whether the evening's
   opening then fits a frame is a separate debt in `gameguy`: it is over budget today.)
2. **The panel at 60 on mainline.** `dtbo/mainline/mipi-panel-60.dts` in place of the card's panel
   overlay. Passes when the game's log says 16.67 ms.
3. **Sound and the role switch from one overlay.** `dtbo/mainline/cradle-mainline.dts`, with a
   start-up service on the card that logs `/sys/class/usb_role` and the kernel's messages to the
   card, so a boot with no link can still be read. Passes when the laptop link comes up by itself
   and the role file is there.
4. **A role by a write.** `echo host`, `echo device`, with no reboot, and back by itself when the
   cable is pulled.
5. **A guest that can host.** Two cards with the same system, one in each unit. Passes when either
   hosts the other and the host's log shows no handing over.
6. **A link with 5 V never switched on.** The host takes its role with the port's supply left off;
   the guest is told to be a device. Passes if they find each other. If they do, two consoles can
   never feed each other, and nobody has to choose a side (next section).
7. **The game on mainline, outside the compositor.** With the game's own way to the screen from
   experiment 1. The line bench against the vendor's, with each of the two graphics drivers.

## The link, as it should feel

From his sentences. It is a design, and experiments 4 to 6 say how much of it the hardware allows.

- **A computer or a charger on the port** shows as 5 V coming in. The console is a device, always.
  That rule already holds and never bends.
- **Another console on the port** shows as nothing at all, because neither feeds the other. Each
  console takes the host role for a moment now and then, at times of its own, and looks for a
  device. The first to find the other stays host. With no 5 V in it, two hosts meeting hurts
  nothing. Pulling the cable ends it. Nobody picked.
- **A thing that needs power** (a phone to share its network, a drive, a keyboard) is the one case
  where the console feeds the port. That stays a thing you ask for by name, behind the check that
  nothing is feeding it.
- **If the hardware won't link without 5 V,** the fallback is what is built and measured today: one
  verb, Host, with that same check, and everything else by itself.

## The one card

After a base passes.

- A stock ROCKNIX image, the overlay in the slot ROCKNIX keeps for a panel overlay, and a `/storage`
  that already holds Cradle, the game and Handy. One card, put in any R36S, is that console.
- Its menu can copy itself onto the unit's built-in storage, with ROCKNIX's own installer, after
  checking what it is about to write over.
- Before the first write to either unit, its built-in storage is read whole to the laptop and
  checked. The black was rewritten on 2026-12-04 without that.
- Each write to a unit, and each card that is erased, waits for Morgan's word at that moment.

## Where things are (2026-12-05)

- **The black (134):** built-in storage holds dArkOS4Clone 20261126 (kernel 5.10.252, with 4.4.189
  beside it) and this repository's overlay as of commit `24a1a88`. Its root is 90% full.
- **The purple (164):** built-in storage as it was: the golden image of 2026-11-12 (kernel 4.4.189,
  device-only tree) with a game build of 2026-12-04. Read from the records; it was off the cable.
- **Cards:** a SanDisk 32 GB with the same dArkOS4Clone and overlay, last booted in the purple; an
  ONN 32 GB with ROCKNIX 20261101 "b" (its tree and files changed by hand that night); and a 29 GB
  card labelled GAMEGUY in the black's second slot, holding only empty folders ROCKNIX made.
- **On the laptop:** `.cache/` holds the images and trial trees. The Arch R image there is not
  needed.

## What is set aside

- **The host role as a reboot** (`docs/history/2026-12-05-reboot-adapter.patch`), and the handoff
  written that night (`docs/history/HANDOFF-2026-12-05.md`).
- **A vendor image of our own as the way forward** (`base/build-emmc-image.sh`). It stays as the way
  back to the system the black runs.
- **Arch R.**
