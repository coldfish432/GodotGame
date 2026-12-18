extends SceneTree
## A9 rule R1, activation by sense (CHANGE-BRIEF.md "Observable rules", r1 (2),
## r2 (1)); plan step 1 (agent, 2026-12-12). Scenario S1: a lone ordinary
## (NORMAL) enemy in open ground on the mine's first floor at seed 1729.
##
##   ./scripts/run-test.sh test_a9_r1_sense.gd 60 600
##
## R1: an IDLE NORMAL enemy whose home is within 22 m of the player switches to
## CHASING on the first physics tick on which she is within its 10 m
## perception radius with line of sight (entities/enemy.gd:586-587, 651-656);
## a wall between them prevents it at any distance.
##
## How the test drives it (no decision function is called; nothing writes
## state, aggro, home_position or _rearm_timer):
##  - The enemy is a "thug" (the mine's ordinary melee type, radius 10 m)
##    spawned by GameManager._spawn_enemy at a spot found by a deterministic
##    search. Its facing comes from its position (enemy.gd:495-498).
##  - She approaches along a bearing at least 60 deg off its facing, so its
##    16 m +-30 deg view cone (R2) cannot fire and only the 10 m sense applies.
##  - She is PLACED 14 m out between ticks, then walks in by a real left click
##    on the ground 8 m from the enemy (Input.parse_input_event mouse events).
##  - The wall case PLACES her 5 m away behind a sight-blocking StaticBody3D;
##    removing the wall between ticks is the positive control (F4).
## Ticks are printed relative to the click (or to the placement), so two runs
## can be compared line by line.

const Rig = preload("res://tests/a9_rig.gd")
const TYPE := "thug"
## Off its facing by at least this much: well outside the cone's 30 deg.
const MIN_OFF_FACING := 60.0
const START := 14.0
const CLICK_AT := 8.0
const WALL_AT := 2.5
const BEHIND := 5.0

var r

func _initialize() -> void: call_deferred("run")

