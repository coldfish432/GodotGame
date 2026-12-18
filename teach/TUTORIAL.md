# Downfall · From first sight to disengagement

> Working handout assembled from the existing A9 brief. The exercise text below is reproduced from the brief. Commands and diagrams are agent-generated support. The student's original theory discussion and personal walkthrough are pending.

## The learner [USER]

_Written by the user in Chinese on 2026-12-12 and translated into English by
the agent (translated); the original is in the conversation record and in
`prompts/a9_user_sections_zh.md`._

**Who the learner is.** A beginning game developer who already has basic
Godot 4 development skills and wants to build enemy AI for their own action
game or RPG.

**What they already know.**
- Creating scenes and nodes in Godot.
- Writing basic game logic in GDScript.
- Variables, functions, conditionals and enums.
- Moving a character with `CharacterBody3D`.
- `Vector3`, distance calculations and the basic use of
  `_physics_process(delta)`.
- Running the game and reading the errors in the console.

**What they don't know yet.**
- How to manage an enemy's different behaviours with a finite state machine.
- How to combine distance, field of view and obstacles to decide whether the
  enemy has noticed the player.
- How to make the enemy go around obstacles instead of moving straight at the
  player.
- How to control the enemy's disengage with aggro and an activity range
  (leash).
- How to verify that the AI behaves as designed with deterministic tests and
  visual debugging.

**The problem the learner ends up solving.** The learner may already be able
to make an enemy that always moves toward the player, but that enemy notices
the player through walls, runs into walls, chases forever, or switches back
and forth between states at the edge of its perception range. This tutorial
helps the learner solve these problems step by step and build an enemy AI
with explicit behaviour rules that can be tested on its own.

## Learning objectives [USER]

_The user's, translated (translated)._ Four objectives, each matched to one
of four progressive exercises.

| # | Learning objective | Exercise | Automated check |
|---|---|---|---|
| LO1 | After the tutorial, the learner can use a finite state machine to decide, from distance and line of sight, when an enemy goes from idle to chasing. | Exercise 1: enemy perception and activation | Verifies the perception distance, line-of-sight blocking and the timing of the state switch. |
| LO2 | After the tutorial, the learner can implement the A* pathfinding algorithm on a simple grid and make the enemy follow the path around obstacles to approach the player. | Exercise 2: obstacles and path search | Verifies that the path is legal, the shortest path length, and the actual movement result. |
| LO3 | After the tutorial, the learner can control how long an enemy keeps chasing with a time-decaying aggro value and an activity range. | Exercise 3: aggro and disengage | Verifies that aggro holds, the decay rate, the out-of-range decay and the time to disengage. |
| LO4 | After the tutorial, the learner can implement a complete returning state and prevent the enemy from being re-activated while it returns. | Exercise 4: returning and state reset | Verifies the returning behaviour, the re-activation block, health recovery and the state reset. |

The four objectives form one complete teaching sequence:
**notice the player → chase the player → give up the chase → return home.**


## Lab map

```mermaid
stateDiagram-v2
    IDLE --> CHASING: visible and in range
    CHASING --> CHASING: hold or drain aggro
    CHASING --> RETURNING: meter depleted
    RETURNING --> IDLE: home, then 0.6 s rearm
```

Open starter/project.godot in Godot 4.7.2. F5 runs the scene. Keys 1–4 restart individual exercises. Arrow keys move the cyan player except on the fixed grid. The orange box is the enemy. Each exercise starts from its own state. Run commands from the game root in Git Bash with GODOT set to the console executable. To compare answers change starter to solution.

### Exercise 1: enemy perception and activation

LO1 · [starter/lab.gd](starter/lab.gd) · `sense` · [solution](solution/lab.gd)

```bash
GODOT_PROJECT=teach/starter bash scripts/run-test.sh ex1_activation.gd 60
```


Objective LO1; game rule R1.

**The starter provides:** a simple Godot 3D greybox scene; a player that can
move and one ordinary enemy; a wall that blocks line of sight; the three
states IDLE, CHASING and RETURNING, already defined; helper functions for
distance and line of sight; an unfinished perception function; the automated
test script.

**The learner writes:** the enemy's perception test and the switch from IDLE
to CHASING. It must require all of:
- the player is no more than 10 m from the enemy;
- the player is no more than 22 m from the enemy's home (spawn point);
- nothing blocks the line of sight between the enemy and the player;
- only an enemy in IDLE can enter the chase through this perception logic.

In this exercise the view cone and the other enemies' alarm are switched off,
so they do not interfere with the basic perception test.

**The check asserts:**

| Test case | Expected |
|---|---|
| Player 10.5 m from the enemy | stays IDLE |
| Player exactly 10 m from the enemy, unobstructed | enters CHASING within one physics tick |
| Player 5 m from the enemy, with a wall between them | stays IDLE |
| Player 5 m from the enemy, but more than 22 m from the enemy's home | stays IDLE |

