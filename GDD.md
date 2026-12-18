# Downfall — Game Design Document

A top-down extraction ARPG set in the world of Arknights.

Author: Yuan Jingya · CSYE 7270 — Fall 2026 · Engine: Godot 4.7.2 (GDScript)
Version 1.0 · 20 October 2026 (Assignment 4). Status labels and revisions added
2026-12-18 for Assignment 10.

> **How to read this file.** Sections 1–10 are the Assignment 4 text, carried
> over from `docs/Downfall-GDD-v1.0.pdf` (SHA-256
> `c7d71655bf8e8fd8a9d82f6629f222b8bdccede8244230ae9444504836eed6a4`) without
> rewriting; its figures stay in the PDF. Under each section, a **Status
> (2026-12-18)** block labels every feature **proposed**, **implemented**,
> **tested** (an automated suite asserts it; the suite is named) or **human
> decision pending** (a judgement no check can make: fun, fairness, feel,
> recognisability). Where the game has moved away from the v1.0 text, the
> status block says **changed** and points to the revision at the end. Test
> results for this revision are in `TEST-REPORT.md`.

> Rights note: Downfall is a non-commercial fan game made for coursework.
> Arknights, Rhodes Island, PRTS and all named characters, enemies and regions
> belong to Hypergryph / Yostar. All sprites, paintings, sounds and code in the
> project were made for this game; no original game assets are used.

## 1. Name of the Game

Title: Downfall

Platform: PC (Windows), single player, mouse and keyboard.

Genre: Top-down extraction action RPG (looter + roguelite run structure).

Why "Downfall": The name refers to the one-way descent: every floor goes further
down, and the player can only climb back out at an extraction point.

**Status (2026-12-18)**
- Platform PC (Windows), single player, mouse and keyboard — **implemented**.
- Title — **changed** (R1): the public name is now "罗德岛的日常 / Rhodes Daily";
  `Downfall` remains the project and save-folder name.

## 2. Concept

The player is the Doctor of Rhodes Island, a pharmaceutical company that runs
field contracts across the continent of Terra. The Doctor sends an operator (a
playable character) into a dangerous region, controls that operator in real-time
combat, and pushes floor by floor deeper into the zone. Every floor holds better
loot and harder enemies. Loot sits in a grid backpack and only becomes the
player's own when the operator reaches an extraction point. If the operator goes
down first, everything that was not protected is lost.

The game is built around one repeated question: "Do I go one floor deeper, or do
I leave now with what I have?"

**Elevator pitch.** Diablo-style combat and loot, the keep-it-or-lose-it tension
of Escape from Tarkov, and the floor-by-floor descent of Greedy Cave, set in the
regions and factions of Arknights.

**Design pillars**

| Pillar | What it means in play |
|---|---|
| Positioning and timing win fights | Every enemy attack has a readable wind-up. Elite, boss and magic attacks also show a red danger zone. Standing in it and stepping out must lead to different results. |
| Every descent is a trade-off | Going deeper raises both the value of the loot and the chance of losing it. There is no single "correct" time to leave. |
| Regions feel different | Each region has its own terrain, enemy mix, loot profile, special hazard and boss, so the player can tell where they are without reading a label. |
| Growth comes from gear and builds, not numbers | No power rating is shown. The player gets stronger through the gear they bring back and the relics they combine during a run. |

**Status (2026-12-18)**
- Extract-or-lose loop — **tested** (`test_flow`, `test_run_save`, `test_run_goals`).
- Wind-ups and red danger zones; standing in vs stepping out — **tested**
  (`test_enemy_attacks`, `test_enemy_frames`, `test_attack_impact`).
- "No single correct time to leave" — **human decision pending**: a few players
  have tried the game; the sample is too small to judge.
- Regions distinguishable without a label — **implemented** (`test_regions`,
  `test_city_variants`, `test_siracusa` check the content differs); whether a
  player *can tell* is **human decision pending**.
- No power rating anywhere — **implemented** (removed by design decision; no
  suite asserts its absence).

