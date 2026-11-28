extends SceneTree
## Captures the 持仓 page with a currency and a goods CFD (用户 2026-11-26: 持仓界面显示手续费).
## Writes evidence/positions-fees.png. Not part of run_all (no checks).
func _initialize() -> void: call_deferred("run")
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
	for i in range(15): await process_frame
	var game := find_game(rig)
	game.save_enabled = false
	if is_instance_valid(game.system_screens): game.system_screens.hide()
	game.base.set_facility("exchange", 1)
	game.gold = 2000000
	game.exchange.open_cfd("x_col", 1, 888, 50000.0)
	game.exchange.open_cfd("build", -1, 20, 50000.0)
	if OS.get_environment("FINANCE") == "1":
		game.base.play_mode = "finance"
		game.exchange.open_forward("karlan", "建材包", 4, 0, true, 3)
		game.exchange.open_forward("lungmen", "建材包", 2, 0, true, 3)
		game.base.shelf.append(MaterialCatalog.create("建材包", 3))
		game.base.shelf.append(MaterialCatalog.create("建材包", 3))
		game.exchange.ship_forward(int(game.exchange.forwards[-1].id))
		game.exchange.buy_material("lungmen", "医疗包", 3)
	ExchangeScreen.tab = 2
	game.menu.show_station("exchange")
	for i in range(90): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../evidence/positions-%s.png" % ("finance" if OS.get_environment("FINANCE") == "1" else "fees"))
	if OS.get_environment("FINANCE") == "1":
		quit()
		return
	var c: Dictionary = game.exchange.cfds[0]
	game.market.advance_to(game.market.t + 600)
	ExchangeScreen.margin_card = int(c.id)
	var least := game.exchange.min_top_up(c)
	ExchangeScreen.margin_amount = ceilf(least) if least > 0.0 else 25000.0
	ExchangeScreen.build(game.menu)
	for i in range(20): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../evidence/positions-margin-card.png")
	quit()
