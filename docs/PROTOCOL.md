# Standing Development Protocol (`r36s-cradle` / `gameguy` / `handy`)

1. **Single-Change Discipline.**
   Every meaningful code, DTB, OS overlay, or hardware configuration change lands in its own commit or script run, verified independently before starting the next change. Never bundle unrelated fixes.

2. **Clean Stopping Points (Gate 0 Before Infrastructure).**
   Before pivoting from game/app development into OS or fleet work, leave the active game repo cleanly committed, tested with real pass/skip/fail counts, pushed to `origin`, and documented with cold-restart resume notes (`PROGRESS.md`).

3. **Overlay Recipe + Changelog Discipline.**
   - Never maintain a brittle full OS fork or opaque mutated disk blob. Keep a pinned `dArkOS4Clone` base release (`base/pinned-release.env`) plus idempotent overlay scripts (`overlay/install-overlay.sh`).
   - Every physical or software mutation to either unit (`134` or `164`) must be a scripted run plus an appended line in `inventory/changelog.md`. No console state lives only in a chat transcript.
   - Always test new OS releases or kernels on a **spare TF1 microSD card in Black `134`** before touching any internal eMMC.

4. **Strict Channel Separation (Black `134` Dev vs. Purple `164` Stable).**
   - **Black `134` (Morgan's) = Development Channel:** First target for `dArkOS4Clone` upgrades, `5.10.252` kernel checks, `.dtbo` / OTG experiments, and active `gameguy`/`handy` development. Maintain a 15% CPU headroom safety margin for Purple `164`'s heavier thermal throttling.
   - **Purple `164` (JJ's) = Stable Player Channel:** Never receives unproven DTBs, experimental builds, or destructive tests. Receives promotions only via verified, idempotent profiles after backing up JJ's saves and `keep/`.

5. **Non-Negotiable USB-C VBUS Safety Interlock.**
   Never assert `gpio-100` (5V OTG VBUS boost) when `/sys/class/extcon/extcon0/state` reports `USB=1` (external host or charger feeding 5V) or while `vbus_host` regulator has active users (`num_users > 0`). Every OTG host-mode script and `Cradle` UI action must enforce this check in code.

6. **Strict Fact Provenance.**
   Every technical claim carries its source:
   - `[measured on hardware]` (command output or saved log path + line),
   - `[read in code]` (file path + line), or
   - `[claimed by prior session / unverified]` (must be re-verified before new work builds on it).
   Skipped tests are reported as skipped, never as passing.

7. **Human Canon Sovereignty.**
   No AI model working in these repositories promotes its own output to canon. Design, naming, controls, and creative decisions belong solely to Morgan. Process documents never outrank Morgan's word in a session.
