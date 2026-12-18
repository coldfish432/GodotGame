extends SceneTree
## A10 save rules, the parts outside the records file (CHANGE-BRIEF.md):
## 1. test isolation on Windows: under scripts/run-test.sh, user:// resolves
##    inside ../scratch-home (APPDATA is redirected), never the real folder;
## 2. the main save: a save written by a newer version is never overwritten
##    and its .bak is not loaded in its place; the game stays playable.
var failures := 0
var checks := 0
const PATH := "user://save_rules_TEST_ONLY.json"

func _initialize() -> void: call_deferred("run")

func step(n: int = 1) -> void:
	for i in range(n):
		await physics_frame
		await process_frame

func check(label: String, passed: bool, detail: Variant = "") -> void:
	checks += 1
	print(("PASS " if passed else "FAIL ") + label + ("" if str(detail).is_empty() else "  " + str(detail)))
	if not passed: failures += 1

func put(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func clean() -> void:
	for suffix in SaveSlots.SUFFIXES:
		if FileAccess.file_exists(PATH + suffix): DirAccess.remove_absolute(PATH + suffix)

func run() -> void:
	# 1. Where user:// is during a wrapped test run.
	var user_dir := OS.get_user_data_dir().replace("\\", "/").to_lower()
	var scratch := OS.get_environment("APPDATA").replace("\\", "/").to_lower()
	print("user data dir: ", OS.get_user_data_dir(), "  APPDATA: ", OS.get_environment("APPDATA"))
	if OS.get_environment("RUN_TEST_REAL_APPDATA") == "1":
		print("SKIP isolation check: RUN_TEST_REAL_APPDATA=1")
	else:
		check("APPDATA points at the scratch folder", scratch.ends_with("/scratch-home"), scratch)
		check("user:// resolves inside it", user_dir.begins_with(scratch), user_dir)
	check("Records.path is empty in a test session", Records.path.is_empty())

	# 2. A newer main save is never overwritten.
	clean()
	var newer := JSON.stringify({"version": 4, "gold": 999999, "base": {}, "note": "written by a later build"})
	var older_bak := JSON.stringify({"version": 3, "gold": 4242, "base": {}})
	put(PATH, newer)
	put(PATH + ".bak", older_bak)
	var game := GameManager.new()
	game.fixed_map_seed = 1729
	game.save_path = PATH
	game.save_enabled = true
	root.add_child(game)
	await step(10)
	check("a version-4 save turns saving off", not game.save_enabled)
	check("its .bak is not loaded in its place", game.gold != 4242, game.gold)
	game.gold = 123
	game.save_base()
	game.saves.flush()
	await step(2)
	check("the newer file's bytes are unchanged after a save attempt", FileAccess.get_file_as_string(PATH) == newer)
	check("the .bak is unchanged too", FileAccess.get_file_as_string(PATH + ".bak") == older_bak)
	check("the game is still running (playable)", game.is_inside_tree() and is_instance_valid(game.player))
	game.queue_free()
	await step(2)
	clean()
	print("DOWNFALL TEST_SAVE_RULES: %d checks / %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
