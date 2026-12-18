extends RefCounted
## A9 shared test rig (agent, 2026-12-12, plan step 1; CHANGE-BRIEF.md r2).
## Not a suite: the a9_ prefix keeps it out of scripts/run-baseline.sh, which
## runs tests/test_*.gd only. A suite preloads it:
##   const Rig = preload("res://tests/a9_rig.gd")
##   var r = Rig.new(self)          # self: the test's SceneTree
##
## What it guarantees (brief "The evidence split", r2):
##  - The real loop: res://game/main.tscn (PixelDisplay -> SubViewport ->
##    GameManager), persist_sessions false, so no save is read or written.
##  - Seeds: fixed_map_seed 1729; game.seed_rng(1729) after the scene is built
##    (GameManager._build_scene randomizes the streams, game_manager.gd:386);
##    seed(1729) after the floor is built (_floor_built calls randomize(),
##    game_manager.gd:1433).
##  - The time step: preconditions assert Engine.physics_ticks_per_second 60,
##    Engine.time_scale 1, one physics tick per step() and a physics delta of
##    1/60 s (what --fixed-fps 60 gives, scripts/run-test.sh:21).
##  - Input: the player walks only by mouse events at the screen projection of
##    a ground point (game/gm_pointer.gd:105-111), sent as
##    tests/test_a7_pins.gd:58-79 sends them.
##  - Fixture writes are declared: each prints a FIXTURE or PLACED line when it
##    happens. The rig never writes Enemy.state, aggro, home_position or
##    _rearm_timer and never calls a decision function.
##
## step() is one physics tick and one process frame; state read after it is
## the state the tick left, and anything written before the next step() is
## written between ticks.

const SEED := 1729
## A test wall is this tall: well over the 0.7 m both ends of
## GameManager.line_of_sight are raised to (game_manager.gd:6240-6242).
const WALL_HEIGHT := 3.0

var tree: SceneTree
var rig: Node
var game: GameManager
var original_count := 0
var checks := 0
var failures := 0

func _init(p_tree: SceneTree) -> void:
	tree = p_tree

# ---- the clock ------------------------------------------------------------

func step(n: int = 1) -> void:
	for i in range(n):
		await tree.physics_frame
		await tree.process_frame

## Physics ticks since the engine started (read-only).
func tick() -> int:
	return Engine.get_physics_frames()

# ---- reporting ------------------------------------------------------------

## One PASS/FAIL line per assertion: "<PASS|FAIL> <rule> <id> <label>  <detail>".
func check(rule: String, id: String, label: String, passed: bool, detail: Variant = "") -> bool:
	checks += 1
	if not passed: failures += 1
	var line := "%s %s %s %s" % ["PASS" if passed else "FAIL", rule, id, label]
	if not str(detail).is_empty(): line += "  " + str(detail)
	print(line)
	return passed

func note(text: String) -> void:
	print("  " + text)

func fixture(text: String) -> void:
	print("FIXTURE (between ticks) " + text)

## Prints the RESULT line, frees the game and returns the exit code.
func finish() -> int:
	print("RESULT: %d checks, %d failures" % [checks, failures])
	if is_instance_valid(rig): rig.queue_free()
	await step(3)
	return 1 if failures > 0 else 0

# ---- boot -----------------------------------------------------------------

func _find_game(node: Node) -> GameManager:
	if node is GameManager: return node
	for child in node.get_children():
		var found := _find_game(child)
		if found != null: return found
	return null

## Boots the game, starts a contract on `region` at seed 1729, clears the
## floor's own actors and asserts the preconditions. False when one fails.
func boot(region: String = "mine") -> bool:
	var ok := true
	ok = check("PRE", "P1", "Engine.physics_ticks_per_second is 60", Engine.physics_ticks_per_second == 60, Engine.physics_ticks_per_second) and ok
	ok = check("PRE", "P2", "Engine.time_scale is 1", is_equal_approx(Engine.time_scale, 1.0), Engine.time_scale) and ok
	rig = load("res://game/main.tscn").instantiate()
	rig.persist_sessions = false
	tree.root.add_child(rig)
	await step(10)
	game = _find_game(rig)
	if not check("PRE", "P3", "main.tscn built a GameManager", game != null): return false
	game.fixed_map_seed = SEED
	game.seed_rng(SEED)
	note("seeds: fixed_map_seed %d, game.seed_rng(%d) after the scene is built" % [SEED, SEED])
	await game.start_contract(region)
	seed(SEED)
	note("seed(%d) after the floor is built" % SEED)
	original_count = game.floor_enemies().size()
	game._clear_field()
	fixture("game._clear_field(): the floor's own enemies, posts and containers removed")
	await step(3)
	game.player.invulnerable = true
	fixture("player.invulnerable = true")
	game.threat.value = 0.0
	fixture("threat.value = 0")
	await step(3)
	var before := tick()
	await step()
	var ticks := tick() - before
	ok = check("PRE", "P4", "one physics tick per step (--fixed-fps 60)", ticks == 1, ticks) and ok
	var delta := game.get_physics_process_delta_time()
	ok = check("PRE", "P5", "physics delta is 1/60 s", absf(delta - 1.0 / 60.0) < 1e-9, "%.9f" % delta) and ok
	ok = check("PRE", "P6", "in the field, the simulation running", not game.in_base and game.simulation_active() and not game.transitioning) and ok
	ok = check("PRE", "P7", "navigation is ready (F4)", game.world_map.is_navigation_ready()) and ok
	ok = check("PRE", "P8", "the floor is cleared: no enemy, no guard post",
		game.floor_enemies().is_empty() and tree.get_nodes_in_group("guard_posts").filter(func(p): return is_instance_valid(p) and p.game == game).is_empty()) and ok
	return ok

