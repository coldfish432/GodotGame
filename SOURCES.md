# SOURCES.md — Rhodes Daily (罗德岛的日常), Assignment 10

Individual project by Yuan Jingya. The A5-era version of this file is in the
course repository and git history.

## Starting point and intellectual property

- Started from an empty Godot project in September 2026; no course demo,
  walker-jumpman or other template code. First `.gd` file 2026-09-16, first
  commit `722c8111` 2026-10-03.
- **Arknights** (明日方舟) and every character, faction, place and story name
  in the game belong to Hypergryph / Yostar. This is a non-commercial fan game
  made for a course. The MIT license in `LICENSE` covers only the author's own
  code, documents and original assets; it grants nothing for the Arknights IP.
  Official character art from PRTS (the Arknights wiki) was used only as
  drawing reference for the generated sprites; those references are ignored by
  git and are not shipped (`.gitignore`, "official PRTS character references").

## Assets

| Asset | Source | Licence / status |
|---|---|---|
| Character, enemy, NPC sprites and paintings; item, relic and gear icons; UI art; base and terrain material textures | Generated with **Sol**, the AI image assistant the student directed, from briefs in `art/` (e.g. `art/Sol_guide_2026-10-11.md`); touched up and baked to atlases by scripts in `art/` and `tools/` | The student's own generated assets; subject to the Arknights IP note above |
| Music: base, mine and title loops, stings (`audio/music/`, sources in `music/`) | **Gemini** music generation; prompts in `audio/PROMPTS.md`; cut by `audio/tools/cut_audio.py` | Generated for this project |
| Music: four boss themes, Lungmen / Sami / Siracusa field loops | **ElevenLabs** music agent, brief `audio/ELEVENLABS_AGENT_BRIEF.md` (2026-11-07) | Generated for this project |
| Sound effects (`audio/sfx/`) | Gemini generation, cut per `audio/asset_log.json` (source file, cut, gain, SHA-256) | Generated for this project |
| Cargo panel textures (`textures/cargo_panel/`) | Rusty Metal Sheet by Amal Kumar, Poly Haven | CC0 1.0 (`textures/cargo_panel/ATTRIBUTION.md`) |
| Terrain kit, base rooms, bridges, props (`art/blender/`, `art/models/`) | Modelled in **Blender** (by script, and through the Blender MCP add-on in the student's Blender) | Original |
| Fonts | System fonts at run time (`SystemFont`: Microsoft YaHei UI / Noto Sans SC …); no font files ship | Not redistributed |
| Lappland wave rig (`animations/`) | Assignment 7, the student's rig | Original |

No addon is used (the project has no `addons/` folder). No asset has an unresolved licence
other than the Arknights IP itself, which both films name.

## Tools

- **Godot 4.7.2** (official build `ed1daf0bf`), Forward+ / D3D12; Godot Movie
  Maker for film captures.
- **Claude Code** (Anthropic), Claude Opus 5.5 in Assignment 10; earlier
  sessions used the Claude models of their time. Code, tests, documents, the
  capture driver and the films' assembly.
- **Codex** (OpenAI) in Assignment 5 (recorded in that assignment's SOURCES).
- **Sol** (AI image generation) for 2D art; **Gemini** and **ElevenLabs** for
  music and sound; **Blender** with the Blender MCP add-on for models.
- **Brutalist** course workflows (`godot-waikthrough`, `godot-gdd`) with local
  **Kokoro** TTS, voice `am_onyx` ("Liam"), Remotion bookends and ffmpeg.
- Python 3 (tools/, art/ and i18n/ scripts), Git, GitHub.

## Playtesters and feedback

A few players have tried builds; their words were not recorded as quotes, so
none are given here. The sample is too small to judge balance or fun (the
student's verdict, CHANGE-BRIEF.md). The course instructor's in-class comment
is the only outside feedback quoted anywhere ("可能已经打磨了两年", reported by
the student).

## Labor separation (syllabus disclosure)

**Stage reached:** the student directs and decides; the AI implements. The
student wrote or settled every design document with the AI over several
rounds, allowing and refusing parts (about 200 documents, see FRICTIONAL.md),
designed the characters' looks, attacks and skills, tuned systems, the UI and
the on-screen look, and played the game to catch what tests did not. Claude
Code wrote almost all code, tests and English documents; Sol, Gemini and
ElevenLabs generated the art and audio from the student's briefs. In
Assignment 10 specifically, Claude Code drafted the brief, predictions, audit,
fixes, export record, these documents and both films; the student's decisions
are listed in CHANGE-BRIEF.md.

**The five supervisory capacities** (details and commits in FRICTIONAL.md):
PA `1fbc309a` (bridges that hid the player, caught by playing); PF
`d75b6000` (the jungle-camp pursuit rule, specified before any code); TO the
A10 run order `6caff5c9` → `d0f3625d`; IJ `c61a5993` (sprites must be
recognisable Arknights characters); EI one repository since Assignment 2,
every assignment's layer in this game.
