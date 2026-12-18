extends Node

## Renders the 3D world in its own SubViewport, with the HUD/inventory panel
## outside it. It used to render at 640x360 and upscale 2x nearest for a
## chunky pixel look; the world now renders at the window's resolution with
## MSAA and FXAA (场景渲染统一改造案_v1 §4.1, 用户 2026-10-20: 角色用烘焙像素图，
## 场景用原始建模) — the characters keep their pixel sprites, the scene is drawn
## whole. GameManager itself is unaware of any of this; it just gets handed a
## ui_root to attach its CanvasLayers to instead of attaching them to itself
## (see GameManager.ui_root).

const RENDER_WIDTH := 1280
const RENDER_HEIGHT := 720
@export var persist_sessions := true

func _ready() -> void:
	# A card picked in 设置 → 画面 → 显卡 (GpuChoice): before anything is built,
	# the real game restarts once on it.
	if get_tree().current_scene == self:
		# config/name stays "downfall-godot": it names the user:// folder that holds the saves.
		get_window().title = "罗德岛的日常 · Rhodes Daily"
		SystemScreens.load_settings()
		if GpuChoice.apply_at_start(get_tree()): return
	var world_viewport := SubViewport.new()
	world_viewport.size = Vector2i(RENDER_WIDTH, RENDER_HEIGHT)
	world_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	world_viewport.msaa_3d = Viewport.MSAA_4X
	world_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA

	var world_layer := CanvasLayer.new()
	world_layer.layer = 0
	add_child(world_layer)

	var container := SubViewportContainer.new()
	container.stretch = true
	container.stretch_shrink = 1
	container.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	container.set_anchors_preset(Control.PRESET_FULL_RECT)
	world_layer.add_child(container)
	container.add_child(world_viewport)

	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 1
	add_child(ui_layer)

	var game := GameManager.new()
	game.save_enabled = persist_sessions
	game.ui_root = ui_layer
	# `-- --exchange` / `-- --ticker` (交易终端与盯盘小窗策划案_v1_0.md §1): the
	# exchange alone, no world drawn, no title, no sound.
	var user_args := OS.get_cmdline_user_args()
	var real := get_tree().current_scene == self
	# The slot last played (SaveSlots); the title picks one in the real game.
	if real:
		SystemScreens.load_settings()
		game.save_path = SaveSlots.path(clampi(int(SystemScreens.settings.get("save_slot", 0)), 0, SaveSlots.COUNT - 1))
	var own_save := false
	# Checking aids: `--save=user://x.json` plays another save, `--shot=path.png`
	# saves the window after a few seconds (`--shot=path.png@20` after 20).
	for arg in user_args:
		if arg.begins_with("--save="):
			game.save_path = arg.substr(7)
			own_save = true
		if arg.begins_with("--shot="): _shot_later(arg.substr(7))
	if real and ("--exchange" in user_args or "--ticker" in user_args):
		game.app_mode = "exchange" if "--exchange" in user_args else "ticker"
		world_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		container.hide()
		SystemScreens.load_settings()
		I18n.set_language(str(SystemScreens.settings.language))
		AudioServer.set_bus_mute(0, true)
		var window := get_window()
		if game.app_mode == "ticker":
			window.borderless = true
			window.always_on_top = true
			window.content_scale_size = TickerView.SIZE
			window.size = TickerView.SIZE
			window.title = "罗德岛盯盘"
		else:
			window.mode = Window.MODE_WINDOWED
			window.title = "罗德岛交易终端"
		world_viewport.add_child(game)
		return
	# Title, loading and settings only in the real game; tests instantiate this
	# scene under their own SceneTree and go straight in.
	if not real:
		world_viewport.add_child(game)
		return
	# Debug builds only, `-- --hotbar-test`: no title, no save, straight into a
	# contract with one of each flask in the pack, to drag them onto the bar.
	if OS.is_debug_build() and "--hotbar-test" in user_args:
		game.save_enabled = false
		world_viewport.add_child(game)
		await get_tree().process_frame
		await game.start_contract("city")
		for kind in ["A", "B", "C", "D", "rat", "ursus"]:
			game.inventory.add_stack(BaseCatalog.create_potion(kind))
		game.toggle_panel("inventory")
		return
	var system_layer := CanvasLayer.new()
	system_layer.layer = 30
	add_child(system_layer)
	# The real game (用户 2026-11-25): saves wait for the autosave, and closing
	# the window asks 保存/不保存 first (SystemScreens.ask_save).
	GmSave.deferred = true
	get_tree().auto_accept_quit = false
	# A10 save rules: only the real game gives the records file a path; a run
	# started with --script (every test and capture) leaves it empty unless it
	# asks with `-- --records`.
	if not "--script" in OS.get_cmdline_args() or "--records" in user_args:
		Records.path = Records.default_path()
		Records.load_file()
	var screens := SystemScreens.new()
	screens.game = game
	system_layer.add_child(screens)
	game.system_screens = screens
	# Picked on the title while another save was in play: straight in on it.
	if SystemScreens.pending_slot >= 0 or own_save:
		if not own_save: game.save_path = SaveSlots.path(SystemScreens.pending_slot)
		screens.slot = SystemScreens.pending_slot
		SystemScreens.pending_slot = -1
		await screens.show_loading_now()
		world_viewport.add_child(game)
		return
	# Nothing loads until a slot is picked on the title.
	_game = game
	screens.launch = func(slot: int):
		game.save_path = SaveSlots.path(slot)
		world_viewport.add_child(game)
	screens.show_title()
	GameMusic.play_title(self)

var _game: GameManager

func _exit_tree() -> void:
	# Quit from the title: the game was never added.
	if is_instance_valid(_game) and not _game.is_inside_tree(): _game.free()

## `path.png` or `path.png@seconds` (6 by default); several can be given.
func _shot_later(spec: String) -> void:
	var parts := spec.split("@")
	await get_tree().create_timer(float(parts[1]) if parts.size() > 1 else 6.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(parts[0])
