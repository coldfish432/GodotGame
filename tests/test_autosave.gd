extends SceneTree
## 自动保存 (用户 2026-11-25): in the real game a save only marks the account
## changed and is written every few minutes (设置 → 自动保存), at once when a
## contract starts or ends; leaving asks 保存/不保存.
var failures := 0
const PATH := "user://autosave_TEST_ONLY.json"
func _initialize() -> void: call_deferred("run")
func step(n: int = 1) -> void:
	for i in range(n):
		await physics_frame
		await process_frame
func check(label: String, passed: bool, detail: Variant = null) -> void:
	print(("PASS " if passed else "FAIL ") + label + ("" if detail == null or passed else "  %s" % str(detail)))
	if not passed: failures += 1

func on_disk() -> Dictionary:
	if not FileAccess.file_exists(PATH): return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return d if d is Dictionary else {}

func clean() -> void:
	for suffix in ["", ".bak", ".tmp", ".market", ".market.bak", ".market.tmp"]:
		if FileAccess.file_exists(PATH + suffix): DirAccess.remove_absolute(PATH + suffix)

func run() -> void:
	clean()
	var game := GameManager.new()
	game.save_enabled = false
	game.fixed_map_seed = 1729
	root.add_child(game)
	await step(8)
	game.save_path = PATH
	game.save_enabled = true
	GmSave.deferred = true
	var minutes := int(SystemScreens.settings.get("autosave_minutes", 10))
	SystemScreens.settings.autosave_minutes = 10
	check("10 minutes unless set", GmSave.autosave_minutes() == 10)

	game.gold = 1000
	game.save_base()
	check("a slot with no file yet is written at once", int(on_disk().get("gold", -1)) == 1000)
	game.gold = 2000
	game.save_base()
	check("then a save only marks the account changed", int(on_disk().get("gold", -1)) == 1000 and game.saves.dirty)
	game.saves.autosave_tick()
	check("nothing is written before its time", int(on_disk().get("gold", -1)) == 1000)
	game.save_base(true)
	check("a contract starting is written at once", int(on_disk().get("gold", -1)) == 2000 and bool(on_disk().get("active_contract", false)) and not game.saves.dirty)
	game.gold = 3000
	game.save_base(true)
	check("in the field it waits again", int(on_disk().get("gold", -1)) == 2000)
	game.saves._last_write -= 11 * 60000
	game.saves.autosave_tick()
	check("after 10 minutes the autosave writes it", int(on_disk().get("gold", -1)) == 3000 and not game.saves.dirty)
	game.gold = 4000
	game.save_base()
	check("the contract ending is written at once", int(on_disk().get("gold", -1)) == 4000 and not bool(on_disk().get("active_contract", true)))
	SystemScreens.settings.autosave_minutes = 30
	game.gold = 5000
	game.save_base()
	game.saves._last_write -= 11 * 60000
	game.saves.autosave_tick()
	check("set to 30 minutes, 11 are not enough", int(on_disk().get("gold", -1)) == 4000 and game.saves.dirty)
	SystemScreens.settings.autosave_minutes = 7
	check("a value not offered falls back to 10", GmSave.autosave_minutes() == 10)

	game.leave_game(false)
	check("不保存 leaves the disk as it was and writes nothing after", int(on_disk().get("gold", -1)) == 4000 and not game.save_enabled)
	game.save_base()
	game.saves.save_now()
	check("not even a forced write", int(on_disk().get("gold", -1)) == 4000)
	game.save_enabled = true
	game.gold = 6000
	game.save_base()
	game.leave_game(true)
	check("保存 writes what was pending, then stops", int(on_disk().get("gold", -1)) == 6000 and not game.save_enabled)

	GmSave.deferred = false
	SystemScreens.settings.autosave_minutes = minutes
	clean()
	print("TEST_AUTOSAVE: %d failures" % failures)
	quit(1 if failures > 0 else 0)