## 3. Game Flow

A session is a series of contracts. Each contract is one run from the Rhodes
Island base into a region and back. (Figure 1 in the PDF: core loop base →
contract → floors → extract or go down → base.)

| Step | What the player does |
|---|---|
| 1. Base | Walk around the Rhodes Island ship. Store and sort loot in the warehouse, upgrade and re-roll gear at the workshop, promote operators, recruit new ones, trade on the faction exchange, and steer the ship on the sand table. |
| 2. Contract | Choose a region and a starting point (floor 1, or any unlocked camp at floor 10, 20, 30 …). Choose which operator to send. |
| 3. Prepare | Equip weapon, armour and accessory. Insure gear you are afraid to lose. Put potions on the hotbar and valuables in the small secure pouch. |
| 4. Floor | Explore a terraced map with ramps and cliffs. Fight patrols, open vaults, avoid traps, read clues, pick up loot, and choose relics. A threat level rises over time and sends patrols after you. |
| 5. Descent | At the end of a floor, choose the next route (each with a different danger level), or take an extraction point if one is on this floor. |
| 6. Camp (every 10 floors) | A guard team or boss blocks the camp. After winning, the camp offers a fixed extraction and Closure's shop. The camp unlocks as a new starting point. |
| 7. Settle | Extract: keep everything. Downed: keep only the secure pouch and insured gear. Return to the base and start again. |

**Status (2026-12-18)**
- Base activities — **tested**: warehouse (`test_warehouse`), workshop
  re-roll (`test_prefixes`, `test_prefix_families`), promotion
  (`test_progression`), recruitment (`test_recruit`, `test_recruit_kits`),
  exchange (`test_exchange`, `test_unified_market`), sand table (`test_voyage`).
- Contract and starting camp — **tested** (`test_contract_board`, `test_route_map`).
  The contract board (O key) replaced the contract screen — **changed** (R6).
- Prepare: equip, insure, hotbar, secure pouch — **tested**
  (`test_workbench_support`, `test_hotbar`, `test_inventory`).
- Floor: threat, vaults, traps, clues — **tested** (`test_threat`,
  `test_vault_mouth`, `test_traps_traces`).
- Descent — **changed** (R5): a ten-floor route map with visible nodes
  replaced per-floor exits; every 4–6-floor stretch has one extraction node
  (`test_route_map`).
- Camp every 10 floors — **tested** (`test_bosses`, `test_arenas`); the camp is
  now a small walkable map (R5).
- Settle — **tested** (`test_run_save`, `test_flow`).

## 4. Game Elements and Assets

| Element | Contents in the current build |
|---|---|
| Playable operators | 9: Amiya (Guard), Lappland, Texas, Hellagur, Rosa, Hoshiguma, Lin, Typhon, Santalla. Each has its own attacks, Space skill and skill tree. |
| Regions | 4: Chernobog Collapsed Mine (Ursus), Lungmen Lower City Ruins (Yan), Sami Permafrost Treeline, Siracusa Volsini Old Town. |
| Enemies | About 30 regular enemy types (melee chasers, ranged suppressors, casters, shield units, elites), 4 wardens and 4 bosses. |
| Gear | Weapons (melee, ranged, staff), armour and accessories in region-specific styles; 145 base item icons; 150 random prefixes in 5 colour tiers; 36 boss-exclusive items. |
| Relics | 94 in-run relics adapted from Arknights' Integrated Strategies mode. They last for one run only. |
| Items | Materials (stack like PRTS items), potions, Pure Gold (in-run currency that takes backpack space), Originium ore (valuable but harmful to carry). |
| Interactables | Vaults hidden in the terrain, traps, operator traces (recruit clues), supply crates, the Rhodes Island squad, Cannot (a wandering trader). |
| Base rooms | Bridge hall with the sand table, warehouse, workshop, medical ward, logistics bay, 3D-modelled in Blender. |
| Audio | Base music, field music, death and extraction stings, warehouse event sounds, 13 combat/UI cues. |
| Interface | MMO-style HUD with PRTS styling, grid backpack, map, relic panel, contract screen, settlement screen, Chinese and English text. |

