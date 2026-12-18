#!/usr/bin/env python3
"""Writes the A10 GDD reel's beat_sheet.json and gdd-evidence.json.

Excerpts are cut from GDD.md by line number, never retyped, so the checker's
verbatim test is the source of truth. Run again after editing a beat; it keeps
actual_duration_s / audio_file already measured by the Kokoro step.
Usage: python make_gdd.py REEL GDD.md
"""
import base64, hashlib, json, subprocess, sys
from pathlib import Path

reel, gdd = Path(sys.argv[1]), Path(sys.argv[2])
lines = gdd.read_text(encoding='utf-8').splitlines()
SLUG = 'claude-liam-rhodes-daily-gdd'
TITLE = 'Rhodes Daily | The design document, checked'
SRC = 'GDD.md v1.0 (2026-10-20) + status labels 2026-12-18 · game revision d0f3625d'


def ex(a, b):
    return '\n'.join(lines[a - 1:b])


def img(name):
    """A real capture frame (same build), as a data URI the board can show."""
    p = reel / 'frames' / name
    return 'data:image/jpeg;base64,' + base64.b64encode(p.read_bytes()).decode()


def board(bid, section, status, narration, title, sec_label, a, b, st_label,
          visual, cards, layout='cards', image=None, cues=None):
    props = {
        'title': title, 'section': sec_label, 'excerpt': ex(a, b),
        'source': f'Verbatim: GDD.md lines {a}–{b} · {SRC}',
        'status': st_label, 'visualLabel': visual, 'layout': layout,
        'cards': [{'label': l, 'text': t} for l, t in cards],
        'cues': cues if cues is not None else [{'at': 1.0 + 3.2 * i, 'card': i} for i in range(len(cards))],
    }
    if image:
        props['image'] = img(image)
    return {'beat_id': bid, 'act': 'BODY', 'design_status': status, 'gdd_sections': section,
            'narration_text': narration, 'estimated_duration_s': 18,
            'excerpt_lines': [a, b],
            'shot': {'remotion': {'pattern': 'GodotDesignBoard', 'props': props}}}


