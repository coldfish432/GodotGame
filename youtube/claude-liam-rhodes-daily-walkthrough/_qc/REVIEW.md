# Review of the final cut (Claude Code, 2026-12-18)

Film: `exports/landscape/claude-liam-rhodes-daily-walkthrough.mp4`
3840 × 2160, 30 fps, 279.1 s, H.264 + AAC.
SHA-256 `d9f428de539935b5f3dce97b5b8c01eb9ada607f7a2afcad1084e20e8fa0ed6e`.

## Checks run

- `verify_walkthrough.py`: exit 0 (15 features, 14 gameplay captures, all 3840 × 2160).
- Gate V (`_qc/REPORT.md`): 38 frames, 0 BLOCKER, 0 MAJOR.
- Original speed: final frames compared with the trimmed source clips by PSNR at
  1 s and at the clip's end − 1 s (B03 over 36 s). The best match is the same
  one-frame offset at both ends (about 50 dB), so there is no drift and no
  retiming. B04C and B12 match at 56–59 dB at 1 s.
- One contact sheet every 6 s, inspected by eye: opening ask, hesitant
  writer, every gameplay beat, verdict, your turn, outro. No burned captions.

## First attempt refused, and what changed

The first `./art final` was refused by Gate V. The gameplay beats declared one
contrast region (the floor badge, a box too small and absent from menu screens),
and B01 filled 54 % of the safe area (minimum 55 %). Fixes:

- B02 was cut at the loading screen into B02 and B02B, and B04 into B04, B04B
  and B04C at the title and loading screens. No frames dropped; each beat
  declares one region holding its essential text at both sampled moments
  (listed in each beat's `qc.contrast_reason`). Narration for those beats
  was split and regenerated.
- B01 font 88 → 100 (re-rendered).

## Left for a human

Content and framing review of the gameplay (the gate does not judge it), and
the header mismatch in B08 (Lappland fielded, ward header names Amiya), which
the narration states and does not explain.
