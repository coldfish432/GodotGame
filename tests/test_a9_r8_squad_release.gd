extends SceneTree
## A9 rule R8, squad disengage, plus R3's second half (CHANGE-BRIEF.md
## "Observable rules", r2 (1), r5); plan step 5 (agent, 2026-12-12).
## Scenario S2: a guard post with its squad on the mine's first floor at
## seed 1729.
##
##   ./scripts/run-test.sh test_a9_r8_squad_release.gd 60 600
##
## R8 (entities/guard_post.gd:42-48, 59-62; entities/enemy.gd:692-720): a
## guard holds her while the post is active and she is within 12 m of it
## (_holds, :704-706); otherwise its aggro drains (15 a second inside the post's
## 14 m ring, (30 + 5 * out) a second outside it). When one guard's aggro
## empties, _reset calls GuardPost.release: the post goes inactive, starts a
## 0.8 s cooldown and every guard turns RETURNING on that tick. Her hit on a
## guard feeds hit_aggro() to every CHASING guard of the squad (:716-720).
## R3, second half (the user's decision): while any guard is RETURNING or
## re-arming, the post does not trigger (guard_post.gd:47-48), so her walking
## back inside 7 m wakes no guard and leaves the post inactive.
##
## How the test drives it (no decision function is called; nothing writes
## state, aggro, home_position, _rearm_timer, facing or GuardPost.active; she
## is invulnerable, r2 Q4):
##  - Post and guards as in R3 (GameManager._spawn_guard_post at the buff
##    position, seeded stations), with an approach bearing no guard's cone
##    covers from 5.5 m to 13.5 m (a 5 deg margin), so no cone wakes a guard
##    by accident on her way in, at her 13 m stand or on her way back.
##  - She is PLACED 12 m out and walks in by a real click 5 m from the post:
##    the post wakes the squad (R3's first half). She then walks out by a real
##    click to 13 m (between the 12 m hold and the 14 m ring).
##  - Unheld, every guard drains. Once every guard's aggro leaves room for a
##    hit (<= 100 - 35 - 5 = 60, the cap at 100 would hide more), she
##    click-attacks the nearest guard; after the first landed hit she clicks
##    the ground at her stand, which drops the lock.
##  - After the release she walks back in by a real click 5 m from the post.
##
## The per-tick aggro model (used by A2 and A3), derived from the code:
##  - A guard updates its aggro only on a tick it is not frozen: hitstop above
##    0 (entities/enemy.gd:556-558; her landed swing sets 0.03 or 0.05 s,
##    entities/player.gd:1041, 1051) or stun above 0 (:562-565) returns before
##    _tick_aggro. Frozen: hitstop or stun above 0 before the tick, or hitstop
##    above 0 after it but no longer the full 0.03 / 0.05 (the guard ticked
##    after her hit this frame, frozen; brief r5).
##  - Unfrozen: out = max(her, the guard) distance to the post - 14. The
##    guard's position is the previous sample's (_tick_aggro runs before it
##    moves); hers is this tick's, because her node ticks before the guards in
##    the frame (shown in the run: her swing freezes the guard on the same
##    tick, "hit_first true"; and a first run that used her previous position
##    was one tick early at the 12 m crossing, every value 0.25 ahead). out > 0: drop
##    (30 + 5 * out) / 60; else held (post active, she within 12 m): 100;
##    else drop 15 / 60.
##  - A hit on a guard adds 35 * clamp(1 - out_hit / 10, 0, 1) (that guard's
##    hit_aggro) to every guard CHASING before the tick, capped at 100. When
##    the hit guard's hitstop shows it ticked after the hit, the feed came
##    before every guard's drain (min(100, a + hit) - drop); otherwise after
##    it (min(100, a - drop + hit)).

const Rig = preload("res://tests/a9_rig.gd")
const START := 12.0
const WALK_IN := 5.0
const STAND := 13.0
const CONE_MARGIN := 5.0
## Room for a readable hit: 100 - AGGRO_HIT - 5.
const HIT_ROOM := Enemy.AGGRO_MAX - Enemy.AGGRO_HIT - 5.0
## The drain phase: from 100 at 0.25 a tick a guard empties in 400 ticks
## (R6); with one hit of up to 35 that is at most 400 + 35 / 0.25 = 540 ticks
## after she crosses 12 m, plus her walk out; 1200 is a cap, not a window.
const DRAIN_CAP := 1200
## After the release: rearm 0.6 s = 36 ticks (enemy.gd:601, :573) after a
## guard is home, cooldown 0.8 s = 48 ticks (guard_post.gd:61, :37) after the
## release. Cap for the return and re-trigger: 600 ticks.
const REARM_TICKS := 36
const COOLDOWN_TICKS := 48
const AFTER_CAP := 600