beats = [
    {'beat_id': 'B00', 'act': 'ASK',
     'narration_text': "I'm Liam. This is an illustrative reconstruction of a Walker prompt, not a transcript. "
                       "The design document behind Rhodes Daily asks one question: one more floor, or leave now?",
     'shot': {'remotion': {'pattern': 'ClaudeComposerAsk', 'props': {
         'command': 'Please use Walker to convert my game design document about a Doctor who sends '
                    'Arknights operators floor by floor into ruined regions, keeping the loot only if '
                    'they reach an extraction point, into a playable Godot project.',
         'greeting': 'Rhodes Daily', 'topic': 'RECONSTRUCTED PROMPT', 'segment': 'Design document',
         'runningText': 'Illustrative reconstruction', 'output': ['Do I go deeper, or leave now?'],
         'modelLabel': 'Walker', 'effortLabel': 'A10', 'largeText': True}}}},
    {'beat_id': 'B01', 'act': 'BLUF', 'lead_silence_s': 0.8,
     'narration_text': "The document is version one point zero, from October. The game kept moving after it. "
                       "Twelve dated revisions record where. So this film reads each section beside the build, "
                       "and labels every claim: proposed, implemented, tested, or still a human call.",
     'shot': {'remotion': {'pattern': 'BrutalistHesitantWriter', 'props': {
         'text': 'The build follows the document.\nTwelve revisions say where it moved.\n'
                 'Tested is not the same as fun.\nEach section, beside the game.',
         'triggerWords': 'follows', 'replacementWords': 'outgrew', 'fontSize': 100, 'lineSpacing': 2.5,
         'seed': 'rhodes-daily-gdd-a10', 'ink': '#3D3929', 'accent': '#D97757', 'bg': '#FAF9F5',
         'face': 'serif', 'align': 'center', 'brandLabel': 'Rhodes Daily  ·  A10'}}}},
    board('B02', ['1. Name of the Game'], 'comparison',
          "Section one. The name Downfall means a one way descent: you only climb out at an extraction point. "
          "The platform line holds: Windows, one player, mouse and keyboard. The title changed. Revision one "
          "made the public name Rhodes Daily, and kept Downfall as the save folder, so old saves still load.",
          'Section 1 · the name and the platform', '§ 1. Name of the Game', 33, 34,
          'COMPARISON  ·  implemented / changed (R1)', 'v1.0 claim against the build',
          [('Platform', 'Windows, single player, mouse and keyboard: implemented'),
           ('Title', 'Changed (R1): public name Rhodes Daily'),
           ('Save folder', 'Still downfall-godot, so existing saves keep working')]),
    board('B03', ['2. Concept'], 'comparison',
          "Section two is the concept. Every floor pays better and kills faster, and loot is yours only once you "
          "extract. That loop is tested end to end. Wind ups and red danger zones are tested too. But pillar two "
          "says there is no single correct time to leave. No test can check that. A few players have tried it; "
          "too few to judge.",
          'Section 2 · the one repeated question', '§ 2. Concept', 51, 52,
          'COMPARISON  ·  tested loop / human decision pending', 'Pillars and what can check them',
          [('Extract or lose it', 'Tested: test_flow, test_run_save, test_run_goals'),
           ('Readable wind-ups, red zones', 'Tested: test_enemy_attacks, test_attack_impact'),
           ('No single correct time to leave', 'Human decision pending: sample too small'),
           ('No power rating', 'Implemented by removal; no suite asserts it')]),
    board('B04', ['3. Game Flow'], 'observed',
          "Section three is the flow: base, contract, floors, camp, settle. The settle rule is the sharp edge. "
          "Extract and keep everything. Go down and keep only the pouch and insured gear. The film's extraction "
          "take walks this path by scripted input, and the base, board, route map and camp each have a test.",
          'Section 3 · one contract, base to base', '§ 3. Game Flow', 93, 93,
          'OBSERVED  ·  tested by suite and seen in the scripted capture', 'The loop, in order',
          [('Base and contract', 'Contract board (O) replaced the contract screen: R6'),
           ('Floors and route', 'Ten-floor route map replaced per-floor exits: R5'),
           ('Camp every 10 floors', 'Walkable camp, Closure, fixed extraction'),
           ('Settle', 'Extract keeps all; downed keeps pouch and insured gear')], layout='flow'),
    board('B05', ['4. Game Elements and Assets', '5. Main Characters'], 'comparison',
          "Sections four and five list the content: nine operators, four regions, about thirty enemy types, "
          "relics, gear, base rooms. Amiya is the starting operator, a three hit sword combo with Shadowless on "
          "Space. Each kit has a suite. Whether each sprite reads as its Arknights original is a human "
          "judgement, and stays pending.",
          'Sections 4–5 · content and characters', '§ 5. Main Characters', 152, 152,
          'COMPARISON  ·  tested kits / recognisability pending', 'Amiya (Guard) in a new save: real frame, same build, scripted capture',
          [('Kits', 'Tested: test_amiya, test_lappland, test_recruit_kits'),
           ('Recognisable as the original?', 'Human decision pending')], layout='image', image='amiya.jpg'),
    board('B06', ['6. Story'], 'comparison',
          "Section six chose no cutscenes. The story lives in PRTS announcements, recruitment traces, "
          "exchange events and bosses that return every twenty floors. Those pieces are implemented and "
          "tested. A guided base storyline came later, in revision six. Whether a world told story lands "
          "is a question for players, not a test.",
          'Section 6 · story told through the world', '§ 6. Story', 191, 194,
          'COMPARISON  ·  tested parts / human decision pending', 'What carries the story',
          [('PRTS, traces, events', 'Tested: test_prts, test_traps_traces, test_event_hooks'),
           ('Guided base storyline', 'Added after v1.0: R6, test_story'),
           ('Does it land?', 'Human decision pending')]),
    board('B07', ['7. Gameplay'], 'comparison',
          "Section seven, the controls. Version one says right click to move. That line is now wrong. "
          "Revision two removed movement keys and right click: the left button means go there or hit that. "
          "Section seven also gained elements, resistances and ten reactions in revision seven.",
          'Section 7.2 · a control that changed', '§ 7.2 Game mechanics', 226, 226,
          'COMPARISON  ·  changed (R2), tested input', 'v1.0 against the build',
          [('v1.0', 'Right-click moves; left-click attacks'),
           ('Build (R2)', 'Left-click on the ground moves and attacks'),
           ('Tests', 'test_movement, test_amiya_input, test_loot_input'),
           ('Added (R7)', 'Four elements, resistances, ten reactions')]),
    board('B08', ['7. Gameplay'], 'observed',
          "Version one never described enemy behaviour. The Assignment nine state machine fills that gap: "
          "idle, chasing, returning. Sight starts a chase; an aggro meter has to drain to end it. "
          "The F three overlay shows the state above each enemy. Rule tests one to eight check it at sixty hertz.",
          'Section 7 · the enemy state machine (R10)', '§ 7 Status · enemy behaviour', 343, 346,
          'OBSERVED  ·  tested (A9 rule tests, overlay)', 'F3 overlay, real frame, same build',
          [('States', 'IDLE → CHASING → RETURNING'),
           ('Hysteresis', 'Sight starts it; aggro reaching 0 ends it')], layout='image', image='overlay.jpg'),
    board('B09', ['7. Gameplay'], 'comparison',
          "Section seven point five said quitting mid run counts as going down. Revision three replaced that "
          "with save and quit. The Assignment ten audit tested the gap: a chaser saved mid chase came back idle, aggro zero, "
          "at its spawn. The fix stores each enemy's state, aggro and home. After it, eighteen checks pass.",
          'Section 7.5 · quitting, then the audit', '§ 7.5 Losing and restarting', 305, 306,
          'COMPARISON  ·  changed (R3), audited and fixed (A10)', 'From v1.0 to the A10 fix',
          [('v1.0', 'Quitting mid-run counts as going down'),
           ('R3', 'Save and quit resumes the floor'),
           ('A10 audit, before', 'Case B came back IDLE, aggro 0, at its spawn'),
           ('After the fix', 'CHASING, aggro 94.3: 18 checks, 0 failures')], layout='flow'),
    board('B10', ['7. Gameplay'], 'pending',
          "Section seven point six lists what a good player is good at. Risk judgement: knowing when the "
          "backpack is full enough. This is a design hypothesis about people. Suites can prove the rules run. "
          "Only play can show the game rewards these skills, and that has not been shown.",
          'Section 7.6 · what a good player is good at', '§ 7.6 Player skills', 316, 317,
          'HUMAN DECISION PENDING', 'What a check can and cannot settle',
          [('Rules run', 'Tested: threat, region meters, inventory'),
           ('Skill is rewarded', 'Pending: a few players, too few to judge'),
           ('How to test it', 'Watch new players choose when to leave')]),
    board('B11', ['8. Graphics and Styling'], 'comparison',
          "Section eight sets the look and one interface rule: only data, state and buttons. No explanatory "
          "text, no power rating, no names floating in the world, only an E prompt. The build keeps that, with "
          "one recorded exception: the PRTS tutorial cards. Recognisability again stays pending.",
          'Section 8 · the interface rule', '§ 8. Graphics and Styling', 373, 373,
          'COMPARISON  ·  implemented, one exception (R6)', 'Base, real frame, same build',
          [('Rule kept', 'Data, state and buttons; E prompt only'),
           ('Exception', 'PRTS tutorial cards (R6)')], layout='image', image='base.jpg'),
    board('B12', ['9. Music and Sound Effects'], 'implemented',
          "Section nine planned one field theme per region and boss themes. Revision nine, in November, "
          "added three regional field themes and the boss themes. The audio suite checks the buses, stings and "
          "pause behaviour. How the music sounds is a human call.",
          'Section 9 · a planned line, delivered', '§ 9. Music and Sound Effects', 411, 411,
          'IMPLEMENTED  ·  R9; how it sounds is pending', 'Planned in v1.0, delivered later',
          [('Delivered (R9)', 'Three regional field themes, boss themes'),
           ('Tested', 'test_audio: buses, stings, pause, mute'),
           ('Pending', 'Whether it sounds right')]),
    board('B13', ['10. Technical Description'], 'comparison',
          "Section ten names the GL Compatibility renderer. That is out of date. Revision four moved to "
          "Forward plus on D3D twelve, because Vulkan only saw the integrated GPU. The Windows export now "
          "builds: a release executable, over eight thousand files in the pack, no tests or tools inside, "
          "and a headless run that exits clean.",
          'Section 10 · renderer and export', '§ 10. Technical Description', 424, 424,
          'COMPARISON  ·  changed (R4), export-ready (R12)', 'v1.0 against the build',
          [('v1.0', 'GL Compatibility, OpenGL 3.3'),
           ('Build (R4)', 'Forward+ on D3D12; keeps decals, SSIL, GPU particles'),
           ('Export', 'Windows Desktop: 8241 pack entries, none from tests/ or tools/'),
           ('Smoke run', 'Exported exe, headless, exit 0, clean log')]),
    board('B14', ['Revisions'], 'comparison',
          "The revisions section is the honest part. The old text stays; each change is dated with a reason. "
          "Set against the pitch: music, delivered. Economy, changed: we added economy system gameplay, "
          "but balance is unproven. The bug test pass ran from a fresh clone, and the first sixty seconds were "
          "measured.",
          'Revisions · and the pitch ledger', '§ Revisions', 460, 461,
          'COMPARISON  ·  pitch promise against delivery', 'Assignment 8 "will exist" items',
          [('Music', 'Delivered: regional and boss themes'),
           ('Economy', 'Changed: added economy-system gameplay; balance unproven'),
           ('Bug-test pass', 'PITCH_BUG'),
           ('First 60 seconds', 'PITCH_60')]),
    board('B15', ['Revisions'], 'observed',
          "The last revision, eleven, is a set of save rules written before the code. Read the version first. "
          "Never overwrite a newer file. Validate the whole file before anything changes. Warn and stay playable. "
          "A personal records file follows them, shown here on the title screen after a scripted run.",
          'R11 · save rules, written first', '§ Revisions · R11', 497, 500,
          'OBSERVED  ·  test_records 26/0, test_save_rules 8/0', 'Title screen with the record (scripted capture)',
          [('Newer file', 'Read-only for the session; bytes unchanged'),
           ('Half-valid file', 'Rejected whole; live state untouched')], layout='image', image='record.jpg'),
    {'beat_id': 'B16', 'act': 'VERDICT',
     'narration_text': "Verdict. The document's loop, content and controls are in the build, and every change "
                       "since version one is dated. A few players have tried the game, but the sample is too small "
                       "to judge whether the numbers are balanced or whether it is fun. The AI organised the "
                       "document, traced the source and ran the checks. The calls were the student's, in five "
                       "capacities.",
     'shot': {'remotion': {'pattern': 'ClaudeVerdictArtifact', 'props': {
         'artifactTitle': 'Verdict   /   Rhodes Daily GDD',
         'artifactHeading': 'Built and tested is not proven fun',
         'artifactLines': [
             'Tested     loop, kits, save rules, export',
             'Changed     12 dated revisions, v1.0 text kept',
             'Pending     balance and fun: too few players',
             'AI     organised, traced source, ran checks',
             'Student     made the calls (next card)'],
         'brandLabel': 'Rhodes Daily    /    A10     ·     B16'}}}},
    {'beat_id': 'B19', 'act': 'VERDICT',
     'narration_text': "Plausibility auditing: the lower city's bridges passed every test, but playing showed they "
                       "hid the fight, so commit one F B C removed them. Problem formulation: the jungle camp pursuit "
                       "rule, written before any code. Tool orchestration: this assignment's order, the brief first, "
                       "the audit failing before its fix, the films last. Interpretive judgement: every sprite must "
                       "read as its Arknights original. Executive integration: one repository since Assignment two, "
                       "every layer in one game.",
     'shot': {'remotion': {'pattern': 'ClaudeVerdictArtifact', 'props': {
         'artifactTitle': 'Verdict   /   five capacities',
         'artifactHeading': 'Five capacities, five moments',
         'artifactLines': [
             'PA     1fbc309a     bridges hid the fight: seen only in play',
             'PF     d75b6000     jungle-camp pursuit, specified first',
             'TO     6caff5c9 → d0f3625d     brief, audit, fix, export, films',
             'IJ     c61a5993     sprites must read as the originals',
             'EI     one repository since A2     every layer, one game'],
         'brandLabel': 'Rhodes Daily    /    A10     ·     B19'}}}},
    {'beat_id': 'B20', 'act': 'VERDICT',
     'narration_text': "One more record, from the repository itself. The first GDScript file is dated September "
                       "sixteenth, and git begins on October third. By December fourth there were fifty eight "
                       "commits and about one hundred thirty two thousand lines of GDScript, built up assignment "
                       "by assignment.",
     'still': {'file': 'evidence/from-zero/evidence_1080p_en.png', 'rendered': 'evidence_4k_en.png',
               'how': 'evidence/from-zero/plot_en.py, same commits.csv, saved at 200 dpi (3840x2160)'},
     'shot': {'source': 'own', 'treatment': 'none', 'motion': 'hold'},
     'qc': {'full_bleed': True, 'contrast_regions': [{'label': 'chart title', 'box': [0.05, 0.03, 0.56, 0.1]}],
            'contrast_reason': 'A dark chart drawn edge to edge; the title row carries the claim and holds '
                               'at every sample, since the image does not move.'}},
    {'beat_id': 'B17', 'act': 'YOUR-TURN',
     'narration_text': "Your turn. Pick one human decision pending line, say no single correct time to leave. "
                       "Ask Walker to rewrite it as a hypothesis with a test: five new players, and a log of the "
                       "floor each one leaves on. If they all leave on the same floor, the pillar failed. "
                       "This is Liam, signing off.",
     'shot': {'remotion': {'pattern': 'ClaudeComposerAsk', 'props': {
         'topic': 'YOUR TURN', 'segment': 'One hypothesis', 'greeting': 'Your turn.',
         'command': 'Using Walker, rewrite the pillar "there is no single correct time to leave" as a testable '
                    'hypothesis, and specify a playtest that could reject it.',
         'runningText': 'Hypothesis → test → rejection rule',
         'output': ['Log the floor each new player leaves on', 'All leave on one floor → pillar fails'],
         'modelLabel': 'Walker', 'effortLabel': 'A10', 'largeText': True}}}},
    {'beat_id': 'B18', 'act': 'OUTRO', 'narration_text': '',
     'shot': {'remotion': {'pattern': 'ClaudeTitleOutro', 'props': {'title': TITLE, 'slug': SLUG}}}},
]

