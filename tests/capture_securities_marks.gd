extends SceneTree
## Captures the 证券 page with a fund and two bonds held (用户 2026-11-30: 浮动线、
## 浮动盈亏): evidence/securities-marks.png. Not part of run_all (no checks).
## Quits on its own after 150 s whatever happens.
var game: GameManager
func _initialize() -> void:
	call_deferred("run")
	create_timer(150.0).timeout.connect(func(): quit(1))
func step(n: int = 1) -> void:
	for i in range(n):
		await physics_frame
		await process_frame
func find_game(node: Node) -> GameManager:
	if node is GameManager: return node
	for c in node.get_children():
		var g := find_game(c)
		if g != null: return g
	return null
func shot(name: String) -> void:
	for i in range(30): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../evidence/%s.png" % name)

func run() -> void:
	SystemScreens.settings.tutorial_tips = false
	var rig: Node = load("res://game/main.tscn").instantiate()
	rig.persist_sessions = false
	root.add_child(rig)
	await step(15)
	game = find_game(rig)
	game.save_enabled = false
	SystemScreens.settings.tutorial_step = TutorialCard.STEPS.size()
	game.base.max_facilities()
	game.gold = 5000000
	var m := game.market
	for i in range(3): m.advance_to(m.t + 86400)
	var sec := game.exchange.securities
	game.base.receive(MaterialCatalog.create(Economy.GOLD_ID, 10))
	sec.buy_fund(str(sec.fund_ids()[0]), 5.0)
	sec.buy_bond("lmd", 200000.0, 7)
	sec.buy_bond("firm:raythean", 150000.0, 3)
	for i in range(2): m.advance_to(m.t + 86400)
	game.open_station("exchange")
	await step(10)
	ExchangeScreen.tab = 5
	AssetsScreen.asset_tab = 3
	AssetsScreen.gold_pick = 0
	ExchangeScreen.build(game.menu)
	await shot("securities-marks")
	quit()
