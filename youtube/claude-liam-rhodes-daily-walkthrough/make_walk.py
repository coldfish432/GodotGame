#!/usr/bin/env python3
"""A10 walkthrough reel: trims gameplay beats frame-exactly from the raw Movie
Maker captures, writes beat_sheet.json and coverage.json.

  python make_walk.py REEL RAWDIR sheet   # trims media, writes the sheet (before Kokoro)
  python make_walk.py REEL RAWDIR post    # after Kokoro: clock WAVs, durations, coverage

Gameplay beats keep their original speed: each media/Bxx.mp4 is an uninterrupted
run of whole frames of one capture, and its narration is padded with silence to
the clip's exact frame count (n/30 s). Game audio is not used (narration only).
"""
import hashlib, json, os, shutil, subprocess, sys
from pathlib import Path

reel, raw, mode = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
FF = os.environ.get('FFMPEG', 'ffmpeg')
FPS = 30
SLUG = 'claude-liam-rhodes-daily-walkthrough'
TITLE = 'Rhodes Daily | From brief to export'
GAME_REV = 'd0f3625d'
DRIVER_REV = '0ce6c3b7'
LEAD = 0.4  # seconds of silence before narration in a gameplay beat

# beat id, capture, raw start s, raw end s, narration
PLAY = [
    ('B02', 'extract', 0.0, 8.5,
     "Scripted input from here. A fresh launch, and the record row is empty. "
     "Three presses of Enter: start, slot one, new save."),
    ('B02B', 'extract', 8.5, 13.0,
     "Then the base, and PRTS says hello."),
    ('B03', 'mine', 3.0, 41.0,
     "Chernobog mine, floor one, with the F three overlay on. The rings are each enemy's sense radius, "
     "the wedge is its view cone. Orange means chasing. The driver walks in and fights with left clicks. "
     "Labels flip from idle to chasing as she is seen. Neighbours within twelve metres are woken too. "
     "Kills drop loot plates on the ground."),
    ('B04', 'chase', 8.0, 17.5,
     "Now the audit case. One enemy sees her and chases, aggro near a hundred. "
     "Escape, then save and quit, mid chase."),
    ('B04B', 'chase', 17.5, 23.0,
     "Back on the title, she loads slot one."),
    ('B04C', 'chase', 23.0, 30.5,
     "First frame after the load: still chasing, aggro seventy seven. Before the fix, it came back idle."),
    ('B05', 'regions', 1.0, 12.5,
     "Lungmen lower city: a street grid, neon, short sight lines. Same operator, same driver, new enemies."),
    ('B06', 'regions', 15.0, 26.0,
     "Sami treeline: open snow, few enemies, and a cold meter that climbs while she stays."),
    ('B07', 'regions', 28.5, 40.0,
     "Siracusa old town, under lamplight. Kills here raise Blood Debt, the red counter at the top."),
    ('B08', 'death', 1.5, 26.0,
     "A genuine failure. The driver walks her into a group and never fights back. About nine seconds "
     "later she falls, and the backpack is lost. In the medical ward the header names Amiya injured, but "
     "this take fielded Lappland. We saw that mismatch in the frames and have not explained it."),
    ('B09', 'extract', 19.0, 38.0,
     "A success, from camp ten. Unlocking the camp is logged setup, standing in for ten floors. She "
     "walks to Closure, opens the camp shop, and takes the fixed extraction. Operation complete. This "
     "settlement writes the deepest floor to records dot json."),
    ('B10', 'route', 9.0, 23.5,
     "From the same camp, Continue opens the next block's route map. Each node shows its danger, and "
     "one holds an extraction beacon. The driver takes the first node, into floor eleven."),
    ('B11', 'base', 0.0, 21.8,
     "Between contracts, the ship. She crosses the bridge hall. Then the dispatch desk with floors and "
     "camps, the exchange with its market packs, and the research tree. Two rooms were set built for "
     "this take, and that is logged."),
    ('B12', 'front', 0.0, 23.5,
     "Last, a restart in a new process. The record row now reads Chernobog ten, read back from disk. "
     "Everything here is keyboard only: arrows move the focus, Enter opens settings and closes them, "
     "Enter loads slot one. In the base, Escape opens pause on Resume, and Enter resumes."),
]