**Status (2026-12-18)**
- 9 operators, own attacks and Space skills — **tested** (`test_amiya`,
  `test_lappland`, `test_hellagur`, `test_recruit_kits`).
- 4 regions — **tested** (`test_regions`, `test_terrain`, `test_siracusa`).
- Enemies, wardens, bosses — **tested** (`test_new_enemies`,
  `test_siracusa_enemies`, `test_bosses`).
- Gear, prefixes, boss items — **tested** (`test_gear`, `test_gear_expansion`,
  `test_prefixes`); gear now has 8 equipment slots — **changed** (R7).
- Relics — **tested** (`test_relics`).
- Items, Pure Gold, Originium — **tested** (`test_gold`, `test_materials`).
- Interactables — **tested** (`test_vault_mouth`, `test_traps_traces`,
  `test_box_pick`).
- Base rooms, Blender-modelled — **tested** (`test_base_scene`, `test_a3_assets`).
- Audio — **tested** (`test_audio`); regional and boss music added —
  **changed** (R9).
- Interface, Chinese and English — **tested** (`test_i18n`, `test_ui_v1`).

## 5. Main Characters

(Figure 2 in the PDF: in-game sprites of Amiya (Guard), Lappland, Closure, Cannot.)

| Character | Role | How they play |
|---|---|---|
| The Doctor | Protagonist (the player) | Commander of Rhodes Island. Walks the base as the player's avatar, chooses contracts and operators, and is the voice the PRTS system reports to. In the field the Doctor travels with the operator and directs them. |
| Amiya (Guard) | Starting operator | Sword fighter with a three-hit combo. Space: Shadowless, a skill-shot where she vanishes and strikes enemies in a chain. |
| Lappland | Operator (Siracusa) | Twin swords. Three hits charge a sword wave that pierces enemies on the next swing. |
| Texas | Operator (Siracusa) | Fast one-handed blade. Space: Sword Rain, a ring of falling blades that stuns enemies around her. |
| Hellagur · Rosa | Operators (Chernobog) | Hellagur: heavy blade, potions heal him only half as much. Rosa: ranged weapon with long, heavy shots. |
| Hoshiguma · Lin | Operators (Lungmen) | Hoshiguma: shield defender who blocks and counters. Lin: area caster. |
| Typhon · Santalla | Operators (Sami) | Typhon: ranged weapon, single-target burst. Santalla: caster whose arts spread between targets. |
| Closure | Shopkeeper | Runs the shop at every camp and buys Pure Gold for LMD. |
| Cannot | Wandering trader | Appears at random in a run and sells relics, gear and potions; stock can be refreshed. |

**Status (2026-12-18)**
- Every character's kit — **tested** (`test_amiya`, `test_lappland`,
  `test_hellagur`, `test_recruit_kits`, `test_potion_shops` for Closure and Cannot).
- The Doctor as the base avatar — **implemented** (`test_base_crew`).
- Every character recognisable as its Arknights original — **human decision
  pending**.

## 6. Story

Terra is a continent shaped by Originium, a mineral that powers its cities and
also spreads a deadly infection. After the wars and riots of the main Arknights
story, many places are left half-ruined: mines collapsed, city blocks abandoned,
villages frozen under snow, family districts emptied by feuds. These zones are
full of valuable salvage, and full of people and creatures who will kill for it.

Rhodes Island takes field contracts in these zones. The Doctor, recovered from
amnesia and back in command, decides where the ship sails and who goes out. Each
region gives Rhodes Island its own reason to be there:

- Chernobog mine: recover unstable Originium left behind after Reunion's
  uprising, before scavengers do, and measure how far the contamination goes
  down. Boss: Patriot.
- Lungmen lower city: collect military equipment and medical stock left in the
  ruins, and check on the infected who still live there. Boss: the Rat King.