# Keep measured audio from an earlier run.
old = {}
if (reel / 'beat_sheet.json').exists():
    old = {b['beat_id']: b for b in json.loads((reel / 'beat_sheet.json').read_text(encoding='utf-8'))['beats']}
subs = json.loads((reel / 'pitch.json').read_text(encoding='utf-8')) if (reel / 'pitch.json').exists() else {}
for b in beats:
    for c in b['shot'].get('remotion', {}).get('props', {}).get('cards', []):
        c['text'] = subs.get(c['text'], c['text'])
    o = old.get(b['beat_id'], {})
    if o.get('narration_text') == b['narration_text']:
        for k in ('actual_duration_s', 'audio_file', 'render_duration_s'):
            if k in o:
                b[k] = o[k]
    if 'actual_duration_s' in b and 'remotion' in b['shot']:
        b['shot']['remotion']['props']['durationSeconds'] = b['actual_duration_s'] + b.get('lead_silence_s', 0)
        n = len(b['shot']['remotion']['props'].get('cards', []))
        if n and b['shot']['remotion']['pattern'] == 'GodotDesignBoard' and b['shot']['remotion']['props']['layout'] != 'image':
            step = (b['actual_duration_s'] - 1.0) / n
            b['shot']['remotion']['props']['cues'] = [{'at': round(0.8 + step * i, 2), 'card': i} for i in range(n)]

