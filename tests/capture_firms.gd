extends SceneTree
## Screenshots of the firms page (势力与企业经济模型策划案 v0.2 §7.2): the
## listed by region with *ST, the IPO calendar, a regional index on the market
## page. evidence/firms-*.png. Not part of run_all.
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
func shot(name: String) -> void:
	game.menu.show_station("exchange")
	await step(12)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../evidence/firms-%s.png" % name)
func run() -> void:
	var rig: Node = load("res://game/main.tscn").instantiate()
	rig.persist_sessions = false
	root.add_child(rig)
	await step(15)
	game = find_game(rig)
	game.save_enabled = false
	game.gold = 500000
	game.base.set_facility("exchange", 1)
	var m := game.market
	for i in range(4): m.advance_to(m.t + 86400)
	m.firms.f_of("rose").st = 1
	m.firms.announce_ipo(m, "boris")
	m.firms.announce_ipo(m, "tashan")
	game.exchange.securities.subscribe("boris", 50000.0)
	m.firms.tenders.append({"firm": "fastrun", "price": 120.0, "until": m.t + 3 * 86400, "by": "sunvalley"})
	game.open_exchange()
	await step(30)
	ExchangeScreen.tab = 6
	AssetsScreen.firm_view = 0
	await shot("listed")
	AssetsScreen.firm_view = 1
	AssetsScreen.ipo_pick = "boris"
	await shot("ipo")
	AssetsScreen.firm_view = 2
	await shot("tenders")
	ExchangeScreen.tab = 0
	ExchangeScreen.filter = 2
	ExchangeScreen.selected = "reg:kazimierz"
	await shot("region-index")
	quit()
