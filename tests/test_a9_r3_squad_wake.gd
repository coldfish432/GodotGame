extends SceneTree
## A9 rule R3, squad activation (CHANGE-BRIEF.md "Observable rules", evidence
## split, r2 (1), (4); plan step 2, agent, 2026-12-12). Scenario S2: a guard
## post with its squad on the mine's first floor at seed 1729.
##
##   ./scripts/run-test.sh test_a9_r3_squad_wake.gd 60 600
##
## R3: when the player comes within 7 m of a guard post (trigger_radius),
## every guard of that post switches to CHASING on the same tick
## (entities/guard_post.gd:18, 42-48, 65-68). The "no wake while returning"
## half of R3 is plan step 5's (test_a9_r8_squad_release.gd), not this test's.
##
## How the test drives it (no decision function is called; nothing writes
## state, aggro, home_position, _rearm_timer or GuardPost.active; no facing
## is set):
##  - The post and its two guards come from GameManager._spawn_guard_post at
##    the floor's buff position (as tests/test_guards.gd:124-127 does), the
##    guard stations from the seeded rng_floor. Guards face away from their
##    post (Enemy.configure_guard, enemy.gd:851) and have no all-round sense
##    (r2 (1)), so the only other thing that could wake them is a guard's view
##    cone. The approach bearing is chosen so that no guard's cone (by the
##    test's own geometry, with a 5 deg margin) covers any point of her walk
##    from 12.5 m to 5.5 m. Fallback (plan): if no such bearing exists at the
##    buff position, the floor's points of interest are tried in order.
##  - She is PLACED 12 m out between ticks, then walks in by a real left click
##    on the ground 5 m from the post.
##  - Positive control (F4): the post does trigger and wake every guard.

const Rig = preload("res://tests/a9_rig.gd")
const START := 12.0
const CLICK_AT := 5.0
const CONE_MARGIN := 5.0

var r

func _initialize() -> void: call_deferred("run")

func states(list: Array) -> String:
	return str(list.map(func(e): return Enemy.State.keys()[e.state] if is_instance_valid(e) else "freed"))

## R3's subject: an IDLE ordinary guard of `post` (read-only).
func idle_guard_of(g: Enemy, post: GuardPost) -> bool:
	var p := g.attack_profile
	return (g.behavior == Enemy.Behavior.GUARD and g.state == Enemy.State.IDLE and g.guard_post == post
		and not p.get("neutral", false) and not p.get("alarm", false) and not p.get("roadblock", false))

## True when no guard's cone could see any point of the walk from `r1` m in to `r0` m.
func cone_free(anchor: Vector3, b: Vector3, guards: Array, r0: float, r1: float) -> bool:
	var d := r1
	while d >= r0 - 0.001:
		var p: Vector3 = r.walkable(anchor + b * d)
		for g in guards:
			if r.cone_could_see(g, p, CONE_MARGIN): return false
		d -= 0.25
	return true