BADGE = [0.0, 0.0, 0.045, 0.07]
REG = {
    'B02': ('Title wordmark / new-save dialog', [0.25, 0.3, 0.6, 0.45], 'the RHODES DAILY wordmark, then the new-save dialog'),
    'B02B': ('PRTS card', [0.25, 0.68, 0.78, 0.92], 'the PRTS welcome card'),
    'B03': ('Floor badge', BADGE, 'the CH-01 floor badge'),
    'B04': ('Floor badge / pause title', BADGE, 'the CH-01 floor badge, then the Paused title'),
    'B04B': ('Title wordmark', [0.06, 0.28, 0.42, 0.48], 'the RHODES DAILY wordmark'),
    'B04C': ('Floor badge', BADGE, 'the CH-01 floor badge'),
    'B05': ('Floor badge', BADGE, 'the LG-01 floor badge'),
    'B06': ('Floor badge', BADGE, 'the SM-01 floor badge'),
    'B07': ('Floor badge', BADGE, 'the SR-01 floor badge'),
    'B08': ('Return button / base hotbar', [0.0, 0.75, 0.25, 1.0], 'the Return to Rhodes Island button, then the base hotbar labels'),
    'B09': ('PRTS results card', [0.37, 0.57, 0.63, 0.75], 'the Operation Results card'),
    'B10': ('Screen title', [0.04, 0.0, 0.2, 0.045], 'the Choose Route title, then the region name'),
    'B11': ('Screen title', [0.04, 0.0, 0.2, 0.045], 'the Dispatch Desk title, then the Research Dept. title'),
    'B12': ('Title wordmark / settings labels', [0.25, 0.25, 0.5, 0.5], 'the RHODES DAILY wordmark, then the settings labels'),
}

# feature id -> (beat, raw start, raw action, raw end, observation, riff)
FEATURES = [
    ('Keyboard title and new save', 'B02', 0.5, 4.5, 8.4,
     'Title with Start focused and an empty record row; Enter on Start, slot 1, new-save Start; the base loads.',
     'Three Enters, no mouse: focus is set when each screen opens.'),
    ('Base arrival and PRTS guidance', 'B02B', 11.0, 12.2, 12.9,
     'The bridge hall with the PRTS welcome card.', 'Guidance cards are the one explanatory-text exception.'),
    ('Field combat and loot', 'B03', 8.0, 14.0, 40.5,
     'She attacks, enemies take damage numbers, kills drop loot plates.', 'Left click moves and attacks.'),
    ('Enemy state machine with F3 overlay', 'B03', 3.5, 11.0, 20.0,
     'Overlay rings and view cones; a label turns orange when an enemy starts chasing.',
     'Sight starts the chase; the meter must drain to end it.'),
    ('Chase kept through save and quit', 'B04C', 23.0, 24.2, 30.0,
     'First frame after reloading the mid-chase save (made in B04 at aggro 86.5, reloaded in B04B): CHASING, aggro 77.',
     'Before the A10 fix the enemy came back IDLE at its spawn.'),
    ('Pause menu by keyboard', 'B04', 13.0, 16.3, 17.3,
     'Esc opens pause on Resume; Down four times reaches Save and quit, readable when focused.',
     'The R3 focus fix keeps the focused label dark on white.'),
    ('Lungmen lower city region', 'B05', 1.0, 4.0, 12.0, 'Street grid with neon; enemies engage.', 'Region told by look, not a label.'),
    ('Sami treeline region', 'B06', 15.0, 18.0, 25.5, 'Snowfield with trees; cold counter in the top bar.', 'Few enemies, open ground.'),
    ('Siracusa old town region', 'B07', 28.5, 31.0, 39.5, 'Lamp-lit roofs; Blood Debt counter rises with kills.', 'Killing has a cost here.'),
    ('Death and injury', 'B08', 2.0, 11.6, 25.5,
     'She falls at 11.6 s; Operation Failed lists 1 item lost; the medical ward; the header names Amiya (Guard) injured though Lappland was fielded.',
     'A real loss, not a forced state: hp reached 0 in combat. The name mismatch is unexplained.'),
    ('Camp, Closure and extraction', 'B09', 19.5, 27.8, 37.5,
     'Walk to Closure, E opens the camp shop, Extract, Operation Complete.', 'The camp is reached by logged setup.'),
    ('Personal records file', 'B12', 0.5, 5.5, 11.0,
     'After a restart the title record row reads Chernobog 10 (records.json read back).',
     'The extract take wrote it; a new process read it.'),
    ('Route map', 'B10', 9.0, 11.6, 23.0,
     'Continue opens Choose Route with nodes and an Extraction Beacon; floor CH-11 loads.',
     'One-way choice, ten floors at a time.'),
    ('Base stations', 'B11', 0.5, 7.8, 21.5,
     'Bridge hall walk; dispatch desk floors; exchange market; research tree.', 'Exchange and research set built in memory, logged.'),
    ('Settings and resume by keyboard', 'B12', 5.5, 7.6, 23.0,
     'Arrow keys move focus; Enter opens and closes settings; Enter loads slot 1; Esc pause, Enter resume.',
     'Keyboard-only path through every menu shown.'),
]

