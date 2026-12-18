extends SceneTree
## A9 rule R7, disengage and return (CHANGE-BRIEF.md "Observable rules");
## plan step 4 (agent, 2026-12-12). Scenario S1: a lone ordinary (NORMAL)
## enemy in open ground on the mine's first floor at seed 1729.
##
##   ./scripts/run-test.sh test_a9_r7_return.gd 60 600
##
## R7 (entities/enemy.gd:71-72, 594-606, 669, 723-735): when aggro reaches 0
## the enemy turns RETURNING: it runs home at 2.5x speed (current_speed,
## :1895), heals 12 % of its maximum health a second, and nothing makes it
## chase until it is home (begin_chase returns for RETURNING, :669). Within
## 0.3 m of home it snaps home, is back at full health, turns IDLE and
## ignores her for 0.6 s more (_rearm_timer = 0.6).
##
## How the test drives it (no decision function is called; nothing writes
## state, aggro, home_position or _rearm_timer; she is invulnerable, r2 Q4):
##  - RETURNING is reached as in R6 part A: a thug at the R1 spot; she is
##    PLACED 7 m out in clear sight and it wakes; an enclosure of four
##    sight-only walls (brief r3 (b)) is built round her; unseen, its aggro
##    drains to 0 (R6: 400 ticks) and it turns RETURNING on its own tick.
##  - On the first RETURNING tick, between ticks: health = 0.5 x max (the one
##    declared state write, brief r2 Q4) and the walls are removed (r3 (b)).
##  - Once it is 3 m or less from home (so the ground she aims at is clear of
##    it), she walks toward home by a real click on the ground 4 m from home:
##    she approaches while it returns, within its 10 m and in clear sight.

const Rig = preload("res://tests/a9_rig.gd")
const TYPE := "thug"
const MIN_OFF_FACING := 60.0
const WAKE_AT := 7.0
const APPROACH_TO := 4.0
const BOX_HALF := 1.5
const BOX_THICK := 0.4
## Unseen inside its ring it gives up 100 / (15 / 60) = 400 ticks after the
## last tick at 100 (R6); wait up to 500 for RETURNING.
const DRAIN_MAX_TICKS := 500
## Home is under 6 m away and it runs 2.5 x 2.52 = 6.3 m/s (current_speed(),
## printed below): about 1 s. Wait up to 600 ticks for it.
const RETURN_MAX_TICKS := 600
## The rearm: _rearm_timer = 0.6 on the arrival tick (enemy.gd:601); each
## later tick subtracts 1/60 before the IDLE check (:573, :581), so it reaches
## 0 on the 0.6 * 60 = 36th tick after arrival (37th if the float sum lands
## just above 0). IDLE through +35, CHASING on +36 or +37.
const REARM_TICKS := 36
const AFTER_MAX_TICKS := 60

var r

func _initialize() -> void: call_deferred("run")

