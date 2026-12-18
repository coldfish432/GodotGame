# SUBMISSION.md — Assignment 10

```text
Assignment: Assignment 10 - Final Project: From Brief to Export
Student: Yuan Jingya
Project name: Rhodes Daily (罗德岛的日常; repository and save folder name downfall-godot)
GitHub repository URL: https://github.com/coldfish432/GodotGame
Tag a10 commit SHA: the commit tagged a10, which adds this file (a commit cannot
  carry its own SHA; the SHA is in the Canvas note)
Game-source revision shown in both films: d0f3625d (R3 focus fix, the last
  game-code change). The capture driver is tests/capture_a10_film.gd at 0ce6c3b7.
  Commits after d0f3625d change no game source: f4a09f0c adds a test fixture
  (.md), 0ce6c3b7 changes the capture driver under tests/, the final commit adds
  documents, film documents and the youtube/ reel folders
  (check: git diff --stat d0f3625d a10 -- . ':!tests' ':!*.md' ':!youtube' ':!evidence'
  ':!.gitignore' ':!LICENSE' prints nothing).
Godot version, renderer, and operating system: Godot 4.7.2 stable (official),
  Forward+ with the D3D12 driver, Windows 11 (10.0.22631), RTX 4060 Laptop GPU
Renderer changed for export (yes/no; if yes, from what): no
Game-AI or systems element (from Assignment 9, or changed and why), in one sentence:
  The Assignment 9 enemy state machine (IDLE, CHASING, RETURNING with a draining
  aggro meter, leash and shared guard-squad state) runs on every field floor of all
  four regions, with the F3 overlay, and since the A10 audit it keeps its state
  through save and quit.
Persisted data and save rules (one line): records.json (deepest floor per region,
  across the three slots): version read first, whole file validated before live
  state changes, corrupt copied to .corrupt, newer version read-only and never
  overwritten, unwritable warns and play continues, write to .tmp then rename;
  a newer main save now turns saving off instead of being overwritten.
State claimed (source-ready or export-ready) and its evidence: export-ready.
  evidence/a10/EXPORT.txt (second record): --export-pack and --export-release exit 0
  from a clean clone at the filmed game source, the pack listing (8241 entries)
  has nothing under tests/, tools/, teach/, design/, evidence/, docs/, prompts/,
  logs/ or youtube/ and carries the 20 music and audio files, and the exported
  executable runs headless with scratch APPDATA: exit 0, 0 errors, 0 warnings.
Export target; templates installed (yes/no): Windows Desktop (preset in
  export_presets.cfg); yes, 4.7.2 debug and release templates
Export package filename and SHA-256 (if built):
  RhodesDaily.exe (694,450,240 bytes, pack embedded)
    b93e508b497789c5ea8d15ab95c3aa6741dae392efc7a2232575a56af4566ecc
  RhodesDaily.pck (585,322,544 bytes)
    5f303d6e6f3c06a30ed6c41177ac3c6d08b54b78025fa5f24255f1da1ea7db17
  Neither is in GitHub (over 25 MB).
Pitch ledger (delivered / changed / dropped counts): 3 delivered / 1 changed /
  0 dropped (README.en.md "Pitch ledger")
License for my contributions: MIT (LICENSE); Arknights names and designs belong
  to Hypergryph and are not covered
Walkthrough film URL, filename, SHA-256: URL to be added by the student after upload;
  claude-liam-rhodes-daily-walkthrough.mp4 (3840x2160, 30 fps, 279.1 s)
  d9f428de539935b5f3dce97b5b8c01eb9ada607f7a2afcad1084e20e8fa0ed6e
GDD film URL, filename, SHA-256: URL to be added by the student after upload;
  claude-liam-rhodes-daily-gdd.mp4 (3840x2160, 30 fps, 345.1 s)
  140eba5531c172e2556ec40e45046e8838667de09319c73208b2f7da191f207d
Summary of my work: In the student's words (translated from Chinese): I did the
  design, building and tuning every system, and the design of the characters'
  looks, their attack effects and their skills. The AI generated the assets and
  kept the code quality up. I checked and tuned the UI and how the game looks on
  screen. Every design document was settled with the AI over several rounds of
  discussion, in which I allowed some things and refused others. For A10 the
  student set the decisions listed in CHANGE-BRIEF.md; Claude Code wrote the A10
  code, tests, audit, documents, capture driver and both films (FRICTIONAL.md).
Known limitations:
  - Balance and fun are unproven: a few players have tried the game, but the
    sample is too small to judge either.
  - The human checks in TEST-REPORT.md (playing against the AI, quit and relaunch,
    a full session, the exported build) rest on the student's statement, 2026-12-18:
    "I have played it; no problems" (translated). No session notes or log were kept.
  - Both films are scripted input, not a person playing; the walkthrough covers
    part of the game (CAPTURE.md "Not shown"), with logged setup steps.
  - Clean-clone sweep: 152 suites, 149 passed on first run; test_builds was a real
    clone defect, fixed; test_market (wall clock) and test_new_enemies (2 of 3)
    are real-time intermittents, listed, not weakened.
  - In the death take Lappland is fielded but the ward header names Amiya
    injured; seen in the frames, not investigated.
  - The export was tested only on the build machine; it does not show the game
    runs elsewhere.
```

## Where things are

- Brief, predictions and dated revisions: CHANGE-BRIEF.md. Design document with
  status labels: GDD.md (from docs/Downfall-GDD-v1.0.pdf).
- Tests and results: TEST-REPORT.md; run steps: README.en.md "Running" and
  "Assignment 10"; frame budget and first sixty seconds: PERFORMANCE.md.
- Honest log and who did what: FRICTIONAL.md. Tools and credits: SOURCES.md.
  Last agent run: HANDOFF.md.
- Films: youtube/claude-liam-rhodes-daily-walkthrough/ and
  youtube/claude-liam-rhodes-daily-gdd/ hold the beat sheets, narration,
  coverage and evidence files, capture logs, fact checks and QC reports. The
  MP4s, audio and raw captures stay local; their SHA-256 are above and in each
  reel's film.verified.json and CAPTURE.md.
