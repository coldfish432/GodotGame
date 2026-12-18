# CHANGE-BRIEF.md — Assignment 10: Final Project, from brief to export

Written 2026-12-18, before any A10 code. The student (Yuan Jingya) set the
decisions recorded under "Student decisions"; the rest of this brief — the
predictions included — was drafted by Claude Code at the student's instruction
("一直做到成片", 2026-12-18) and is labelled as the agent's prediction where it
is one. Earlier briefs stay in history: `git log -p -- CHANGE-BRIEF.md`
(the A5 brief is in commit history; A9's brief is in the course repository at
tag `a9`, `fall-2026/jingyao-y/assignment-9/walker-downfall/CHANGE-BRIEF.md`).
Dated revisions go at the end; this text is not rewritten.

## Student decisions (2026-12-18)

- A10 is built and tagged in this repository, `coldfish432/GodotGame`
  (the game's home since Assignment 2), not in the course repository.
- The GDD is the Assignment 4 document, `docs/Downfall-GDD-v1.0.pdf`
  (v1.0, 2026-10-20), carried into `GDD.md` with status labels.
- Both films are captured by scripted input (the game is too large for the
  student to record every system by hand) and labelled as such; coverage is
  as complete as possible. A10 is finished and the source frozen before
  capture.
- Pitch-ledger wording for the economy item: "added economy-system
  gameplay".
- Verdict wording: a few players have tried the game, but the sample is too
  small to judge whether the numbers are balanced or whether it is fun.

## The element: the Assignment 9 enemy state machine, in the whole game

**Technique (Module 14 option: state-machine character).** Every ordinary
enemy runs `enum State { IDLE, CHASING, RETURNING }` (`entities/enemy.gd`)
with explicit transitions: activation by a 10/14/17 m sense radius with line
of sight or a 16 m ±30° view cone (plus a one-hop alarm to neighbours within
12 m); pursuit on a `NavigationAgent3D` path; disengage through a draining
aggro meter (15/s unseen, faster outside the leash ring); RETURNING runs home
at 2.5×, heals, ignores the player and re-arms for 0.6 s. Guard squads share
one machine through `entities/guard_post.gd` (trigger 7 m, release 12 m,
leash 14 m). The hysteresis is the point: the condition that starts a chase
(sight) is not the one that ends it (aggro reaching 0).
It meets Module 14's minimum: three behaviours, explicit transitions,
hysteresis at the sight boundary, and read-only state (`Enemy.state`,
`aggro`) that tests read instead of internals.

**What finishing it means.** A9 built the debug overlay (F3,
`game/ai_overlay.gd`), the rule tests `tests/test_a9_r1…r8`, the cost script
and the `teach/` package in a copy of this game inside the course repository.
That copy's game code differs from this repository by three hunks only
(the overlay node in `GameManager._ready`, one corrected comment in
`guard_post.gd`) plus new files. A10 carries all of it here, so the technique
is in the shipped game, not in a copy.

**Scenes it now works in.** Every field floor of all four regions
(Chernobog mine, Lungmen lower city, Sami treeline, Siracusa old town): the
5–8 wandering groups, the 2–6-guard squads at points of interest, vault
guardians and the threat patrols (whose leash is unbounded, so they never
return). Not in camps (no enemies) or the base. Bosses and wardens use their
own phase logic and are outside the technique.

**What changes when other systems are live around it** (agent's list, to be
probed):
- the pause menu and every modal stop the simulation (`simulation_active()`):
  aggro must not drain while paused;
- the in-run save ("保存并退出", 2026-10-24) writes enemies by position, type
  and health only (`game/run_save.gd`), not their state, aggro or home;
- threat patrols, the element/resistance enemies and region meters add
  enemies and damage the A9 scenarios never had;
- the player's gear and faction multiply sight (`_sight_mult`), which every
  A9 test pinned to 1.

## The test contract

Tests read only: `Enemy.state`, `Enemy.aggro`, `Enemy.home_position`,
enemy and player global positions, `GuardPost.active`, the overlay's
`visible` flag, file bytes and the public `Records` API (`load_file`,
`record_depth`, `deepest`, `warning`, `read_only`). They never call
`_tick_physics`, `begin_chase`, `_tick_aggro`, `_reset` or any other decision
function. Where a test places the player it either moves her by input or sets
her position between physics ticks and lets the enemy decide on the next
tick, and says which. Time: `--fixed-fps 60`, physics 60 Hz,
`Engine.time_scale` 1, fixed map seed, seeded RNG streams. Persistence tests
run against a scratch user-data folder and an injected path.

## Save rules (written before implementation)

**What persists.** A new, small personal-records file: the deepest floor
reached on each region's contracts, kept across all three save slots
(a slot can be deleted; the record stays). Shown as data on the title screen.

- **Path.** `records.json` in the save folder: `user://` by default
  (Windows: `%APPDATA%/Godot/app_userdata/<project name>/`), or the folder
  named by `user://save_folder.txt` when the player moved the saves.
  The path is injectable: `Records.path`. It is empty until the real game's
  `SystemScreens._ready` sets it, so **a test session saves nothing unless the
  test sets a path**.
- **Format.** UTF-8 JSON object: `{"version": 1, "deepest": {"<region id>": <int>}}`.
  Region ids are the game's four (`mine`, `city`, `snow`, `siracusa`);
  depths are integers 1–100000.
- **Version first.** `version` is read before any other field. Missing or not
  an integer → corrupt. Greater than 1 → **newer**.
- **Validate the whole file before live state changes.** Every field is
  checked first; only a fully valid file replaces the in-memory records.
  Any invalid field rejects the whole file.
- **Missing file** → empty records, no warning; the file is created on the
  first new record.
- **Corrupt file** → warning, empty records in memory, the game stays
  playable; the bad file is copied once to `records.json.corrupt` before the
  first write replaces it.
- **Newer version** → warning; records are read-only for the session: new
  records update memory but the file is **never overwritten**.
- **Unwritable** (folder missing or read-only, disk full) → warning, the game
  stays playable, records stay in memory.
- **Write** to `records.json.tmp`, read the size back, then rename it over the
  old file (`SaveSlots.write_text`, which keeps the previous copy as `.bak`).

**Main save, one added rule.** `GmSave.read` today treats a save whose
version is newer than 3 as unreadable, loads the `.bak` instead and keeps
saving — overwriting the newer file. A10 makes a newer version stop all
writes for the session with a warning, and never fall back to `.bak`.

**Test isolation on Windows.** `user://` lives under `%APPDATA%`, so `HOME`
does nothing here. Every save-touching run sets `APPDATA` to `../scratch-home`;
the test asserts `OS.get_user_data_dir()` is under it, and a second check
lists the real save folder before and after and asserts it is unchanged.

## Export target and renderer

- Target: **Windows Desktop**, preset `Windows Desktop` in the committed
  `export_presets.cfg` (tests, tools and design sources excluded).
- Renderer: **Forward+** with the D3D12 driver — what the game is built and
  tested on since 2026-10-24. No renderer switch. (The GDD's "GL
  Compatibility" line is out of date; see GDD revisions.)
- Features a switch would put at risk, and why the Web target is rejected:
  Compatibility would drop the fire scorch `Decal` (A5,
  `entities/ground_hazard.gd`), SSIL in the base environment, and the A6 GPU
  particle features (trails and collision on the rain/snow systems); the
  Web target also needs GDScript-only (met) and threads/cross-origin headers.
- State expected (agent's prediction): **source-ready, not export-ready.**
  Only the 4.7.2 *debug* templates are installed
  (`%APPDATA%/Godot/export_templates/4.7.2.stable/` holds
  `windows_debug_x86_64*.exe`, no release template, no `version.txt`), so
  `--export-release` should fail; downloading the ~1.3 GB template file is the
  student's decision and is not assumed.

## Pitch ledger (Assignment 8 "will exist", predicted)

| A8 "will exist" item | Prediction |
|---|---|
| Music for regions and combat, credited in SOURCES.md | **Delivered** (regional field themes and boss themes, 2026-11-24) |
| Balanced cross-system economy, with a balance log | **Changed**: added economy-system gameplay (fiscal, firms, credit, FX, fund); balance logs exist, balance itself is unproven by players |
| Bug-test pass with a rerunnable test report from a fresh clone | **Delivered** if the a10 clean-clone run passes; otherwise changed with the failures listed |
| A measured first-sixty-seconds time and a committed profiling log | **Delivered** if measured in A10 (first 60 s by scripted input; A6/A9 cost scripts re-run in PERFORMANCE.md) |

## Predictions (agent's, in writing before the work)

1. **Gap the A9 tests miss, which the audit probes:** saving and quitting in
   the middle of a chase. The run save drops `state`, `aggro` and
   `home_position`, so on reload a chaser comes back IDLE with its home moved
   to where it stood — the player escapes, and the guard's leash ring has
   moved. Audit: `tests/audit_a10_save_chase.gd`.
2. **Where existing tests' runs will be saved once persistence exists:**
   nowhere new — `Records.path` is empty in tests; the old suites that write
   through `GmSave` already use `SaveSlots.folder` set by the test or the
   scratch `APPDATA`.
3. **Files a fresh-clone import creates that are not committed:** the
   `.godot/` cache folder (ignored), `.uid` files for any script added since
   the last commit (A10 commits them), and `.import` files for new images.
4. **Without templates:** `--export-pack` works (it needs no template) and
   writes a `.pck`/`.zip`; `--export-release` fails with a missing-template
   error and writes no executable.

## Predicted failure cases and their checks

| # | Failure | Check |
|---|---|---|
| F1 | An old suite writes to the player's real save folder | List the real `%APPDATA%` save folder before and after the full sweep; assert unchanged; run every save-touching suite with scratch `APPDATA` |
| F2 | A newer `records.json` is overwritten by the first new record | `test_records.gd`: write version 2, record a deeper floor, assert the file's bytes are identical |
| F3 | A half-valid file changes live state before it is rejected | `test_records.gd`: a file with one good region and one bad depth leaves every in-memory record empty |
| F4 | Keyboard focus is lost when the title or pause menu opens, so the menu is mouse-only | `test_menu_keyboard.gd`: open each menu, assert `get_viewport().gui_get_focus_owner()` is a menu button, and drive start/pause/resume/quit by `ui_up/ui_down/ui_accept` events only |
| F5 | The overlay or the restored-AI code changes a decision | the A9 state-hash test (overlay on = off over 300 ticks) and every A9 rule test re-run here |
| F6 | The export pack ships tests or tools, or misses audio | inspect the `--export-pack` listing against the preset filters |

## Boundaries

Unchanged: every enemy decision value, attacks, player movement, input map
(except nothing new — F3 is handled inside the overlay), the A5 shaders, the
A6 effects, the A7 animation clips and their one-authority rules, and every
earlier test's expected values. The overlay reads enemy state and never
writes it. A fix found by the audit goes in its own commit with a dated
revision below.

## Revisions

### R1 — 2026-12-18: the audit's answer, and the fix (inspect and revise)

- **What the audit found** (`tests/audit_a10_save_chase.gd`,
  `evidence/a10/audit_save_chase_before_fix.log`). Prediction 1 was half
  right. The run save does drop `state`, `aggro` and position for the floor's
  original enemies: they are rebuilt from the seed at their spawn points. But
  their home did **not** move — the spawn point *is* the home — so the leash
  ring stayed put. Case A (saved while she was in sight) hid the loss: the
  rebuilt enemy simply saw her again. Case B (saved while she was 19 m away and
  it chased on aggro 95) came back IDLE, aggro 0, 2.14 m away at its spawn.
- **Revision.** The audit gained case B, and its aggro tolerance is 3, not 1:
  the reloaded game runs a few physics ticks before the read, and unseen aggro
  drains 0.25 a tick. Order, as it happened: case A failed (position only),
  the fix was written, then case B was added because A's state check passed
  by coincidence; both cases were then run with the fix removed (the
  before-fix log) and restored (the after log).
- **Fix.** `Enemy.ai_data()` / `Enemy.restore_ai()` (the enemy stays the only
  writer of its state); `RunSave` stores them per floor id for the original
  enemies and per entry for later spawns, and restores them after the floor is
  rebuilt. A chasing guard sets its post active. An older save has no `ai` key
  and loads as before.
- **After** (`evidence/a10/audit_save_chase_after_fix.log`): 18 checks, 0
  failures; B comes back CHASING, aggro 94.3, 0.13 m from where it was.
  Re-run: `test_run_save`, the eight A9 rule tests, `test_a9_overlay`,
  `test_guards`, `test_view_cone` all pass.

### R2 — 2026-12-18: export state, prediction 4 was wrong

- The template folder does hold `windows_release_x86_64.exe` (and its
  console twin) beside the debug ones; the survey that wrote "no release
  template" misread the listing. `--export-release` exits 0 and writes a
  694 MB executable with the pack embedded; a headless smoke run of it
  (scratch `APPDATA`, `--quit-after 900`) exits 0 with a clean log.
  **State: export-ready for Windows Desktop**, not source-ready.
- F6 checked: the pack lists 8241 entries, none under tests/, tools/, teach/,
  design/, evidence/, docs/, prompts/ or logs/; 20 under music/ and audio/.
  `tools/export_manifest.py` now also skips teach/, prompts/, docs/, a2/,
  pitch/ and bilibili/. Record: `evidence/a10/EXPORT.txt`.

### R3 — 2026-12-18: a focus bug seen in the film frames

- **Observation.** Frames from the first `chase` capture showed the pause
  menu's lit item (white box, dark text) turning white on white when the
  keyboard focus reached it: the focus font colour was Godot's default
  white. `test_menu_keyboard` passed, because it checked which button had the
  focus, not whether its label could be read.
- **Revision.** The test gained two checks that the focused button's
  `font_focus_color` equals its `font_color` (title and pause menu); both
  failed on the unfixed code (`24 checks / 2 failures`).
- **Fix.** `AK.style_button` and the pause buttons set `font_focus_color` and
  `font_hover_pressed_color` to the button's own text colour. After: 24 / 0;
  `test_save_slots`, `test_play_mode`, `test_story`, `test_tutorial` pass.
  The game-source revision for the films moves to this commit; the pause
  clips are recaptured.
