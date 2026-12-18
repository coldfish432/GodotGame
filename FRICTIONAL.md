# FRICTIONAL.md — Assignment 10: Final Project, from brief to export

Rhodes Daily (罗德岛的日常; repository `coldfish432/GodotGame`, the game's
home since Assignment 2). This file records what was tried in Assignment 10,
what was expected, what happened, and who did what. The A5-era version of this
file lives in the course repository (`assignment-5`) and in git history.

## Who did what, in the student's words

The student wrote this in Chinese on 2026-12-18 and asked for it in English
only. Translated by Claude Code; nothing was added.

> I did the design, building and tuning every system, and the design of the
> characters' looks, their attack effects and their skills. The AI generated
> the assets and kept the code quality up. I checked and tuned the UI and how
> the game looks on screen. Every design document was settled with the AI over
> several rounds of discussion, in which I allowed some things and refused
> others. (Attach the commit data.) *(translated)*

### Commit data (from `git log`, 2026-12-18)

- 73 commits on 24 days up to `d0f3625d`, first commit `722c8111` on 2026-10-03; the first
  `.gd` file is dated 2026-09-16, before the repository existed, so the first
  commit already held about 14,000 lines.
- 581 tracked `.gd` files, 136,803 lines of GDScript at `d0f3625d`.
- About 200 Chinese design documents (策划案, 修订案, 调研, 美术需求) on 140
  topics, kept locally beside the project (`*.md` is ignored; the student's
  rule is that old versions are never deleted, so a v0.1 sits beside its v0.6).
  Each was argued over before code: for example `势力与交易所策划案` went
  v0.1 → v0.7 and `罗德岛运营与资产管理策划案` v0.1 → v0.12.
