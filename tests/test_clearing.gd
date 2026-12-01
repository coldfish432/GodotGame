extends SceneTree
## 资金闭环与帧数策划案 v0.1 H1–H3: the clearing. A buyer pays the book's keeper
## (from its stock past its own use) and abroad the rest; a seller is paid by
## the keeper up to its target, abroad the rest; an order on one's own book is
## the home economy (abroad); the crowds trade among themselves; a share's
## float is the crowds'; the households' shops pay the region's makers; the
## services pool pays the firms and the factions' industries by what they
## served; interest reaches the depositors through the pool; a faction pays its
## staff and tax out of what it sold; the float's dividends go to the rich and
## the clerks; the save. Exits non-zero on a failure.
var failures := 0
const T0 := 1791972000
func _initialize() -> void: call_deferred("run")
func check(label: String, passed: bool, detail: Variant = null) -> void:
	print(("PASS " if passed else "FAIL ") + label + ("" if passed or detail == null else "  " + str(detail)))
	if not passed: failures += 1

func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var m := MarketState.new()
	m.start(T0, 11)
	for i in range(3): m.advance_to(m.t + 86400)
	var c := m.clearing
	var lm: Dictionary = m.actors.factions.lungmen
	var price := m.index("lungmen:build")
	var keep := MarketClearing.reserve(m, "lungmen", "build")
	# 1. A buyer: the keeper sells from its stock past its reserve.
	lm.inv["build"] = keep + 1000.0
	var cash0 := float(lm.cash)
	var w0 := float(c.world.get("lungmen", 0.0))
	c.settle(m, "lungmen:build", 500.0, "faction:rhine", false)
	check("a buyer pays the keeper (+%.0f)" % (float(lm.cash) - cash0), is_equal_approx(float(lm.cash) - cash0, 500.0 * price) and is_equal_approx(float(lm.inv.build), keep + 500.0))
	# 2. Its stock at its reserve: the goods come from abroad.
	lm.inv["build"] = keep
	cash0 = float(lm.cash)
	w0 = float(c.world.get("lungmen", 0.0))
	c.settle(m, "lungmen:build", 300.0, "faction:rhine", false)
	check("short of stock: abroad is paid", is_equal_approx(float(lm.cash), cash0) and is_equal_approx(float(c.world.lungmen) - w0, 300.0 * price))
	# 3. A seller: the keeper buys up to its target, abroad the rest.
	var target := MarketLedgers.target(m, "f:lungmen", "build")
	lm.inv["build"] = target - 100.0
	cash0 = float(lm.cash)
	w0 = float(c.world.get("lungmen", 0.0))
	c.settle(m, "lungmen:build", -300.0, "faction:rhine", false)
	check("a seller: the keeper takes 100 into its stock", is_equal_approx(cash0 - float(lm.cash), 100.0 * price) and is_equal_approx(float(lm.inv.build), target))
	check("and abroad buys the other 200", is_equal_approx(w0 - float(c.world.lungmen), 200.0 * price))
	# 4. A resale pays less (the keeper pays the seller's share).
	lm.inv["build"] = 0.0
	cash0 = float(lm.cash)
	c.settle(m, "lungmen:build", -100.0, "faction:rhine", false, 0.6)
	check("a resale at 60%%: the keeper pays 60%% of the price", is_equal_approx(cash0 - float(lm.cash), 100.0 * price * 0.6))
	# 5. On its own book: the home economy, abroad.
	cash0 = float(lm.cash)
	w0 = float(c.world.get("lungmen", 0.0))
	c.settle(m, "lungmen:build", 100.0, "faction:lungmen", false)
	check("its own book: abroad, not itself", is_equal_approx(float(lm.cash), cash0) and is_equal_approx(float(c.world.lungmen) - w0, 100.0 * price))
	# 6. The crowds trade among themselves.
	var crowd_total := func() -> float:
		var t := 0.0
		for g in m.actors.groups: t += float(m.actors.groups[g].cash)
		return t
	var ct0: float = crowd_total.call()
	var cat: String = m.lines.keys()[0]
	m.actors._crowd_order(m, "value", cat, 2000.0, false, m.index(cat))
	check("a crowd's trade on a line: the crowds' total unchanged", absf(float(crowd_total.call()) - ct0) < ct0 * 1e-9 + 1.0, [crowd_total.call(), ct0])
	# 7. A share bought: the float (the crowds) is paid.
	ct0 = crowd_total.call()
	var spend := 1.0e6
	var got := m.firms.buy_shares(m, "swire", spend, "faction:lungmen")
	check("a faction buys shares: the crowds sold them (+%.0f)" % (float(crowd_total.call()) - ct0), got > 0.0 and is_equal_approx(float(crowd_total.call()) - ct0, spend))
	# 8. The shops: the region's makers of the pack.
	var rat: Dictionary = m.actors.factions.rat
	var l0 := float(lm.cash)
	var r0 := float(rat.cash)
	c.retail(m, "lungmen", "electronic", 7000.0)
	var mk := MarketClearing.makers(m, "lungmen", "electronic")
	var mt := 0.0
	for f in mk: mt += float(mk[f])
	check("the shops pay 龙门 and 鼠王 by what they make", is_equal_approx(float(lm.cash) - l0, 7000.0 * float(mk.lungmen) / mt) and is_equal_approx(float(rat.cash) - r0, 7000.0 * float(mk.rat) / mt))
	# 9. The services pool: firms and the factions' industries by what they served.
	c.services.erase("columbia")
	c.spend_services("columbia", 1000.0)
	var col_firms: Array = []
	for id in m.firms.firms:
		m.firms.firms[id]["served"] = 0.0
		if RegionCatalog.of_firm(str(id)) == "columbia": col_firms.append(str(id))
	m.firms.firms[col_firms[0]]["served"] = 3000.0
	for f in c.industry.keys(): c.industry.erase(f)
	c.serve_industry("rhine", 1000.0)
	var f0 := float(m.firms.firms[col_firms[0]].cash)
	var rh0 := float(m.actors.factions.rhine.cash)
	var rev0 := float(m.firms.firms[col_firms[0]].today.rev)
	c.pay_services(m, "columbia")
	check("a short pool shared by what was served (firm 750, 莱茵 250)", is_equal_approx(float(m.firms.firms[col_firms[0]].today.rev) - rev0, 750.0) and is_equal_approx(float(m.actors.factions.rhine.cash) - rh0, 250.0))
	check("the firm's overheads on it leave its cash", float(m.firms.firms[col_firms[0]].cash) - f0 < 750.0)
	# 10. Interest: through the pool to the depositors, the rest the region's.
	var hh: Dictionary = m.households.state.columbia
	var hh0 := 0.0
	for s in hh.cash: hh0 += float(hh.cash[s])
	var pool := CreditPool.home_of_firm("col")
	var tr0 := float(m.regions.state.columbia.treasury)
	for p in c.pools.keys(): c.pools[p] = 0.0
	c.pay_interest(pool, 1000.0)
	c.world.clear()   # (no return flows in the way: §5.3 runs at the same close)
	c.day_close(m)
	var hh1 := 0.0
	for s in hh.cash: hh1 += float(hh.cash[s])
	check("interest: 60%% to 哥伦比亚's depositors, 40%% its treasury", is_equal_approx(hh1 - hh0, 600.0) and is_equal_approx(float(m.regions.state.columbia.treasury) - tr0, 400.0), [hh1 - hh0, float(m.regions.state.columbia.treasury) - tr0])
	# 11. A faction's day: its staff and tax out of what it sold.
	c.sales["karlan"] = 50000.0
	var today: Dictionary = m.regions.state.kjerag.today
	var wages0 := float(today.get("wages", 0.0))
	var out := m.regions.faction_income("karlan", 10000.0, 1.1, m)
	var wages := float(today.wages) - wages0
	var t := float(RegionCatalog.info("kjerag").corp)
	check("a faction pays its staff and tax (%.0f out)" % -out, out < 0.0 and is_equal_approx(-out, wages + (50000.0 - wages) * t))
	check("its sales are taken once", c.take_sales("karlan") == 0.0)
	# 12. The float's dividend: 富裕 70%, 职员 30%, less the withholding.
	# v0.6 第五期: abroad its share of the float, the rest to the countries that fund the crowds.
	var rich0 := {}
	var clerk0 := {}
	for r in m.households.state:
		rich0[r] = float(m.households.state[r].cash.rich)
		clerk0[r] = float(m.households.state[r].cash.clerk)
	var wht := float(RegionCatalog.info(RegionCatalog.of_firm("swire")).wht)
	var w_abroad := float(m.clearing.world.get(MarketClearing.TERRA, 0.0))
	m.firms._retail_paid(m, "swire", 10000.0)
	var d_rich := 0.0
	var d_clerk := 0.0
	for r in m.households.state:
		d_rich += float(m.households.state[r].cash.rich) - float(rich0[r])
		d_clerk += float(m.households.state[r].cash.clerk) - float(clerk0[r])
	var to_abroad := w_abroad - float(m.clearing.world.get(MarketClearing.TERRA, 0.0))
	check("the float's dividend: to the rich and the clerks 7:3, abroad its share (%.0f / %.0f / %.0f)" % [d_rich, d_clerk, to_abroad], is_equal_approx(d_rich * 3.0, d_clerk * 7.0) and is_equal_approx(d_rich + d_clerk + to_abroad, 10000.0 * (1.0 - wht)))
	# 13. 维多利亚 (no faction): its own small trades take what its people buy (用户 2026-11-27).
	c.local_due.erase("victoria")
	c.hiring["victoria"] = 1.0
	var wv0 := float(c.world.get("victoria", 0.0))
	c.retail(m, "victoria", "fuel", 1000.0)
	check("no maker at home: its own trades staff it (60%%), their stock bought on the books or abroad", is_equal_approx(float(c.local_due.victoria), 600.0) and float(c.world.get("victoria", 0.0)) - wv0 <= 400.0 + 1e-6)
	var vt: Dictionary = m.regions.state.victoria.today
	var vw0 := float(vt.get("wages", 0.0))
	var vx0 := float(vt.tax)
	c.take_local(m, "victoria")
	check("booked on its next day: 500 pay, 100 tax", is_equal_approx(float(vt.wages) - vw0, 500.0) and is_equal_approx(float(vt.tax) - vx0, 100.0))
	c.hiring["victoria"] = 0.0
	c.retail(m, "victoria", "fuel", 1000.0)
	check("no free hands: all of it brought in", float(c.local_due.get("victoria", 0.0)) == 0.0)
	# 14. §5.3: abroad pays back 2% a day of the services the region bought abroad (外部世界注资修订案 Q4).
	c.world_svc["victoria"] = 100000.0
	c.world["victoria"] = 100000.0
	c.services.erase("victoria")
	c._world_return(m)
	check("abroad pays back 2%% of the services bought abroad into the region's services", is_equal_approx(float(c.world_svc.victoria), 98000.0) and is_equal_approx(float(c.world.victoria), 98000.0) and is_equal_approx(float(c.services.victoria), 2000.0))
	# 15. Save.
	c.world["test"] = 123.0
	c.pools["x"] = 5.0
	var m2 := MarketState.new()
	m2.load_data(m.to_data())
	check("the world accounts and the pools are saved", is_equal_approx(float(m2.clearing.world.get("test", 0.0)), 123.0) and is_equal_approx(float(m2.clearing.pools.get("x", 0.0)), 5.0))
	print("TEST_CLEARING: %d failures" % failures)
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
