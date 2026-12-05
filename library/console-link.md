# Console Link (one USB-C cable between two R36S units)

The measured working protocol (2026-11-13; re-verified 2026-12-05 on 5.10.252):

- **Host unit:** `dr_mode=otg`, phy role `host`, 5V VBUS on. It is the USB A-device.
- **Guest unit:** `dr_mode=peripheral` (device-only). Its normal USB Ethernet state is already
  the guest state.
- Host command: `cradle link-host` (Cradle menu: "Console Link: HOST").
- Guest: `cradle link-guest`, or just USB Ethernet (Cradle menu: "USB Ethernet").
- 2026-12-05 result: `LINKED: peer=unit_164 iface=usb0`, peer answered ping, and the host
  returned to Ethernet without a reboot afterwards.

## Why the guest must be peripheral-only

dwc2's host driver always sets `hcd->self.otg_port = 1` on 5.10, and a gadget whose controller
booted with `dr_mode=otg` advertises an OTG descriptor with HNP. The USB core then tries to
hand the host role to the peer, and the two units ping-pong (`Dual-Role OTG device on HNP
port`, new device numbers, no enumeration). 5.10's dwc2 does not parse `hnp-disable`, so a DTB
tweak cannot stop it.

Consequence: a unit booted OTG can host, but cannot be a guest without the HNP clash. Guest
duty needs a peripheral boot. The current fleet uses Black `134` as the OTG host and Purple
`164` as the peripheral guest/player.

## Host bring-up on 5.10 (measured)

1. Stop cradle-dhcp and tear down the USB gadget.
2. Unbind dwc2 from `ff300000.usb`.
3. Write `host` to the phy `otg_mode` node and read it back.
4. Rebind dwc2 so it probes as a host controller (this was the missing step before).
5. Enable VBUS. If dwc2 already holds the `vbus_host` regulator (1 user), leave it in control;
   do not unbind it (unbinding while dwc2 is a consumer triggers a kernel WARNING).
6. Wait for a peer interface whose MAC is `02:36:00:00:<unit>:02`, excluding our own MACs.
7. Configure `10.36.<peer>.2/24`, bring the interface up, ping `10.36.<peer>.1`.

## Implicit disconnect (measured 2026-12-05)

After a successful link the host starts `cradle-link-watch` as a transient systemd service
(`systemd-run`). It waits for the peer interface's DELLINK event (`ip monitor link`, with a
5 s existence backstop) and, when the cable is pulled, returns the unit to USB Ethernet and
releases 5V.

Measured: pull at 17:57:46 -> `link-watch: peer usb0 gone; returning to USB Ethernet`;
afterwards mode `ethernet`, role `peripheral`, `vbus_host` disabled with 0 users.

The menu needs only two entries: "USB Ethernet (Peer / Default)" and "Console Link: Host".
"Join" is not an action - the unit already boots in the peer state.

## Safety

- Never assert 5V while `extcon USB=1` (a computer or charger is on the port).
- The host role keeps 5V on while linked. The disconnect watcher releases it when the peer
  goes away; power-cycle if in doubt before connecting the host unit to a computer.
- The 5V also powers whatever is plugged in (a phone charges, a USB drive runs).

## Proposal (not built): automatic role election

Both units start peripheral and listen on `extcon`:

- `USB=1` seen: stay guest.
- After T seconds with no VBUS: the lower unit ID becomes host; the higher waits 2T and only
  becomes host if still no VBUS.
- While hosting: peer disconnect drops host mode and 5V and returns to Ethernet.

This would remove the manual HOST/GUEST choice, with the existing VBUS interlock unchanged.
Needs Morgan's yes before it is built.
