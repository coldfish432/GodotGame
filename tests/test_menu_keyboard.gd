extends SceneTree
## A10 front door (CHANGE-BRIEF.md failure case F4): the title, the save-slot
## list, the new-save page, the pause menu and the save card work from the
## keyboard alone. Every press here is a real key event (arrow keys, Enter,
## Esc) sent through Input.parse_input_event; no button is pressed by code.
## It reads only the focused control, its accessible name, which screen is up
## (title / slots / modal) and whether the process quits.
##
## Order: title → settings and back → 开始游戏 → slot 1 → new-save page →
## 开始 → base → Esc opens pause → Enter resumes (and must not open the PRTS
## terminal, which Enter also opens in the base) → Esc → down to 回到标题 →
## save card → 保存 → title → down to 退出 → Enter quits the game.
var failures := 0
var checks := 0
const DIR := "user://menu_keyboard_TEST_ONLY"

func _initialize() -> void: call_deferred("run")

func step(n: int = 1) -> void:
	for i in range(n):
		await physics_frame
		await process_frame

func check(label: String, passed: bool, detail: Variant = "") -> void:
	checks += 1
	print(("PASS " if passed else "FAIL ") + label + ("" if str(detail).is_empty() else "  " + str(detail)))
	if not passed: failures += 1

func clean() -> void:
	var dir := DirAccess.open(DIR)
	if dir == null: return
	for f in dir.get_files(): dir.remove(f)

## One key, pressed and released a frame apart, as a player would.
func key(code: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		Input.parse_input_event(e)
		await step(1)
	await step(1)

func focus_name() -> String:
	var f := root.gui_get_focus_owner()
	return "" if f == null else str(f.accessibility_name)

## The focused button's text keeps its own colour (found in the A10 film
## frames: a lit pause item went white on white when it took the focus).
func focus_readable() -> bool:
	var f := root.gui_get_focus_owner() as Button
	return f != null and f.get_theme_color("font_focus_color") == f.get_theme_color("font_color")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	SaveSlots.folder = DIR
	clean()
	SystemScreens.settings["auto_potion"] = ""
	var game := GameManager.new()
	var screens := SystemScreens.new()
	screens.game = game
	screens.launch = func(slot: int):
		game.save_path = SaveSlots.path(slot)
		root.add_child(game)
	game.system_screens = screens
	var layer := CanvasLayer.new()
	layer.layer = 30
	root.add_child(layer)
	layer.add_child(screens)
	SystemScreens._game = null
	screens.show_title()
	await step(3)

	# The title.
	check("the title opens with 开始游戏 focused", focus_name() == "Start game", focus_name())
	check("its focused text keeps its colour", focus_readable())
	await key(KEY_DOWN)
	check("down: 设置", focus_name() == "Settings", focus_name())
	await key(KEY_DOWN)
	check("down: 退出", focus_name() == "Quit", focus_name())
	await key(KEY_UP)
	check("up: 设置 again", focus_name() == "Settings", focus_name())
	await key(KEY_ENTER)
	check("Enter opens the settings with 确定 focused", screens._settings.visible and focus_name() == "Done", focus_name())
	await key(KEY_ENTER)
	check("Enter on 确定 closes them, focus back on 开始游戏", not screens._settings.visible and focus_name() == "Start game", focus_name())

	# Slots and the new-save page.
	await key(KEY_ENTER)
	check("Enter on 开始游戏 shows the slots, slot 1 focused", screens._slots.visible and focus_name() == "Save 1, empty", focus_name())
	await key(KEY_ENTER)
	check("Enter on an empty slot opens the new-save page, 开始 focused", is_instance_valid(screens._mode_card) and focus_name() == "Start", focus_name())
	await key(KEY_ENTER)
	for i in range(1200):
		if game.is_inside_tree() and not game.booting: break
		await step(1)
	await step(10)
	check("Enter on 开始 starts the new save", game.is_inside_tree() and not game.booting and not screens._title.visible)
	check("in play no menu button keeps the focus", root.gui_get_focus_owner() == null, focus_name())

	# Pause in the base. A new save may open first-visit cards: each Esc closes
	# one (TutorialSpotlight.go_back) until the pause menu opens.
	for i in range(8):
		if game.modal == "pause": break
		await key(KEY_ESCAPE)
	check("Esc opens the pause menu", game.modal == "pause", game.modal)
	check("继续作业 is focused", focus_name() == "Resume", focus_name())
	await key(KEY_ENTER)
	check("Enter on 继续作业 closes the menu", game.modal != "pause", game.modal)
	check("and the same Enter does not open the PRTS terminal", game.modal != "station", game.modal)
	# Control: with nothing open, Enter does open the terminal, so the check
	# above can see it. (A button acts when the key is released; in the frame
	# Enter went down the pause menu was still open, so the terminal stays shut.)
	await key(KEY_ENTER)
	check("control: Enter with nothing open opens the PRTS terminal", game.modal == "station", game.modal)
	await key(KEY_ESCAPE)
	for i in range(4):
		if game.modal.is_empty(): break
		await key(KEY_ESCAPE)
	check("Esc closes it", game.modal.is_empty(), game.modal)
	await key(KEY_ESCAPE)
	check("Esc opens it again, 继续作业 focused", game.modal == "pause" and focus_name() == "Resume", focus_name())
	# In the base 放弃合同 and 保存并退出 are not on the menu (no run to save).
	var seen: Array = []
	for i in range(3):
		await key(KEY_DOWN)
		seen.append(focus_name())
	check("down walks 设置, 按键设置, 回到标题", seen == ["Settings", "Key bindings", "Back to title"], seen)
	check("a focused pause item keeps its text colour", focus_readable())
	await key(KEY_ENTER)
	check("Enter asks 是否保存 with 保存 focused", focus_name() == "Save", focus_name())
	await key(KEY_ENTER)
	await step(5)
	check("Enter on 保存 saves and shows the title", screens._title.visible and SaveSlots.used(0))
	check("the title has 开始游戏 focused again", focus_name() == "Start game", focus_name())
	await key(KEY_DOWN)
	await key(KEY_DOWN)
	check("down twice: 退出", focus_name() == "Quit", focus_name())
	print("DOWNFALL TEST_MENU_KEYBOARD: %d checks / %d failures (before the last Enter)" % [checks, failures])
	if failures > 0:
		clean()
		quit(1)
		return
	clean()
	# The last check is the process itself: Enter on 退出 must quit (exit 0).
	# If it does not, the run hangs until the wrapper's timeout and fails.
	await key(KEY_ENTER)
	await step(30)
	print("FAIL Enter on 退出 did not quit")
	quit(1)