_Adopted from Claude's suggestion (user: "按建议改", translated: "change it as
suggested", 2026-12-12):_ an idle ordinary enemy stands on its home, so the
last case cannot arise on its own in the real loop. Its scenario places the
enemy's home marker 18 m or more from the enemy, and the tutorial says the
case is constructed on purpose (an enemy that has been pushed or lured away
from home). Every distance case puts the player on an axis from the enemy
(e.g. exactly (10, 0, 0) away), so "exactly 10 m" is exact in floating point.

**Typical mistakes and their messages:**

| Mistake | Message |
|---|---|
| Checks distance only, not line of sight | `FAIL: Enemy detected the player through a wall. Check line of sight before entering CHASING.` |
| Uses `<` instead of `<=` | `FAIL: The player at exactly 10 m should be detectable. Check the boundary condition.` |
| Ignores the leash around the home position | `FAIL: Enemy activated outside its leash. Measure the player's distance from the home position.` |

**Teaching focus:** the conditions of a state switch, and the difference
between perception distance and actual visibility.

### Exercise 2: obstacles and A* pathfinding

LO2 · [starter/lab.gd](starter/lab.gd) · `search` · [solution](solution/lab.gd)

```bash
GODOT_PROJECT=teach/starter bash scripts/run-test.sh ex2_path.gd 60
```


Objective LO2; game rule R4.

This is a key exercise for the assignment: when a technique uses a Godot
built-in, the course requires showing the underlying algorithm at least once.
The Downfall game uses `NavigationAgent3D`; the teaching project uses a
simplified grid A* to help the learner understand path search.

**The starter provides:** a fixed 7×7 grid map; a start, a goal and
impassable obstacles; a function returning the four orthogonal neighbours of
a cell; functions converting between grid and world coordinates; an enemy
already in CHASING; a first implementation that moves straight at the target;
path visualization and the automated test script.

**The learner writes:** a simple A* search that
- records the explored nodes and the nodes waiting to be explored;
- computes the actual cost g(n) from the start to the current node;
- computes the heuristic cost h(n) with the Manhattan distance;
- picks the next node by f(n) = g(n) + h(n);
- reconstructs the full path by walking back;
- makes the enemy follow the path's points in order.

**The check asserts.** Start (1,3), goal (5,3), a wall from (3,1) to (3,5),
four-way movement, cost 1 a step:

```
. . . . . . .
. . . # . . .
. . . # . . .
. E . # . P .
. . . # . . .
. . . # . . .
. . . . . . .

E = enemy   P = player   # = obstacle
```

| Test case | Expected |
|---|---|
| Wall removed | shortest path is 4 steps |
| With the wall above | shortest path is 10 steps |
| Every node of the path | contains no obstacle |
| Consecutive path nodes | each move is to one adjacent cell |
| Goal fully enclosed | returns an empty path |
| Second map (below) | shortest path is 10 steps |
| Run in the real physics loop | the enemy goes around the wall and arrives near the target |

_Adopted from Claude's suggestion (2026-12-12):_ on the first map a search
that uses only the heuristic (greedy best-first) also finds 10 steps, so the
"accumulated movement cost" message could never fire there. The second map
adds three walls at (2,1), (4,3) and (5,4). Correct A* finds 10 steps; a
heuristic-only search finds 12 under every one of the 24 neighbour orders and
both tie-break rules (checked by script, `prompts/a9_astar_map_check.py`).
That case carries the "accumulated movement cost" message.

```
. . . . . . .
. . # # . . .
. . . # . . .
. E . # # P .
. . . # . # .
. . . # . . .
. . . . . . .
```

**Typical mistakes and their messages:**

| Mistake | Message |
|---|---|
| Moves straight at the player | `FAIL: The enemy stopped at the wall. Follow the computed waypoints instead of steering directly toward the player.` |
| Does not exclude obstacles | `FAIL: The calculated path contains a blocked cell. Check neighbour filtering.` |
| Uses only the heuristic distance | `FAIL: Expected a shortest path of 10 steps. Check whether your search includes the accumulated movement cost.` |
| Reconstructs the path in the wrong order | `FAIL: The path starts at the goal. Reverse the reconstructed path before following it.` |

**Teaching focus:** the relation between path search and character movement,
and how a navigation system solves the obstacle problem.

### Exercise 3: aggro and disengage

LO3 · [starter/lab.gd](starter/lab.gd) · `drain` · [solution](solution/lab.gd)

```bash
GODOT_PROJECT=teach/starter bash scripts/run-test.sh ex3_aggro.gd 60
```


Objective LO3; game rules R5, R6, R7.

