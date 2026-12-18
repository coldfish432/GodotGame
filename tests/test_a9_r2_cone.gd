extends SceneTree
## A9 rule R2, activation by view cone and the alarm (CHANGE-BRIEF.md
## "Observable rules", evidence split; plan step 2, agent, 2026-12-12).
## Scenario S1-like: ordinary (NORMAL) "thug" enemies in open ground on the
## mine's first floor at seed 1729.
##
##   ./scripts/run-test.sh test_a9_r2_cone.gd 60 600
##
## R2: an IDLE enemy that has the player within 16 m and within +-30 deg of its
## facing, with line of sight, switches to CHASING on that tick, and so does
## every other IDLE ordinary enemy within 12 m of it (one hop). Outside the
## cone the 10 m sense of R1 still applies (entities/enemy.gd:482-484,
## 508-528, 582-583).
##
## How the test drives it (no decision function is called; nothing writes
## state, aggro, home_position or _rearm_timer; no facing is set):
##  - The watcher W is spawned by GameManager._spawn_enemy at a spot found by
##    a deterministic search; its facing comes from its position
##    (enemy.gd:495-498) and is only read (facing_dir()). The player's spots
##    are chosen along that facing: 14 m ahead, 14 m behind, 9.5 m behind.
##  - Neighbour A is spawned 8 m from W, neighbour B 15 m from W, both more
##    than 16 m from the player's spot ahead, so neither can see her itself.
##  - The player is PLACED between ticks (the brief's "at 14 m"): walking in
##    from farther would cross the cone's 16 m edge first. Every placement and
##    spawn prints a PLACED / FIXTURE line.
##  - Positive controls (F4): the cone case itself (W does react) and the
##    9.5 m-behind case (the sense still applies).

const Rig = preload("res://tests/a9_rig.gd")
const TYPE := "thug"
const AHEAD := 14.0
const NEAR_N := 8.0
const FAR_N := 15.0
const SENSE_BEHIND := 9.5

var r

func _initialize() -> void: call_deferred("run")

func states(list: Array) -> String:
	return str(list.map(func(e): return Enemy.State.keys()[e.state] if is_instance_valid(e) else "freed"))

## R2's subject: an IDLE ordinary enemy with a 10 m sense (read-only).
func ordinary_idle(e: Enemy) -> bool:
	var p := e.attack_profile
	return (e.behavior == Enemy.Behavior.NORMAL and e.state == Enemy.State.IDLE and is_equal_approx(e.perception_radius, 10.0)
		and not e.boss and not p.get("neutral", false) and not p.get("alarm", false) and not p.get("roadblock", false))

