extends SceneTree
## 玩家资金闭环修订案 v0.6 第三期 §3.5: imports past their usual cost a premium
## and push the line; a line's fair level follows its cost and the world's
## stock (Rhodes' own not counted); a keeper's book thins with its stock, cash
## and nerve; spreads widen with the swings; swans come sooner in a fragile
## world; Rhodes hoarding a pack: the factions mind, then stop dealing it and
## charge double, forgive when it comes down; holdings past 5% make the news.
## Exits non-zero on a failure.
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

func days(m: MarketState, n: int) -> void:
	for i in range(n):
		var end := m.t + 86400
		while m.t + 3600 <= end: m._step(3600)

func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = 1791972000
	# --- The world: a bare market ----------------------------------------------------------------
	var m := MarketState.new()
	m.start(BaseState.frozen_clock, 41)
	days(m, 32)
	var c := m.corner
	check("the opening's usual scarcity is measured by day %d" % MarketCorner.REF_TO, c.ratio_ref.size() == m.lines.size() and not c.swan_ref.is_empty())
	# A: imports.
	var usual := float(c.imports_usual.get("fuel", 0.0))
	check("abroad's usual sales of 燃料 are known (%.0f亿 a day)" % (usual / 1e8), usual > 0.0)
	c.imports_day["fuel"] = c.room("fuel")
	check("at its room: no premium", c.premium("fuel") == 0.0)
	c.imports_day["fuel"] = c.room("fuel") * 2.0
	check("twice its room: a premium of %.0f%%" % (c.premium("fuel") * 100.0), absf(c.premium("fuel") - MarketCorner.IMPORT_PREMIUM) < 1e-9)
	var fl0 := (m.lines.fuel as MarketState.Book).fl
	c._day_close(m)
	check("and the want past it pushes the line up", (m.lines.fuel as MarketState.Book).fl > fl0)
	# B: scarcity and cost.
	var r0 := m.corner.fresh()._ratio(m, "medical")
	var saved := {}
	for pid in MarketLedgers.participants(m):
		var st := MarketLedgers.store(m, pid)
		if not st.has("inv") or not (st.inv as Dictionary).has("medical"): continue
		saved[pid] = float(st.inv.medical)
		st.inv.medical = float(st.inv.medical) * 0.2
	m.corner.fresh()._survey(m)
	m.corner._fair_step(m, 30 * 86400)
	var r1 := m.corner.fresh()._ratio(m, "medical")
	check("the world's 医疗 stock cut to a fifth: its scarcity %.2f, the fair level %.2f" % [float(c.scarcity.medical), c.fair_of("medical")], r1 > r0 * 1.5 and float(c.scarcity.medical) > 1.1 and c.fair_of("medical") > 1.05)
	for pid in saved: MarketLedgers.store(m, pid).inv.medical = float(saved[pid])
	MarketLedgers._tot_t = -1
	var cost0 := m.corner.fresh()._cost(m, "build")
	for r in m.households.state: m.households.state[r]["wage"] = float(m.households.state[r].get("wage0", 1.0)) * 1.5
	var cost_all := m.corner.fresh()._cost(m, "build")
	check("everyone's wages up half: 建材's cost the same (%.2f → %.2f), the central banks' to answer" % [cost0, cost_all], absf(cost_all - cost0) < 0.02)
	for r in m.households.state: m.households.state[r]["wage"] = float(m.households.state[r].get("wage0", 1.0))
	# A pack made in one region only: its makers' wages alone.
	var one := ""
	var makers := {}
	for cat in m.lines:
		var regs := {}
		for pid in MarketLedgers.participants(m):
			if MarketLedgers.prod_day(m, pid, str(cat)) <= 0.0: continue
			var rr := RegionCatalog.of_firm(MarketLedgers.id_of(pid)) if MarketLedgers.is_firm(pid) else RegionCatalog.of_faction(MarketLedgers.id_of(pid))
			if not rr.is_empty(): regs[rr] = true
		if regs.size() == 1 and str(regs.keys()[0]) != "ursus" and str(regs.keys()[0]) != "columbia":
			one = str(cat)
			makers = regs
			break
	var c_one0 := m.corner.fresh()._cost(m, one)
	for r in makers: m.households.state[r]["wage"] = float(m.households.state[r].get("wage0", 1.0)) * 1.5
	var cost1 := m.corner.fresh()._cost(m, one)
	cost0 = c_one0
	for r in m.households.state: m.households.state[r]["wage"] = float(m.households.state[r].get("wage0", 1.0))
	var b_cost0 := cost0
	check("%s made in %s only, its wages up half: its cost up %.0f%%" % [one, ",".join(makers.keys()), (cost1 / cost0 - 1.0) * 100.0], cost1 > cost0 * 1.15)
	# The line follows its fair level.
	var m2 := MarketState.new()
	m2.load_data(m.to_data())
	m2.corner.ratio_ref["trinket"] = 1e-6
	var tr0 := m2.index("trinket")
	days(m2, 12)
	check("饰品 scarce (fair level → %.2f): the line climbs (%.2f → %.2f)" % [m2.corner.fair_of("trinket"), tr0, m2.index("trinket")], m2.corner.fair_of("trinket") > 1.8 and m2.index("trinket") > tr0 * 1.25)
	# C: depth.
	var lc: Dictionary = m.actors.factions.lungmen
	var d0 := m.depth("lungmen:build")
	var cash0 := float(lc.cash)
	lc.cash = cash0 * 0.25
	c._depth_step(m)
	m._depth_slot = -1
	var d1 := m.depth("lungmen:build")
	check("龙门商会's cash cut to a quarter: its books half as deep (%.2f×)" % (d1 / d0), d1 < d0 * 0.6)
	lc.cash = cash0
	var risk0 := m.fxflows.risk
	m.fxflows.risk = 0.05
	c._depth_step(m)
	check("in a panic (appetite 0.05): shallower (%.2f)" % c.depth_of("lungmen"), c.depth_of("lungmen") < 0.75)
	m.fxflows.risk = risk0
	c._depth_step(m)
	# D: spreads.
	var b: MarketState.Book = m.books.fx_urs
	var ew0 := b.ew
	b.ew = MarketState.FX_CALM * b.noise * 5.0
	c._spread_step(m)
	check("卢布 swinging 5× its usual: its spread ×%.1f" % Currencies.spread_mult("urs"), Currencies.spread_mult("urs") > 2.5 and Currencies.spread("urs", "gold") > float(Currencies.info("urs").spread) * 2.5)
	b.ew = 0.0
	c._spread_step(m)
	check("calm: narrower (×%.2f)" % Currencies.spread_mult("urs"), Currencies.spread_mult("urs") < 0.7)
	b.ew = ew0
	c._spread_step(m)
	# E: swans.
	for r in m.regions.state: m.regions.state[r].stability = float(m.regions.state[r].stability) - 30.0
	c._swan_day(m)
	var fragile := c.swan_x
	for r in m.regions.state: m.regions.state[r].stability = float(m.regions.state[r].stability) + 60.0
	c._swan_day(m)
	var calm := c.swan_x
	for r in m.regions.state: m.regions.state[r].stability = float(m.regions.state[r].stability) - 30.0
	c._swan_day(m)
	check("stability 30 down: swans %.1f× as often; 30 up: %.2f×" % [fragile, calm], fragile > 2.0 and calm < 0.5)
	c.swan_x = 2.0
	var waits := 0.0
	var at0 := m.t
	for i in range(400):
		m._schedule_swan()
		waits += float(int(m.swan.at) - at0)
	var mean_days := waits / 400.0 / 86400.0 / BaseState.time_scale
	check("at 2×, a swan every %.1f days on average (21 at rest)" % mean_days, mean_days > 8.0 and mean_days < 13.0)
	c._swan_day(m)
	# Save.
	var m3 := MarketState.new()
	m3.load_data(m.to_data())
	check("the corner's state is saved", m3.corner.ratio_ref.size() == m.lines.size() and is_equal_approx(m3.corner.fair_of("build"), c.fair_of("build")))
	# --- F: Rhodes hoarding (a game) ---------------------------------------------------------------
	BaseState.frozen_clock = 1791972000
	game = GameManager.new()
	game.save_enabled = false
	game.fixed_map_seed = 1729
	game.fixed_market_seed = 77
	root.add_child(game)
	await step(8)
	var ex := game.exchange
	var gm := game.market
	game.base.set_facility("exchange", 1)
	game.gold = 1000000
	for f in FactionCatalog.ORDER: ex.rank_gifts[f] = FactionRewards.GIFT_RANKS.duplicate()
	var world := MarketCorner.world_stock_of(gm, "trinket")
	var unit := float(MaterialCatalog.create("饰品包", 1).unit_value * Economy.LMD_PER_VALUE)
	# 8% of the world's stock, counted with Rhodes' own.
	var n := ceili(world * 0.08 / 0.92 / unit)
	ex.fin.stock["饰品包"] = n
	check("Rhodes holds %d 饰品包: %.1f%% of the world's" % [n, ex.hoard_share("trinket") * 100.0], absf(ex.hoard_share("trinket") - 0.08) < 0.01)
	var rel0 := {}
	for f in FactionCatalog.trading(): rel0[f] = ex.standing(f)
	var news0 := gm.news.size()
	ex.hoard_day()
	check("disclosed at once: past 5%%", gm.news.slice(news0).any(func(x): return "饰品包超过全世界库存" in str(x.title)))
	ex.hoard_day()
	var same := FactionCatalog.trading().all(func(f): return ex.standing(f) == int(rel0[f]))
	ex.hoard_day()
	var lost := FactionCatalog.trading().filter(func(f): return ex.standing(f) < int(rel0[f]) or int(rel0[f]) == 0).size()
	check("two days: nobody minds yet; the third, every trading faction (%d of %d) takes it off" % [lost, FactionCatalog.trading().size()], same and lost == FactionCatalog.trading().size())
	check("and it makes the news", gm.news.slice(news0).any(func(x): return "罗德岛大量囤积饰品包" in str(x.title)))
	check("8% is not severe: still sold and bought", not ex.hoard_severe("trinket") and ex.quote_buy("karlan", "饰品包").ok or ex.quote_buy("karlan", "饰品包").why != "囤积过多，限购")
	# Severe.
	ex.fin.stock["饰品包"] = n * 3
	ex.hoard_day()
	check("past 15%% (%.0f%%): no more sold to Rhodes" % (ex.hoard_share("trinket") * 100.0), ex.hoard_severe("trinket") and ex.quote_buy("karlan", "饰品包").why == "囤积过多，限购")
	var pack := MaterialCatalog.create("饰品包", 1)
	var seller := ""
	for f in FactionCatalog.trading():
		if gm.books.has("%s:trinket" % f):
			seller = f
			break
	check("none taken back from Rhodes (%s)" % seller, ex.quote_sell(pack, seller).why == "囤积过多，拒收")
	var fee := ex.remote_fee(seller, "%s:trinket" % seller)
	var fee_other := ex.remote_fee(seller, "%s:build" % seller)
	check("and dealing it costs double (%.3f against %.3f)" % [fee, fee_other], fee > fee_other * 1.8)
	# Down again: forgiven a day at a time.
	ex.fin.stock.erase("饰品包")
	var after := {}
	for f in FactionCatalog.trading(): after[f] = ex.standing(f)
	ex.hoard_day()
	var back := FactionCatalog.trading().filter(func(f): return ex.standing(f) > int(after[f])).size()
	check("sold down (%.1f%%): no longer severe, the factions forgive (%d)" % [ex.hoard_share("trinket") * 100.0, back], not ex.hoard_severe("trinket") and back >= 1)
	# A firm's shares.
	var firm := str(gm.firms.listed_ids()[0])
	ex.securities.shares[firm] = {"n": float(gm.firms.firms[firm].shares) * 0.06, "cost": 1.0}
	news0 = gm.news.size()
	ex.hoard_day()
	check("6%% of %s's shares: disclosed" % firm, gm.news.slice(news0).any(func(x): return "的股份" in str(x.title)))
	var d := ex.to_data()
	check("the hoarding state is saved", d.has("hoard") and d.has("hoard_lost") and d.has("disclosed"))
	print("TEST_CORNER: %d failures" % failures)
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
