extends SceneTree
## A9 rule R4, pursuit by path (CHANGE-BRIEF.md "Observable rules", evidence
## split, r2 (2), (3); plan step 3, agent, 2026-12-12). Scenario S3: the
## player behind a wall, on the mine's first floor at seed 1729.
##
##   ./scripts/run-test.sh test_a9_r4_path.gd 60 600
##
## R4: a CHASING enemy moves along a navigation path to the player (her
## current position every tick, r2 (2)), re-pathing every 0.3 s
## (entities/enemy.gd:14, 853-858); with a wall between them it walks round
## the wall: it does not pass through it and does not stop at it.
##
## The wall: brief r2 (2) - a wall the navmesh does not know stops the enemy
## at its face (_step_toward refuses a step across a sight-blocking body), so
## R4 uses a wall the navmesh knows. Plan route 1: a test box under the floor's
## NavigationRegion3D and the game's own navmesh bake run again
## (a9_rig.add_nav_wall). Preconditions F2/F3 prove the bake took the wall in
## (the navigation path round it is longer than the straight line, which it
## was not before the wall). The plan's fallback (a seeded-floor pillar, as
## tests/test_guards.gd:245-266 finds one) is used only if those fail; the
## log says which route ran.
##
## How the test drives it (no decision function is called; nothing writes
## state, aggro, home_position, _rearm_timer or facing; no target_position is
## set and no re-path forced - the enemy's path is only read with
## NavigationAgent3D.get_current_navigation_path(), r2 Q2):
##  - A thug is spawned by GameManager._spawn_enemy at home H in a 15 x 12 m
##    open, level area found by a deterministic search; the wall stands 4 m
##    from H across bearing b, 8 m wide; her spot P is 8 m from H behind it.
##  - She is PLACED 7 m to the side of H (in clear sight, within 10 m): the
##    enemy wakes (R1/R2); on the first CHASING tick she is PLACED at P.
##  - 360 ticks (6 s) are sampled; A4 is read at 3 s (180 ticks) as before.

const Rig = preload("res://tests/a9_rig.gd")
const TYPE := "thug"
const WALL_AT := 4.0
const WALL_WIDTH := 8.0
const WALL_THICK := 0.8
const BEHIND := 8.0
const SIDE := 7.0
## The sampling window. Revised 2026-12-12 (user: "change it as
## recommended"): the first version sampled 3 s, which did not allow for the
## detour. The run's rebaked path round the wall is 13.374 m (F2 prints it)
## and a thug walks 2.52 m/s (Enemy.current_speed(), A6 prints it): about
## 5.3 s, 318 ticks. 6 s covers that walk; A6 prints the predicted tick
## (path length / speed * 60) beside the tick the enemy really got there.
const TICKS := 360
## A4 ("it did not stop at the wall") stays at 3 s, as first written.
const A4_TICK := 180

var r

func _initialize() -> void: call_deferred("run")

## (along b, across b) of `p` relative to the wall centre.
func wall_local(p: Vector3, c: Vector3, b: Vector3, side: Vector3) -> Vector2:
	var d := p - c
	d.y = 0.0
	return Vector2(d.dot(b), d.dot(side))

## Open ground (the carved floor, 0.8 m in from its edge) over the 13 x 11 m
## the detour needs, and room to stand (_has_clearance) where the enemy,
## the wall's ends and her two spots are.
func area_open(h: Vector3, b: Vector3, side: Vector3) -> bool:
	var wm: ContinuousWorldMap = r.game.world_map
	for v in range(-1, 10):
		for u in range(-6, 7):
			var p := h + b * float(v) + side * float(u)
			if not wm._is_open(p.x, p.z, -0.8): return false
	for p in [h, h + b * BEHIND, h + side * SIDE, h + b * WALL_AT + side * 5.5, h + b * WALL_AT - side * 5.5]:
		if not wm._has_clearance(Vector2(p.x, p.z)): return false
	return true

