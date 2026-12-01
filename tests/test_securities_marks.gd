extends SceneTree
## 用户 2026-11-30 (有浮动线能看吗 → 加上): the 证券 page shows the picked
## fund's NAV line and its cost, worth and gain, and each bond held its gain.
## Headless (no window). Exits non-zero on a failure.
var game: GameManager
var failures := 0
func _initialize() -> void: call_deferred("run")
func step(n: int = 1) -> void:
	for i in range(n):
		await physics_frame
		await process_frame
func check(label: String, passed: bool, detail: Variant = null) -> void:
	print(("PASS " if passed else "FAIL ") + label + ("" if passed or detail == null else "  " + str(detail)))
	if not passed: failures += 1

static func texts(node: Node, out: Array) -> Array:
	if node is Label: out.append((node as Label).text)
	for c in node.get_children(): texts(c, out)
	return out

static func curves(node: Node) -> int:
	var n := 1 if node is AssetsScreen.LineCurve else 0
	for c in node.get_children(): n += curves(c)
	return n

func run() -> void:
	SystemScreens.settings.tutorial_tips = false
	SystemScreens.settings.tutorial_step = TutorialCard.STEPS.size()
	game = GameManager.new()
	game.save_enabled = false
	game.fixed_map_seed = 1729
	game.fixed_market_seed = 77
	root.add_child(game)
	await step(3)
	game.base.max_facilities()
	game.gold = 5000000
	var m := game.market
	for i in range(3): m.advance_to(m.t + 86400)
	var sec := game.exchange.securities
	game.base.receive(MaterialCatalog.create(Economy.GOLD_ID, 60))
	var fid := str(sec.fund_ids()[0])
	if not sec.buy_fund(fid, 5.0):
		check("bought 5 bars of %s" % sec.fund_name(fid), false)
		quit(1)
		return
	check("bought 5 bars of %s" % sec.fund_name(fid), true)
	check("and two bonds", sec.buy_bond("lmd", 200000.0, 7) and sec.buy_bond("firm:raythean", 150000.0, 3))
	for i in range(2): m.advance_to(m.t + 86400)
	game.open_station("exchange")
	await step(3)
	ExchangeScreen.tab = 5
	AssetsScreen.asset_tab = 3
	AssetsScreen.gold_pick = 0
	ExchangeScreen.build(game.menu)
	await step(2)
	var all := texts(game.menu, [])
	check("the fund's NAV line is drawn (%d days kept)" % sec.nav_history(fid).size(), sec.nav_history(fid).size() >= 2 and curves(game.menu) >= 1)
	var h: Dictionary = sec.funds[fid]
	var gain := float(h.units) * sec.nav(fid) - float(h.cost)
	check("its cost, worth and gain: 成本 5.00, 浮动盈亏 %+.2f" % gain, all.has("成本") and all.has("市值") and all.has("浮动盈亏") and all.has("5.00") and all.has("%+.2f" % gain))
	var heads := all.filter(func(x): return x == "浮动盈亏").size()
	check("the bonds' table has a 浮动盈亏 column (%d)" % heads, heads >= 2)
	var b: Dictionary = sec.bonds[0]
	var cell := ("+" if sec.bond_gain(b) >= 0.0 else "") + AssetsScreen._fmt(sec.bond_gain(b))
	check("a bond's gain in its row (%s)" % cell, all.has(cell))
	print("TEST_SECURITIES_MARKS: %d failures" % failures)
	quit(1 if failures > 0 else 0)
