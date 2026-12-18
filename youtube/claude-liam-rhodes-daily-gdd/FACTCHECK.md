# Fact check — Rhodes Daily GDD film

- Document: `GDD.md` at the repository root, v1.0 (2026-10-20, A4 PDF carried
  over) with status labels and revisions R1–R12 added 2026-12-18. Excerpts are cut
  by line number from that file and checked verbatim (`./art godot-gdd --check`).
- Game build named on screen: `d0f3625d` (see `build-id.json`, `snapshot.txt`).
- Numbers and where they come from:
  - B09: audit before the fix, case B IDLE, aggro 0 at its spawn; after, 18 checks /
    0 failures, CHASING aggro 94.3 — `evidence/audit_save_chase_*_fix.log`,
    `evidence/clean_clone_audit_a10_save_chase.log`.
  - B13: 8241 pack entries, none under tests/ or tools/; exported exe exits 0 —
    `evidence/EXPORT.txt`, `evidence/export_smoke_godot.log`. Vulkan saw only the
    integrated GPU; D3D12 uses the RTX 4060 — GDD R4 (2026-10-24).
  - B14: fresh-clone sweep 152 suites, 149 pass; the three failures and their
    reruns are in the repository's TEST-REPORT.md; first sixty seconds — base at
    23 s, field map at 30 s — `evidence/first60.txt`.
  - B15: test_records 26/0, test_save_rules 8/0 — `evidence/clean_clone_test_*.log`.
  - B05/B08/B11/B15 pictures: frames from the A10 scripted captures (same build),
    listed with their frame numbers in `evidence-index.json`.
- Wording set by the student: the economy line ("added economy-system gameplay")
  and the Verdict ("a few players have tried the game, but the sample is too
  small to judge whether the numbers are balanced or whether it is fun").
- Human decisions shown as pending, not settled: no single correct time to leave;
  recognisability; whether the story lands; whether the player skills are
  rewarded; how the music sounds; playing the exported build by hand.
- No figures from the A4 PDF are shown; the boards are reconstructed reading
  views (exact excerpt left, interpretation right).

## Added after the first render

- B19 (five capacities), each against the repository's FRICTIONAL.md and the
  commit named: PA `1fbc309a` (2026-11-22, lower-city gate-bridges removed after
  play showed they hid the fight); PF `d75b6000` (2026-10-25, the jungle-camp
  pursuit rule specified before code); TO `6caff5c9` → `d0f3625d` (brief first,
  audit failing before its fix, films last); IJ `c61a5993` / `942d3842`
  (2026-10-18, sprites must be recognisable as the originals); EI one repository
  since Assignment 2. The moments were drafted by Claude Code from the history.
- B13 and `evidence/EXPORT.txt` here are the export at film time. After the films
  the export was rebuilt from the clean clone at the filmed game source, with the
  same 8241 paths and a clean smoke run (the repository's
  `evidence/a10/EXPORT.txt`, second record); the board's claims hold for both.

## Added after the second render (B20)

- B20 shows the from-zero chart made for the student on 2026-12-08
  (`D:/CSYE 7370/evidence/from-zero/`, `plot_en.py` over `commits.csv`), drawn
  again from the same data at 3840 × 2160 so it is not upscaled; copy in
  `stills/`. Checked against the repository: 58 commits up to 2026-12-04
  (`git log --until=2026-12-04T23:59:59 | wc -l`), GDScript 131,775 lines at
  `dd66ee56`, first commit 2026-10-03. "First GDScript file September 16" is the
  oldest `.gd` file's date on disk, as the chart itself notes; git does not
  record it. The chart stops at December 4; A10 added 18 commits after it.
