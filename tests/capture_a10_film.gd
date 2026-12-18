extends SceneTree

## A10 film capture choreography (filming, not game code; excluded from the
## export). Built on the A8 pitch driver (tests/ai_driver.gd plays combat by
## issuing the calls a click makes: Player.set_move_target, Player.attack,
## GameManager._interact). Keys are real InputEventKey events through
## Input.parse_input_event; menu buttons are pressed with the keyboard (arrow
## keys, Enter, Esc) or a real mouse click at the button's centre.
## Every input and every setup shortcut is logged with its frame number to
## user://<clip>-inputs.jsonl. Labelled "scripted input" in the films.
##
## godot --path <capture clone> --script res://tests/capture_a10_film.gd
##       --write-movie <out>.avi --fixed-fps 30 -- <clip> [seed] [--records]
## Clips (run in this order; they share the clone's user data folder):
##   extract  the launch path into a new save, camp 10|11 -> Closure -> E ->
##            Extract -> settlement (writes records.json: deepest mine floor)
##   front    a restart: the title reads the record back; keyboard menus,
##            settings, the save, the base, pause and resume
##   mine     a mine floor fought by the driver with the F3 AI overlay on
##   chase    a chase, then Esc -> 保存并退出 by keyboard, the reload, the
##            title, the save picked by keyboard, and the chase still running
##   death    the driver stands in a group without fighting until she falls;
##            the loss screen, and back at the base
##   regions  Lungmen, Sami and Siracusa, 12 s each
##   route    camp 10|11, Closure, Continue, the route map, floor 11
##   base     base walk and three stations

const FPS := 30.0
var rig: Node
var game: GameManager
var clip := ""
var log_lines: PackedStringArray = []
var frame := 0
var driver: AiDriver
var failed := false

func _initialize() -> void: call_deferred("run")

func note(event: String, data: Dictionary = {}) -> void:
	data["frame"] = frame
	data["t"] = snappedf(frame / FPS, 0.001)
	# Wall clock since the engine started: real seconds when run without
	# --write-movie (the first-sixty-seconds measurement), offline otherwise.
	data["wall_ms"] = Time.get_ticks_msec()
	data["event"] = event
	log_lines.append(JSON.stringify(data))
	print("[a10film] ", JSON.stringify(data))

func expect(what: String, ok: bool, data: Dictionary = {}) -> void:
	data["ok"] = ok
	data["what"] = what
	note("expect", data)
	if not ok: failed = true

func frames(n: int) -> void:
	for i in range(n):
		await process_frame
		frame += 1

func seconds(s: float) -> void:
	await frames(int(round(s * FPS)))

func find_game(node: Node) -> GameManager:
	if node == null: return null
	if node is GameManager: return node
	for child in node.get_children():
		var found := find_game(child)
		if found != null: return found
	return null

func key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)

func focus_name() -> String:
	var f := root.gui_get_focus_owner()
	return "" if f == null else str(f.accessibility_name)

func tap(code: Key, hold_after: float = 0.6) -> void:
	note("key", {"key": OS.get_keycode_string(code), "focus_before": focus_name()})
	key(code, true)
	await frames(2)
	key(code, false)
	await frames(1)
	await seconds(hold_after)

func click(at: Vector2) -> void:
	for pressed in [true, false]:
		var m := InputEventMouseMotion.new()
		m.position = at
		m.global_position = at
		Input.parse_input_event(m)
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
		await frames(3)

func find_button(node: Node, text: String) -> BaseButton:
	if node is BaseButton and node.is_visible_in_tree():
		var label := str(node.text) if "text" in node else ""
		if label.contains(text) or str(node.get_meta("label", "")).contains(text): return node
	for child in node.get_children():
		var found := find_button(child, text)
		if found != null: return found
	return null

## A real mouse click on the visible button whose text contains one of `texts`.
func click_button(texts: Array) -> bool:
	for text in texts:
		var b := find_button(root, text)
		if b == null: continue
		var at: Vector2 = b.get_viewport().get_screen_transform() * b.get_global_rect().get_center()
		note("click", {"button": text, "window_xy": [at.x, at.y]})
		await click(at)
		return true
	note("button_missing", {"texts": texts})
	return false

