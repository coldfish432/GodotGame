extends SceneTree
## A9 rule R6, aggro drains when unseen (CHANGE-BRIEF.md "Observable rules");
## plan step 4 (agent, 2026-12-12). Scenario S1: a lone ordinary (NORMAL)
## enemy in open ground on the mine's first floor at seed 1729.
##
##   ./scripts/run-test.sh test_a9_r6_drain.gd 60 600
##
## R6 (entities/enemy.gd:63-70, 692-714): unseen inside its 22 m ring, aggro
## falls 15 a second, so from full it gives up after 100/15 s; with her or it
## outside the ring by `out` m, it falls (30 + 5 * out) a second; a hit by her
## adds 35 * clamp(1 - out / 10, 0, 1). At aggro <= 0 it turns RETURNING on the
## same tick (_tick_aggro -> _reset -> begin_return).
##
## How the test drives it (no decision function is called; nothing writes
## state, aggro, home_position or _rearm_timer; she is invulnerable, r2 Q4):
##  Part A (inside the ring, unseen): a thug at the R1 spot (a9_rig.find_spot,
##   a bearing 60 deg or more off its facing). She is PLACED 7 m out in clear
##   sight; it wakes by its 10 m sense. On that tick an enclosure of four
##   sight-only walls (brief r3 (b); not in the navmesh) is built round her, so
##   it paths to her but stops at the face: _step_toward refuses a step whose
##   line of sight is blocked (enemy.gd:914-922, brief r2 (2)).
##  Part B (outside the ring): a fresh thug at the same home; she wakes it the
##   same way and, on its first CHASING tick, is PLACED 24 m from its home.
##  Part C (a hit outside the ring, conditional): a fresh thug; she leads it
##   out by real clicks, 3 m at a time, staying in its sight, until she stands
##   just outside its ring with it beside her, then she click-attacks it. If no
##   hit lands, C prints why and is skipped (it is not counted as a pass).
##
## Every per-tick expectation is computed from the rule and from positions the
## run samples; ticks are printed relative to each part's start.

const Rig = preload("res://tests/a9_rig.gd")
const TYPE := "thug"
const MIN_OFF_FACING := 60.0
const WAKE_AT := 7.0
## The enclosure: walls 1.5 m from her on each side, 0.4 m thick.
const BOX_HALF := 1.5
const BOX_THICK := 0.4
## Part A's give-up: 100 / (15 / 60) = 400 ticks from the last tick at 100
## (AGGRO_MAX / AGGRO_DECAY * 60, the brief's 6.67 s); +-2 for the float sum.
const GIVE_UP_TICKS := 400
## Sampled for at most this long: the 400 ticks and 100 more.
const A_MAX_TICKS := 500
## Part B: she stands 24 m from its home, out = 2 m, so it drains
## (30 + 5 * 2) / 60 = 0.667 a tick and gives up after about 150 ticks
## (predicted exactly from the sampled positions below); 300 is ample.
const B_OUT_AT := 24.0
const B_MAX_TICKS := 300
## Part C: she stops 22.6 m from its home (out 0.6 m), each lead step 3 m.
const C_STOP_AT := 22.6
const C_STEP := 3.0

var r
var game: GameManager
var player: Player

func _initialize() -> void: call_deferred("run")

## Drop per tick by R6 for her and the enemy where the samples put them.
func expected_drop(her: Vector3, it: Vector3, home: Vector3, ring: float) -> float:
	var out: float = maxf(r.flat(her, home), r.flat(it, home)) - ring
	return (Enemy.AGGRO_LEASH_DECAY + Enemy.AGGRO_LEASH_PER_M * out) / 60.0 if out > 0.0 else Enemy.AGGRO_DECAY / 60.0

func out_of(her: Vector3, it: Vector3, home: Vector3, ring: float) -> float:
	return maxf(r.flat(her, home), r.flat(it, home)) - ring