**The starter provides:** an enemy that the check's scenario puts straight
into CHASING (see "Independent checks" below; Exercise 1's perception is still
the learner's stub in the starter); an `aggro` value starting at 100; a scene that can block line of sight; a
visible ring for the enemy's activity range; a display of the current aggro;
an unfinished aggro update function.

**The learner writes,** following Downfall's existing aggro rules:

| Condition | Aggro change |
|---|---|
| Player inside the activity range and continuously visible | stays 100 |
| Player inside the activity range but not visible | −15 a second |
| Player or enemy outside the activity range | −(30 + 5 × distance outside) a second |
| Aggro falls to 0 | switch to RETURNING |

Every decay uses `delta`, so the rate is set by the game time that actually
passed.

**The check asserts:**

| Test case | Expected |
|---|---|
| Player continuously visible for 3 s | aggro 100 |
| Player out of sight for 2 s | aggro 70 |
| Player out of sight for 4 s | aggro 40 |
| Player out of sight for about 6.67 s | aggro exhausted, enters RETURNING |
| Player 2 m outside the activity range for 1 s | aggro falls from 100 to 60 |
| Player back in sight inside the range | aggro returns to 100 |
| Same game time at different physics rates | aggro the same within floating-point tolerance |

_Adopted from Claude's suggestion (2026-12-12):_ one run has one pinned rate,
so the last case is the same check run twice, at 30 and at 60 fps; both runs
must give the same expected values (70, 40, 60, …) within tolerance. The
tutorial gives both commands:
`GODOT_PROJECT=teach/starter ./scripts/run-test.sh <exercise-3 check>.gd 30`
and the same with `60`.

**Typical mistakes and their messages:**

| Mistake | Message |
|---|---|
| Subtracts 15 every frame | `FAIL: Aggro depleted too quickly. Multiply the decay rate by delta.` |
| Disengages as soon as the player leaves sight | `FAIL: The enemy should continue chasing while aggro remains above zero.` |
| No out-of-range penalty | `FAIL: Expected 60 aggro after one second at 2 m outside the leash. Check the additional distance penalty.` |
| Aggro not restored when the player is seen again | `FAIL: Aggro should return to 100 when the player becomes visible inside the leash.` |

**Teaching focus:** time-based decisions, and how hysteresis keeps an enemy
from switching states back and forth at the edge of its perception.

### Exercise 4: returning and state reset

LO4 · [starter/lab.gd](starter/lab.gd) · `recover` · [solution](solution/lab.gd)

```bash
GODOT_PROJECT=teach/starter bash scripts/run-test.sh ex4_return.gd 60
```


Objective LO4; game rule R7.

**The starter provides:** an enemy that the check's scenario puts straight
into RETURNING, with its aggro just run out (see "Independent checks" below;
Exercises 1–3 are still the learner's stubs in the starter); its recorded
spawn position `home_position`; a base move speed and
maximum health; a navigation movement helper; a test scene that triggers a
disengage; the unfinished RETURNING logic.

**The learner writes** the full return when aggro runs out:
- switch to RETURNING;
- return to the spawn point at 2.5× the normal move speed;
- recover 12 % of maximum health a second;
- ignore any re-activation by the player while returning;
- finish returning when less than 0.3 m from the spawn point;
- restore full health and switch to IDLE;
- block re-activation for 0.6 s after returning.

**The check asserts:**

| Test case | Expected |
|---|---|
| Player approaches during the return | stays RETURNING |
| Normal speed 4 m/s | return speed 10 m/s |
| Max health 100, current 50, returning for 1 s | health 62 |
| 0.2 m from the spawn point | back at the spawn point, switches to IDLE |
| Return complete | health at maximum |
| Player approaches 0.3 s after returning | stays IDLE |
| More than 0.6 s after returning, player meets the perception conditions | can enter CHASING again |

**Typical mistakes and their messages:**

| Mistake | Message |
|---|---|
| Still allows the chase while returning | `FAIL: A returning enemy restarted the chase. Block activation until it reaches home.` |
| Requires reaching the spawn point exactly | `FAIL: The enemy is oscillating near home. Use an arrival tolerance of 0.3 m.` |
| Forgets to restore health | `FAIL: Enemy reached home without restoring maximum health.` |
| Re-activates immediately after returning | `FAIL: Enemy reactivated during the 0.6-second recovery period. Check the activation cooldown.` |

**Teaching focus:** mutually exclusive states, entry and exit conditions, and
how to keep an AI out of unreasonable behaviour loops.


## Extension

Add a second idle enemy just outside the first enemy's detection radius. Implement the one-hop alarm in [R2](../CHANGE-BRIEF.md). Test a neighbour at 8 m, another at 15 m, and a third reachable only through the first neighbour. Which should wake?

[Debugging guide](DEBUGGING.md) · [Check matrix](../scripts/check-teach.sh)