BOOK_ASK = {'beat_id': 'B00', 'act': 'ASK',
    'narration_text': "I'm Liam. This prompt is an illustrative reconstruction, not a transcript. Rhodes Daily is "
                      "a big game, so every take in this film is scripted input, not a person playing.",
    'shot': {'remotion': {'pattern': 'ClaudeComposerAsk', 'props': {
        'command': 'Please use Walker to convert my game design document about a Doctor who sends Arknights '
                   'operators floor by floor into ruined regions, keeping the loot only if they reach an '
                   'extraction point, into a playable Godot project.',
        'greeting': 'Rhodes Daily', 'topic': 'RECONSTRUCTED PROMPT', 'segment': 'Final project',
        'runningText': 'Illustrative reconstruction', 'output': ['One more floor, or leave now?'],
        'modelLabel': 'Walker', 'effortLabel': 'A10', 'largeText': True}}}}
BLUF = {'beat_id': 'B01', 'act': 'BLUF', 'lead_silence_s': 0.8,
    'narration_text': "Here is what was built. A playable extraction game: four regions, nine operators, a ship "
                      "to run between contracts. New for this assignment: enemies that keep a chase through save "
                      "and quit, a records file, keyboard menus, and a Windows export. What it cannot claim yet "
                      "is balance, or fun.",
    'shot': {'remotion': {'pattern': 'BrutalistHesitantWriter', 'props': {
        'text': 'Rhodes Daily is a finished game.\nFour regions, nine operators, one ship.\n'
                'Chases survive a save and quit.\nBalance and fun: not yet proven.',
        'triggerWords': 'finished', 'replacementWords': 'playable', 'fontSize': 100, 'lineSpacing': 2.5,
        'seed': 'rhodes-daily-walk-a10', 'ink': '#3D3929', 'accent': '#D97757', 'bg': '#FAF9F5',
        'face': 'serif', 'align': 'center', 'brandLabel': 'Rhodes Daily  ·  A10'}}}}
VERDICT = {'beat_id': 'B13', 'act': 'VERDICT',
    'narration_text': "Verdict. Working in these takes: keyboard menus, a chase kept through save and quit, the "
                      "records file, extraction, death, the route map and four regions. Not shown: bosses, vaults, "
                      "relics, the workshop and most of the economy. A few players have tried the game, but the "
                      "sample is too small to judge balance or fun.",
    'shot': {'remotion': {'pattern': 'ClaudeVerdictArtifact', 'props': {
        'artifactTitle': 'Verdict   /   Rhodes Daily',
        'artifactHeading': 'Seen working, by scripted input',
        'artifactLines': [
            'Seen     menus by keyboard, save mid-chase, records',
            'Seen     extraction, death, route map, 4 regions',
            'Not shown     bosses, vaults, relics, workshop',
            'Untested by players     balance and fun',
            f'Game {GAME_REV}     ·     driver {DRIVER_REV}'],
        'brandLabel': 'Rhodes Daily    /    A10     ·     B13'}}}}
