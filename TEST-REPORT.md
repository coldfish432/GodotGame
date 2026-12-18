# TEST-REPORT.md — Assignment 10

- **Revision:** game source `d0f3625d` (the last game-code change, the R3 focus
  fix; later commits change only the capture driver, one test fixture and
  documents). Working-checkout sweep on `d1e4e218` + the sweep script (before
  R3); clean-clone sweep on `d0f3625d` (see "Clean clone"), which is the result
  this report claims.
- **Engine:** Godot 4.7.2.stable.official.ed1daf0bf.
- **Renderer:** Forward+, D3D12 driver (headless runs use the dummy renderer).
  Not changed for export.
- **OS:** Windows 11 Home China 10.0.22631.6199, NVIDIA GeForce RTX 4060
  Laptop GPU.
- **Date:** 2026-12-18.
- The A5-era report is in git history and the course repository.

## Full sweep (`bash scripts/a10-sweep.sh 12`)

152 suites through `scripts/run-test.sh` with scratch `APPDATA`: the 138
headless suites of `tests/run_all.ps1` in real time (how run_all runs them),
and the 14 A9/A10 suites at fixed 60 fps. Summary and logs:
`logs/sweep/summary.txt`, `logs/sweep/<suite>.out` (local; logs are ignored).

**Result: 149 passed, 3 failed** in the 12-way parallel run.

| Suite | Failure in the sweep | Isolated reruns (3 each, real time, 9 in parallel) | Reading |
|---|---|---|---|
| test_market | "a week offline catches up in under 6 s: 6202 ms" and "more than a day … 6177 ms" | 3/3 pass | wall-clock threshold exceeded under 12-way load; threshold not changed |
| test_wave_edges | "f5 the press came during STARTUP (frame 4 before it)" | 3/3 pass | real-time frame timing under load (an A7 suite run without --fixed-fps by run_all) |
| test_guards | "mine guards stay at stations outside search-point trigger" | 2/3 pass; run 2 failed the same check | the intermittent recorded in A9's TEST-REPORT ("Guard repeats": 3 of 5 runs failed, mine post active with the player 9 m from a 7 m trigger). Pre-dates A10; not weakened; cause still unknown |

**Real save folder:** listed before and after the sweep
(`%APPDATA%/Godot/app_userdata/downfall-godot/` and the folder its
`save_folder.txt` names, `D:/CSYE 7370/downfall-saves`): **unchanged**
(`logs/sweep/real_saves_before.txt` = `real_saves_after.txt`).

## The game-AI element (A9 state machine in the finished game)

All at `--fixed-fps 60`, physics 60 Hz, time_scale 1, fixed seeds.

| Check | Runs | Result |
|---|---|---|
| test_a9_r1_sense … test_a9_r8_squad_release | 3 each in the clean clone (sweep + 2 reruns) | 3/3 exit 0, 0 failures every run |
| test_a9_overlay (overlay on/off state hash over 300 ticks) | 3 in the clean clone | 3/3 exit 0, 8 checks / 0 failures |
| test_view_cone, test_guards | sweeps | both pass in the clean clone; test_guards failed 1 of 3 reruns in the working checkout (intermittent, see sweep) |
| audit_a10_save_chase (own audit) | before fix: 18 checks / 4 failures; after: 18 / 0 | `evidence/a10/audit_save_chase_{before,after}_fix.log` |
| check-teach.sh: teach/solution passes, teach/starter fails on assertions | clean clone | exit 0 (every solution exercise PASS, every starter exercise FAIL on its assertion) |

**HUMAN CHECK — play against it:** done by the student, 2026-12-18: "I have played it; no problems" (translated from Chinese). That is the student's own statement; no session notes or log were kept.

## Persistence

| Case | Test | Result |
|---|---|---|
| round trip, `.bak` kept, no `.tmp` left | test_records | pass |
| missing file → empty, no warning | test_records | pass |
| corrupt (garbage, half-valid, unknown region, depth 0, no version, array) → warning, whole file rejected, live records unchanged, `.corrupt` copy | test_records | pass |
| newer version → read-only, file bytes unchanged, no `.tmp/.bak/.corrupt` | test_records | pass |
| unwritable (missing folder, path is a folder) → warning, playable, kept in memory | test_records | pass |
| main save version 4 → saving off, `.bak` not loaded, bytes unchanged, game running | test_save_rules | pass |
| tests isolated: `APPDATA` under `../scratch-home`, user dir under it | test_save_rules | pass |
| real save folder untouched by the whole sweep | a10-sweep.sh | unchanged |
| in-run save keeps enemy AI state | audit_a10_save_chase | pass after fix |