## First-visit PRTS cards: a real click on 知道了 ("Got it") until none is up.
func dismiss_cards() -> void:
	for i in range(4):
		if find_button(root, "知道了") == null: return
		await click_button(["知道了"])
		await seconds(0.8)

## Moves her toward `goal` the way a click on the ground does
## (Player.set_move_target), until within `near` m or `limit` s.
func walk_to(goal: Vector3, near: float = 1.4, limit: float = 15.0) -> void:
	note("move_target", {"to": [snappedf(goal.x, 0.01), snappedf(goal.z, 0.01)]})
	var n := 0
	while n < int(limit * FPS) and Vector2(game.player.global_position.x - goal.x, game.player.global_position.z - goal.z).length() > near:
		driver._move_toward(game, game.player, goal)
		await frames(1)
		n += 1
	game.player.clear_move_target()

## Let AiDriver play for `s` seconds (or until `stop` is true). A route or
## relic choice is held on screen before the driver takes it.
func play(s: float, stop: Callable = Callable(), route_hold: float = 3.0) -> void:
	var n := 0
	var held := 0
	while n < int(s * FPS):
		if stop.is_valid() and stop.call(): return
		if game.modal == "route" and held < int(route_hold * FPS):
			held += 1
		elif game.modal == "build" and held < int(2.5 * FPS):
			held += 1
		else:
			if game.modal in ["route", "build"]:
				note("driver_choice", {"modal": game.modal})
				held = 0
			driver.decide(game)
		await frames(1)
		n += 1

## The A8 way in: the main scene as a child (no title), saves off.
func boot(seed: int) -> void:
	rig = load("res://game/main.tscn").instantiate()
	rig.persist_sessions = false
	root.add_child(rig)
	await frames(20)
	game = find_game(rig)
	while game.booting: await frames(1)
	game.save_enabled = false
	if seed:
		game.fixed_map_seed = seed
		game.seed_rng(seed)
	driver = AiDriver.new()

## The real launch path: main.tscn as the current scene, so the title shows
## and saves work, as in the exported game.
func launch() -> void:
	change_scene_to_file("res://game/main.tscn")
	await seconds(3.0)
	driver = AiDriver.new()

func wait_for_game(limit: float = 40.0) -> void:
	var n := 0
	while n < int(limit * FPS):
		game = find_game(current_scene)
		if game != null and game.is_inside_tree() and not game.booting and not game.transitioning and not game.system_screens._loading.visible: return
		await frames(1)
		n += 1

func run() -> void:
	var args := OS.get_cmdline_user_args()
	clip = args[0] if args.size() > 0 else "mine"
	var seed := int(args[1]) if args.size() > 1 and args[1].is_valid_int() else 1729
	I18n.set_language("en")  # English UI to match the narration (the game ships both)
	SystemScreens.settings["language"] = "en"
	SystemScreens.settings["auto_potion"] = ""
	note("start", {"clip": clip, "seed": seed, "engine": Engine.get_version_info().string,
		"renderer": str(ProjectSettings.get_setting("rendering/renderer/rendering_method")),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"window": [root.size.x, root.size.y], "records": Records.path})
	match clip:
		"front": await front()
		"extract": await extract()
		"chase": await chase(seed)
		_:
			await boot(seed)
			match clip:
				"mine": await mine()
				"death": await death()
				"regions": await regions()
				"route": await route()
				"base": await base_tour()
	note("end", {"failed": failed})
	var f := FileAccess.open("user://%s-inputs.jsonl" % clip, FileAccess.WRITE)
	if f != null: f.store_string("\n".join(log_lines) + "\n")
	print("[a10film] log at ", ProjectSettings.globalize_path("user://%s-inputs.jsonl" % clip))
	if is_instance_valid(rig): rig.queue_free()
	await create_timer(0.3).timeout
	quit(1 if failed else 0)

## Esc until the pause menu is up (each Esc first closes a first-visit card),
## then Enter on Resume: the base with nothing open.
func clear_to_play() -> void:
	for i in range(8):
		if game.modal == "pause": break
		await tap(KEY_ESCAPE, 1.0)
	expect("pause open, Resume focused", game.modal == "pause" and focus_name() == "Resume", {"modal": game.modal, "focus": focus_name()})
	await seconds(1.0)
	await tap(KEY_ENTER, 1.0)

