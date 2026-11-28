extends SceneTree
## Captures the 外汇 page (用户 2026-11-26: 货币的y轴单位长度变小，更多小数).
## Writes evidence/fx-axis-*.png. Not part of run_all (no checks).
var game: GameManager
func _initialize() -> void: call_deferred("run")
func step(count: int = 10) -> void:
	for i in range(count): await process_frame
func find_game(node: Node) -> GameManager:
	if node is GameManager: return node
	for child in node.get_children():
		var found := find_game(child)
		if found != null: return found
	return null
func run() -> void:
	var rig: Node = load("res://game/main.tscn").instantiate()
	rig.persist_sessions = false
	root.add_child(rig)
	await step(15)
	game = find_game(rig)
	game.save_enabled = false
	if is_instance_valid(game.system_screens): game.system_screens.hide()
	game.base.set_facility("exchange", 1)
	game.market.advance_to(game.market.t + 86400)
	game.gold = 2000000
	game.exchange.open_cfd(Currencies.cross("vic"), 1, 888, 50000.0)
	game.exchange.open_cfd(Currencies.cross("urs"), -1, 100, 50000.0)
	for cfg in [[1, "vic"], [1, "urs"], [0, "lmd"]]:
		ExchangeScreen.tab = 1
		ExchangeScreen.fx_list = cfg[0]
		ExchangeScreen.fx_selected = Currencies.cross(cfg[1]) if cfg[0] == 1 else Currencies.book(cfg[1])
		game.menu.show_station("exchange")
		await step(90)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../evidence/fx-axis-%s.png" % cfg[1])
	quit()