**HUMAN CHECK — quit, relaunch, confirm:** done by the student, 2026-12-18: "I have played it; no problems" (translated from Chinese). That is the student's own statement; no session notes or log were kept. The walkthrough
film shows `records.json` written by one process (extract take) and read back
by a new one (front take), by scripted input.

## Menu (keyboard only)

`test_menu_keyboard` (24 checks + Enter on Quit exits 0; the two checks R3
added — the focused button's text keeps its colour, title and pause — failed
before the fix, 24 / 2): title opens with
Start focused; arrows move focus; settings open/close by Enter; slots, the
new-save page and Start by Enter; Esc opens pause with Resume focused; Enter
resumes (and does not open the PRTS terminal, with a control check that it
does when nothing is open); down to Back to title; the save card; back on the
title; Quit by Enter ends the process. Each menu button carries an English
`accessibility_name`. No screen reader was tried.

## Export

`evidence/a10/EXPORT.txt`: `--export-pack` exit 0 (585 MB, 8241 entries, none
under tests/, tools/, teach/, design/, evidence/, docs/, prompts/, logs/; 20
under music/ and audio/); `--export-release` exit 0 (694 MB executable, pack
embedded); headless smoke run of the exported executable with scratch
`APPDATA` exit 0, clean log. That build predated `d0f3625d`; it was rebuilt
from the clean clone at the filmed game source (same 8241 paths, release exe
SHA-256 `b93e508b…`, smoke exit 0, 0 errors / 0 warnings; EXPORT.txt second
record). **HUMAN CHECK — play the exported build:**
done by the student, 2026-12-18: "I have played it; no problems" (translated from Chinese). That is the student's own statement; no session notes or log were kept.

## Clean clone

`git clone` of the local repository at `d0f3625d` into
`E:\CSYE7370-a10\a10-check` (D: was full; the brief's `../a10-check` sits
beside the repository, this one on another drive — same commands, nothing
else differs), then:

| Step | Command | Result |
|---|---|---|
| import | `godot --headless --path . --import` | exit 0 in 258 s, 0 `ERROR` lines |
| files the import made that are not committed | `git status --short` | **none** (`.godot/` is ignored; the `.uid`/`.import` files are committed) |
| every test | `bash scripts/a10-sweep.sh 10` (scratch `APPDATA` beside the clone) | 152 suites in 988 s, **149 passed, 3 failed**; real save folder unchanged |
| teaching package | `bash scripts/check-teach.sh` | exit 0 |
| launch | `timeout 120 godot --headless --path . --quit-after 120` | exit 0 |

The three failures, and what was done:

| Suite | Failure | Cause and action | Reruns (clean clone) |
|---|---|---|---|
| test_builds | "every relic appears in the PRTS research table" | **real fresh-clone defect**: the test reads `res://局内构筑调研_集成战略藏品.md`, which `*.md` in `.gitignore` kept out of Git. Committed as a fixture in `f4a09f0c`; the test unchanged | 3/3 pass after the commit |
| test_market | "a week offline catches up in under 6 s: 6737 ms", "more than a day … 6197 ms" | wall-clock threshold under 10-way load (the same check failed in the working-checkout sweep); threshold not changed | 3/3 pass |
| test_new_enemies | "a silenced enemy shows the grey × over its head" | real-time timing: `silence(2.0)` then two frames; under load the frames can outlast the silence. Passed in the working-checkout sweep. Not weakened | 2/3 pass (run 1 failed the same check): **intermittent** |

After `f4a09f0c` and `0ce6c3b7` the clone was updated with `git pull` and
`git status --short` stayed empty.

## Frame budget

PERFORMANCE.md.

## Pitch ledger

README.en.md "Pitch ledger".

## Human playtest

Done by the student, 2026-12-18: "I have played it; no problems" (translated from Chinese). That is the student's own statement; no session notes or log were kept. A scripted route is
not a playtest; this one was played by hand.