## Places her `WAKE_AT` m out along `b` and waits for the enemy to chase.
## Returns the tick count it took, or -1.
func wake(e: Enemy, home: Vector3, b: Vector3) -> int:
	r.place(home + b * WAKE_AT, "%.0f m out in clear sight, to wake it" % WAKE_AT)
	var t0: int = r.tick()
	for i in range(30):
		await r.step()
		if e.state == Enemy.State.CHASING: return r.tick() - t0
	return -1

func run() -> void:
	r = Rig.new(self)
	var booted: bool = await r.boot("mine")
	if not booted:
		quit(await r.finish())
		return
	game = r.game
	player = game.player

	# A 24 m open line from home, in sight at the distances she stands or walks.
	var spot: Dictionary = r.find_spot(TYPE, MIN_OFF_FACING, B_OUT_AT, [WAKE_AT, 10.0, 14.0, 18.0, C_STOP_AT])
	var e: Enemy = spot.enemy
	var home: Vector3 = spot.home
	var b: Vector3 = spot.bearing
	r.note("spot: candidates tried %d; home (%.3f, %.3f); bearing (%.4f, %.4f), %.1f deg off its facing" % [
		spot.tried, home.x, home.z, b.x, b.z, r.flat_angle(b, e.facing_dir()) if e != null else -1.0])
	if not r.check("PRE", "P9", "found open ground with a clear %.0f m line at least %.0f deg off the enemy's facing" % [B_OUT_AT, MIN_OFF_FACING], e != null):
		quit(await r.finish())
		return
	r.check("PRE", "P10", "the enemy is NORMAL, IDLE, radius 10 m, leash 22 m, not neutral, sight multiplier 1",
		e.behavior == Enemy.Behavior.NORMAL and e.state == Enemy.State.IDLE and is_equal_approx(e.perception_radius, 10.0)
		and is_equal_approx(e.leash_radius, 22.0) and not e.attack_profile.get("neutral", false) and is_equal_approx(e._sight_mult(), 1.0))
	var ring: float = e.leash_radius

	# ==== Part A: unseen inside the ring ========================================
	var woke: int = await wake(e, home, b)
	if not r.check("R6", "F4a", "positive control: placed %.0f m out in sight, it is CHASING (tick %d)" % [WAKE_AT, woke], woke >= 1):
		quit(await r.finish())
		return
	var her_at: Vector3 = player.global_position
	var walls: Array[StaticBody3D] = r.add_enclosure(her_at, BOX_HALF, BOX_THICK)
	var t0: int = r.tick()
	var last_full := 0  # the CHASING tick itself had aggro 100
	var returned := -1
	var prev: float = e.aggro
	var bad_drop: Array = []
	var drops := 0
	var outside_ring: Array = []
	var seen_after: Array = []
	var trail: Array = []
	for i in range(A_MAX_TICKS):
		await r.step()
		var t: int = r.tick() - t0
		var a: float = e.aggro
		if e.state == Enemy.State.RETURNING:
			returned = t
			break
		if a == Enemy.AGGRO_MAX:
			last_full = t
		else:
			drops += 1
			if absf((prev - a) - Enemy.AGGRO_DECAY / 60.0) > 1e-6: bad_drop.append("%d:%.9f" % [t, prev - a])
			if game.line_of_sight(e.global_position, player.global_position): seen_after.append(t)
		if r.flat(player.global_position, home) > ring or r.flat(e.global_position, home) > ring: outside_ring.append(t)
		prev = a
		if t % 60 == 0: trail.append("%d:%.3f:%.2f m" % [t, a, r.flat(e.global_position, player.global_position)])
	r.note("part A trail (tick:aggro:distance): %s" % str(trail))
	r.note("part A: last tick at 100 = %d, first RETURNING tick = %d, %d ticks between; %d draining ticks; she is %.3f m from home, it %.3f m" % [
		last_full, returned, returned - last_full, drops, r.flat(player.global_position, home), r.flat(e.global_position, home)])
	r.check("R6", "A1", "unseen inside its ring it gives up %d +- 2 ticks after the last tick at 100 (100 / (15 / 60)); measured %d" % [GIVE_UP_TICKS, returned - last_full],
		returned >= 0 and absi((returned - last_full) - GIVE_UP_TICKS) <= 2)
	r.check("R6", "A2", "on every draining tick aggro falls by 15 / 60 = 0.25 (+- 1e-6)", drops > 0 and bad_drop.is_empty(),
		"%d draining ticks; off: %s" % [drops, str(bad_drop.slice(0, 10))])
	r.check("R6", "A3", "fixture: both stay inside the 22 m ring and the walls keep her out of its sight on every draining tick",
		outside_ring.is_empty() and seen_after.is_empty(), "outside %s, seen %s" % [str(outside_ring.slice(0, 10)), str(seen_after.slice(0, 10))])
	for w in walls: r.remove_wall(w)

	# ==== Part B: outside the ring ==============================================
	game._clear_field()
	r.fixture("game._clear_field(): part A's enemy removed")
	r.place(home + b * 40.0, "away while the part B enemy is spawned")
	await r.step(3)
	e = r.spawn_enemy(home, TYPE)
	home = e.home_position
	woke = await wake(e, home, b)
	if not r.check("R6", "F4b", "positive control: placed %.0f m out in sight, the part B enemy is CHASING (tick %d)" % [WAKE_AT, woke], woke >= 1):
		quit(await r.finish())
		return
	var aim: Vector3 = home + b * B_OUT_AT
	var placed: Vector3 = r.place(aim, "%.0f m from its home, outside its 22 m ring" % B_OUT_AT)
	var aim_err: float = r.flat(placed, aim)
	r.check("R6", "F5", "fixture: she stands %.3f m from its home (aim error %.3f m < 0.2 m)" % [r.flat(placed, home), aim_err], aim_err < 0.2)
	t0 = r.tick()
	var b_prev_a: float = e.aggro
	var b_prev_her: Vector3 = player.global_position
	var b_prev_e: Vector3 = e.global_position
	var b_last_full := 0
	var b_returned := -1
	var b_bad: Array = []
	var b_drops := 0
	var b_not_out: Array = []
	var predicted := -1
	var sim: float = e.aggro
	var b_trail: Array = []
	for i in range(B_MAX_TICKS):
		await r.step()
		var t: int = r.tick() - t0
		var a: float = e.aggro
		# The rule's drop for this tick, from where both stood when it decided
		# (the previous sample: _tick_aggro runs before it moves).
		var want: float = expected_drop(b_prev_her, b_prev_e, home, ring)
		if out_of(b_prev_her, b_prev_e, home, ring) <= 0.0: b_not_out.append(t)
		if predicted < 0:
			sim -= want
			if sim <= 0.0: predicted = t
		if e.state == Enemy.State.RETURNING:
			b_returned = t
			break
		if a == Enemy.AGGRO_MAX: b_last_full = t
		else:
			b_drops += 1
			if absf((b_prev_a - a) - want) > 1e-3: b_bad.append("%d:%.6f/%.6f" % [t, b_prev_a - a, want])
		if t % 30 == 0: b_trail.append("%d:%.3f:out %.3f" % [t, a, out_of(player.global_position, e.global_position, home, ring)])
		b_prev_a = a
		b_prev_her = player.global_position
		b_prev_e = e.global_position
	var moved: float = r.flat(player.global_position, placed)
	r.note("part B trail (tick:aggro:out): %s" % str(b_trail))
	r.note("part B: last tick at 100 = %d, first RETURNING tick = %d, predicted %d; %d draining ticks; she moved %.4f m" % [
		b_last_full, b_returned, predicted, b_drops, moved])
	r.check("R6", "B1", "outside the ring every tick's drop is (30 + 5 * out) / 60 (+- 1e-3), out from the sampled positions", b_drops > 0 and b_bad.is_empty(),
		"%d draining ticks; off: %s" % [b_drops, str(b_bad.slice(0, 10))])
	r.check("R6", "B2", "it turns RETURNING on the predicted tick +- 2 (predicted %d, measured %d)" % [predicted, b_returned],
		b_returned >= 0 and predicted >= 0 and absi(b_returned - predicted) <= 2)
	r.check("R6", "B3", "fixture: she stayed put (moved %.4f m < 0.05 m) and was outside the ring on every tick" % moved,
		moved < 0.05 and b_not_out.is_empty(), "not out %s" % str(b_not_out.slice(0, 10)))

	# ==== Part C (conditional): a hit outside the ring ==========================
	await part_c(home, b, ring)

	var patrols := get_nodes_in_group("patrols").filter(func(p): return is_instance_valid(p) and p.game == game)
	r.check("PRE", "P12", "no threat patrol entered during the test (threat %.2f)" % game.threat.value, patrols.is_empty())
	quit(await r.finish())