func run() -> void:
	r = Rig.new(self)
	var booted: bool = await r.boot("mine")
	if not booted:
		quit(await r.finish())
		return
	var game: GameManager = r.game
	var player: Player = game.player

	var spot: Dictionary = r.find_spot(TYPE, MIN_OFF_FACING, WAKE_AT + BOX_HALF + 1.0, [APPROACH_TO, WAKE_AT, 10.0])
	var e: Enemy = spot.enemy
	var home: Vector3 = spot.home
	var b: Vector3 = spot.bearing
	r.note("spot: candidates tried %d; home (%.3f, %.3f); bearing (%.4f, %.4f), %.1f deg off its facing" % [
		spot.tried, home.x, home.z, b.x, b.z, r.flat_angle(b, e.facing_dir()) if e != null else -1.0])
	if not r.check("PRE", "P9", "found open ground with a clear line at least %.0f deg off the enemy's facing" % MIN_OFF_FACING, e != null):
		quit(await r.finish())
		return
	r.check("PRE", "P10", "the enemy is NORMAL, IDLE, radius 10 m, leash 22 m, not neutral, sight multiplier 1",
		e.behavior == Enemy.Behavior.NORMAL and e.state == Enemy.State.IDLE and is_equal_approx(e.perception_radius, 10.0)
		and is_equal_approx(e.leash_radius, 22.0) and not e.attack_profile.get("neutral", false) and is_equal_approx(e._sight_mult(), 1.0))
	home = e.home_position

	# ---- reach RETURNING as in R6 part A --------------------------------------
	r.place(home + b * WAKE_AT, "%.0f m out in clear sight, to wake it" % WAKE_AT)
	var woke := -1
	var t0: int = r.tick()
	for i in range(30):
		await r.step()
		if e.state == Enemy.State.CHASING:
			woke = r.tick() - t0
			break
	if not r.check("R7", "F4", "positive control: placed %.0f m out in sight, it is CHASING (tick %d)" % [WAKE_AT, woke], woke >= 1):
		quit(await r.finish())
		return
	var walls: Array[StaticBody3D] = r.add_enclosure(player.global_position, BOX_HALF, BOX_THICK)
	t0 = r.tick()
	var gave_up := -1
	for i in range(DRAIN_MAX_TICKS):
		await r.step()
		if e.state == Enemy.State.RETURNING:
			gave_up = r.tick() - t0
			break
	if not r.check("R7", "F1", "fixture: unseen in the enclosure, it turns RETURNING on its own (tick %d, aggro %.3f)" % [gave_up, e.aggro], gave_up >= 1):
		quit(await r.finish())
		return

	# ---- between ticks: the declared health write, the walls removed ---------
	e.health = 0.5 * e.max_health
	r.fixture("enemy.health = 0.5 x max_health = %.3f (brief r2 Q4)" % e.health)
	for w in walls: r.remove_wall(w)
	r.note("it is %.3f m from home, she %.3f m from it; move_speed %.3f, current_speed() %.3f" % [
		r.flat(e.global_position, home), r.flat(e.global_position, player.global_position), e.move_speed, e.current_speed()])

	# ---- the return -------------------------------------------------------------
	t0 = r.tick()
	var arrived := -1
	var left_as := -1
	var seen_ticks := 0
	var bad_speed: Array = []
	var max_step := 0.0
	var steps: Array = []
	var bad_heal: Array = []
	var heal_ticks := 0
	var prev_pos: Vector3 = e.global_position
	var prev_h: float = e.health
	var want_speed: float = e.move_speed * Enemy.RESET_SPEED
	var want_heal: float = e.max_health * Enemy.RESET_HEAL / 60.0
	var clicked_at := -1
	var trail: Array = []
	for i in range(RETURN_MAX_TICKS):
		# She approaches once it is clear of the ground she aims at. A refused
		# click (its figure under the pointer) takes no step, so step then.
		var stepped_by_click := false
		if clicked_at < 0 and r.flat(e.global_position, home) <= 3.0:
			var aim: Vector3 = home + b * APPROACH_TO
			aim.y = game.ground_y(aim)
			if await r.click_ground(aim):
				clicked_at = r.tick() - t0
				stepped_by_click = true
		if not stepped_by_click:
			await r.step()
		var t: int = r.tick() - t0
		var pos: Vector3 = e.global_position
		var d: float = r.flat(pos, player.global_position)
		if e.state != Enemy.State.RETURNING:
			arrived = t
			left_as = e.state
			break
		# A RETURNING tick (not the arrival): speed, step and heal.
		if not is_equal_approx(e.current_speed(), want_speed): bad_speed.append("%d:%.4f" % [t, e.current_speed()])
		var stepped: float = r.flat(pos, prev_pos)
		max_step = maxf(max_step, stepped)
		steps.append(stepped)
		heal_ticks += 1
		if absf((e.health - prev_h) - want_heal) > 1e-6: bad_heal.append("%d:%.6f" % [t, e.health - prev_h])
		if d <= e.perception_radius and game.line_of_sight(pos, player.global_position) and r.flat(player.global_position, home) <= e.leash_radius:
			seen_ticks += 1
		if t % 10 == 0: trail.append("%d:%.2f m home:%.2f m her:%.1f hp" % [t, r.flat(pos, home), d, e.health])
		prev_pos = pos
		prev_h = e.health
	r.note("return trail (tick:distance home:distance to her:health): %s" % str(trail))
	r.note("return: click at tick %d; arrival tick %d; %d RETURNING ticks, %d with her seen within 10 m; largest step %.5f m (want %.5f)" % [
		clicked_at, arrived, heal_ticks, seen_ticks, max_step, want_speed / 60.0])
	r.check("R7", "A1", "it stays RETURNING on every tick until home although she approaches in sight (%d of %d ticks with her seen within 10 m; at least 10); it leaves RETURNING as %s, never CHASING" % [
		seen_ticks, heal_ticks, Enemy.State.keys()[left_as] if left_as >= 0 else "-"],
		arrived >= 1 and seen_ticks >= 10 and left_as == Enemy.State.IDLE)
	r.check("R7", "A2", "it runs home at 2.5 x its speed: current_speed() = %.3f x 2.5 = %.3f on every tick, largest step %.5f = that / 60 (+- 1e-3)" % [e.move_speed, want_speed, max_step],
		bad_speed.is_empty() and heal_ticks > 0 and absf(max_step - want_speed / 60.0) <= 1e-3, "off speed %s" % str(bad_speed.slice(0, 10)))
	r.check("R7", "A3", "it heals 12 %% of max a second: %.6f a tick on each of %d RETURNING ticks (+- 1e-6)" % [want_heal, heal_ticks],
		heal_ticks > 0 and bad_heal.is_empty(), "off %s" % str(bad_heal.slice(0, 10)))
	var at_home: float = e.global_position.distance_to(e.home_position)
	r.check("R7", "A4", "on the arrival tick it is home (%.6f m), at full health (%.3f / %.3f) and IDLE" % [at_home, e.health, e.max_health],
		arrived >= 1 and at_home < 1e-4 and e.health == e.max_health and e.state == Enemy.State.IDLE)

	# ---- after arrival: the 0.6 s rearm -----------------------------------------
	var t_home: int = r.tick()
	var chased := -1
	var unseen: Array = []
	var not_idle_early: Array = []
	for i in range(AFTER_MAX_TICKS):
		await r.step()
		var k: int = r.tick() - t_home
		if e.state == Enemy.State.CHASING:
			chased = k
			break
		if e.state != Enemy.State.IDLE: not_idle_early.append(k)
		var d: float = r.flat(e.global_position, player.global_position)
		if not (d <= e.perception_radius and game.line_of_sight(e.global_position, player.global_position) and r.flat(player.global_position, e.home_position) <= e.leash_radius):
			unseen.append("%d:%.3f" % [k, d])
	r.note("after arrival: CHASING on tick +%d; she is %.3f m from it" % [chased, r.flat(e.global_position, player.global_position)])
	r.check("R7", "A5", "home, it ignores her for 0.6 s: IDLE on ticks +1..+%d and CHASING on +%d or +%d (measured +%d)" % [REARM_TICKS - 1, REARM_TICKS, REARM_TICKS + 1, chased],
		not_idle_early.is_empty() and chased >= REARM_TICKS and chased <= REARM_TICKS + 1, "not IDLE %s" % str(not_idle_early))
	r.check("R7", "A5f", "fixture: on every tick after arrival until it chased she was seen (within 10 m, clear sight, inside the ring)",
		unseen.is_empty(), "unseen %s" % str(unseen))

	var patrols := get_nodes_in_group("patrols").filter(func(p): return is_instance_valid(p) and p.game == game)
	r.check("PRE", "P12", "no threat patrol entered during the test (threat %.2f)" % game.threat.value, patrols.is_empty())
	quit(await r.finish())
