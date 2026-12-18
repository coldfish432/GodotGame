extends SceneTree
## A9 probe: confirms, in the pinned engine, the Godot 4 names CLAUDE.md lists
## as unconfirmed, and how --fixed-fps relates to the physics step (the
## Exercise 3 "different physics rates" case). Prints one line per fact and
## exits 1 if any expected name is missing.
##   ./scripts/run-test.sh a9_probe_headless.gd 30

var _fails := 0
var _frames := 0
var _physics_deltas: Array[float] = []

func check(label: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: _fails += 1

func _initialize() -> void:
	print("engine ", Engine.get_version_info().string)
	check("class NavigationAgent3D", ClassDB.class_exists("NavigationAgent3D"))
	check("NavigationAgent3D.get_current_navigation_path()", ClassDB.class_has_method("NavigationAgent3D", "get_current_navigation_path"))
	check("NavigationAgent3D.get_current_navigation_path_index()", ClassDB.class_has_method("NavigationAgent3D", "get_current_navigation_path_index"))
	check("NavigationAgent3D.get_next_path_position()", ClassDB.class_has_method("NavigationAgent3D", "get_next_path_position"))
	check("class AStarGrid2D", ClassDB.class_exists("AStarGrid2D"))
	check("AStarGrid2D.get_id_path()", ClassDB.class_has_method("AStarGrid2D", "get_id_path"))
	check("AStarGrid2D.set_point_solid()", ClassDB.class_has_method("AStarGrid2D", "set_point_solid"))
	check("class ImmediateMesh", ClassDB.class_exists("ImmediateMesh"))
	check("ImmediateMesh.surface_begin()", ClassDB.class_has_method("ImmediateMesh", "surface_begin"))
	check("Godot 3 Navigation is gone", not ClassDB.class_exists("Navigation"))
	check("Godot 3 ImmediateGeometry is gone", not ClassDB.class_exists("ImmediateGeometry"))
	print("physics_ticks_per_second ", Engine.physics_ticks_per_second)

func _physics_process(delta: float) -> bool:
	_physics_deltas.append(delta)
	return false

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 30: return false
	var mean := 0.0
	for d in _physics_deltas: mean += d
	mean /= maxf(1.0, _physics_deltas.size())
	print("after %d frames: %d physics ticks, mean physics delta %.6f s" % [_frames, _physics_deltas.size(), mean])
	print("PROBE RESULT: %d failures" % _fails)
	quit(1 if _fails > 0 else 0)
	return true