func skip_c(why: String) -> void:
	print("SKIPPED R6 C (not counted as a pass): %s" % why)

func part_c(home_spot: Vector3, b: Vector3, ring: float) -> void:
	game._clear_field()
	r.fixture("game._clear_field(): part B's enemy removed")
	r.place(home_spot + b * 40.0, "away while the part C enemy is spawned")
	await r.step(3)
	var e: Enemy = r.spawn_enemy(home_spot, TYPE)
	var home: Vector3 = e.home_position
	var woke: int = await wake(e, home, b)
	if woke < 1:
		skip_c("the part C enemy did not wake")
		return
	# Lead it out: each time it is within 2.6 m of her (it closes to its reach
	# less 0.3 m, 2.1 m, enemy.gd:618) and she is not walking, she clicks the
	# ground C_STEP m further out, until she stands C_STOP_AT m from its home.
	var t0: int = r.tick()
	var lead: Array = []
	var beside := false
	for i in range(1200):
		await r.step()
		if e.state != Enemy.State.CHASING:
			skip_c("it stopped chasing while she led it out (state %s, aggro %.2f, tick %d)" % [Enemy.State.keys()[e.state], e.aggro, r.tick() - t0])
			return
		var her_d: float = r.flat(player.global_position, home)
		var gap: float = r.flat(player.global_position, e.global_position)
		if player._has_move_target: continue
		if her_d >= C_STOP_AT - 0.2:
			if gap <= player.weapon_range() * 0.9:
				beside = true
				break
			continue
		if gap <= 2.6:
			var to: float = minf(her_d + C_STEP, C_STOP_AT)
			var point: Vector3 = home + b * to
			point.y = game.ground_y(point)
			if await r.click_ground(point): lead.append("%d:%.1f m" % [r.tick() - t0, to])
	r.note("part C lead clicks (tick:to): %s; she is %.3f m from its home, it %.3f m from her, aggro %.3f" % [
		str(lead), r.flat(player.global_position, home), r.flat(player.global_position, e.global_position), e.aggro])
	if not beside:
		skip_c("she did not get it beside her outside the ring within 1200 ticks")
		return
	# Aggro is capped at 100 (feed_aggro, enemy.gd:720), so a hit is readable
	# only while aggro <= 100 - (the hit) - (a margin of 5): the rule's own
	# numbers, read from where the two stand now. Outside the ring it drains
	# (30 + 5 * out) / 60 a tick, so she waits for that before she swings.
	var waited := 0
	while waited < 180 and e.state == Enemy.State.CHASING:
		var room: float = Enemy.AGGRO_HIT * clampf(1.0 - out_of(player.global_position, e.global_position, home, ring) / Enemy.AGGRO_HIT_FADE, 0.0, 1.0)
		if e.aggro <= Enemy.AGGRO_MAX - room - 5.0: break
		await r.step()
		waited += 1
	r.note("part C: waited %d ticks for aggro to leave room for the hit: aggro %.3f, it %.3f m from her, she %.3f m from its home" % [
		waited, e.aggro, r.flat(player.global_position, e.global_position), r.flat(player.global_position, home)])
	if e.state != Enemy.State.CHASING:
		skip_c("it stopped chasing before she could swing (state %s)" % Enemy.State.keys()[e.state])
		return
	var pre_a: float = e.aggro
	var pre_her: Vector3 = player.global_position
	var pre_e: Vector3 = e.global_position
	var pre_h: float = e.health
	var pre_hs: float = e.hitstop_remaining
	var clicked: bool = await r.click_enemy(e)
	if not clicked:
		skip_c("no point up its figure picks it under the pointer")
		return
	# The click took one step; its tick is sampled as any other.
	var hit_at := -1
	var jump := 0.0
	var want_hit := 0.0
	var want_drop := 0.0
	var out := 0.0
	var a_before := pre_a
	var a_after := pre_a
	var capped := false
	var hs_before := 0.0
	var hs_after := 0.0
	var froze := false
	var applied_drop := 0.0
	t0 = r.tick()
	for i in range(180):
		if e.health < pre_h:
			hit_at = r.tick() - t0
			out = out_of(pre_her, pre_e, home, ring)
			want_hit = Enemy.AGGRO_HIT * clampf(1.0 - out / Enemy.AGGRO_HIT_FADE, 0.0, 1.0)
			want_drop = expected_drop(pre_her, pre_e, home, ring)
			hs_before = pre_hs
			hs_after = e.hitstop_remaining
			# Revised 2026-12-12 (user: "change it as recommended"). Her landed
			# swing sets the enemy's hitstop_remaining to 0.03 or 0.05 s
			# (entities/player.gd:1041, 1051), and while it is above 0 the
			# enemy's tick returns before _tick_aggro (entities/enemy.gd:556-558),
			# so on such a tick nothing drains. Whether this tick was one is read
			# from the run, read-only: the enemy entered the tick in hitstop
			# (hitstop_remaining > 0 before it), or the hit's hitstop was already
			# consumed by the enemy's tick this frame (after it, above 0 but no
			# longer the 0.03 or 0.05 the swing set: the enemy ticked after the
			# hit, frozen). A hit landing after the enemy's own tick leaves the
			# full 0.03 or 0.05: the enemy drained first, and the drain counts.
			froze = hs_before > 0.0 or (hs_after > 0.0 and not is_equal_approx(hs_after, 0.03) and not is_equal_approx(hs_after, 0.05))
			applied_drop = 0.0 if froze else want_drop
			a_before = pre_a
			a_after = e.aggro
			jump = a_after - a_before + applied_drop
			capped = a_before - applied_drop + want_hit >= Enemy.AGGRO_MAX
			break
		if e.state != Enemy.State.CHASING: break
		pre_a = e.aggro
		pre_her = player.global_position
		pre_e = e.global_position
		pre_h = e.health
		pre_hs = e.hitstop_remaining
		await r.step()
	if hit_at < 0:
		skip_c("no hit landed within 180 ticks of the attack click (state %s, aggro %.3f, health %.1f / %.1f)" % [
			Enemy.State.keys()[e.state], e.aggro, e.health, e.max_health])
		return
	r.note("part C hit: tick %d after the click; out %.3f m; aggro %.3f -> %.3f; this tick's drain %.4f; health %.1f -> %.1f" % [
		hit_at, out, a_before, a_after, want_drop, pre_h, e.health])
	# Diagnostic only (read-only, no assertion): her landed swing sets the
	# enemy's hitstop_remaining (entities/player.gd:1051), and while it is above
	# 0 the enemy's tick returns before _tick_aggro (entities/enemy.gd:556-558).
	r.note("part C diagnostic: enemy hitstop_remaining after the hit tick %.4f s; jump without this tick's drain %.3f" % [
		e.hitstop_remaining, a_after - a_before])
	r.note("part C hitstop: before the hit tick %.4f s, after it %.4f s; hit tick a hitstop tick (no aggro update): %s; drain applied %.4f" % [
		hs_before, hs_after, str(froze), applied_drop])
	if capped or out <= 0.0:
		skip_c("the hit landed where the check cannot read it (out %.3f m, capped at 100: %s)" % [out, str(capped)])
		return
	r.check("R6", "C", "her hit %.3f m outside the ring adds 35 * (1 - out / 10) = %.3f (+- 0.5) after this tick's drain (%.4f; hitstop tick %s); measured %.3f" % [
		out, want_hit, applied_drop, str(froze), jump], absf(jump - want_hit) <= 0.5)