- Sami treeline: take samples of how Originium behaves in extreme cold, and dig
  out strange relics buried in the permafrost. Boss: Eikthyrnir.
- Siracusa old town: search districts abandoned after a family war, full of
  private weapons. Lappland and Texas, both from Siracusa, can be found here.
  Boss: Zaro, Lord of Wolves.

The story is told through the world rather than cutscenes: PRTS announcements,
item descriptions, operator recruitment traces, faction events on the exchange
(200 linked events), and the bosses that return stronger every 20 floors. The
game borrows the setting of Arknights; it does not retell the main story.

**Status (2026-12-18)**
- PRTS announcements — **tested** (`test_prts`).
- Recruitment traces and lost operators — **tested** (`test_traps_traces`,
  `test_lost_operators`).
- Exchange events — **tested** (`test_event_hooks`); the event network grew
  past 200 with regional events — **changed** (R8).
- Bosses returning stronger every 20 floors — **tested** (`test_bosses`).
- A linear base storyline that guides (never locks) the first hours —
  **implemented** after v1.0 (`test_story`) — R6.
- Whether the world-told story lands — **human decision pending**.

## 7. Gameplay

### 7.1 Goal — why the player plays

- Short-term: survive the current floor, find good loot, and get it out.
- Mid-term: reach the next camp (every 10 floors), beat its warden or boss, and
  unlock it as a starting point.
- Long-term: build a stronger roster: better gear with better prefixes, promoted
  operators, newly recruited operators, a richer Rhodes Island.
- Emotional goal: the thrill of a great drop, the feeling of a relic build
  "coming together", and the tension of carrying it all through one more floor.

There is no final ending and no score target. Depth is endless; the challenge is
how deep you dare to go.

### 7.2 Game mechanics — what the player does

| Input | Action |
|---|---|
| Right-click | Move (click-to-move with pathfinding) |
| Left-click | Attack the target (hold and drag off a loot label to attack instead of picking up) |
| Shift | Dodge (short invulnerable roll) |
| Space | Operator's active skill |
| 1–5 / Q | Hotbar items and potion (an auto-potion slot can drink for you at low HP) |
| E | Interact: loot, open vaults, talk to traders, use extraction points |
| Alt | Show item labels on the ground |
| I / C, R, M, J, Esc | Backpack, relics, map, contract, pause / settings |

- Combat: real-time hits, physical damage reduced by Defense and arts damage by
  Resistance (Arknights-style stats). All enemy attacks have a wind-up; elites
  and bosses add red ground zones.
- Looting: items drop as labelled plates on the ground. The backpack is a 10×6
  grid; items take space by size and cannot rotate. A 2×2 secure pouch keeps
  items even if you go down.
- Threat: a hidden threat value builds up on each floor and spawns patrols, and
  grows faster the longer you stay. Traps and noise raise it. 30% carries to the
  next floor.
- Route choice: each floor ends at exits with different danger levels; one-way
  only, no going back.
- Region meters: Contamination (mine), Cold (Sami) and Blood Debt (Siracusa)
  build up and punish players who stay too long or fight carelessly. Each has its
  own way to lower it, such as a campfire in the snow.

(Figure 3 in the PDF: backpack, secure pouch, equipped gear and the relics of the
current run.)

### 7.3 Abilities and power-ups

| System | Lasts | How it works |
|---|---|---|
| Relics (94) | One run | Found in devices, combat rewards, vaults and Cannot's shop. Each has a name, a one-line hook and a real effect (e.g. healing on kill, extra sword waves, stronger first hits). They stack into builds; they clear when the run ends. |
| Gear + prefixes | Permanent | Weapon, armour, accessory. Up to two random prefixes from 150, in five colour tiers with rolled values. The workshop can re-forge, calibrate and fine-tune prefixes. |
| Operator skills | Permanent | Each operator has a unique combo and Space skill. Elite Promotion unlocks a choice of three skill variants. |
| Elite Promotion + attributes | Permanent | Operators gain experience, promote (Elite 0 → 2), and spend points on attributes and a skill tree. Weapon tiers T1–T6 need promotion. |
| Potions | Consumable | Instant heal on the hotbar; natural regeneration also ticks after leaving combat. |
| Special gear | Permanent | 9 rare items that add their own attack effects: sweep, burning, splitting shots, homing waves. |
| Boss gear | Permanent | Each boss drops 9 exclusive items (3 weapons, 3 armour, 3 accessories). |