func run() -> void:
	r = Rig.new(self)
	var booted: bool = await r.boot("mine")
	if not booted:
		quit(await r.finish())
		return
	var game: GameManager = r.game
	var player: Player = game.player

	# ---- S2: the buff position first, then the points of interest ------------
	var anchors: Array[Vector3] = [game.world_map.buff_position]
	for p in game.world_map.cache_positions: anchors.append(p)
	var post: GuardPost = null
	var anchor := Vector3.ZERO
	var bearing := Vector3.ZERO
	var used := -1
	for i in range(anchors.size()):
		var at: Vector3 = anchors[i]
		at.y = 0.0
		r.place_away(at, 30.0, "away from candidate anchor %d while its post is spawned" % i)
		var cand := game._spawn_guard_post(at, "A9 test post", false, "thug", 2)
		r.fixture("spawned a guard post at anchor %d (%.3f, %.3f) via GameManager._spawn_guard_post, %d guards" % [i, cand.global_position.x, cand.global_position.z, cand.guards.size()])
		var pick := Vector3.ZERO
		if cand.guards.size() == 2:
			var centre := cand.global_position
			for k in range(48):
				var b := Vector3(cos(TAU * k / 48.0), 0.0, sin(TAU * k / 48.0))
				if not r.open_line(centre, b, CLICK_AT, START + 0.5): continue
				if not cone_free(centre, b, cand.guards, CLICK_AT + 0.5, START + 0.5): continue
				pick = b
				break
		if pick != Vector3.ZERO:
			post = cand
			anchor = cand.global_position
			bearing = pick
			used = i
			break
		game._clear_field()
		r.fixture("game._clear_field(): anchor %d rejected (no cone-free approach)" % i)
		await r.step(2)
	r.note("anchor: %s (index %d of %d); post (%.3f, %.3f); approach bearing (%.4f, %.4f)" % [
		"buff position" if used == 0 else "point of interest (fallback)", used, anchors.size(), anchor.x, anchor.z, bearing.x, bearing.z])
	if not r.check("PRE", "P9", "found a post with 2 guards and an approach no guard's cone covers", post != null):
		quit(await r.finish())
		return
	var guards: Array = post.guards.duplicate()
	for g in guards:
		r.note("guard %s at (%.3f, %.3f), %.3f m from the post, facing (%.4f, %.4f)" % [g.enemy_type, g.global_position.x, g.global_position.z,
			r.flat(g.global_position, anchor), g.facing_dir().x, g.facing_dir().z])
	r.check("PRE", "P10", "both guards are GUARD, IDLE, of this post, not neutral, sentinels or roadblocks; the post is inactive",
		not post.active and guards.all(func(g): return idle_guard_of(g, post)), states(guards))
	r.check("PRE", "P11", "trigger radius is 7 m", is_equal_approx(post.trigger_radius, 7.0), post.trigger_radius)

	# ---- 12 m out, then a real click 5 m from the post ------------------------
	r.place(anchor + bearing * START, "S2 start, 12 m from the post, outside every guard's cone")
	var quiet := true
	for i in range(30):
		await r.step()
		if post.active or not guards.all(func(g): return g.state == Enemy.State.IDLE): quiet = false
	var start_d: float = r.flat(player.global_position, anchor)
	r.check("R3", "F0", "fixture: at %.3f m from the post nobody wakes for 30 ticks" % start_d, quiet and start_d > 7.5, states(guards))

	var target: Vector3 = anchor + bearing * CLICK_AT
	target.y = game.ground_y(target)
	var t0: int = r.tick()
	var clicked: bool = await r.click_ground(target)
	if not r.check("R3", "F1", "fixture: the click is a walk on the ground (on screen, no hotbar, no enemy under it)", clicked):
		quit(await r.finish())
		return
	var samples: Array[Dictionary] = []
	var active_at := -1
	for i in range(300):
		await r.step()
		var s := {"t": r.tick() - t0, "d": r.flat(player.global_position, anchor), "active": post.active,
			"states": guards.map(func(g): return g.state)}
		samples.append(s)
		if active_at < 0 and post.active: active_at = int(s.t)
		if active_at >= 0 and int(s.t) - active_at >= 10: break
	var first_in := -1
	var d_first_in := -1.0
	var outside := 0
	var min_outside := INF
	var bad_outside: Array = []
	var on_trigger: Dictionary = {}
	for s in samples:
		if float(s.d) > 7.0:
			outside += 1
			min_outside = minf(min_outside, float(s.d))
			if bool(s.active) or not (s.states as Array).all(func(x): return x == Enemy.State.IDLE): bad_outside.append(s)
		elif first_in < 0:
			first_in = int(s.t)
			d_first_in = float(s.d)
		if int(s.t) == active_at: on_trigger = s
	var tail: Array = samples.filter(func(s): return int(s.t) >= first_in - 3 and int(s.t) <= first_in + 1).map(func(s): return "%d:%.3f:%s:%s" % [s.t, s.d, "active" if s.active else "inactive", str((s.states as Array).map(func(x): return Enemy.State.keys()[x]))])
	r.note("walk: %d ticks sampled; ticks after the click: first within 7 m %d (%.4f m), post active %d; around the crossing: %s" % [
		samples.size(), first_in, d_first_in, active_at, str(tail)])
	r.check("R3", "A1", "every tick with her beyond 7 m the post is inactive and every guard IDLE (%d ticks, nearest %.4f m)" % [outside, min_outside],
		outside > 0 and bad_outside.is_empty(), str(bad_outside.map(func(s): return "%d:%.3f" % [s.t, s.d])))
	r.check("R3", "A2", "the post triggers within one tick of her first being within 7 m (first within 7 m tick %d, post active tick %d)" % [first_in, active_at],
		first_in >= 0 and active_at >= 0 and active_at - first_in >= 0 and active_at - first_in <= 1, active_at - first_in)
	r.check("R3", "A3", "on that tick every guard is CHASING", not on_trigger.is_empty() and (on_trigger.states as Array).all(func(x): return x == Enemy.State.CHASING),
		str((on_trigger.get("states", []) as Array).map(func(x): return Enemy.State.keys()[x])))
	r.check("R3", "F4", "positive control: the post is active and its whole squad chasing at the end", post.active and guards.all(func(g): return g.state == Enemy.State.CHASING),
		states(guards))

	var patrols := get_nodes_in_group("patrols").filter(func(p): return is_instance_valid(p) and p.game == game)
	r.check("PRE", "P12", "no threat patrol entered during the test (threat %.2f)" % game.threat.value, patrols.is_empty())
	quit(await r.finish())
