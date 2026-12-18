# Fact check — Rhodes Daily walkthrough

Every gameplay claim below was checked against the capture log (`captures/<clip>.log`)
and the frames; source claims against the code at `d0f3625d`.

| Beat | Claim | Evidence |
|---|---|---|
| B02 | Fresh launch, record row empty; three Enters start a new save | extract.log: `expect … no record yet` (frame 135, record_mine 0); Enter at frames 135, 183, 246 |
| B02B | The base, PRTS says hello | extract.log `in the base` frame 364; PRTS welcome card in the frames |
| B03 | F3 overlay: rings = sense radius, wedge = view cone, orange = chasing | `game/ai_overlay.gd`; mine.log `overlay on` frame 68; CHASING labels visible in frames (e.g. raw frame 495) |
| B03 | Neighbours within 12 m are woken | `entities/enemy.gd` one-hop alarm (A9 R3, `test_a9_r3_squad_wake`); stated as source fact, not singled out on screen |
| B04–B04C | Chasing near aggro 100, saved mid-chase (B04), slot 1 loaded on the title (B04B), after reload still chasing at aggro 77 (B04C) | chase.log: `it chases` aggro 100 (frame 369); `before_save` state 1 aggro 86.5 (frame 396); Save and quit Enter frame 513; `first_frame_after_load` state 1 aggro 77.0 (frame 713) |
| B04C | Before the fix it came back idle | `evidence/a10/audit_save_chase_before_fix.log` (repository): case B IDLE, aggro 0 |
| B05–B07 | Three regions, same driver | regions.log `start_contract` city / snow / siracusa |
| B06 | Cold meter climbs | top-bar snowflake counter 0 → 1 in the frames (Sami, `test_map_features`) |
| B07 | Kills raise Blood Debt (red counter) | top-bar red counter 0 → 2 in the frames |
| B08 | She falls after about nine seconds without fighting back | death.log `fell` frame 348, 9.5 s of driver time, hp −179 |
| B08 | Header names Amiya injured though Lappland was fielded | frames: HUD shows Lappland's Sword Wave in the field; base top bar "Critical Injury Amiya (Guard)". `GameManager.base_status_text` lists `BaseState.injuries`, set from `base.operator` in `settle_medical`. Cause not investigated: the boot path starts from a default in-memory state that a real save may never reach. Reported as seen, not explained |
| B09 | Camp unlock is logged setup; Extract writes records.json | extract.log `setup_unlock_camp`; click `撤离` frame 833; `records.json has the mine record` best 10 (frame 1139) |
| B10 | Continue opens the route map; first node into floor 11 | route.log click `继续` frame 297; modal `route` frame 348; `driver_choice advance(0)`; `on floor 11` frame 708 |
| B11 | Two rooms set built, logged | base.log `setup_facilities` exchange, research |
| B12 | New process reads the record back; keyboard only | front.log `record read back` record_mine 10 (frame 165); keys Down, Down, Up, Enter… ; `pause open, Resume focused`; `resumed` |
| B13 | Not shown: bosses, vaults, relics, workshop, most of the economy | CAPTURE.md "Not shown" |
| B13 | "A few players have tried the game, but the sample is too small to judge balance or fun" | the student's wording (2026-12-18) |
| B13 | Game d0f3625d, driver 0ce6c3b7 | CAPTURE.md |

Machine checks: `./art godot-waikthrough --check` (structure, hashes, 4K,
time ranges). They do not certify that the actions happened; the frame review
in `_qc/REPORT.md` does that.