for b in beats:
    if b['beat_id'] == 'B18':
        jingle = json.loads((reel / 'outro-audio.json').read_text())
        b['audio_file'] = 'mp3/beat-B18.mp3'
        b['actual_duration_s'] = jingle['duration']
        b['shot']['remotion']['props']['durationSeconds'] = jingle['duration']

sheet = {'metadata': {'slug': SLUG, 'title': TITLE, 'palette': 'claude', 'voice_kokoro': 'am_onyx',
                      'engine': 'kokoro', 'voice': 'am_onyx', 'aspect_ratio': '16:9', 'captions': False},
         'beats': beats}
(reel / 'beat_sheet.json').write_text(json.dumps(sheet, indent=1, ensure_ascii=False), encoding='utf-8')

# Section map: every '## ' heading once.
cover = {}
for b in beats:
    for s in b.get('gdd_sections', []):
        cover.setdefault(s, []).append(b['beat_id'])
headings = [l[3:].strip() for l in lines if l.startswith('## ')]
missing = [h for h in headings if h not in cover]
assert not missing, missing
ev = []
for p in sorted((reel / 'evidence').glob('*')):
    meta = json.loads((reel / 'evidence-index.json').read_text(encoding='utf-8'))[p.name]
    ev.append({'path': f'evidence/{p.name}', 'sha256': hashlib.sha256(p.read_bytes()).hexdigest(),
               'method': meta['method'], 'supports': meta['supports']})
ledger = {'schema_version': 1,
          'document': {'path': 'GDD.md (repository root)', 'sha256': hashlib.sha256(gdd.read_bytes()).hexdigest(),
                       'version': 'v1.0 2026-10-20; status labels and revisions 2026-12-18'},
          'sections': [{'heading': h, 'beat_ids': cover[h]} for h in headings],
          'excerpts': [{'beat_id': b['beat_id'], 'start_line': b['excerpt_lines'][0], 'end_line': b['excerpt_lines'][1],
                        'text': ex(*b['excerpt_lines'])} for b in beats if 'excerpt_lines' in b],
          'evidence': ev}
(reel / 'gdd-evidence.json').write_text(json.dumps(ledger, indent=1, ensure_ascii=False), encoding='utf-8')
print('beats', len(beats), 'sections', len(headings), 'excerpts', len(ledger['excerpts']), 'evidence', len(ev))