func run() -> void:
	r = Rig.new(self)
	var booted: bool = await r.boot("mine")
	if not booted:
		quit(await r.finish())
		return
	var game: GameManager = r.game
	var player: Player = game.player

	# ---- spot: the entry, then each open room, in the floor's order -----------
	var candidates: Array[Vector3] = [ContinuousWorldMap.ENTRY_POSITION]
	for c in game.world_map._open_circles: candidates.append(Vector3(c.x, 0.7, c.y))
	var w: Enemy = null
	var home := Vector3.ZERO
	var f := Vector3.ZERO
	var side := Vector3.ZERO
	var tried := 0
	for c in candidates:
		if tried >= 12: break
		var at: Vector3 = r.walkable(c)
		if not game.world_map._has_clearance(Vector2(at.x, at.z)): continue
		tried += 1
		r.place_away(at, 30.0, "away from the candidate spot while the watcher is spawned")
		var cand: Enemy = r.spawn_enemy(at, TYPE)
		var h: Vector3 = cand.home_position
		var facing := cand.facing_dir()
		var ok: bool = r.open_line(h, facing, 1.0, AHEAD + 1.0) and r.open_line(h, -facing, 1.0, AHEAD + 1.0)
		for p in [h + facing * AHEAD, h - facing * AHEAD, h - facing * SENSE_BEHIND]:
			if ok and not game.line_of_sight(h, p): ok = false
		var pick := Vector3.ZERO
		if ok:
			var her: Vector3 = h + facing * AHEAD
			for i in range(24):
				var d := Vector3(cos(TAU * i / 24.0), 0.0, sin(TAU * i / 24.0))
				var a_aim: Vector3 = h + d * NEAR_N
				var b_aim: Vector3 = h + d * FAR_N
				var fits := true
				for aim in [a_aim, b_aim]:
					if not game.world_map._has_clearance(Vector2(aim.x, aim.z)) or r.flat(r.walkable(aim), aim) > 0.3: fits = false
					elif r.flat(aim, her) < Enemy.VIEW_CONE_RANGE + 1.0: fits = false
				if fits:
					pick = d
					break
		if pick != Vector3.ZERO:
			w = cand
			home = h
			f = facing
			side = pick
			break
		r.remove_enemy(cand)
	r.note("spot: candidates tried %d; watcher home (%.3f, %.3f), facing (%.4f, %.4f); neighbours along (%.4f, %.4f)" % [
		tried, home.x, home.z, f.x, f.z, side.x, side.z])
	if not r.check("PRE", "P9", "found open ground %.0f m ahead of and behind the watcher's facing, with room for both neighbours" % (AHEAD + 1.0), w != null):
		quit(await r.finish())
		return
	var a: Enemy = r.spawn_enemy(home + side * NEAR_N, TYPE)
	var b: Enemy = r.spawn_enemy(home + side * FAR_N, TYPE)
	var ahead: Vector3 = r.walkable(home + f * AHEAD)
	r.note("neighbours: A %.3f m from W, B %.3f m from W; from her spot ahead: A %.3f m, B %.3f m" % [
		r.flat(a.global_position, w.global_position), r.flat(b.global_position, w.global_position), r.flat(a.global_position, ahead), r.flat(b.global_position, ahead)])
	var all := [w, a, b]
	r.check("PRE", "P10", "W, A and B are NORMAL, IDLE, radius 10 m, not neutral, not sentinels, roadblocks or bosses",
		all.all(ordinary_idle))
	r.check("PRE", "P11", "sight multipliers 1 and the player is not concealed at 14 m",
		all.all(func(e): return is_equal_approx(e._sight_mult(), 1.0)) and not player.families.concealed_from(AHEAD))
	r.check("R2", "F1", "fixture: A within 12 m of W, B beyond 12 m",
		r.flat(a.global_position, w.global_position) <= Enemy.VIEW_CONE_ALERT_RADIUS - 0.5 and r.flat(b.global_position, w.global_position) >= Enemy.VIEW_CONE_ALERT_RADIUS + 0.5,
		"A %.3f m, B %.3f m" % [r.flat(a.global_position, w.global_position), r.flat(b.global_position, w.global_position)])
	r.check("R2", "F2", "fixture: from her spot ahead neither A nor B can sense her (> 10 m) or see her in its cone (> 16 m or off its cone)",
		[a, b].all(func(e): return r.flat(e.global_position, ahead) > 10.0 and not r.cone_could_see(e, ahead, 5.0)))
	await r.step(30)
	r.check("R2", "F3", "fixture: with her away, W, A and B stay IDLE for 30 ticks", all.all(func(e): return e.state == Enemy.State.IDLE), states(all))

	# ---- A1-A3: 14 m ahead, inside the cone ------------------------------------
	var her: Vector3 = r.place(home + f * AHEAD, "14 m ahead of W along its facing (inside the cone, outside 10 m)")
	var d_w: float = r.flat(her, w.global_position)
	var ang: float = r.flat_angle(her - w.global_position, w.facing_dir())
	r.check("R2", "F4", "fixture: she is %.3f m from W, %.2f deg off its facing, in clear sight, home within 22 m" % [d_w, ang],
		d_w > 10.5 and d_w < Enemy.VIEW_CONE_RANGE and ang < Enemy.VIEW_CONE_HALF_ANGLE - 5.0 and game.line_of_sight(w.global_position, her)
		and r.flat(her, w.home_position) <= 22.0)
	await r.step()
	r.note("after 1 tick: W %s, A %s, B %s" % [Enemy.State.keys()[w.state], Enemy.State.keys()[a.state], Enemy.State.keys()[b.state]])
	r.check("R2", "A1", "W, which has her in its cone at %.3f m, is CHASING on the first tick (positive control F4)" % d_w, w.state == Enemy.State.CHASING)
	r.check("R2", "A2", "A, %.3f m from W, is CHASING on the same tick (the alarm)" % r.flat(a.global_position, w.global_position), a.state == Enemy.State.CHASING)
	var b_idle := b.state == Enemy.State.IDLE
	for i in range(10):
		await r.step()
		if b.state != Enemy.State.IDLE: b_idle = false
	r.check("R2", "A3", "B, %.3f m from W, stays IDLE on that tick and the next 10" % r.flat(b.global_position, w.global_position), b_idle, Enemy.State.keys()[b.state])

	# ---- A4-A5: the same watcher spot, her behind its back --------------------
	game._clear_field()
	r.fixture("game._clear_field(): W, A and B removed")
	r.place_away(home, 30.0, "away while the watcher is spawned again")
	await r.step(3)
	var w2: Enemy = r.spawn_enemy(home, TYPE)
	r.check("R2", "F5", "fixture: the watcher spawned again at the same home faces the same way",
		r.flat(w2.home_position, home) < 0.001 and r.flat_angle(w2.facing_dir(), f) < 0.01,
		"%.4f m, %.4f deg" % [r.flat(w2.home_position, home), r.flat_angle(w2.facing_dir(), f)])
	await r.step(3)
	her = r.place(home - f * AHEAD, "14 m behind W (the same distance, outside the cone)")
	d_w = r.flat(her, w2.global_position)
	ang = r.flat_angle(her - w2.global_position, w2.facing_dir())
	r.check("R2", "F6", "fixture: she is %.3f m from W, %.2f deg off its facing, in clear sight" % [d_w, ang],
		d_w > 10.5 and d_w < Enemy.VIEW_CONE_RANGE and ang > 150.0 and game.line_of_sight(w2.global_position, her))
	var back_idle := true
	for i in range(30):
		await r.step()
		if w2.state != Enemy.State.IDLE: back_idle = false
	r.check("R2", "A4", "with her the same 14 m behind its back it stays IDLE for 30 ticks", back_idle, Enemy.State.keys()[w2.state])
	her = r.place(home - f * SENSE_BEHIND, "9.5 m behind W (outside the cone, inside the 10 m sense)")
	d_w = r.flat(her, w2.global_position)
	r.check("R2", "F7", "fixture: she is %.3f m from W, behind it, in clear sight" % d_w,
		d_w <= 10.0 and r.flat_angle(her - w2.global_position, w2.facing_dir()) > 150.0 and game.line_of_sight(w2.global_position, her))
	await r.step()
	r.check("R2", "A5", "outside the cone the 10 m sense still applies: CHASING on the first tick (positive control F4)", w2.state == Enemy.State.CHASING,
		Enemy.State.keys()[w2.state])

	var patrols := get_nodes_in_group("patrols").filter(func(p): return is_instance_valid(p) and p.game == game)
	r.check("PRE", "P12", "no threat patrol entered during the test (threat %.2f)" % game.threat.value, patrols.is_empty())
	quit(await r.finish())