### 7.4 Levels and challenges

Floors are generated from hand-tuned terrain kits: terraces, ramps, cliff walls,
bridges, and a main path with side branches. Map size varies from 1.0× to 1.5×.
Every floor has a depth number; numbers are tuned in a table that repeats with
increasing strength, so depth is unlimited.

| Region | Terrain and enemies | Loot profile | Special hazard | Boss |
|---|---|---|---|---|
| Chernobog Collapsed Mine | Narrow tunnels, mine rails, ore veins. Dense, close fights with Reunion remnants and Originium slugs. | Most materials, little gear. Raw Originium ore: very valuable but hurts while carried. | Contamination | Patriot |
| Lungmen Lower City Ruins | Street grid, barricades, wrecked cars, short sight lines, corner ambushes. | Best armour, good standard gear. | — | Rat King |
| Sami Permafrost Treeline | Open snowfields, frozen rock, forest edges, stone bridges. Few enemies, all dangerous. | Rare but high-value drops. | Cold (campfires warm you) | Eikthyrnir |
| Siracusa Volsini Old Town | Alleys, courtyards, theatre fronts, cars used as roadblocks; family soldiers and assassins. | Most accessories and odd items. | Blood Debt (killing raises it) | Zaro |

(Figures 4–5 in the PDF: the four regions.)

**Depth milestones**

| Floors | Challenge |
|---|---|
| 1–9 | Normal floors. At most one random extraction point, on floor 4–6. |
| 10, 30, 50 … | Warden fight (Crownslayer, Skullshatterer, Hollow Snowpriest, Father Agnir by region) guarding the camp. |
| 20, 40, 60 … | Regional boss in a 14 m arena. It returns every 20 floors with more phases: stronger attacks (40), a new phase with a big area attack (60), reinforcements (80), arena hazards (100), extra modifiers after that. |
| Every 10 | Camp: fixed extraction, Closure's shop, new starting point. |
| Every 20 | The region meter grows 10% faster. |

(Figure 6 in the PDF: Patriot boss fight; a hidden vault route in Lungmen.)

### 7.5 Losing and restarting

- Losing condition: the operator's HP reaches 0. The run ends at once.
- What is lost: everything in the backpack that is not protected, all relics
  from the run, and all Pure Gold not yet sold.
- What is kept: items in the secure pouch come back right away. Insured gear
  comes back after 2–4 real-world hours. A Rhodes Island squad met during the run
  can insure items or send one item home early.
- Injury: the downed operator is badly injured and must rest in the medical ward
  before going out again; the player can send a different operator meanwhile.
- Restarting: there is no game over. The player returns to the base, sorts the
  warehouse, and takes a new contract from floor 1 or any unlocked camp.
- Quitting mid-run: counts as going down (prevents save-scumming). Saves are
  written with a backup copy.

(Figure 7 in the PDF: settlement screen after a run.)

### 7.6 Player skills — what a good player is good at

- Reading attacks: recognising each enemy's wind-up and dodging at the right
  moment instead of spamming dodge.
- Positioning: using ramps, cliffs and corridors so only a few enemies can reach
  you; staying out of red zones.
- Risk judgement: knowing when the backpack is "full enough" and leaving before
  the threat level or region meter gets out of hand.
- Inventory management: packing the grid well, deciding what goes in the secure
  pouch, and what is worth insuring.
- Build crafting: picking relics that work together and with the current
  operator and gear, instead of the biggest single number.