var r
var game: GameManager
var player: Player
var post: GuardPost
var guards: Array = []
var centre := Vector3.ZERO

func _initialize() -> void: call_deferred("run")

func states() -> String:
	return str(guards.map(func(g): return Enemy.State.keys()[g.state] if is_instance_valid(g) else "freed"))

func idle_guard_of(g: Enemy, p: GuardPost) -> bool:
	var prof := g.attack_profile
	return (g.behavior == Enemy.Behavior.GUARD and g.state == Enemy.State.IDLE and g.guard_post == p
		and not prof.get("neutral", false) and not prof.get("alarm", false) and not prof.get("roadblock", false))

func cone_free(anchor: Vector3, b: Vector3, list: Array, r0: float, r1: float) -> bool:
	var d := r1
	while d >= r0 - 0.001:
		var p: Vector3 = r.walkable(anchor + b * d)
		for g in list:
			if r.cone_could_see(g, p, CONE_MARGIN): return false
		d -= 0.25
	return true

func guard_snap(g: Enemy) -> Dictionary:
	return {"state": g.state, "aggro": g.aggro, "pos": g.global_position, "hs": g.hitstop_remaining, "stun": g.stun_timer, "hp": g.health, "rearm": g._rearm_timer}

func snap() -> Dictionary:
	return {"her": player.global_position, "active": post.active, "g": guards.map(func(g): return guard_snap(g))}

func full_stop(hs: float) -> bool:
	return is_equal_approx(hs, 0.03) or is_equal_approx(hs, 0.05)

func frozen(before: Dictionary, after: Dictionary) -> bool:
	return float(before.hs) > 0.0 or float(before.stun) > 0.0 or (float(after.hs) > 0.0 and not full_stop(float(after.hs)))

func out_of(her: Vector3, at: Vector3) -> float:
	return maxf(r.flat(her, centre), r.flat(at, centre)) - post.leash_radius

## One tick of the model from `prev` to `cur` applied to aggro values `a`.
## Returns {"a": new values, "hit": total fed, "hit_first": bool, "frozen": [], "drop": []}.
func model(prev: Dictionary, cur: Dictionary, a: Array) -> Dictionary:
	var total := 0.0
	var hit_first := false
	var any_hit := false
	for i in range(guards.size()):
		if float(cur.g[i].hp) < float(prev.g[i].hp) and int(prev.g[i].state) == Enemy.State.CHASING:
			var out_h := out_of(cur.her, prev.g[i].pos)
			total += Enemy.AGGRO_HIT * clampf(1.0 - out_h / Enemy.AGGRO_HIT_FADE, 0.0, 1.0)
			if not any_hit: hit_first = float(cur.g[i].hs) > 0.0 and not full_stop(float(cur.g[i].hs))
			any_hit = true
	var next: Array = []
	var froz: Array = []
	var drops: Array = []
	for i in range(guards.size()):
		var v: float = a[i]
		var fz := frozen(prev.g[i], cur.g[i])
		froz.append(fz)
		if int(prev.g[i].state) != Enemy.State.CHASING:
			next.append(v)
			drops.append(0.0)
			continue
		var drop := 0.0
		var held := false
		if not fz:
			var out := out_of(cur.her, prev.g[i].pos)
			if out > 0.0: drop = (Enemy.AGGRO_LEASH_DECAY + Enemy.AGGRO_LEASH_PER_M * out) / 60.0
			elif bool(prev.active) and r.flat(cur.her, centre) <= post.release_radius: held = true
			else: drop = Enemy.AGGRO_DECAY / 60.0
		drops.append(drop)
		if held: v = Enemy.AGGRO_MAX
		elif any_hit and hit_first: v = minf(Enemy.AGGRO_MAX, v + total) - drop
		elif any_hit: v = minf(Enemy.AGGRO_MAX, v - drop + total)
		else: v = v - drop
		if held and any_hit: v = Enemy.AGGRO_MAX
		next.append(v)
	return {"a": next, "hit": total, "hit_first": hit_first, "any_hit": any_hit, "frozen": froz, "drop": drops}

