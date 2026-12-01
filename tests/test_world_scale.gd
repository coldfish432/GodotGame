extends SceneTree
## 用户 2026-11-30 (给 WORLD_SCALE 留出一个接口……新存档开启时有一个设置页，档位
## 50w 和 20w): the world's scale chosen on the new-save page (1,000,000 /
## 500,000 / 200,000), the market built at it, kept in the save, a save loaded
## at its own scale; a smaller world is as much thinner for Rhodes.
## Exits non-zero on a failure.
var failures := 0
const DIR := "user://world_scale_TEST_ONLY"
const T0 := 1791972000
func _initialize() -> void: call_deferred("run")
func step(n: int = 1) -> void:
	for i in range(n):
		await physics_frame
		await process_frame
func check(label: String, passed: bool, detail: Variant = null) -> void:
	print(("PASS " if passed else "FAIL ") + label + ("" if passed or detail == null else "  " + str(detail)))
	if not passed: failures += 1

func clean() -> void:
	var dir := DirAccess.open(DIR)
	if dir == null: return
	for f in dir.get_files(): dir.remove(f)

func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	# --- The scale itself ----------------------------------------------------------------------
	check("the default is 1,000,000, with 500,000 and 200,000 to pick", is_equal_approx(MarketState.WORLD_SCALE, 1000000.0) and MarketState.SCALES == [1000000.0, 500000.0, 200000.0])
	var rev0 := float(FirmCatalog.info("swire").revenue)
	var cash0 := float(FactionAICatalog.info("lungmen").cash)
	var big := MarketState.new()
	big.start(T0, 19)
	while big.t + 3600 <= T0 + 86400: big._step(3600)
	var d_big := 0.0
	for b in big.books.values():
		if not b.fx and not b.faction.is_empty(): d_big += big.depth(b.id)
	var cash_b := 0.0
	for f in big.actors.factions: cash_b += float(big.actors.factions[f].cash)
	MarketState.set_scale(200000.0)
	check("200,000: the catalogs, the depth and the crowds a fifth", absf(float(FirmCatalog.info("swire").revenue) - rev0 * 0.2) < 1.0 and absf(float(FactionAICatalog.info("lungmen").cash) - cash0 * 0.2) < 1.0
		and is_equal_approx(MarketState.DEPTH_LMD, 200000.0 * 200000.0) and is_equal_approx(MarketActors.CROWD_CASH, 30000000.0 * 200000.0)
		and is_equal_approx(CreditPool.MIN_SUPPLY, 1000000.0 * 200000.0) and is_equal_approx(MarketFxFlows.FUND_CASH, 1000000.0 * 200000.0) and is_equal_approx(MarketLedgers.TRADE_ONLY, 3000.0 * 200000.0))
	var small := MarketState.new()
	small.start(T0, 19)
	while small.t + 3600 <= T0 + 86400: small._step(3600)
	check("a market started now is at 200,000", is_equal_approx(small.scale, 200000.0) and is_equal_approx(big.scale, 1000000.0))
	var d_small := 0.0
	for b in small.books.values():
		if not b.fx and not b.faction.is_empty(): d_small += small.depth(b.id)
	check("its books a fifth as deep (%.0f亿 against %.0f亿)" % [d_small / 1e8, d_big / 1e8], absf(d_small / d_big - 0.2) < 0.01)
	var cash_s := 0.0
	for f in small.actors.factions: cash_s += float(small.actors.factions[f].cash)
	check("the factions' money a fifth (%.0f亿 against %.0f亿)" % [cash_s / 1e8, cash_b / 1e8], absf(cash_s / cash_b - 0.2) < 0.01)
	# A week runs at it (the books balance, nothing blows up).
	MoneyAudit.enabled = true
	var aud := MarketState.new()
	aud.start(T0, 23)
	for d in range(8):
		while aud.t + 3600 <= T0 + (d + 1) * 86400: aud._step(3600)
	var worst := 0.0
	for h in aud.audit.history: worst = maxf(worst, absf(float(h.residual)))
	MoneyAudit.enabled = false
	var u := 0.0
	for r in RegionCatalog.ORDER: u += aud.households.unemployment(r) / RegionCatalog.ORDER.size()
	check("a week at 200,000: the books balance (worst day %.0f), unemployment %.1f%%" % [worst, u * 100.0], worst < 1e6 and u < 0.2)
	# --- Saved and loaded at its own scale ------------------------------------------------------
	var data := small.to_data()
	MarketState.set_scale(1000000.0)
	var back := MarketState.new()
	back.load_data(data)
	check("loaded under another scale: its own (200,000), its world kept", is_equal_approx(MarketState.WORLD_SCALE, 200000.0) and is_equal_approx(back.scale, 200000.0)
		and absf(float(back.actors.factions.lungmen.cash) - float(small.actors.factions.lungmen.cash)) < 1.0 and back.firms.firms.size() == small.firms.firms.size())
	var old := big.to_data()
	old.erase("world_scale")
	var legacy := MarketState.new()
	legacy.load_data(old)
	check("a save from before the scale: the default, its world rebuilt", is_equal_approx(MarketState.WORLD_SCALE, 1000000.0) and is_equal_approx(legacy.scale, 1000000.0))
	# --- The new-save page ----------------------------------------------------------------------
	DirAccess.make_dir_recursive_absolute(DIR)
	SaveSlots.folder = DIR
	clean()
	var game := GameManager.new()
	var screens := SystemScreens.new()
	screens.game = game
	screens.launch = func(slot: int):
		game.save_path = SaveSlots.path(slot)
		root.add_child(game)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	layer.add_child(screens)
	SystemScreens._game = null
	screens.show_title()
	await step(2)
	screens._show_slots(true)
	await step(1)
	screens._pick(0)
	await step(1)
	var page: Control = screens._mode_card
	check("an empty slot opens the new-save page: play mode, world scale, 开始",
		is_instance_valid(page) and page.find_child("Mode_full", true, false) != null and page.find_child("Mode_finance", true, false) != null
		and page.find_child("Scale_1000000", true, false) != null and page.find_child("Scale_500000", true, false) != null and page.find_child("Scale_200000", true, false) != null
		and page.find_child("Start", true, false) != null and not game.is_inside_tree())
	check("1,000,000 and the full game picked to begin with", screens._pick_scale == 1000000.0 and screens._pick_mode == "full")
	(page.find_child("Scale_500000", true, false) as Button).pressed.emit()
	await step(1)
	page = screens._mode_card
	check("500,000 picked", screens._pick_scale == 500000.0 and (page.find_child("Scale_500000", true, false) as Button) != null)
	(page.find_child("Start", true, false) as Button).pressed.emit()
	await step(2)
	while not game.is_inside_tree() or game.booting: await step(1)
	check("开始: the save's market is at 500,000", is_equal_approx(game.market.scale, 500000.0) and is_equal_approx(MarketState.WORLD_SCALE, 500000.0))
	game.save_base()
	MarketState.set_scale(1000000.0)
	var reread := MarketState.new()
	check("and its file says so", reread.load_file(game.market_path()) and is_equal_approx(reread.scale, 500000.0))
	layer.queue_free()
	game.queue_free()
	await step(3)
	clean()
	DirAccess.remove_absolute(DIR)
	MarketState.set_scale(MarketState.SCALE_DEFAULT)
	BaseState.frozen_clock = 0
	print("TEST_WORLD_SCALE: %d failures" % failures)
	quit(1 if failures > 0 else 0)