- Region knowledge: learning each region's enemies, hazards, vault clues and
  boss phases.
- Economy: selling Pure Gold at the right time, using the faction exchange,
  planning the ship's voyage.

**Status (2026-12-18)**
- 7.1 goals: floor → camp → roster loop — **tested** (`test_flow` walks a new
  save through 13 story stages). The emotional goal — **human decision pending**.
- 7.2 input — **changed** (R2): movement is left-click on the ground (no
  right-click, no movement keys); Space, Shift, E, Alt and the panel keys as
  listed — **tested** (`test_movement`, `test_amiya_input`,
  `test_lappland_input`, `test_hotbar_input`, `test_loot_input`).
- Combat stats, wind-ups, red zones — **tested** (`test_combat`,
  `test_enemy_attacks`); four elements, resistances and reactions added —
  **changed** (R7; `test_elements`, `test_element_reactions`,
  `test_resistance_king`).
- Looting grid and secure pouch — **tested** (`test_inventory`,
  `test_drag_transfer`); pack pages added — **changed** (R7).
- Threat — **tested** (`test_threat`).
- Route choice — **changed** (R5; `test_route_map`).
- Region meters — **tested** (`test_map_features`).
- **Enemy behaviour (not described in v1.0)** — the Assignment 9 state machine:
  activation, pursuit around walls, aggro drain and return; squads through guard
  posts — **tested** (`test_guards`, `test_view_cone`, `test_a9_r1…r8`,
  `test_a9_overlay`) — R10.
- 7.3 relics, prefixes, promotion, potions, special and boss gear — **tested**
  (`test_relics`, `test_prefixes`, `test_progression`, `test_potion_shops`,
  `test_bosses`, `test_gear_expansion`).
- 7.4 terrain kits, size range, unlimited depth — **tested** (`test_terrain`,
  `test_layout`, `test_bridges`, `test_growth`); depth milestones, wardens and
  returning bosses — **tested** (`test_bosses`, `test_arenas`,
  `test_boss_show`). Extraction rule — **changed** (R5).
- 7.5 losing, keeping, insurance, injury — **tested** (`test_run_save`,
  `test_medical`, `test_workbench_support`). Quitting mid-run — **changed**
  (R3): "Save and quit" now resumes the floor.
- 7.6 player skills — **human decision pending**: these describe a good
  player; only play can show whether the game rewards them.

## 8. Graphics and Styling

The art direction is "illustrated pixel art" that should feel like the base
illustrations of Arknights: chibi characters with bold outlines and flat colour,
low-contrast terrain so that characters and red danger zones stand out, and
lighting that carries the mood.

| Rule | Detail |
|---|---|
| Characters | Each character starts as a painted concept (bold outline, flat colour), approved before it is cut into an 8-direction sprite sheet. Every character must be recognisable as its Arknights original. |
| Colour language | Blue #0098DC = confirm / Rhodes Island; red = enemies and danger; Originium orange only for contamination and raw ore. |
| Terrain | Terraced maps with ramps and cliff walls; per-region lighting (warm lamps in the mine, neon in Lungmen, cold blue snow, lamp-lit red roofs in Siracusa). |
| Base | A 3D-modelled ship interior (Blender) with dark steel, white plastic panels and glowing screens; the sand table is a holographic terrain map. |
| Interface | MMO-style layout with PRTS styling: dark panels, thin blue lines. The UI shows only data, state and buttons; no explanatory text, no power rating, no floating name labels in the world (only an E prompt). |

(Figures 8–10 in the PDF: bridge hall and sand table; the Patriot concept
painting; the exchange room and the contract screen.)

References used: Arknights (character and setting), Diablo II / Path of Exile
(loot and prefixes), Escape from Tarkov and Escape from Duckov (extraction, grid
backpack), Greedy Cave (endless floor-by-floor descent).

**Status (2026-12-18)**
- Concept → 8-direction sheets — **implemented** (`test_baked_frames`,
  `test_enemy_frames` check the sheets); recognisability — **human decision
  pending**.
