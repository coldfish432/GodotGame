extends SceneTree
## 玩家资金闭环修订案 v0.6 §4 / §5 恶意玩家测试: the known tricks, on a fixed
## seed, do not pay without risk. Pumping a pack with her own buying while
## long a CFD at 888×: the issuer caps the lever and hedges, her buying hardly
## moves the line, the round trip loses; trading a pack back and forth for
## relations costs the fee both ways; borrowing to hoard: her share of the world
## stays tiny (and past 5% the factions mind, test_corner); hiding money in the
## 金库 and shorting: the money she hides is not the world's, the world does not
## notice. (Self-dealing with a fund: test_rhodes_fund.) Exits non-zero on a failure.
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

func later(seconds: int) -> void:
	BaseState.clock_offset += seconds
	game.market.advance_to(BaseState.now())

func worth() -> float:
	return game.exchange.fin.net_worth()

func run() -> void:
	BaseState.time_scale = 1
	MarketState.tz_override = 0
	BaseState.frozen_clock = 1791972000
	game = GameManager.new()
	game.save_enabled = false
	game.fixed_map_seed = 1729
	game.fixed_market_seed = 77
	root.add_child(game)
	await step(8)
	var ex := game.exchange
	var m := game.market
	for f in FactionCatalog.ORDER: ex.rank_gifts[f] = FactionRewards.GIFT_RANKS.duplicate()
	game.base.set_facility("exchange", BaseCatalog.facility_max("exchange"))
	game.gold = 100000000
	later(3 * 86400)
	# --- 1. Pump a pack while long 888× ---------------------------------------------------------
	var line := "build"
	var lev_cap := ex.issuer_max_lev(line)
	check("the issuer caps the lever (%d×, of 888)" % lev_cap, lev_cap <= Exchange.CFD_LEVERAGE_MAX)
	var w0 := worth()
	var i0 := m.index(line)
	var opened := ex.open_cfd(line, 1, mini(888, lev_cap), 2000000.0)
	var bought := 0
	for k in range(40):
		if ex.buy_material("lungmen", "建材包", 50): bought += 50
	var value := float(MaterialCatalog.create("建材包", 1).unit_value * Economy.LMD_PER_VALUE) * bought
	var depth := m.depth(line)
	check("40 lots of her buying (%.0f): %.4f%% of the line's depth (she is 1/WORLD_SCALE of the world)" % [value, value / depth * 100.0], value / depth < 0.01)
	later(3600)
	if opened: ex.close_cfd(int(ex.cfds[-1].id)) if not ex.cfds.is_empty() else null
	for s in ex.shipments: s.due = 0
	ex._tick_shipments()
	var sold := 0
	for it in game.base.shelf.duplicate():
		if it is Item and (it as Item).material_id == "建材包":
			if ex.sell_item(it, "lungmen", false): sold += (it as Item).quantity
	later(3600)
	var w1 := worth()
	print("  opened %s, bought %d sold %d, net worth %.0f → %.0f" % [str(opened), bought, sold, w0, w1])
	check("the round trip with the CFD does not pay without risk (net %.0f)" % (w1 - w0), w1 - w0 < absf(w0) * 0.01)
	# --- 2. Back and forth for relations ---------------------------------------------------------
	# At the terminal (the fee both ways, 企鹅物流 both ways). (At a field post a
	# faction high enough in its relation buys back dearer than it sells: §14.)
	var rel0 := ex.standing("lungmen")
	var g0 := game.gold
	for k in range(10):
		if ex.buy_material("lungmen", "建材包", 5):
			for s2 in ex.shipments: s2.due = 0
			ex._tick_shipments()
			for it in game.base.shelf.duplicate():
				if it is Item and (it as Item).material_id == "建材包": ex.sell_item(it, "lungmen")
			for s3 in ex.shipments: s3.due = 0
			ex._tick_shipments()
	var spent := g0 - game.gold
	check("trading a pack back and forth at the terminal costs money every time (%d spent for +%d relation)" % [spent, ex.standing("lungmen") - rel0], spent > 0)
	# At a field post, at the top of the relation (its buying price 0.88×, selling 1.05×):
	# a faction never takes back for more than it sells for (用户 2026-11-30).
	ex.relations["lungmen"] = Exchange.RELATION_MAX
	var g1 := game.gold
	var trips := 0
	for k in range(10):
		if ex.buy_material("lungmen", "建材包", 5, false):
			trips += 1
			for it in game.base.shelf.duplicate():
				if it is Item and (it as Item).material_id == "建材包": ex.sell_item(it, "lungmen", false)
	check("and at a post, high in its favour, the same (%d trips, %d spent)" % [trips, g1 - game.gold], trips > 0 and g1 - game.gold > 0)
	# --- 3. Borrow to hoard ----------------------------------------------------------------------
	var limit := ex.loan_limit()
	ex.borrow(limit)
	var cat := "electronic"
	var n := 0
	for k in range(30):
		if ex.buy_material("rhine", "电子包", 100): n += 100
	for s in ex.shipments: s.due = 0
	ex._tick_shipments()
	check("borrowing her line (%d) to hoard 电子包: %.4f%% of the world's" % [limit, ex.hoard_share(cat) * 100.0], ex.hoard_share(cat) < MarketCorner.HOARD_WARN)
	ex.repay(mini(ex.loan, game.gold))
	# --- 4. Hide money in the 金库 and short ------------------------------------------------------
	var money0 := m.money.money_of(m, "lmd")
	var hide := mini(game.gold - 1000000, 50000000)
	ex.fin.vault_in(hide)
	var money1 := m.money.money_of(m, "lmd")
	check("%d into the 金库: the world's 龙门币 change by what was on deposit (%.0f), not by more" % [hide, money1 - money0], money0 - money1 <= float(hide) * RhodesFinance.ACCOUNT_LEND + 1.0)
	var r0 := m.policy_rate("lmd")
	later(7 * 86400)
	check("and a week on, the policy rate (%.2f%% → %.2f%%) is the world's business" % [r0 * 100.0, m.policy_rate("lmd") * 100.0], absf(m.policy_rate("lmd") - r0) < 0.03)
	ex.fin.vault_out(ex.fin.vault)
	print("TEST_MALICIOUS: %d failures" % failures)
	BaseState.frozen_clock = 0
	BaseState.clock_offset = 0
	quit(1 if failures > 0 else 0)