func run() -> void:
	r = Rig.new(self)
	var booted: bool = await r.boot("mine")
	if not booted:
		quit(await r.finish())
		return
	var game: GameManager = r.game
	var player: Player = game.player

	# ---- S3 area: the entry, then each open room, in the floor's order -------
	var candidates: Array[Vector3] = [ContinuousWorldMap.ENTRY_POSITION]
	for c in game.world_map._open_circles: candidates.append(Vector3(c.x, 0.7, c.y))
	var home := Vector3.ZERO
	var b := Vector3.ZERO
	var tried := 0
	for c in candidates:
		var at: Vector3 = r.walkable(c)
		if not game.world_map._has_clearance(Vector2(at.x, at.z)): continue
		tried += 1
		for i in range(24):
			var d := Vector3(cos(TAU * i / 24.0), 0.0, sin(TAU * i / 24.0))
			var s := d.cross(Vector3.UP).normalized()
			if not area_open(at, d, s): continue
			if not game.line_of_sight(at, at + d * BEHIND) or not game.line_of_sight(at, at + s * SIDE): continue
			home = at
			b = d
			break
		if b != Vector3.ZERO: break
	var side := b.cross(Vector3.UP).normalized()
	r.note("area: candidates tried %d; home (%.3f, %.3f); bearing (%.4f, %.4f)" % [tried, home.x, home.z, b.x, b.z])
	if not r.check("PRE", "P9", "found a 13 x 11 m open area with room to stand at the five key spots and clear sight across it", b != Vector3.ZERO):
		quit(await r.finish())
		return
	var spot_p: Vector3 = r.walkable(home + b * BEHIND)
	var centre: Vector3 = home + b * WALL_AT
	var before: PackedVector3Array = r.nav_path(home, spot_p)
	var straight_before: float = r.flat(home, spot_p)
	var ratio_before: float = r.polyline_length(before) / maxf(straight_before, 0.001)
	r.note("navmesh path H -> P before the wall: %d points, %.3f m for %.3f m straight (x%.3f)" % [before.size(), r.polyline_length(before), straight_before, ratio_before])
	r.check("R4", "F1", "fixture: before the wall the navmesh path from H to P is straight (under 1.05 x the line) and the line of sight clear",
		before.size() >= 2 and ratio_before < 1.05 and game.line_of_sight(home, spot_p), "x%.3f" % ratio_before)

	# ---- route 1: a navmesh wall --------------------------------------------
	var region: NavigationRegion3D = game.world_map._generated_root
	var mesh_before: NavigationMesh = region.navigation_mesh
	var polys_before: int = mesh_before.get_polygon_count() if mesh_before != null else -1
	var wall: StaticBody3D = await r.add_nav_wall(centre, b, WALL_WIDTH, WALL_THICK)
	var mesh_after: NavigationMesh = region.navigation_mesh
	r.note("region navmesh: %d polygons before, %d after, same object %s; wall in tree %s, parent %s" % [polys_before,
		mesh_after.get_polygon_count() if mesh_after != null else -1, str(mesh_after == mesh_before), str(wall.is_inside_tree()), str(wall.get_parent().name)])
	# The map may take some ticks to take the new mesh in: poll (read-only) for up to 2 s.
	var after: PackedVector3Array = r.nav_path(home, spot_p)
	var ratio_after: float = r.polyline_length(after) / maxf(straight_before, 0.001)
	var waited := 0
	while ratio_after <= 1.2 and waited < 120:
		await r.step()
		waited += 1
		after = r.nav_path(home, spot_p)
		ratio_after = r.polyline_length(after) / maxf(straight_before, 0.001)
	r.note("navmesh path polled for %d ticks after the bake" % waited)
	var reaches: bool = after.size() >= 2 and r.flat(after[after.size() - 1], spot_p) < 1.0
	r.note("navmesh path H -> P with the wall: %d points, %.3f m (x%.3f), ends %.3f m from P" % [after.size(), r.polyline_length(after), ratio_after,
		r.flat(after[after.size() - 1], spot_p) if after.size() > 0 else -1.0])
	var route_ok: bool = r.check("R4", "F2", "fixture: with the wall the navmesh path from H to P goes round it (over 1.2 x the line) and still reaches P",
		reaches and ratio_after > 1.2, "x%.3f" % ratio_after)
	route_ok = r.check("R4", "F3", "fixture: the wall blocks the line of sight from H to P", not game.line_of_sight(home, spot_p)) and route_ok
	if not route_ok:
		r.note("route 1 (rebaked navmesh wall) failed its preconditions; the plan's fallback (a seeded-floor pillar) would be next - not run, see the report")
		quit(await r.finish())
		return
	r.note("wall route: 1, a test wall in the rebaked navmesh")

	# ---- the enemy, woken from the side ---------------------------------------
	r.place_away(home, 30.0, "away while the enemy is spawned")
	await r.step(2)
	var e: Enemy = r.spawn_enemy(home, TYPE)
	var h: Vector3 = e.home_position
	r.check("PRE", "P10", "the enemy is NORMAL, IDLE, radius 10 m, at H", e.behavior == Enemy.Behavior.NORMAL and e.state == Enemy.State.IDLE
		and is_equal_approx(e.perception_radius, 10.0) and r.flat(h, home) < 0.3, "%.3f m from H" % r.flat(h, home))
	await r.step(2)
	r.place(home + side * SIDE, "7 m to the side of the enemy, in clear sight, to wake it")
	var woke := -1
	for i in range(5):
		await r.step()
		if e.state == Enemy.State.CHASING:
			woke = i + 1
			break
	if not r.check("R4", "F4", "fixture: seen from the side, the enemy is CHASING (tick %d)" % woke, woke >= 1):
		quit(await r.finish())
		return
	var her: Vector3 = r.place(spot_p, "behind the wall, 8 m from H")
	var start_e := e.global_position
	var d_start: float = r.flat(start_e, her)
	var c_local: Vector2 = wall_local(start_e, centre, b, side)
	r.note("start: enemy (%.3f, %.3f), %.3f m from her, wall-local (%.3f, %.3f)" % [start_e.x, start_e.z, d_start, c_local.x, c_local.y])

	# ---- 360 ticks (A4 is read at tick 180) ------------------------------------
	var t0: int = r.tick()
	var a4_e := Vector3.ZERO
	var a4_d := -1.0
	var a4_local := Vector2.ZERO
	var reach_at := -1
	var bent_at := -1
	var bent_ratio := 0.0
	var max_ratio := 0.0
	var inside: Array = []
	var shut: Array = []
	var resets: Array[int] = []
	var last_timer: float = e._repath_timer
	var moving_until := -1
	var max_across := 0.0
	var trail: Array = []
	for i in range(TICKS):
		await r.step()
		var t: int = r.tick() - t0
		var pos := e.global_position
		var path: PackedVector3Array = e._nav_agent.get_current_navigation_path()
		var straight: float = r.flat(pos, her)
		var ratio: float = (r.flat(pos, path[0]) + r.polyline_length(path)) / maxf(straight, 0.001) if path.size() > 0 else 0.0
		max_ratio = maxf(max_ratio, ratio)
		if bent_at < 0 and ratio > 1.2:
			bent_at = t
			bent_ratio = ratio
		var loc: Vector2 = wall_local(pos, centre, b, side)
		if absf(loc.x) < WALL_THICK * 0.5 and absf(loc.y) < WALL_WIDTH * 0.5: inside.append(t)
		if not game.world_map._is_open(pos.x, pos.z): shut.append(t)
		max_across = maxf(max_across, absf(loc.y))
		var timer: float = e._repath_timer
		if timer > last_timer + 0.0001: resets.append(t)
		last_timer = timer
		if moving_until < 0 and straight <= float(e.attack_profile.reach) + 0.5: moving_until = t
		if reach_at < 0 and straight <= float(e.attack_profile.reach): reach_at = t
		if t == A4_TICK:
			a4_e = pos
			a4_d = r.flat(pos, player.global_position)
			a4_local = loc
		if t % 30 == 0: trail.append("%d:(%.2f,%.2f):%.2f:x%.2f:%s" % [t, loc.x, loc.y, straight, ratio, Enemy.State.keys()[e.state]])
	var end_e := e.global_position
	var d_end: float = r.flat(end_e, player.global_position)
	r.note("end of window (tick %d): enemy (%.3f, %.3f), %.3f m from her; at tick %d: (%.3f, %.3f), %.3f m from her" % [
		TICKS, end_e.x, end_e.z, d_end, A4_TICK, a4_e.x, a4_e.z, a4_d])
	r.note("trail (tick:wall-local along,across:distance to her:path ratio:state): %s" % str(trail))
	r.note("path first bent at tick %d (x%.3f), largest ratio x%.3f; widest %.3f m across; reached her reach at tick %d; re-path ticks %s" % [
		bent_at, bent_ratio, max_ratio, max_across, moving_until, str(resets)])
	r.check("R4", "A1", "within the first re-path (19 ticks) its navigation path is longer than 1.2 x the straight line to her (tick %d, x%.3f)" % [bent_at, bent_ratio],
		bent_at >= 1 and bent_at <= 19)
	r.check("R4", "A2", "over %.0f s its distance to her falls by more than 3 m (positive control F4: %.3f -> %.3f m)" % [TICKS / 60.0, d_start, d_end], d_end < d_start - 3.0)
	r.check("R4", "A3", "on no tick of the %d does it stand inside the wall's footprint or off open ground" % TICKS, inside.is_empty() and shut.is_empty(),
		"inside %s, off open ground %s" % [str(inside), str(shut)])
	r.check("R4", "A4", "it did not stop at the wall: at 3 s it is past the wall on her side or within reach of her (wall-local along %.3f m, %.3f m from her)" % [a4_local.x, a4_d],
		a4_local.x > WALL_THICK * 0.5 or a4_d <= float(e.attack_profile.reach) + 0.5)
	# The predicted tick: the rebaked path length (F2, `after`) over the speed
	# the enemy reports, in physics ticks. Both are read from the run.
	var reach: float = float(e.attack_profile.reach)
	var path_len: float = r.polyline_length(after)
	var speed: float = e.current_speed()
	var predicted: float = path_len / maxf(speed, 0.001) * 60.0
	r.check("R4", "A6", "within %d ticks it comes within its attack reach (%.1f m) of her (first tick %d; predicted %.0f = %.3f m / %.3f m/s * 60)" % [
		TICKS, reach, reach_at, predicted, path_len, speed], reach_at >= 1 and reach_at <= TICKS)
	var window_end: int = moving_until if moving_until >= 0 else TICKS
	var gaps: Array[int] = []
	for i in range(1, resets.size()):
		if resets[i] <= window_end: gaps.append(resets[i] - resets[i - 1])
	r.check("R4", "A5", "while it walks to her the path is renewed every 0.3 s (18 +- 1 ticks; gaps %s)" % str(gaps),
		gaps.size() >= 2 and gaps.all(func(g): return g >= 17 and g <= 19))

	r.remove_wall(wall)
	r.note("the wall is removed; the navmesh is not baked again (the test ends)")
	var patrols := get_nodes_in_group("patrols").filter(func(p): return is_instance_valid(p) and p.game == game)
	r.check("PRE", "P12", "no threat patrol entered during the test (threat %.2f)" % game.threat.value, patrols.is_empty())
	quit(await r.finish())
