# PERFORMANCE.md — Assignment 10 frame budget

Final build, game source `b1b75cdf` (scripts at `3a7e23c5`), Godot 4.7.2,
headless (dummy renderer), `--fixed-fps 60`, Windows 11, 2026-12-18. Both
scripts measure **CPU wall time only**; headless draws nothing, so neither
says anything about GPU time or real-time frame rate.

## Assignment 9 AI cost (`bash scripts/a9-cost.sh`, three trials)

`tests/a9_cost.gd`: net physics-tick cost of N live enemies over an empty
baseline, mine floor, seed fixed. Logs `logs/a9_cost_trial{1,2,3}.log`.

| Enemies | Trial 1 | Trial 2 | Trial 3 | A10 mean | A9 (tag `a9`) | Target |
|---|---|---|---|---|---|---|
| 60 | 2.8700 ms | 2.8873 ms | 2.8754 ms | **2.8776 ms** (47.96 µs each) | 2.9941 ms (49.90 µs) | 2.0 ms — **over** |
| 80 | 3.5967 ms | 3.8330 ms | 3.5787 ms | **3.6695 ms** (45.87 µs each) | 3.7117 ms (46.40 µs) | 2.0 ms — **over** |

The A10 changes (overlay node, `restore_ai`) add nothing per tick; the
numbers are within run-to-run spread of A9's. The budget miss A9 reported
stands: 60 enemies cost about 2.9 ms of CPU per physics tick. A real floor
spawns 5–8 groups plus squads; the 60/80 cases are a stress fixture.

## Assignment 6 particle cost (`bash scripts/run-test.sh cost_effects.gd 60 900`)

`tests/cost_effects.gd` (copied from the A6 course copy): wall ms per frame,
Sami floor 1, seed 2026, 3 fire pits, 91 enemies; 5 rounds × 300 frames,
cases interleaved. Log `logs/cost_effects_60fps.log`.

| Case | A10 mean ms/frame | paired vs effects off | A6 (2026-11-07) |
|---|---|---|---|
| empty scene | 0.0038 | — | 0.0032 |
| game, effects off | 8.1635 | — | 7.6759 |
| 8 HitSparks alive | 8.1253 | −0.038 ± 0.477 | 7.7008 (+0.025) |
| one pit at full | 8.0612 | −0.102 ± 0.413 | 7.6627 (−0.013) |
| all 3 pits at full | 8.1538 | −0.010 ± 0.173 | 7.7380 (+0.062) |

As in A6, the effect cases are **not distinguishable** from effects off
(each within two standard errors of zero): headless, the particles only cost
node bookkeeping. The whole game frame is about 0.5 ms slower than in A6
(8.16 vs 7.68 ms); the floor has two more enemies and the game has grown
(economy simulation, element enemies) since 2026-11-07. Not investigated
further. GPU cost needs the Visual Profiler in a rendered run.

## First sixty seconds

Measured in real time (real window, no Movie Maker, no fixed fps) by the
film's capture driver, fresh user folder: `evidence/a10/first60.txt`.

| Milestone (ms since engine start) | Cold launch (empty shader cache) | Warm launch |
|---|---|---|
| driver script running | 14,619 | 12,767 |
| title ready, Start focused | 16,308 | 14,483 |
| in the base | 22,963 (new save) | 20,468 (slot 1 loaded) |
| in a field map (camp 10, logged setup) | 30,327 | — |

A new player controls the base about 23 s after launch and stands on a field
map about 30 s after. Most of it is engine start and loading, not menus: the
driver presses keys the moment each screen is ready, so these are machine
times, not a person's. Not a playtest.