- Terrain and per-region lighting — **implemented** (`test_terrain`,
  `test_scene_dressing`); the field shader, material, particles and animation
  layers from Assignments 5–7 — **tested** (`test_fire_shader`, `test_materials`,
  `test_hit_spark_state`, `test_gpu_fx`, `test_wave_state_machine`).
- Base 3D interior and holographic sand table — **tested** (`test_base_scene`).
- UI rules (data only, no power rating, E prompt only) — **implemented**; the
  one exception is the PRTS tutorial cards — R6.

## 9. Music and Sound Effects

| Track / cue | When it plays | Feel |
|---|---|---|
| Base theme (loop) | In the Rhodes Island base | Calm, high-tech and warm: "home between contracts". |
| Field theme (loop) | During a contract | Tense and low-key; leaves room for enemy cues. |
| Extraction sting | Once, on extraction | Relief and reward. |
| Failure sting | Once, when downed (field music fades out) | Short and heavy. |
| Warehouse events | Lights on / off, door, shelf rising | Mechanical, ship-like. |
| Combat and UI cues (13) | Hit, hurt, loot pick-up, relic choice, charge ready, each enemy's attack cue | Short and distinct, so attacks can be read by ear. |

- Pausing in the field freezes the music on the same sample; pausing in the base
  lowers it by 10 dB.
- Base music only comes back after a sting has finished.
- Music and SFX use separate audio buses; a mute toggle is in Settings.
- Music and event sounds were generated with Gemini's music mode; combat cues are
  synthesised in code (field_audio.gd).
- Planned: one field theme per region and boss themes.

**Status (2026-12-18)**
- Base/field themes, stings, warehouse events, combat cues, pause behaviour,
  buses, mute — **tested** (`test_audio`).
- "Planned: one field theme per region and boss themes" — **implemented**
  (R9, 2026-11-24): three regional field themes and boss themes. How they sound
  — **human decision pending**.

## 10. Technical Description

| Area | Description |
|---|---|
| Engine | Godot 4.7.2-stable, GL Compatibility renderer, Windows 11. |
| Language | GDScript: about 250 scripts and 61,000 lines. |
| Code layout | game/ (rules, catalogs, economy, save), entities/ (player, enemies, bosses), world/ (map generation, terrain, fog of war), inventory/, ui/, art/, audio/, i18n/, tests/. |
| Data-driven design | Numbers live in catalog scripts (FieldCatalog depth table, BossCatalog, relic, gear and prefix tables), so balance changes do not touch logic. |
| Map generation | Seeded procedural floors built from terrain kits (terraces, ramps, cliffs, bridges, vault patches). A terrain shader draws the ground; fog of war covers the minimap until explored. |
| Combat | Real-time hitboxes with continuous collision for fast projectiles; telegraph timelines per attack (start-up, charge, glint, release); control effects have diminishing returns. |
| Art pipeline | Concept paintings → downscaled 8-direction sprite atlases (Python + PIL scripts); base rooms modelled in Blender and exported to Godot. |
| Save system | JSON in user:// with a .bak copy; quitting mid-run is settled as a death from the last snapshot. |
| Localisation | Chinese source text with English translations (en.json); a test fails if any new text has no translation. |
| Testing | 58 automated test files run headless in parallel (run_all.ps1, about 2 minutes on 12 jobs), plus screenshot checks and long AI-driven simulations. |
| Version control | Git, GitHub repository coldfish432/GodotGame. |
| Target hardware | Any Windows PC with OpenGL 3.3; 1280×720 base window, scales to full screen. |

**Status (2026-12-18)**
- Engine 4.7.2, Windows 11 — **implemented**. Renderer — **changed** (R4):
  Forward+ with D3D12, not GL Compatibility. Target hardware changes with it:
  a D3D12-capable GPU, not OpenGL 3.3.
- Code size — **changed**: 546 GDScript files, 131,775 lines at 2026-12-04.
- Data-driven catalogs, seeded map generation, fog of war — **tested**
  (`test_layout`, `test_terrain`, `test_regions`).