# ---- geometry (read-only) -------------------------------------------------

func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

## The nearest walkable point at standing height (as tests/test_guards.gd:38-41).
func walkable(point: Vector3) -> Vector3:
	var result := game.world_map.nearest_walkable(point)
	result.y = 0.7
	return result

## Every point from `from + dir * r0` to `from + dir * r1` (every `every` m)
## has room to stand and survives the walkable snap where it was aimed.
func open_line(from: Vector3, dir: Vector3, r0: float, r1: float, every: float = 0.5) -> bool:
	var r := r0
	while r <= r1 + 0.001:
		var p := from + dir * r
		if not game.world_map._has_clearance(Vector2(p.x, p.z)): return false
		if flat(walkable(p), p) > 0.3: return false
		r += every
	return true

## Angle in degrees between `dir` and `facing` on the ground plane.
func flat_angle(dir: Vector3, facing: Vector3) -> float:
	var a := Vector2(dir.x, dir.z).normalized()
	var b := Vector2(facing.x, facing.z).normalized()
	return rad_to_deg(acos(clampf(a.dot(b), -1.0, 1.0)))

## (Added in plan step 2.) Whether `e`'s view cone could see point `p`, by
## geometry the test computes itself from what the enemy exposes (read-only):
## within max(16 m, its radius), within 30 deg + `margin` of facing_dir(), and
## a clear GameManager.line_of_sight. It does not call Enemy.in_view_cone (a
## decision function for these tests); a positive `margin` makes it err on
## the side of "could see", for choosing fixture spots that must stay unseen.
func cone_could_see(e: Enemy, p: Vector3, margin: float = 0.0) -> bool:
	if flat(e.global_position, p) > maxf(Enemy.VIEW_CONE_RANGE, e.perception_radius): return false
	if flat(e.global_position, p) > 0.01 and flat_angle(p - e.global_position, e.facing_dir()) > Enemy.VIEW_CONE_HALF_ANGLE + margin: return false
	return game.line_of_sight(e.global_position, p)

## (Added in plan step 2.) Places the player at least `min_d` m from `from`
## (the first of eight 40 m bearings whose walkable snap is that far), so a
## test can spawn enemies without her being anywhere near them.
func place_away(from: Vector3, min_d: float, why: String) -> Vector3:
	for i in range(8):
		var dir := Vector3(cos(TAU * i / 8.0), 0.0, sin(TAU * i / 8.0))
		var at := walkable(from + dir * 40.0)
		if flat(at, from) >= min_d: return place(from + dir * 40.0, why)
	return place(from + Vector3(0, 0, 40), why + " (no bearing far enough; best effort)")

# ---- fixtures (declared writes) -------------------------------------------

## Moves the player between ticks (Player.teleport clears her move target).
func place(point: Vector3, why: String) -> Vector3:
	var at := walkable(point)
	game.player.teleport(at)
	print("PLACED (between ticks) player at (%.3f, %.3f), aimed (%.3f, %.3f): %s" % [at.x, at.z, point.x, point.z, why])
	return game.player.global_position

## An ordinary enemy through the game's own spawn (GameManager._spawn_enemy).
func spawn_enemy(point: Vector3, type: String) -> Enemy:
	var e := game._spawn_enemy(point, false, false, type)
	fixture("spawned %s at (%.3f, %.3f) via GameManager._spawn_enemy" % [type, e.global_position.x, e.global_position.z])
	return e

func remove_enemy(e: Enemy) -> void:
	if not is_instance_valid(e): return
	fixture("removed %s (spot rejected)" % e.enemy_type)
	if e.get_parent() != null: e.get_parent().remove_child(e)
	e.queue_free()