## The real launch path into a new save, then camp 10|11 and its fixed
## extraction through Closure, then the settlement, which writes the record.
## Setup: the camp unlocked in memory, standing in for floors 1-10.
func extract() -> void:
	await launch()
	await seconds(1.5)
	expect("title up, 开始游戏 focused, no record yet", focus_name() == "Start game", {"focus": focus_name(), "record_mine": Records.best("mine"), "path": Records.path})
	await tap(KEY_ENTER, 1.5)
	expect("slot 1 empty and focused", focus_name() == "Save 1, empty", {"focus": focus_name()})
	await tap(KEY_ENTER, 2.0)
	expect("new-save page, Start focused", focus_name() == "Start", {"focus": focus_name()})
	await tap(KEY_ENTER, 0.5)
	await wait_for_game()
	await seconds(3.0)
	expect("in the base", game != null and game.in_base)
	await clear_to_play()
	game.base.unlock_camp("mine", 10)
	note("setup_unlock_camp", {"region": "mine", "depth": 10, "why": "stands in for walking floors 1-10"})
	note("start_contract", {"region": "mine", "camp": 10, "how": "GameManager.start_contract, what the dispatch console calls"})
	await game.start_contract("mine", 10)
	await seconds(2.0)
	expect("in the camp", game.in_camp, {"floor": game.floor_number})
	var closure: Vector3 = game.world_map.encounter_node.global_position if is_instance_valid(game.world_map.encounter_node) else game.player.global_position
	await walk_to(closure, 1.6, 25.0)
	await seconds(0.5)
	await tap(KEY_E, 2.0)
	note("modal", {"modal": game.modal})
	await dismiss_cards()
	await seconds(1.0)
	if not await click_button(["Extract", "撤离"]):
		note("fallback_camp_extract", {"why": "no Extract button on screen; GameManager.camp_extract is what that button calls"})
		game.camp_extract()
	await seconds(10.0)
	expect("records.json has the mine record", Records.best("mine") >= 10 and FileAccess.file_exists(Records.path), {"best": Records.best("mine"), "path": Records.path})

## A new process: the title reads records.json back (the restart), then the
## launch path by keyboard only, the base, pause and resume.
func front() -> void:
	await launch()
	await seconds(2.5)
	expect("title up, 开始游戏 focused, record read back", focus_name() == "Start game" and Records.best("mine") >= 10, {"focus": focus_name(), "record_mine": Records.best("mine")})
	await tap(KEY_DOWN)
	await tap(KEY_DOWN)
	await tap(KEY_UP)
	expect("settings focused", focus_name() == "Settings", {"focus": focus_name()})
	await tap(KEY_ENTER, 2.5)
	await tap(KEY_ENTER, 1.0)
	expect("back on 开始游戏", focus_name() == "Start game", {"focus": focus_name()})
	await tap(KEY_ENTER, 1.5)
	expect("slots up, slot 1 used", focus_name() == "Save 1, used", {"focus": focus_name()})
	await tap(KEY_ENTER, 0.5)
	await wait_for_game()
	await seconds(3.0)
	expect("in the base", game != null and game.in_base)
	# Each Esc first closes whatever card the arrival opened; then the pause menu.
	for i in range(6):
		if game.modal == "pause": break
		await tap(KEY_ESCAPE, 1.5)
	expect("pause open, Resume focused", game.modal == "pause" and focus_name() == "Resume", {"modal": game.modal, "focus": focus_name()})
	await tap(KEY_DOWN, 0.6)
	await tap(KEY_UP, 0.6)
	await tap(KEY_ENTER, 1.5)
	expect("resumed", game.modal != "pause", {"modal": game.modal})
	# A short walk at the base (the click path: set_move_target).
	var goal: Vector3 = game.base_map.station("dispatch").position
	await walk_to(goal, 1.4, 10.0)
	await seconds(2.0)

