extends SceneTree
## Screenshots of the 策略 page's 基金 view (玩家资金闭环修订案 v0.6 第六期 §3.8):
## the list, a running fund, a new one; and the 证券 tab's funds and an open bond
## issue (第五期). evidence/rhodes-fund-*.png. Not part of run_all.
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
	root.get_texture().get_image().save_png("res://../evidence/rhodes-fund-%s.png" % name)
func run() -> void:
	var rig: Node = load("res://game/main.tscn").instantiate()
	rig.persist_sessions = false
	root.add_child(rig)
	await step(15)
	game = find_game(rig)
	game.save_enabled = false
	game.gold = 30000000
	game.base.set_facility("exchange", BaseCatalog.facility_max("exchange"))
	var m := game.market
	for i in range(4): m.advance_to(m.t + 86400)
	var rf := game.exchange.rfunds
	rf.create(3000000.0, [["S1", 0.5], ["S3", 0.3], ["S8", 0.2]], 0.02, 0.2)
	var f: Dictionary = rf.list[0]
	for i in range(8):
		m.advance_to(m.t + 86400)
		rf._day = -1
		rf.new_day()
	f.week = MarketState.day_key(m.t) - RhodesFunds.REDEEM_DAYS
	rf._week(f)
	game.open_exchange()
	await step(30)
	ExchangeScreen.tab = 7
	AssetsScreen.strat_mode = 1
	AssetsScreen.rfund_pick = int(f.id)
	await shot("running")
	AssetsScreen.rf_picks = [["S1", 0.5], ["S3", 0.5]]
	AssetsScreen.rf_bt = rf.backtest(AssetsScreen.rf_picks, 1000000.0)
	await shot("backtest")
	AssetsScreen.strat_mode = 0
	await shot("strategies")
	ExchangeScreen.tab = 5
	AssetsScreen.asset_tab = 3
	m.issues._announce(m, "columbia", "col", 2.0e12, MarketState.day_key(m.t) - MarketIssues.NOTICE_DAYS)
	m.issues._day_step(m, MarketState.day_key(m.t))
	await shot("securities")
	quit()
