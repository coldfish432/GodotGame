# Teaching report · Predicted effectiveness

A beginning Godot developer can already move a body and use a physics callback. The hard part is deciding how much information survives from one tick to the next. In the first lab a single visible point suffices. The second needs a remembered route. The third remembers pursuit even after sight is lost. The last keeps an enemy unavailable until its return finishes.

| Objective | Independent task | Predicted confusion | Observable evidence |
|---|---|---|---|
| LO1 | Gate activation on distance, leash and ray | Confusing distance from home with distance from the actor | The wall and outside-leash fixtures fail separately when those gates are removed. |
| LO2 | Search and follow a four-way route | Direct movement reaches the goal through a wall | The starter reaches the destination but fails obstacle and route assertions. |
| LO3 | Drain aggro over time | Subtracting per call | The solution reaches 70 at two seconds at 30, 60 and 120 Hz. |
| LO4 | Return, heal and rearm | Reactivating on arrival | Tests sample inside and beyond the recovery window. |

The real game uses a physics ray, a navigation mesh and a shared guard post. The lab isolates each state in a separate scene. A* uses an open list, a Manhattan heuristic, accumulated unit costs and predecessor reconstruction. This grid omits mesh smoothing, crowds and combat. A lab can pass independently of the other stubs.

## Cost on AMD Ryzen 9 7940HX · Windows, Godot 4.7.2

60 enemies averaged 2.9941 ms per tick (49.90 microseconds each). 80 enemies averaged 3.7117 ms per tick (46.40 microseconds each). The three-run mean was over the 2.0 ms target. 

| Trial | Enemies | Empty µs | Loaded µs | Net ms per tick | µs per enemy |
|---|---|---|---|---|---|
| 1 | 60 | 0.397 | 3013.33 | 3.0129 | 50.216 |
| 1 | 80 | 0.397 | 3869.943 | 3.8695 | 48.369 |
| 2 | 60 | 0.54 | 2914.03 | 2.9135 | 48.558 |
| 2 | 80 | 0.54 | 3600.75 | 3.6002 | 45.003 |
| 3 | 60 | 0.393 | 3056.16 | 3.0558 | 50.929 |
| 3 | 80 | 0.393 | 3665.773 | 3.6654 | 45.817 |

Three separate headless processes via scripts/a9-cost.sh, 60 fixed fps, debug off. Each group had 60 warm-up and 300 measured ticks. Two probes bracket enemy physics callbacks in a priority range, including their animation and status updates. The empty scene measures bracket overhead. Asynchronous navigation work outside those callbacks and drawing are excluded. Means do not bound the slowest tick. See logs/a9_cost_trial1.log through trial3 for p95 and peak. The seed 1729 mine count is measured before clearing the field. Each workload then uses ordinary thugs at that count or 80 around an invulnerable player. This reproduces the count, not the mix or layout. The concurrent measurements in logs/a9_cost_concurrent.log are excluded for contention. The three reported processes ran serially after other jobs finished. The target is a measurement criterion. No AI parameters or tick rates were adjusted to improve it.

## Comparison with observations

Tryout: none. Effectiveness is predicted. The automated local clone produced four assertion-based starter failures and all 34 solution assertions passed. During implementation the wall fixture itself triggered a false chase before the leash test. Staging the wall fixed that defect. This was a test-authoring mistake, not a learner observation. A future learner could explain why 10.5 m prevents ordinary activation yet does not by itself end an existing chase. The test suite cannot assess that explanation.