YOURTURN = {'beat_id': 'B14', 'act': 'YOUR-TURN',
    'narration_text': "Your turn. Open the chase audit, and add one case: save while the enemy is returning home. "
                      "Before you run it, write down the state you expect after the reload. Ask Walker to check "
                      "your prediction, then run it at sixty hertz. This is Liam, signing off.",
    'shot': {'remotion': {'pattern': 'ClaudeComposerAsk', 'props': {
        'topic': 'YOUR TURN', 'segment': 'One more audit case', 'greeting': 'Your turn.',
        'command': 'Using Walker, add a case to tests/audit_a10_save_chase.gd: save and quit while the enemy '
                   'is RETURNING, predict its state after the reload, then run it at 60 Hz.',
        'runningText': 'Predict first, then run',
        'output': ['Expected: RETURNING, home unchanged', 'Check with --fixed-fps 60'],
        'modelLabel': 'Walker', 'effortLabel': 'A10', 'largeText': True}}}}
OUTRO = {'beat_id': 'B15', 'act': 'OUTRO', 'narration_text': '',
    'shot': {'remotion': {'pattern': 'ClaudeTitleOutro', 'props': {'title': TITLE, 'slug': SLUG}}}}


def sha(p):
    h = hashlib.sha256()
    with open(p, 'rb') as f:
        for b in iter(lambda: f.read(1 << 20), b''):
            h.update(b)
    return h.hexdigest()


def frames(a, b):
    return round(a * FPS), round(b * FPS)


def trim(bid, cap, a, b):
    out = reel / 'media' / f'{bid}.mp4'
    tag = reel / 'media' / f'{bid}.trim.json'
    fa, fb = frames(a, b)
    spec = {'capture': f'{cap}.avi', 'capture_sha256': CAPS[cap], 'start_frame': fa, 'end_frame': fb}
    if out.exists() and tag.exists() and json.loads(tag.read_text()) == spec:
        return fb - fa
    out.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run([FF, '-v', 'error', '-y', '-i', str(raw / f'{cap}.avi'),
                    '-vf', f'trim=start_frame={fa}:end_frame={fb},setpts=PTS-STARTPTS',
                    '-an', '-r', str(FPS), '-c:v', 'libx264', '-preset', 'slow', '-crf', '14',
                    '-pix_fmt', 'yuv420p', '-movflags', '+faststart', str(out)], check=True)
    tag.write_text(json.dumps(spec))
    return fb - fa


CAPS = {}
for cap in sorted({p[1] for p in PLAY}):
    CAPS[cap] = sha(raw / f'{cap}.avi')
    (reel / 'captures').mkdir(exist_ok=True)
    shutil.copyfile(raw / f'{cap}-inputs.jsonl', reel / 'captures' / f'{cap}-inputs.jsonl')
    shutil.copyfile(raw / f'{cap}.log', reel / 'captures' / f'{cap}.log')

sheet_path = reel / 'beat_sheet.json'
old = {b['beat_id']: b for b in json.loads(sheet_path.read_text(encoding='utf-8'))['beats']} if sheet_path.exists() else {}

beats = [BOOK_ASK, BLUF]
play_meta = {}
for bid, cap, a, b, text in PLAY:
    n = trim(bid, cap, a, b)
    play_meta[bid] = (cap, a, b, n)
    beats.append({'beat_id': bid, 'act': 'BODY', 'narration_text': text,
                  'capture': {'file': f'{cap}.avi', 'start_s': a, 'end_s': b, 'frames': n},
                  'shot': {'source': 'own', 'treatment': 'none'},
                  'qc': {'full_bleed': True, 'contrast_regions': [{'label': REG[bid][0], 'box': REG[bid][1]}],
                         'contrast_reason': 'Full game viewport by scripted input; whole-frame averages follow '
                                            'dark terrain and dimmed menus. The declared box holds this beat\'s '
                                            'essential text at both sampled moments: ' + REG[bid][2] +
                                            '. Menus and overlay were inspected frame by frame.'}})