- Charts of commits, code growth and design documents per day:
  `D:\CSYE 7370\evidence\from-zero\` (local; made for this course's final
  review, not committed).

## The five supervisory capacities

Each with one moment from this game's history, cited by commit.

**PA — Plausibility Auditing.** `1fbc309a` (2026-11-22). The Lungmen lower
city had arched gate-bridges (牌楼连廊) over the streets. Every map test passed
and the screenshots looked right. Playing it, the student found that the
bridges hid the operator and enemies under them in the top-down camera — "挡视
野" (they block the view). The bridges were removed from the lower city. No
test checked what the camera could see.

**PF — Problem Formulation.** `d75b6000` (2026-10-25). The student specified
enemy pursuit before any agent wrote it: like a League of Legends jungle camp,
an enemy chases until its aggro runs out, then runs home at 2.5× speed,
healing, and cannot be pulled again on the way. That rule became the
IDLE → CHASING → RETURNING machine that Assignment 9 tested and Assignment 10
carries through the whole game.

**TO — Tool Orchestration.** Assignment 10 itself, `6caff5c9` → `d0f3625d`.
The student ordered the runs: the brief and the GDD committed before any A10
code (`6caff5c9`); the A9 port (`3e929c8c`); the audit committed failing
(`2edc77ee`) before its fix (`3e8e1f66`); save rules and the keyboard menus
(`b1b75cdf`); the export (`d86b0a5c`); and only then the films — "先补 A10
再拍" (finish A10, then film). Each run was given the brief, CLAUDE.md and
HANDOFF.md.

**IJ — Interpretive Judgment.** `c61a5993` and `942d3842` (2026-10-18). The
student's rule for every sprite: a player who knows Arknights must recognise
which operator or enemy it is. Each art request lists the character's PRTS
marks and a portrait to compare against, and acceptance is that comparison by
eye. No automated check can tell whether a pixel figure "is" Lappland.

**EI — Executive Integration.** One repository and one game since
Assignment 2. Assignment 3's Blender terraces went into the field maps
(`ceada157`), Assignment 5's fire shader into the burning-bottle hazard,
Assignment 6's GPU particles into every region's weather and hits
(`4b06eaec`), Assignment 7's strike frames into the operators' swings
(`456ba631`), Assignment 9's state machine into every enemy (`3e929c8c`).
The student chose to build A10 here rather than in the course repository.

## Assignment 10 log: attempts, expectations, results

| # | Tried | Expected | What happened | Response |
|---|---|---|---|---|
| 1 | Port A9 overlay, tests and teach/ into the game | three hunks, all green | eight A9 rule tests, overlay test, view cone, check-teach pass; `test_guards` failed 1 run in 4 at 60 fps ("snow a returned squad can trigger again") and once in the parallel realtime sweep ("mine guards stay at stations…") | known A9 intermittent; recorded, not weakened (TEST-REPORT.md) |
| 2 | The wrapper's scratch APPDATA | one path | first version printed two lines (shell precedence), Godot could not make its user dir, check-teach failed on the error lines | `cygpath -m`; check-teach passes |
| 3 | Audit: save and quit mid-chase | chaser comes back IDLE **and its home moves** (prediction 1) | half wrong: home did not move (spawn = home). In-sight case hid the loss (the enemy saw her again); only the position check failed. | added an out-of-sight case: IDLE, aggro 0, back at spawn. Fixed with `Enemy.ai_data/restore_ai`; 18/0 after. CHANGE-BRIEF R1 gives the real order. |
| 4 | `Records.load_file` | validate, then replace | first draft cleared live records before validating | changed so only a fully valid file replaces them; a missing file test then caught leftover memory | 
| 5 | Keyboard menus: Enter on "Resume" in the base | Enter might also open the PRTS terminal (Enter's base key) | wrote a frame guard, then a mutation run showed the test passed without it: buttons act on key release, when the menu is already closed | removed the guard; the test keeps a control check that Enter with nothing open does open PRTS |
| 6 | Release export | fails: no release template (prediction 4) | the release template was installed; the survey misread the listing; the release build exported and ran headless | CHANGE-BRIEF R2: export-ready, not source-ready |
| 7 | Pause menu in the base by arrow keys | 6 items | 4 in the base (no abandon / save-and-quit without a run) | test walks the 4 actually shown |
| 8 | Read the first film frames | captures only for the film | the pause menu's focused item was white on white; `test_menu_keyboard` passed because it checked which button had focus, not whether it could be read | test gained a readability check that failed first; fix `d0f3625d` (CHANGE-BRIEF R3); pause clips recaptured |
| 9 | Clean clone of the repository, full sweep | all suites as in the working copy | 149 of 152; `test_builds` failed: its research-table fixture was a `.md`, which `*.md` kept out of Git | fixture committed (`f4a09f0c`), then 3/3; two real-time intermittents listed in TEST-REPORT.md |
| 10 | Route clip: teleport to floor 10 for the route map | the route map | she landed beside an elite and died at once | driver goes through camp 10 and Continue instead (`0ce6c3b7`); the setup step is logged |
| 11 | Death clip | Lappland fielded, Lappland injured | the ward header names Amiya (Guard) injured | stated in the film and in TEST-REPORT; not investigated (`settle_medical` uses `base.operator`) |
| 12 | Assemble the films | pass the toolkit's frame check | refused: one contrast box for every gameplay beat did not hold on menu screens; the opening card filled 54 % (min 55 %); on the GDD boards the stock `@NikBearBrown` mark's descender crossed the safe edge | gameplay beats split at loading screens, each with its own text box (no frames dropped); larger card font; the board's mark moved up 1.5 % (a local toolkit patch); re-rendered, both films pass |
| 13 | Export named in SUBMISSION | the build from run 4 | it predated `d0f3625d`, so it lacked the focus fix | rebuilt from the clean clone at the filmed source; same 8241 paths, smoke run clean (EXPORT.txt, second record) |

Unresolved: whether the `test_guards` intermittent is a real squad-timing race
or test timing under load; the human checks in TEST-REPORT.md (play against
the AI, quit and relaunch, a full session, the exported build by hand).

## Human and AI contributions in Assignment 10

- **Student:** the decisions under "Student decisions" in CHANGE-BRIEF.md (repo,
  GDD source, scripted capture, coverage, order, the economy wording, the
  verdict wording, this file's wording and language); the five capacities'
  moments were drafted by Claude Code from this repository's history after
  the student asked what the five capacities are.
- **Claude Code (Opus 5.5):** drafted CHANGE-BRIEF and its predictions, GDD.md
  status labels, all A10 code and tests, the audit and fix, the export record,
  these documents, the capture driver and both films. The predictions are
  marked as the agent's.
- **Accepted / changed / rejected:** the student changed the pitch-ledger
  economy wording ("远超 pitch" → "added economy-system gameplay"), set the
  verdict wording, and rejected attaching the Chinese original here.