## A sight-blocking box: a StaticBody3D on collision layer 1 (the layer
## line_of_sight's ray tests), WALL_HEIGHT tall, standing on the ground at
## `centre`, `width` across `along` and `thickness` along it. It is a child of
## GameManager, outside the NavigationRegion3D, so the navmesh does not know it.
func add_wall(centre: Vector3, along: Vector3, width: float, thickness: float) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.name = "A9TestWall"
	wall.collision_layer = 1
	wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, WALL_HEIGHT, thickness)
	shape.shape = box
	wall.add_child(shape)
	game.add_child(wall)
	var dir := Vector3(along.x, 0.0, along.z).normalized()
	wall.global_basis = Basis.looking_at(dir, Vector3.UP)
	wall.global_position = Vector3(centre.x, game.ground_y(centre) + WALL_HEIGHT * 0.5, centre.z)
	fixture("wall added at (%.3f, %.3f): %.1f m wide, %.1f m thick, %.1f m tall, collision layer 1, not in the navmesh" % [centre.x, centre.z, width, thickness, WALL_HEIGHT])
	return wall

## (Added in plan step 3.) The same box as add_wall, but a child of the
## floor's NavigationRegion3D (world_map._generated_root,
## continuous_world_map.gd:120, 323), and the floor's navmesh baked again with
## the game's own world_map._build_navigation_mesh() (:2836-2847; the game
## does the same for a boss arena's gate, game_manager.gd:1290), so the
## navmesh knows the wall. The bake parses the region's static colliders
## (PARSED_GEOMETRY_STATIC_COLLIDERS, SOURCE_GEOMETRY_ROOT_NODE_CHILDREN). The
## map is flushed with NavigationServer3D.map_force_update and two ticks
## pass. The caller asserts that the path really bends round it.
func add_nav_wall(centre: Vector3, along: Vector3, width: float, thickness: float) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.name = "A9TestNavWall"
	wall.collision_layer = 1
	wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, WALL_HEIGHT, thickness)
	shape.shape = box
	wall.add_child(shape)
	var region: NavigationRegion3D = game.world_map._generated_root
	region.add_child(wall)
	var dir := Vector3(along.x, 0.0, along.z).normalized()
	wall.global_basis = Basis.looking_at(dir, Vector3.UP)
	wall.global_position = Vector3(centre.x, game.ground_y(centre) + WALL_HEIGHT * 0.5, centre.z)
	var started := Time.get_ticks_msec()
	game.world_map._build_navigation_mesh()
	NavigationServer3D.map_force_update(game.world_map.navigation_map_rid())
	fixture("navmesh wall added at (%.3f, %.3f): %.1f m wide, %.1f m thick, %.1f m tall, collision layer 1, child of the NavigationRegion3D; floor navmesh baked again (%d ms)" % [
		centre.x, centre.z, width, thickness, WALL_HEIGHT, Time.get_ticks_msec() - started])
	await step(2)
	NavigationServer3D.map_force_update(game.world_map.navigation_map_rid())
	return wall

## (Added in plan step 3.) The length of a navigation path from `from` to
## `to` on the floor's map (NavigationServer3D.map_get_path, read-only, as
## game_manager.gd:4590 and tests/test_guards.gd:90 query it), and its end.
func nav_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var rid := game.world_map.navigation_map_rid()
	return NavigationServer3D.map_get_path(rid, NavigationServer3D.map_get_closest_point(rid, from), NavigationServer3D.map_get_closest_point(rid, to), true)

func polyline_length(path: PackedVector3Array, flat_only: bool = true) -> float:
	var total := 0.0
	for i in range(1, path.size()):
		total += flat(path[i - 1], path[i]) if flat_only else path[i - 1].distance_to(path[i])
	return total

## (Added in plan step 4.) Four sight-only walls (add_wall: collision layer 1,
## not in the navmesh) round `centre`, `half` m from it on each side, `thick`
## m thick. Each wall is 2 * (half + thick) wide, so the corners overlap and no
## ray slips between them. Returns the walls (remove each with remove_wall).
func add_enclosure(centre: Vector3, half: float, thick: float) -> Array[StaticBody3D]:
	var walls: Array[StaticBody3D] = []
	for dir in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		walls.append(add_wall(centre + dir * (half + thick * 0.5), dir, 2.0 * (half + thick), thick))
	return walls