## A mine floor fought by the driver, with the F3 overlay on.
func mine() -> void:
	note("start_contract", {"region": "mine", "how": "GameManager.start_contract, what the dispatch console calls"})
	await game.start_contract("mine")
	await seconds(1.0)
	await tap(KEY_F3, 0.5)
	expect("overlay on", game.ai_overlay.visible)
	var first := game.floor_number
	await play(70.0, func(): return game.floor_number > first and not game.transitioning)
	note("floor", {"floor": game.floor_number})
	await play(5.0)

## Save and quit mid-chase, by keyboard, and pick the save up again.
func chase(seed: int) -> void:
	await launch()
	await tap(KEY_ENTER, 1.5)  # 开始游戏
	expect("slot 1 used and focused", focus_name() == "Save 1, used", {"focus": focus_name()})
	await tap(KEY_ENTER, 0.5)
	await wait_for_game()
	await seconds(1.0)
	for i in range(4):
		if game.modal.is_empty(): break
		await tap(KEY_ESCAPE, 1.0)
	game.fixed_map_seed = seed
	game.seed_rng(seed)
	note("start_contract", {"region": "mine", "seed": seed, "how": "GameManager.start_contract, what the dispatch console calls"})
	await game.start_contract("mine")
	await seconds(1.0)
	game.player.invulnerable = false
	await tap(KEY_F3, 0.5)
	# The nearest idle enemy; walk at it until it chases.
	var target: Enemy = null
	for e in game.floor_enemies():
		if e is Enemy and not e is Boss and e.behavior == Enemy.Behavior.NORMAL and e.state == Enemy.State.IDLE:
			if target == null or game.player.global_position.distance_to(e.global_position) < game.player.global_position.distance_to(target.global_position): target = e
	expect("an idle enemy", target != null)
	if target == null: return
	var n := 0
	while n < int(20 * FPS) and target.state != Enemy.State.CHASING:
		driver._move_toward(game, game.player, target.global_position)
		await frames(1)
		n += 1
	game.player.clear_move_target()
	expect("it chases", target.state == Enemy.State.CHASING, {"aggro": target.aggro})
	# Step back from it for a moment, still in its sight, so it keeps after her.
	var away := game.player.global_position + (game.player.global_position - target.global_position).normalized() * 6.0
	away = game.world_map.nearest_walkable(away)
	await walk_to(away, 1.0, 1.2)
	var id := int(target.get_meta("floor_id", -1))
	var before := {"state": target.state, "aggro": snappedf(target.aggro, 0.1), "at": [snappedf(target.global_position.x, 0.01), snappedf(target.global_position.z, 0.01)], "floor_id": id}
	note("before_save", before)
	await tap(KEY_ESCAPE, 1.0)
	expect("pause open", game.modal == "pause", {"focus": focus_name()})
	for i in range(4): await tap(KEY_DOWN, 0.4)
	expect("Save and quit focused", focus_name() == "Save and quit", {"focus": focus_name()})
	await seconds(0.8)
	await tap(KEY_ENTER, 3.0)
	# The scene reloads to the title; pick the same save by keyboard.
	await seconds(1.0)
	await tap(KEY_ENTER, 1.5)
	expect("slot 1 focused after the reload", focus_name() == "Save 1, used", {"focus": focus_name()})
	await tap(KEY_ENTER, 0.5)
	await wait_for_game()
	var again: Enemy = null
	for e in RunSave.floor_pieces(game):
		if e is Enemy and int(e.get_meta("floor_id", -1)) == id: again = e
	if again != null:
		note("first_frame_after_load", {"state": again.state, "aggro": snappedf(again.aggro, 0.1), "at": [snappedf(again.global_position.x, 0.01), snappedf(again.global_position.z, 0.01)], "home": [snappedf(again.home_position.x, 0.01), snappedf(again.home_position.z, 0.01)]})
	await seconds(0.5)
	await tap(KEY_F3, 0.2)
	if again != null:
		note("after_load", {"state": again.state, "aggro": snappedf(again.aggro, 0.1), "at": [snappedf(again.global_position.x, 0.01), snappedf(again.global_position.z, 0.01)]})
	expect("the chase survived the reload", again != null and again.state == Enemy.State.CHASING)
	await seconds(6.0)

