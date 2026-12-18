# HANDOFF.md

Written at the end of each agent run. The next run starts by reading this and
rerunning every test listed under "Rerun first".

## Run 6 — 2026-12-18 — clean clone, captures, films, export rebuild (Claude Code, Opus 5.5)

Game source unchanged since `d0f3625d`. Commits this run: `f4a09f0c` (test
fixture), `0ce6c3b7` (capture driver), and the final documents commit (tagged
a10 only with the student's go-ahead).

### What was done, with real results

- Clean clone of `0ce6c3b7` on E: (`E:/CSYE7370-a10/a10-check`): import 258 s
  exit 0, `git status` empty; 152 suites, 149 passed, then `test_builds` fixed
  by `f4a09f0c` (3/3); `check-teach` exit 0; A9 suites 3/3 (TEST-REPORT.md).
- First sixty seconds measured (PERFORMANCE.md, `evidence/a10/first60.txt`).
- Eight captures at `d0f3625d` by `build/a10/capture.sh` (raw hashes in the
  walkthrough's CAPTURE.md). Both films assembled at 3840x2160, 30 fps; both
  pass their toolkit checks and frame check (each reel's `_qc/`).
- After the documents commit, at the student's request, the from-zero chart
  became GDD beat B20 (redrawn at 4K from the same data, `stills/`); GDD film
  now `140eba55…`, 345.1 s, verify_gdd PASS, frame check 42 / 0 / 0. The
  student reported playing the game with no problems (TEST-REPORT human checks).
- Export rebuilt from the clean clone (EXPORT.txt second record): pack and
  release exit 0, 8241 paths, smoke exit 0, 0 errors / 0 warnings.

### Rerun first

```
bash scripts/run-test.sh test_records.gd 60
bash scripts/run-test.sh test_save_rules.gd 60 300
bash scripts/run-test.sh test_menu_keyboard.gd 60 600
bash scripts/run-test.sh audit_a10_save_chase.gd 60 900
bash scripts/run-test.sh test_a9_overlay.gd 60
bash scripts/check-teach.sh
```

### The next run may rely on

- Film media live on E: (`E:/CSYE7370-a10/youtube/<slug>/`, raw captures in
  `E:/CSYE7370-a10/raw`); D: has about 4 GB free. The repository's
  `youtube/claude-liam-rhodes-daily-*` folders hold documents only.
- The reel generators are `youtube/<slug>/make_walk.py` and `make_gdd.py`
  (copies of `D:/CSYE 7370/build/a10/reels/`); the brutalist.art checkout has a
  local patch moving GodotDesignBoard's brand mark up (frame-check fix).

### Unverified

- Human checks (TEST-REPORT.md): the student reports playing with no problems
  (2026-12-18, translated); no session notes, so nothing beyond that statement.
- Why the ward header names Amiya after a Lappland death (`settle_medical`).
- `test_market` and `test_new_enemies` real-time intermittents.

## Run 5 — 2026-12-18 — A10 documents, sweep, capture (Claude Code, Opus 5.5)

State at `d1e4e218` plus uncommitted documents (this file, README.en.md
section, LICENSE, CLAUDE.md, FRICTIONAL.md, SOURCES.md, TEST-REPORT.md,
PERFORMANCE.md, SUBMISSION.md, scripts/a10-sweep.sh).

### Runs so far (each ended in a commit)

| Run | Commit | What | Tests run, result |
|---|---|---|---|
| 1 | `6caff5c9` | CHANGE-BRIEF (A10), GDD.md with status labels, the A4 PDF | none (documents) |
| 2 | `3e929c8c` | A9 port: overlay, rule tests, teach/, wrapper | test_a9_r1…r8, test_a9_overlay, test_a7_pins, test_view_cone: exit 0; check-teach exit 0; test_guards 3 of 4 runs pass |
| 3 | `2edc77ee`, `3e8e1f66`, `4d84d7ca` | audit (fails first), AI-state fix, R1 | audit 18/4 before, 18/0 after; test_run_save 0 failures; A9 suites exit 0 |
| 4 | `b1b75cdf` | records.json save rules, newer-main-save rule, keyboard menus | test_records 26/0, test_save_rules 8/0, test_menu_keyboard 22/0 + quit exit 0, test_i18n, test_save_slots, test_play_mode, test_story, test_camera exit 0 |
| 4 | `d86b0a5c` | export pack + release, R2 | export-pack exit 0, export-release exit 0, smoke run exit 0 |
| 4 | `d1e4e218` | film capture driver | not yet run |

### Rerun first

```
bash scripts/run-test.sh test_records.gd 60
bash scripts/run-test.sh test_save_rules.gd 60 300
bash scripts/run-test.sh test_menu_keyboard.gd 60 600
bash scripts/run-test.sh audit_a10_save_chase.gd 60 900
bash scripts/run-test.sh test_a9_overlay.gd 60
bash scripts/check-teach.sh
```

### The next run may rely on

- `Records.path` is empty in every `--script` run unless `-- --records` is
  passed; tests never write records unless they set a path.
- `Enemy.ai_data()` / `restore_ai()` are the only way RunSave touches AI state.
- `AK.keyboard(button, name)` is how a menu button gets focus and a name;
  play-time buttons stay `FOCUS_NONE`.

### Unverified

- Human checks (TEST-REPORT.md): playing against the AI, quit-and-relaunch,
  a full session, the exported build played by hand.
- `test_guards` and `test_wave_edges` failed once each under the 12-way
  realtime sweep; see TEST-REPORT.md for the isolated reruns.