func run() -> void:
	r = Rig.new(self)
	var booted: bool = await r.boot("mine")
	if not booted:
		quit(await r.finish())
		return
	var game: GameManager = r.game

	# ---- S1 spot: the entry, then each open room, in the floor's order -------
	var candidates: Array[Vector3] = [ContinuousWorldMap.ENTRY_POSITION]
	for c in game.world_map._open_circles: candidates.append(Vector3(c.x, 0.7, c.y))
	var e: Enemy = null
	var home := Vector3.ZERO
	var bearing := Vector3.ZERO
	var tried := 0
	for c in candidates:
		if tried >= 12: break
		var at: Vector3 = r.walkable(c)
		if not game.world_map._has_clearance(Vector2(at.x, at.z)): continue
		tried += 1
		# Keep her out of every candidate's reach while it is spawned.
		r.place(at + Vector3(0, 0, 40), "away from the candidate spot while the enemy is spawned")
		var cand: Enemy = r.spawn_enemy(at, TYPE)
		var h: Vector3 = cand.home_position
		var facing := cand.facing_dir()
		var pick := Vector3.ZERO
		for i in range(24):
			var b := Vector3(cos(TAU * i / 24.0), 0.0, sin(TAU * i / 24.0))
			if r.flat_angle(b, facing) < MIN_OFF_FACING: continue
			if not r.open_line(h, b, 1.0, START + 1.0): continue
			var clear := true
			for reach in [BEHIND, CLICK_AT, 10.0, 10.5, 12.0, START]:
				if not game.line_of_sight(h, h + b * reach): clear = false
			if clear:
				pick = b
				break
		if pick != Vector3.ZERO:
			e = cand
			home = h
			bearing = pick
			break
		r.remove_enemy(cand)
	r.note("spot: candidates tried %d; home (%.3f, %.3f); bearing (%.4f, %.4f), %.1f deg off its facing" % [
		tried, home.x, home.z, bearing.x, bearing.z, r.flat_angle(bearing, e.facing_dir()) if e != null else -1.0])
	if not r.check("PRE", "P9", "found open ground with a clear %.0f m line at least %.0f deg off the enemy's facing" % [START + 1.0, MIN_OFF_FACING], e != null):
		quit(await r.finish())
		return

	# ---- the enemy is what R1 talks about -------------------------------------
	var player: Player = game.player
	r.check("PRE", "P10", "the enemy is NORMAL, IDLE, radius 10 m, leash 22 m, not neutral (R1 applies, r1 (2))",
		e.behavior == Enemy.Behavior.NORMAL and e.state == Enemy.State.IDLE and is_equal_approx(e.perception_radius, 10.0)
		and is_equal_approx(e.leash_radius, 22.0) and not e.attack_profile.get("neutral", false) and not e.attack_profile.get("alarm", false),
		"behavior %d state %d radius %.1f leash %.1f" % [e.behavior, e.state, e.perception_radius, e.leash_radius])
	r.check("PRE", "P11", "sight multiplier 1 and the player is not concealed at 10 m",
		is_equal_approx(e._sight_mult(), 1.0) and not player.families.concealed_from(10.0), "%.3f" % e._sight_mult())

	# ---- A1-A3: she walks in from 14 m by a real click ------------------------
	r.place(home + bearing * START, "S1 start, 14 m out, outside the cone")
	var idle_ok := true
	for i in range(30):
		await r.step()
		if e.state != Enemy.State.IDLE: idle_ok = false
	var start_d: float = r.flat(player.global_position, e.global_position)
	r.check("R1", "F0", "fixture: at %.1f m and off the cone it stays IDLE for 30 ticks (sense radius only beyond here)" % start_d,
		idle_ok and start_d > 10.5 and r.flat_angle(player.global_position - e.global_position, e.facing_dir()) >= MIN_OFF_FACING, "%.3f m" % start_d)

	var target: Vector3 = home + bearing * CLICK_AT
	target.y = game.ground_y(target)
	var t0: int = r.tick()
	var clicked: bool = await r.click_ground(target)
	if not r.check("R1", "F1", "fixture: the click is a walk on the ground (on screen, no hotbar, no enemy under it)", clicked):
		quit(await r.finish())
		return
	var samples: Array[Dictionary] = []
	var chase_at := -1
	for i in range(300):
		await r.step()
		var s := {"t": r.tick() - t0, "d": r.flat(player.global_position, e.global_position), "state": e.state,
			"home_d": r.flat(player.global_position, e.home_position)}
		samples.append(s)
		if chase_at < 0 and e.state == Enemy.State.CHASING: chase_at = int(s.t)
		if chase_at >= 0 and int(s.t) - chase_at >= 10: break
	var first_in := -1
	var d_first_in := -1.0
	var band: Array = []
	var bad_outside: Array = []
	var outside := 0
	var min_outside := INF
	for s in samples:
		if float(s.d) > 10.0:
			outside += 1
			min_outside = minf(min_outside, float(s.d))
			if int(s.state) != Enemy.State.IDLE: bad_outside.append(s)
			if float(s.d) <= 10.5: band.append(s)
		elif first_in < 0:
			first_in = int(s.t)
			d_first_in = float(s.d)
	r.note("walk: %d ticks sampled; ticks after the click: first within 10 m %d (%.4f m), first CHASING %d; %d ticks in (10, 10.5] m: %s" % [
		samples.size(), first_in, d_first_in, chase_at, band.size(), str(band.map(func(s): return "%d:%.3f:%s" % [s.t, s.d, Enemy.State.keys()[s.state]]))])
	r.check("R1", "A1", "every tick with her beyond 10 m it is IDLE (%d ticks, nearest %.4f m)" % [outside, min_outside],
		outside > 0 and bad_outside.is_empty(), str(bad_outside.map(func(s): return "%d:%.3f" % [s.t, s.d])))
	r.check("R1", "A2", "she is sampled between 10 and 10.5 m and it is IDLE there (the 10.5 m case)",
		not band.is_empty() and band.all(func(s): return int(s.state) == Enemy.State.IDLE), band.size())
	r.check("R1", "A3", "CHASING within one tick of first being within 10 m (first within 10 m tick %d, first CHASING tick %d)" % [first_in, chase_at],
		first_in >= 0 and chase_at >= 0 and chase_at - first_in >= 0 and chase_at - first_in <= 1, chase_at - first_in)
	r.check("R1", "F4a", "positive control: the enemy does react, and her home distance stayed inside 22 m",
		chase_at >= 0 and samples.all(func(s): return float(s.home_d) <= 22.0))

	# ---- A4-A5: the same enemy spot, a wall between them ----------------------
	game._clear_field()
	r.fixture("game._clear_field(): the first enemy removed")
	r.place(home + bearing * START, "away while the second enemy is spawned and the wall built")
	await r.step(3)
	var e2: Enemy = r.spawn_enemy(home, TYPE)
	r.note("second enemy home (%.3f, %.3f), %.4f m from the first's" % [e2.home_position.x, e2.home_position.z, r.flat(e2.home_position, home)])
	var wall: StaticBody3D = r.add_wall(e2.home_position + bearing * WALL_AT, bearing, 4.0, 0.6)
	await r.step(2)
	var behind: Vector3 = e2.home_position + bearing * BEHIND
	r.check("R1", "F2", "fixture: the wall blocks the line of sight to the spot 5 m away", not game.line_of_sight(e2.global_position, behind))
	await r.step()
	r.place(behind, "behind the wall, 5 m from the enemy (she cannot walk through it)")
	var t1: int = r.tick()
	var wall_states: Array = []
	var wall_d_max := 0.0
	var wall_home_max := 0.0
	for i in range(60):
		await r.step()
		wall_states.append(e2.state)
		wall_d_max = maxf(wall_d_max, r.flat(player.global_position, e2.global_position))
		wall_home_max = maxf(wall_home_max, r.flat(player.global_position, e2.home_position))
	r.check("R1", "A4", "with a wall between them it stays IDLE for 60 ticks although she is within %.3f m (home within %.3f m)" % [wall_d_max, wall_home_max],
		wall_states.all(func(s): return s == Enemy.State.IDLE) and wall_d_max <= 10.0 and wall_home_max <= 22.0,
		str(wall_states.filter(func(s): return s != Enemy.State.IDLE).size()) + " non-IDLE ticks")
	r.remove_wall(wall)
	var t2: int = r.tick()
	var after := -1
	for i in range(5):
		await r.step()
		if e2.state == Enemy.State.CHASING:
			after = r.tick() - t2
			break
	r.check("R1", "A5", "positive control (F4): with the wall gone it is CHASING within 2 ticks (tick %d after removal)" % after,
		after >= 1 and after <= 2)

	# ---- the fixture held -----------------------------------------------------
	var patrols := get_nodes_in_group("patrols").filter(func(p): return is_instance_valid(p) and p.game == game)
	r.check("PRE", "P12", "no threat patrol entered during the test (threat %.2f)" % game.threat.value, patrols.is_empty())
	quit(await r.finish())
