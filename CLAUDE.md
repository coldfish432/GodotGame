# CLAUDE.md — Rhodes Daily (downfall-godot), Assignment 10

Read this first, then README.en.md, GDD.md, CHANGE-BRIEF.md (imported below),
**HANDOFF.md** (the last run's state: rerun every test it lists before you
change anything), project.godot, and every script and test your task touches.
The A5-era CLAUDE.md is in git history.

## Project facts

- Godot 4.7.2 (`project.godot`), Forward+ with the D3D12 driver on Windows.
  The project is the repository root. Main scene `res://game/main.tscn`
  (`PixelDisplay` → `GameManager`).
- Godot is not on PATH: `../Godot_v4.7.2-stable_win64_console.exe`.
- Saves: `user://` = `%APPDATA%/Godot/app_userdata/downfall-godot/`, or the
  folder named in its `save_folder.txt`. `config/name` stays `downfall-godot`
  (it names the save folder) even though the game is called Rhodes Daily.

## Tests

- Always through the wrapper: `bash scripts/run-test.sh <test>.gd <fps|realtime> [timeout]`.
  It points `APPDATA` at `../scratch-home` (so no test touches real saves),
  writes `logs/<test>_<tag>.log`, and fails on a non-zero exit or any
  `SCRIPT ERROR` / `SHADER ERROR` / `Failed loading resource` line.
- A9/A10 suites run at `60` (fixed 60 fps, physics 60 Hz): `test_a9_*`,
  `test_a7_pins`, `test_records`, `test_save_rules`, `test_menu_keyboard`,
  `audit_a10_save_chase`. The older daily suites run `realtime`, as
  `tests/run_all.ps1` runs them.
- Everything: `bash scripts/a10-sweep.sh 12` (summary in `logs/sweep/`,
  also checks the real save folder is unchanged).
- Teaching package: `bash scripts/check-teach.sh` (solution passes, starter
  fails on assertions).
- New Chinese UI text needs English: `python tools/i18n/extract.py`, then add
  the key to `i18n/en.json` (and `i18n/overrides.json`); `test_i18n` fails
  otherwise.

## Rules

- Never weaken an assertion or delete a failing test; report it.
- Tests read observable state only (see CHANGE-BRIEF "The test contract").
- Enemy state is written only by `Enemy`; the overlay reads it.
- Commit only when asked; check `git diff --cached` first (shared checkout).
- Do not push or tag without the student's go-ahead.
- End each run by updating HANDOFF.md: files changed, exact test commands and
  real results, what the next run may rely on, what is unverified.

## Current change

@CHANGE-BRIEF.md