## (Added in plan step 4.) The R1 spot search (tests/test_a9_r1_sense.gd:48-86)
## as a helper: the entry, then each open room in the floor's order; at the
## first spot with clearance it spawns a `type` enemy (the player PLACED 40 m
## away first) and takes the first of 24 bearings at least `min_off` deg off
## the enemy's facing whose line from 1 m to `line_len` m is open ground and
## whose points at each of `sight_at` m are in clear sight from its home. A
## spot without such a bearing loses its enemy and the next is tried, up to
## `max_tried` spots. Returns {"enemy", "home", "bearing", "tried"}; "enemy"
## is null when none was found.
func find_spot(type: String, min_off: float, line_len: float, sight_at: Array, max_tried: int = 12) -> Dictionary:
	var candidates: Array[Vector3] = [ContinuousWorldMap.ENTRY_POSITION]
	for c in game.world_map._open_circles: candidates.append(Vector3(c.x, 0.7, c.y))
	var tried := 0
	for c in candidates:
		if tried >= max_tried: break
		var at := walkable(c)
		if not game.world_map._has_clearance(Vector2(at.x, at.z)): continue
		tried += 1
		place(at + Vector3(0, 0, 40), "away from the candidate spot while the enemy is spawned")
		var cand := spawn_enemy(at, type)
		var h := cand.home_position
		var facing := cand.facing_dir()
		for i in range(24):
			var b := Vector3(cos(TAU * i / 24.0), 0.0, sin(TAU * i / 24.0))
			if flat_angle(b, facing) < min_off: continue
			if not open_line(h, b, 1.0, line_len): continue
			var clear := true
			for reach in sight_at:
				if not game.line_of_sight(h, h + b * float(reach)): clear = false
			if clear: return {"enemy": cand, "home": h, "bearing": b, "tried": tried}
		remove_enemy(cand)
	return {"enemy": null, "home": Vector3.ZERO, "bearing": Vector3.ZERO, "tried": tried}

## (Added in plan step 4.) A left click on enemy `e` (she locks it and attacks,
## gm_pointer.gd:93-99). It hovers points up the enemy's figure until the
## game's own pick (GameManager._get_enemy_under_pointer, read-only) names
## `e`; it presses only then. Returns false (and clicks nothing) if no point
## picks it. Takes one step.
func click_enemy(e: Enemy) -> bool:
	for lift in [0.8, 0.5, 1.1, 0.3, 1.4]:
		var point := e.global_position + Vector3.UP * float(lift)
		hover(point)
		if game._get_enemy_under_pointer() == e:
			note("attack click on %s at lift %.1f m" % [e.enemy_type, lift])
			mouse(point, true)
			await step()
			mouse(point, false)
			return true
	note("attack click: no point up the figure picks the enemy")
	return false

func remove_wall(wall: StaticBody3D) -> void:
	if not is_instance_valid(wall): return
	fixture("wall removed")
	if wall.get_parent() != null: wall.get_parent().remove_child(wall)
	wall.queue_free()

# ---- input (tests/test_a7_pins.gd:58-79) ----------------------------------

## Under --headless the display server drops the window dispatch of injected
## events, so the event is also pushed into the root window, from where it
## travels root -> SubViewportContainer -> SubViewport -> GameManager._input.
func send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	if DisplayServer.get_name() == "headless": tree.root.push_input(event, true)

func screen_of(point: Vector3) -> Vector2:
	return game.camera.unproject_position(point) * tree.root.get_visible_rect().size / game.get_viewport().get_visible_rect().size

func hover(point: Vector3) -> Vector2:
	var screen := screen_of(point)
	var motion := InputEventMouseMotion.new()
	motion.position = screen
	motion.global_position = screen
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else 0
	send(motion)
	return screen

func mouse(point: Vector3, pressed: bool) -> void:
	var screen := hover(point)
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = screen
	event.global_position = screen
	event.pressed = pressed
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	send(event)

## A left click on the ground at `point`: she walks there (gm_pointer.gd:105-111).
## Before pressing, it checks (read-only) that the point is on screen, not over
## the hotbar or a name plate, and that no enemy is under the pointer, so the
## click is a walk and not an attack. Returns false (and clicks nothing) if
## not. Takes one step: the press is read by GameManager._process.
func click_ground(point: Vector3) -> bool:
	var screen := hover(point)
	var size := tree.root.get_visible_rect().size
	var on_screen := Rect2(Vector2.ZERO, size).grow(-8.0).has_point(screen)
	var ui := game.pointer_ui()
	var hud := game._hud
	var slot: int = hud.hotbar_slot_at(ui) if is_instance_valid(hud) else -2
	var plate: Variant = hud.loot_label_at(ui) if is_instance_valid(hud) else null
	var enemy := game._get_enemy_under_pointer()
	var ground := game._get_pointer_ground()
	note("click at (%.3f, %.3f): screen (%.1f, %.1f) of %s, hotbar %d, plate %s, enemy under pointer %s, ground under pointer %.3f m from the aim" % [
		point.x, point.z, screen.x, screen.y, str(size), slot, str(plate != null), str(enemy != null), flat(ground, point)])
	if not on_screen or slot != -2 or plate != null or enemy != null: return false
	mouse(point, true)
	await step()
	mouse(point, false)
	return true