## A genuine death: the driver walks into the nearest group and does not
## fight back. Then the loss screen and the base.
func death() -> void:
	note("start_contract", {"region": "mine", "how": "GameManager.start_contract, what the dispatch console calls"})
	await game.start_contract("mine")
	await seconds(1.0)
	await tap(KEY_F3, 0.3)
	var n := 0
	while n < int(90 * FPS) and game.player.hp > 0 and not game.in_base and game.modal != "settlement":
		var target := driver._nearest_enemy(game, game.player)
		if is_instance_valid(target): driver._move_toward(game, game.player, target.global_position)
		await frames(1)
		n += 1
	note("fell", {"hp": game.player.hp, "modal": game.modal, "seconds": snappedf(n / FPS, 0.1)})
	expect("she fell in combat", game.player.hp <= 0 or game.modal == "settlement")
	await seconds(8.0)
	note("modal", {"modal": game.modal})
	for t in [["Return", "返回"], ["Confirm", "确认"], ["OK", "确定"]]:
		if find_button(root, t[0]) != null or find_button(root, t[1]) != null:
			await click_button(t)
			break
	await seconds(6.0)
	note("state", {"in_base": game.in_base, "modal": game.modal})

func regions() -> void:
	for region in ["city", "snow", "siracusa"]:
		note("start_contract", {"region": region})
		await game.start_contract(region)
		await seconds(0.5)
		await play(12.0)
		note("settle_for_next_region", {"why": "ends the contract so the next region can start; not shown in the film"})
		game.settle(true)
		await seconds(1.0)

## The route map, from camp 10|11: Closure's "Continue" opens the next
## ten-floor block's map. Setup: the camp unlocked in memory (logged), standing
## in for floors 1-10. (The first take teleported beside a floor-1 descent
## marker; an elite stood there and she fell in a second, so no map was shown.)
func route() -> void:
	game.base.unlock_camp("mine", 10)
	note("setup_unlock_camp", {"region": "mine", "depth": 10, "why": "stands in for walking floors 1-10"})
	note("start_contract", {"region": "mine", "camp": 10, "how": "GameManager.start_contract, what the dispatch console calls"})
	await game.start_contract("mine", 10)
	await seconds(2.0)
	expect("in the camp", game.in_camp, {"floor": game.floor_number})
	var closure: Vector3 = game.world_map.encounter_node.global_position if is_instance_valid(game.world_map.encounter_node) else game.player.global_position
	await walk_to(closure, 1.6, 25.0)
	await seconds(0.5)
	await tap(KEY_E, 2.0)
	await dismiss_cards()
	await seconds(1.0)
	await click_button(["Continue", "继续"])
	await seconds(1.5)
	await dismiss_cards()
	note("modal", {"modal": game.modal})
	expect("the route map is open", game.modal == "route", {"modal": game.modal, "floor": game.floor_number})
	await seconds(5.0)
	if game.modal == "route":
		note("driver_choice", {"modal": "route", "call": "GameManager.advance(0)", "why": "what the first node's button calls"})
		game.advance(0)
	await seconds(7.0)
	note("floor", {"floor": game.floor_number})
	expect("on floor 11", game.floor_number == 11, {"floor": game.floor_number})

## The base: walk, then three stations. Setup: exchange and research set
## built in memory (a fresh state has them unbuilt); screens opened through
## open_station / open_exchange, what the station hotkey or E does.
func base_tour() -> void:
	await seconds(1.5)
	for id in ["dispatch", "workbench"]:
		await walk_to(game.base_map.station(id).position, 1.4, 15.0)
		await seconds(0.8)
	game.base.set_facility("exchange", 1)
	game.base.set_facility("research", 1)
	note("setup_facilities", {"built": ["exchange", "research"], "why": "fresh state has them unbuilt"})
	note("open_station", {"id": "contracts"})
	game.open_station("contracts")
	await seconds(4.0)
	game.close_modal()
	note("open_exchange")
	game.open_exchange()
	await seconds(5.0)
	game.close_modal()
	note("open_station", {"id": "research"})
	game.open_station("research")
	await seconds(4.0)
	game.close_modal()
	await seconds(1.0)