- Combat timelines, continuous collision — **tested** (`test_enemy_attacks`,
  `test_combat`).
- Art pipeline — **implemented** (`tools/`, Blender MCP sessions; `test_a3_assets`).
- Save system — **changed** (R3, R11): in-run save; a newer-version save is
  never overwritten; a personal-records file follows written save rules
  (`test_records`, `test_save_rules`).
- Localisation — **tested** (`test_i18n`).
- Testing — **changed**: 152 suites before A10; results in `TEST-REPORT.md`.
- Export — **tested**: Windows Desktop preset; pack and release exports and a
  headless run of the exported build; state claimed **export-ready**
  (`evidence/a10/EXPORT.txt`, R12). Playing the exported build by hand —
  **human decision pending**.
- Menus by keyboard alone — **tested** (`test_menu_keyboard`, R12).

## Revisions

Each revision records what changed after v1.0, when, and why. The v1.0 text
above is not edited.

- **R1 (2026-11-28) Public name.** "罗德岛的日常 / Rhodes Daily" (the game is
  about the ship's daily work as much as the descent); `Downfall` stays as the
  project and save-folder name so existing saves keep working.
- **R2 (2026-10-22) Movement.** Movement keys and right-click were removed:
  the operator walks where the left button points, and the left button also
  attacks. One button for "go there / hit that" matched how the student played.
- **R3 (2026-10-24) Quitting mid-run.** "Save and quit" in the pause menu
  writes the floor and resumes it on load, instead of settling a death. The
  anti-save-scum rule was dropped in favour of not punishing a closed window.
  A10's audit found the run save did not keep enemy AI state; fixed and
  re-tested (`audit_a10_save_chase`, `CHANGE-BRIEF.md` R1).
- **R4 (2026-10-24) Renderer.** Forward+ with D3D12. Under Vulkan the engine
  only saw the laptop's integrated GPU; D3D12 uses the RTX 4060 (mine floor
  9 → 150 fps). Forward+ also keeps the Decal scorch, SSIL and GPU particles
  that later assignments used.
- **R5 (2026-10-24, 2026-10-31) Route map and camps.** A ten-floor route map
  (visible one node ahead, blurred two ahead, 13 nodes) replaced per-floor
  exits; each 4–6-floor stretch guarantees one extraction node; camps became
  small walkable maps.
- **R6 (2026-10-22 → 2026-11-24) Base guidance.** A linear story guide (guides,
  never locks) and PRTS tutorial cards — the single exception to "no
  explanatory text"; the contract board (O key) replaced the contract screen.
- **R7 (2026-10-21 → 2026-11-25) Gear and combat depth.** Eight equipment slots,
  prefix families and targeted re-forge, four elements with resistances and ten
  reactions, pack pages.
- **R8 (2026-10-16 → 2026-11-30) Economy-system gameplay.** Added on top of the
  v1.0 exchange: factions and ranks, forward contracts, ten FX markets,
  regional fiscal models, firms and listings, credit, a Rhodes fund, a
  finance-only play mode; the event network grew past 200 events.
- **R9 (2026-11-24) Music.** Regional field themes and boss themes, delivering
  section 9's "Planned" line.
- **R10 (2026-12-12 → A10) Enemy AI made visible and tested.** The enemy state
  machine (Assignment 9) gained the F3 decision overlay, rule tests R1–R8 and a
  teaching package; A10 brings them into this repository.
- **R11 (A10) Save rules.** Written first in `CHANGE-BRIEF.md`: version read
  first, newer files never overwritten, whole-file validation, warn and stay
  playable, temporary file then rename; a personal-records file is the data
  that follows them end to end.
- **R12 (A10) Front door and export.** Title and pause menus usable by keyboard
  alone with focus set on open, each button with an accessible name
  (`test_menu_keyboard`); Windows Desktop export preset; export-ready
  (`CHANGE-BRIEF.md` R2).