## A ground click near her stand that no guard covers; true when one landed
## (one step taken), false when none could be clicked (no step taken).
func click_stand(b: Vector3) -> bool:
	for ang in [0.0, 6.0, -6.0, 12.0, -12.0]:
		for rad in [STAND, STAND - 0.4, STAND + 0.4]:
			var p: Vector3 = centre + b.rotated(Vector3.UP, deg_to_rad(ang)) * rad
			p.y = game.ground_y(p)
			if await r.click_ground(p): return true
	return false

func run() -> void:
	r = Rig.new(self)
	var booted: bool = await r.boot("mine")
	if not booted:
		quit(await r.finish())
		return
	game = r.game
	player = game.player

	# ---- S2 as in R3; the cone-free line reaches her 13 m stand ---------------
	var anchors: Array[Vector3] = [game.world_map.buff_position]
	for p in game.world_map.cache_positions: anchors.append(p)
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
			for k in range(48):
				var b := Vector3(cos(TAU * k / 48.0), 0.0, sin(TAU * k / 48.0))
				if not r.open_line(cand.global_position, b, WALK_IN, STAND + 0.5): continue
				if not cone_free(cand.global_position, b, cand.guards, WALK_IN + 0.5, STAND + 0.5): continue
				pick = b
				break
		if pick != Vector3.ZERO:
			post = cand
			centre = cand.global_position
			bearing = pick
			used = i
			break
		game._clear_field()
		r.fixture("game._clear_field(): anchor %d rejected (no cone-free approach)" % i)
		await r.step(2)
	r.note("anchor index %d; post (%.3f, %.3f); approach bearing (%.4f, %.4f)" % [used, centre.x, centre.z, bearing.x, bearing.z])
	if not r.check("PRE", "P9", "found a post with 2 guards and a line from %.1f to %.1f m no guard's cone covers" % [WALK_IN + 0.5, STAND + 0.5], post != null):
		quit(await r.finish())
		return
	guards = post.guards.duplicate()
	for g in guards:
		r.note("guard %s station (%.3f, %.3f), %.3f m from the post, facing (%.4f, %.4f), health %.1f" % [g.enemy_type, g.home_position.x, g.home_position.z,
			r.flat(g.home_position, centre), g.facing_dir().x, g.facing_dir().z, g.max_health])
	r.check("PRE", "P10", "both guards are GUARD, IDLE, of this post, not neutral, sentinels or roadblocks; the post is inactive; radii 7 / 12 / 14",
		not post.active and guards.all(func(g): return idle_guard_of(g, post)) and is_equal_approx(post.trigger_radius, 7.0)
		and is_equal_approx(post.release_radius, 12.0) and is_equal_approx(post.leash_radius, 14.0), states())

	# ---- wake the squad as in R3 -------------------------------------------------
	r.place(centre + bearing * START, "12 m from the post, outside every guard's cone")
	# 30 ticks, as R3 waits: the camera follows her there before the click.
	await r.step(30)
	var target: Vector3 = centre + bearing * WALK_IN
	target.y = game.ground_y(target)
	var clicked: bool = await r.click_ground(target)
	var woke := -1
	var t0: int = r.tick()
	for i in range(300):
		await r.step()
		if post.active and guards.all(func(g): return g.state == Enemy.State.CHASING):
			woke = r.tick() - t0
			break
	if not r.check("R8", "F1", "fixture: walking in by a real click wakes the post and both guards (tick %d, %.3f m)" % [woke, r.flat(player.global_position, centre)],
		clicked and woke >= 0, states()):
		quit(await r.finish())
		return

	# ---- out to 13 m; drain; one hit; release ------------------------------------
	var out_clicked := false
	for i in range(30):
		if await click_stand(bearing):
			out_clicked = true
			break
		await r.step()
	if not r.check("R8", "F2", "fixture: a real click sends her out to her %.0f m stand" % STAND, out_clicked):
		quit(await r.finish())
		return
	t0 = r.tick()
	var prev := snap()
	var sim: Array = prev.g.map(func(s): return float(s.aggro))
	var predicted := -1
	var last_full := -1
	var released := -1
	var crossed := -1
	var attack_clicked := -1
	var stop_clicked := -1
	var first_hit := -1
	var hit_rows: Array = []
	var hit_ok := false
	var hit_ticks: Array = []
	var stand_bad: Array = []
	var trail: Array = []
	for i in range(DRAIN_CAP):
		# One tick per iteration: through a click helper or a plain step.
		var stepped := false
		if first_hit < 0 and attack_clicked < 0 and crossed >= 0 and guards.all(func(g): return g.aggro <= HIT_ROOM):
			var near: Enemy = null
			for g in guards:
				if near == null or r.flat(g.global_position, player.global_position) < r.flat(near.global_position, player.global_position): near = g
			if r.flat(near.global_position, player.global_position) <= player.weapon_range() * 0.9:
				if await r.click_enemy(near):
					attack_clicked = r.tick() - t0
					stepped = true
		elif first_hit >= 0 and stop_clicked < 0:
			if await click_stand(bearing):
				stop_clicked = r.tick() - t0
				stepped = true
		if not stepped: await r.step()
		var t: int = r.tick() - t0
		var her_d: float = r.flat(player.global_position, centre)
		var cur := snap()
		var m := model(prev, cur, sim)
		sim = m.a
		if predicted < 0:
			for k in range(guards.size()):
				if int(prev.g[k].state) == Enemy.State.CHASING and float(sim[k]) <= 0.0: predicted = t
		if m.any_hit:
			hit_ticks.append(t)
			if first_hit < 0:
				first_hit = t
				# A3: the same model, one tick, from the real values before it.
				var one := model(prev, cur, prev.g.map(func(s): return float(s.aggro)))
				hit_ok = true
				for k in range(guards.size()):
					if int(prev.g[k].state) != Enemy.State.CHASING: continue
					var want: float = one.a[k]
					var got := float(cur.g[k].aggro)
					hit_rows.append("guard %d: %.3f -> %.3f, want %.3f (fed %.3f, drop %.4f, frozen %s)" % [k, float(prev.g[k].aggro), got, want, one.hit, one.drop[k], str(one.frozen[k])])
					if absf(got - want) > 0.5: hit_ok = false
				r.note("first hit at tick %d: hit_first %s; hitstop before/after %s; stun before %s" % [t, str(one.hit_first),
					str(range(guards.size()).map(func(k): return "%.4f/%.4f" % [prev.g[k].hs, cur.g[k].hs])), str(prev.g.map(func(s): return "%.3f" % s.stun))])
		if crossed < 0 and her_d > post.release_radius: crossed = t
		if guards.all(func(g): return g.aggro == Enemy.AGGRO_MAX): last_full = t
		if crossed >= 0 and released < 0 and (her_d <= post.release_radius or her_d > post.leash_radius): stand_bad.append("%d:%.3f" % [t, her_d])
		if t % 60 == 0: trail.append("%d:%.2f m:%s:model %s:%s" % [t, her_d, str(guards.map(func(g): return "%.2f" % g.aggro)), str(sim.map(func(v): return "%.2f" % v)), states()])
		if guards.any(func(g): return g.state == Enemy.State.RETURNING):
			released = t
			break
		prev = cur
	r.note("drain trail (tick:her distance to the post:aggro:states): %s" % str(trail))
	r.note("drain: crossed 12 m at tick %d; last tick all at 100 = %d; attack click %d, first hit %d, stop click %d, hit ticks %s; released at tick %d, model predicted %d (without a hit: %d)" % [
		crossed, last_full, attack_clicked, first_hit, stop_clicked, str(hit_ticks), released, predicted, last_full + 400 if last_full >= 0 else -1])
	r.check("R8", "F3", "fixture: from crossing 12 m to the release she stands between the 12 m hold and the 14 m ring", crossed >= 0 and stand_bad.is_empty(), str(stand_bad.slice(0, 10)))
	r.check("R8", "A1", "on the first tick any guard is RETURNING, every guard is and the post is inactive (tick %d)" % released,
		released >= 0 and guards.all(func(g): return g.state == Enemy.State.RETURNING) and not post.active, "%s, active %s" % [states(), str(post.active)])
	r.check("R8", "A2", "the squad lets go on the tick the per-tick aggro model predicts +- 2 (predicted %d, measured %d)" % [predicted, released],
		released >= 0 and predicted >= 0 and absi(released - predicted) <= 2)
	r.check("R8", "A3", "her hit on one guard tops up every CHASING guard by hit_aggro, after that tick's drain where the guard updated (+- 0.5)",
		first_hit >= 0 and hit_ok and not hit_rows.is_empty(), str(hit_rows))

	# ---- back inside 7 m while the squad returns / re-arms ----------------------
	t0 = r.tick()
	var back_clicked := -1
	var arrivals: Array = guards.map(func(g): return -1)
	var first_inside := -1
	var triggered := -1
	var a4_bad: Array = []
	var a4_ticks := 0
	var a4_returning_ticks := 0
	var cone_seen: Array = []
	for i in range(AFTER_CAP):
		var stepped := false
		if back_clicked < 0:
			var aim: Vector3 = centre + bearing * WALK_IN
			aim.y = game.ground_y(aim)
			if await r.click_ground(aim):
				back_clicked = r.tick() - t0
				stepped = true
		if not stepped: await r.step()
		var t: int = r.tick() - t0
		var her_d: float = r.flat(player.global_position, centre)
		for k in range(guards.size()):
			var g: Enemy = guards[k]
			if int(arrivals[k]) < 0 and g.state == Enemy.State.IDLE: arrivals[k] = t
			if g.state == Enemy.State.IDLE and g._rearm_timer <= 0.0 and r.cone_could_see(g, player.global_position, CONE_MARGIN): cone_seen.append("%d:g%d" % [t, k])
		if first_inside < 0 and her_d <= post.trigger_radius: first_inside = t
		if post.active:
			triggered = t
			break
		var blocked: bool = guards.any(func(g): return g.state == Enemy.State.RETURNING or g._rearm_timer > 0)
		if her_d <= post.trigger_radius and blocked:
			a4_ticks += 1
			if guards.any(func(g): return g.state == Enemy.State.RETURNING): a4_returning_ticks += 1
			if guards.any(func(g): return g.state == Enemy.State.CHASING): a4_bad.append("%d:%s" % [t, states()])
	# Earliest re-trigger: the cooldown ends 48 ticks after the release (the
	# release tick is tick 0 here), each guard's rearm 36 ticks after it is home,
	# and she must be inside 7 m. The post may read a guard's rearm before or
	# after that guard's own tick in the frame, and the float sums may land
	# just above 0: hence +0..+2. The test asserts this tick, it does not wait
	# for it: it samples until the post goes active.
	var earliest := maxi(COOLDOWN_TICKS, first_inside)
	for k in range(guards.size()):
		earliest = maxi(earliest, int(arrivals[k]) + REARM_TICKS if int(arrivals[k]) >= 0 else 1 << 30)
	r.note("after the release: walk-back click tick %d; she first inside 7 m at tick %d; guards home at ticks %s; post active at tick %d; earliest predicted %d; ticks inside 7 m while blocked %d (with a guard RETURNING %d)" % [
		back_clicked, first_inside, str(arrivals), triggered, earliest, a4_ticks, a4_returning_ticks])
	r.check("R8", "F4", "fixture: no IDLE, re-armed guard's view cone could see her after the release (no cone decides A4 or A5)", cone_seen.is_empty(), str(cone_seen.slice(0, 10)))
	r.check("R3", "A4", "while a guard is RETURNING or re-arming, her walking back inside 7 m wakes no guard and the post stays inactive (%d such ticks, %d with a guard RETURNING)" % [a4_ticks, a4_returning_ticks],
		a4_ticks > 0 and a4_returning_ticks > 0 and a4_bad.is_empty() and (triggered < 0 or triggered >= earliest), str(a4_bad.slice(0, 10)))
	r.check("R3", "A5", "positive control: after the rearm (36 ticks) and the cooldown (48 ticks) the post triggers again on the earliest tick +0..+2 (earliest %d, measured %d)" % [earliest, triggered],
		triggered >= 0 and triggered >= earliest and triggered <= earliest + 2, states())

	var patrols := get_nodes_in_group("patrols").filter(func(p): return is_instance_valid(p) and p.game == game)
	r.check("PRE", "P12", "no threat patrol entered during the test (threat %.2f)" % game.threat.value, patrols.is_empty())
	quit(await r.finish())