beats += [VERDICT, YOURTURN, OUTRO]

for b in beats:
    o = old.get(b['beat_id'], {})
    if o.get('narration_text') == b['narration_text'] and 'actual_duration_s' in o:
        b['actual_duration_s'] = o['actual_duration_s']
        b['audio_file'] = o.get('audio_file')
        if 'narration_s' in o:
            b['narration_s'] = o['narration_s']

if mode == 'post':
    for b in beats:
        bid = b['beat_id']
        if bid in play_meta:
            n = play_meta[bid][3]
            mp3 = reel / 'mp3' / f'beat-{bid}.mp3'
            speech = b.get('narration_s') or b.get('actual_duration_s')
            b['narration_s'] = speech
            dur = n / FPS
            assert speech + LEAD <= dur - 0.2, f'{bid}: narration {speech}s does not fit clip {dur:.2f}s'
            wav = reel / 'mp3' / f'{bid}-clock.wav'
            subprocess.run([FF, '-v', 'error', '-y', '-i', str(mp3), '-af',
                            f'adelay={int(LEAD * 1000)}:all=1,apad', '-t', f'{dur:.6f}', '-ar', '48000',
                            '-ac', '2', str(wav)], check=True)
            b['audio_file'] = f'mp3/{bid}-clock.wav'
            b['actual_duration_s'] = dur
            b['render_duration_s'] = dur
        elif bid == 'B15':
            jingle = json.loads((reel / 'outro-audio.json').read_text())
            b['audio_file'] = 'mp3/beat-B15.mp3'
            b['actual_duration_s'] = jingle['duration']
            b['shot']['remotion']['props']['durationSeconds'] = jingle['duration']
        elif 'actual_duration_s' in b:
            b['shot']['remotion']['props']['durationSeconds'] = round(b['actual_duration_s'] + b.get('lead_silence_s', 0), 2)

    caps = {}
    for bid, (cap, a, bb, n) in play_meta.items():
        caps[bid] = {'build_id': None, 'method': 'scripted-input', 'source_capture': f'{cap}.avi',
                     'source_capture_sha256': CAPS[cap], 'source_frames': [round(a * FPS), round(bb * FPS)],
                     'input_log': f'captures/{cap}-inputs.jsonl', 'path': f'media/{bid}.mp4',
                     'sha256': sha(reel / 'media' / f'{bid}.mp4')}
    feats = []
    for fid, bid, s, act, e, obs, riff in FEATURES:
        cap, a, bb, n = play_meta[bid]
        rel = lambda t: round(t - a, 3)
        assert a <= s < act < e <= bb, fid
        feats.append({'id': fid, 'status': 'implemented', 'evidence': [{
            'capture': bid, 'beat_id': bid, 'start_s': rel(s), 'action_s': rel(act), 'end_s': rel(e),
            'observation': obs, 'riff': riff}]})
    build = json.loads((reel / 'build-id.json').read_text())
    for c in caps.values():
        c['build_id'] = build['build_id']
    cov = {'schema_version': 1,
           'game': {'name': 'Rhodes Daily (downfall-godot)', 'revision': build['revision'],
                    'build_id': build['build_id'], 'build_id_method': build['method']},
           'captures': caps, 'features': feats}
    (reel / 'coverage.json').write_text(json.dumps(cov, indent=1, ensure_ascii=False), encoding='utf-8')

sheet = {'metadata': {'slug': SLUG, 'title': TITLE, 'palette': 'claude', 'voice_kokoro': 'am_onyx',
                      'engine': 'kokoro', 'voice': 'am_onyx', 'aspect_ratio': '16:9', 'captions': False,
                      'game_revision': GAME_REV, 'driver_revision': DRIVER_REV},
         'beats': beats}
sheet_path.write_text(json.dumps(sheet, indent=1, ensure_ascii=False), encoding='utf-8')
print(mode, 'beats', len(beats), 'play', len(play_meta))
