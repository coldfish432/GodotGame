# Capture record — Rhodes Daily walkthrough (A10)

- **Game source:** `coldfish432/GodotGame` at `d0f3625d` (the A10 game code; later
  commits change only the capture driver, documents and one test fixture).
  Capture harness `tests/capture_a10_film.gd` as of `d0f3625d` for seven clips and
  as of `0ce6c3b7` for the route clip (that commit changed only the route clip).
- **Build id:** `build-id.json` = SHA-256 of `snapshot.txt`, the output of
  `git ls-tree -r d0f3625d` without the harness file.
- **Engine:** Godot 4.7.2.stable.official.ed1daf0bf, Forward+, D3D12, NVIDIA GeForce
  RTX 4060 Laptop GPU, Windows 11 Home China 10.0.22631.
- **Method:** Godot Movie Maker on an isolated clone (`D:\CSYE 7370\a10-capture`,
  `config/name = downfall-a10-capture`, its own APPDATA, window override
  3840×2160, `movie_writer/mjpeg_quality = 0.95`):
  `godot --path a10-capture --script res://tests/capture_a10_film.gd --write-movie raw/<clip>.avi --fixed-fps 30 --quit-after <n> -- <clip> 1729 --records`
  (`build/a10/capture.sh`). The window is clamped by the display to 2564×1570;
  Movie Maker renders the viewport at 3840×2160 natively (checked with ffprobe on
  every AVI). Offline rendering: **not** evidence of real-time frame rate.
- **Input:** scripted. The driver presses keys through `Input.parse_input_event`
  (InputEventKey) and clicks buttons with real mouse events at their screen
  position; it moves her with `Player.set_move_target`, what a click on the ground
  calls. Every input is logged with its frame in `captures/<clip>-inputs.jsonl`
  and the full log in `captures/<clip>.log`; each clip asserts its outcome
  (`expect` lines) and all passed (`"failed":false`). Not a human playtest.
- **Logged setup (not play):** `extract` and `route` unlock camp 10 in memory
  (stands in for walking floors 1–10); `base` sets the exchange and research
  rooms built; `regions` ends each contract with `settle(true)` to start the
  next (those frames are not in the film); `route` takes the first route node
  with `GameManager.advance(0)`, what that node's button calls. `mine`, `death`,
  `regions`, `route` and `base` start through the A8 boot path (no title);
  `extract`, `front` and `chase` through the real launch path (title, slots).
- **Exit:** every capture process segfaults at engine exit after the driver
  ends (exit 139); the AVI is finalised before that (all probe cleanly). Known,
  outside the game code.
- **Audio:** game audio is not used; Liam's narration is the only track.
- **Trims:** `make_walk.py` cuts whole frames (`trim=start_frame:end_frame`)
  into `media/Bxx.mp4` (H.264 CRF 14, 30 fps, 3840×2160); each `media/Bxx.trim.json`
  names the source AVI, its SHA-256 and the frame range. `coverage.json` hashes
  the trimmed files.

## Raw captures (kept outside Git, E:\CSYE7370-a10\raw)

| clip | bytes | SHA-256 |
|---|---|---|
| extract.avi | 405,799,428 | 975d2dc5771664b4f9163f87439af12453d2acfdb1f14478dd55d3171e94fbb1 |
| front.avi | 371,447,638 | 7246d3c56bce5f8914d810f7c040f64eaaca369158ed9be9c679ddb9cf0401a4 |
| chase.avi | 407,082,416 | fee39227a8e1fba7301bf809662497e4673f8b13547acd4e10d41f44d74bcaed |
| mine.avi | 1,512,640,492 | 63309d4e9aa27d03ff36a14eb8eb2d42d72227b05dee2928723ae7f26b2025e1 |
| death.avi | 316,956,268 | ebf26241f7a15435aeabb134b1d483a3d9b1ab08fff7356721ac463d4e92a244 |
| regions.avi | 653,231,296 | af5c36dd2a3249fc52a4fef9b39e48a73a40c030bffd36653c8c3f9bd741d551 |
| route.avi | 271,996,100 | 00bd33e45b126f6301cfab5a94045fea8c33b4ef9bb32041ce2434b806b93724 |
| base.avi | 298,920,656 | 6e5ca870a05b6d36363b1a565ad6fb80aee735f1f67fdee34786bc0eb2198df4 |

## Takes that failed and were redone

- `extract` (first driver): booted without the title, so no records path was set
  and nothing was written; redone through the real launch path.
- `extract`: E at the camp opened a box, not Closure; the driver now walks to the
  camp's encounter node. A first-visit card then blocked the Extract click; the
  driver now clicks "Got it" first.
- `front`: Esc was consumed by a card and Enter opened the PRTS terminal; the
  driver now presses Esc until the pause menu is up.
- `chase`: the enemy's aggro drained outside its leash before the save, so it came
  back RETURNING; the driver now saves while it can still see her.
- `chase` frames showed the focused pause item as white on white: a real game
  bug, fixed in `d0f3625d` (CHANGE-BRIEF R3); every pause clip was recaptured.
- `route` (first take): a teleport beside a floor-1 descent marker put her next
  to an elite, which killed her within a second; no map was shown. Redone
  through camp 10 and Closure's Continue (`0ce6c3b7`).

## Shown and not shown

Shown (15 features, `coverage.json`): keyboard title and new save; base arrival
and PRTS card; field combat and loot; enemy state machine with the F3 overlay;
chase kept through save and quit; pause by keyboard; three more regions;
death and injury; camp, Closure and extraction; personal records file; route
map; base stations; settings and resume by keyboard.

**Not shown — a partial walkthrough** (student, 2026-12-18: the game is too
large to record every system; capture by script, cover as much as possible):
bosses and wardens, vaults, traps and traces, relics and their choice screen,
gear workshop (re-forge, calibrate), promotion and skill trees, recruitment,
the sand-table voyage, the warehouse, the economy beyond one exchange screen
(factions, FX, credit, fund), the threat patrols, other operators' skills,
the Lungmen/Sami/Siracusa bosses, insurance and the Rhodes squad, the
finance-only play mode, English/Chinese switching. They are implemented
(GDD.md status blocks name their suites) but this film does not show them, so
it does not claim a complete walkthrough.
