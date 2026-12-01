extends SceneTree
## 玩家资金闭环修订案 v0.6 第五期 §3.7: the funds hold real shares on the firms'
## registers (NAV = holdings over units), an index fund for each region with
## firms listed; the crowds' money is owned by the countries that funded them
## and the float's dividends go back there (abroad its share); a region's debt
## has a register (interest by it); bonds are dated issues — announced, open,
## priced by cover, allotted pro rata — Rhodes subscribes or buys from the
## float; her foreign bonds are held in their currency; the books balance.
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

func residual(fn: Callable) -> float:
	var m := game.market
	var t0 := MoneyAudit.total(m)
	var n0: Dictionary = m.audit.today.duplicate()
	fn.call()
	var dn := 0.0
	for k in m.audit.today: dn += float(m.audit.today[k]) - float(n0.get(k, 0.0))
	return MoneyAudit.total(m) - t0 - dn

func run() -> void:
	BaseState.time_scale = 1
	MarketState.tz_override = 0
	BaseState.frozen_clock = 1791972000
	MoneyAudit.enabled = true
	game = GameManager.new()
	game.save_enabled = false
	game.fixed_map_seed = 1729
	game.fixed_market_seed = 77
	root.add_child(game)
	await step(8)
	var ex := game.exchange
	var m := game.market
	var sec := ex.securities
	game.base.set_facility("exchange", 3)
	game.gold = 20000000
	for i in range(3):
		BaseState.clock_offset += 86400
		m.advance_to(BaseState.now())
	# --- Funds ----------------------------------------------------------------------------------
	var fs := m.funds
	check("the two funds and %d index funds" % (fs.funds.size() - 2), fs.funds.has("karlan_fund") and fs.funds.has("kaz_fund") and fs.funds.size() > 2)
	var idx := ""
	for id in fs.funds:
		if str(id).begins_with("idx_"):
			idx = str(id)
			break
	var on_reg := 0
	for firm in m.firms.firms:
		if m.firms.holding(str(firm), "fund:" + idx) > 0.0: on_reg += 1
	check("%s holds its region's firms, on their registers (%d)" % [fs.name_of(idx), on_reg], on_reg >= 2)
	var shown := false
	for firm_id in m.firms.firms:
		if m.firms.holding(str(firm_id), "fund:" + idx) > 0.0:
			shown = m.firms.holders(m, str(firm_id)).any(func(r): return str(r[0]) == fs.name_of(idx))
			break
	check("and named among its holders (主要持有人)", shown)
	var v := fs.value_lmd(m, idx)
	check("its NAV is what it holds over its units (%.4f)" % fs.nav(m, idx), absf(fs.nav(m, idx) - v / float(fs.funds[idx].units) / m.fx_rate()) < 1e-9)
	var w := fs.weights(m, idx)
	var off := 0.0
	for firm in w: off = maxf(off, absf(m.firms.holding(str(firm), "fund:" + idx) * m.firms.share_price_lmd(str(firm), m) / v - float(w[firm])))
	check("near its weights after the rebalance (worst %.3f)" % off, off < 0.05)
	# 用户 2026-11-30 (浮动线): a fund keeps its NAV a day for the 证券 page's line.
	var hist := sec.nav_history(idx)
	check("%s keeps its NAV a day (%d days, last %.4f)" % [idx, hist.size(), float(hist[-1]) if not hist.is_empty() else 0.0], hist.size() >= 2 and absf(float(hist[-1]) - fs.nav(m, idx)) < 0.05)
	# Rhodes buys and redeems, balanced.
	game.base.receive(MaterialCatalog.create(Economy.GOLD_ID, 60))
	var r_buy := residual(func(): sec.buy_fund(idx, 8.0))
	var units := float(sec.funds.get(idx, {}).get("units", 0.0))
	check("8 bars into %s: %.2f units (residual %.2f)" % [idx, units, r_buy], units > 0.0 and absf(r_buy) < 2.0)
	var bars0 := ex.home_bars()
	var r_sell := residual(func(): sec.sell_fund(idx, units))
	check("redeemed: about 8 bars back (%d), the fund sold to pay (residual %.2f)" % [ex.home_bars() - bars0, r_sell], absf(ex.home_bars() - bars0 - 8) <= 1 and absf(r_sell) < 2.0)
	# --- The crowds by country -------------------------------------------------------------------
	var cw := m.clearing.crowd_weights(m)
	var sum := 0.0
	for r in cw: sum += float(cw[r])
	check("the crowds' money is owned by country (%d, Σ %.3f)" % [cw.size(), sum], cw.size() >= 3 and absf(sum - 1.0) < 1e-6)
	var firm := str(m.firms.listed_ids()[0])
	var big := ""
	var big_w := 0.0
	for r in cw:
		if float(cw[r]) > big_w:
			big_w = float(cw[r])
			big = str(r)
	var c0: Dictionary = m.households.state[big].cash.duplicate()
	var wa0 := float(m.clearing.world.get(MarketClearing.TERRA, 0.0))
	m.firms._retail_paid(m, firm, 1.0e10)
	var c1: Dictionary = m.households.state[big].cash
	var got := float(c1.clerk) + float(c1.rich) - float(c0.clerk) - float(c0.rich)
	check("the float's dividend: %s's households get their share (%.0f%% of it, they own %.0f%%)" % [big, got / 1e10 * 100.0, big_w * 100.0], got > 0.0 and got <= 1e10 * big_w + 1.0)
	# --- A fund on the register paid when a firm goes private or is delisted ----------------------
	# (2026-11-30: the bidder paid for all the shares, the fund's part reached no one —
	# the audit's 34亿 one-day residual.)
	var held: Array = m.firms.listed_ids().filter(func(x): return m.firms.holding(str(x), "fund:" + idx) > 0.0)
	if held.size() >= 2:
		var tgt := str(held[0])
		var bidder := ""
		for x in m.firms.firms:
			if str(x) != tgt and str(x) != str(held[1]):
				bidder = str(x)
				break
		var n_f := m.firms.holding(tgt, "fund:" + idx)
		var px := m.firms.share_price_lmd(tgt, m) * 1.5
		var cash0 := float(fs.funds[idx].cash)
		var e_t := {"firm": tgt, "bidder": bidder, "price": px, "premium": 0.5, "at": m.t, "until": m.t, "rhodes_in": false}
		m.firms.tenders.append(e_t)
		var r_t := residual(func(): m.firms._settle_tender(m, e_t))
		check("its shares bought in a tender: the fund paid for its %.0f shares (%.0f / %.0f), the books balance (residual %.2f)" % [n_f, float(fs.funds[idx].cash) - cash0, n_f * px, r_t],
			absf(float(fs.funds[idx].cash) - cash0 - n_f * px) < n_f * px * 1e-9 + 1.0 and absf(r_t) < 2.0)
		var dl := str(held[1])
		cash0 = float(fs.funds[idx].cash)
		var r_d := residual(func(): m.firms.delist(m, dl))
		check("delisted: the fund paid too (%.0f), the books balance (residual %.2f)" % [float(fs.funds[idx].cash) - cash0, r_d], float(fs.funds[idx].cash) > cash0 and absf(r_d) < 2.0)
	else: check("the fund holds two listed firms", false, held.size())
	# --- The register and an issue ---------------------------------------------------------------
	var iss := m.issues
	var rg := iss.register("columbia")
	var tot := 0.0
	for k in rg: tot += float(rg[k])
	check("哥伦比亚's debt register starts at the old split (Σ %.3f)" % tot, absf(tot - 1.0) < 1e-9 and absf(float(rg.households) - MarketRegions.HH_BONDS) < 1e-9)
	var hh0 := float(m.households.state.columbia.cash.clerk) + float(m.households.state.columbia.cash.rich)
	m.regions._pay_bondholders(m, "columbia", 1.0e10)
	var hh1 := float(m.households.state.columbia.cash.clerk) + float(m.households.state.columbia.cash.rich)
	check("its interest by the register: the households %.0f%%" % ((hh1 - hh0) / 1e10 * 100.0), absf((hh1 - hh0) / 1e10 - float(rg.households)) < 1e-6)
	var day := MarketState.day_key(m.t)
	var news0 := m.news.size()
	m.regions.state.columbia.debt = maxf(float(m.regions.state.columbia.debt), 1.0e13)
	iss._announce(m, "columbia", "col", 2.0e12, day)
	var e: Dictionary = iss.issues[-1]
	check("an issue announced %d days ahead, in the news" % MarketIssues.NOTICE_DAYS, str(e.status) == "notice" and m.news.slice(maxi(0, m.news.size() - 3)).any(func(x): return "将于" in str(x.title)))
	var r_sec := residual(func(): sec.buy_bond("col", 100000.0, 7))
	check("before it opens, a 金券 bond is bought from the float (residual %.2f)" % r_sec, sec.bonds.size() > 0 and absf(r_sec) < 2.0)
	var bb: Dictionary = sec.bonds[-1]
	check("its cost is kept: the gain is its mark less what was paid (%.0f − %.0f)" % [sec.bond_value(bb), float(bb.get("cost", -1))], bb.has("cost") and float(bb.cost) >= 100000.0 and is_equal_approx(sec.bond_gain(bb), sec.bond_value(bb) - float(bb.cost)))
	# (2026-11-30: its face was at the opening rate, its mark at the live one — 金券
	# stronger than at the start, bought and sold back at once paid 3.4%.)
	var g_rt := game.gold
	sec.buy_bond("col", 100000.0, 7)
	var rt: Dictionary = sec.bonds[-1]
	check("worth what it cost less the exchange's spread (%.0f against %.0f)" % [sec.bond_value(rt), float(rt.cost)], sec.bond_gain(rt) <= 0.0 and sec.bond_gain(rt) > -float(rt.cost) * 0.02)
	sec.sell_bond(int(rt.id))
	check("bought and sold back at once: no gain (%d)" % (game.gold - g_rt), game.gold <= g_rt)
	iss._day_step(m, int(e.open))
	check("open for subscriptions", str(e.status) == "open" and iss.open_in("col") != null)
	var gold0 := game.gold
	var r_sub := residual(func(): sec.buy_bond("col", 500000.0, 7))
	check("Rhodes subscribes 500,000: held back (residual %.2f)" % r_sub, sec.subs.size() == 1 and game.gold < gold0 and absf(r_sub) < 2.0)
	var n_bonds := sec.bonds.size()
	var r_close := residual(func(): iss._day_step(m, int(e.close)))
	check("closed: covered %.1f×, priced at %.2f%% (%.2f%%–%.2f%%), in the news (residual %.2f)" % [float(e.cover), float(e.rate) * 100.0, float(e.lo) * 100.0, float(e.hi) * 100.0, r_close], str(e.status) == "done" and float(e.rate) >= float(e.lo) - 1e-9 and float(e.rate) <= float(e.hi) + 1e-9 and absf(r_close) < 2.0)
	check("Rhodes allotted pro rata: a bond at the issue's rate", sec.subs.is_empty() and sec.bonds.size() == n_bonds + 1 and is_equal_approx(float(sec.bonds[-1].coupon), float(e.rate)))
	check("an allotted bond's cost is what she paid for her share (%d)" % int(sec.bonds[-1].get("cost", -1)), int(sec.bonds[-1].get("cost", -1)) > 0 and int(sec.bonds[-1].cost) <= int(gold0 - game.gold) + 600000)
	tot = 0.0
	for k in iss.register("columbia"): tot += float(iss.register("columbia")[k])
	check("the register moved by the issue, still Σ 1 (%.4f)" % tot, absf(tot - 1.0) < 1e-6)
	# --- Foreign bonds in their currency -----------------------------------------------------------
	var b: Dictionary = sec.bonds[-1]
	var v0 := sec.bond_value(b)
	var book: MarketState.Book = m.books[Currencies.book("col")]
	book.i *= 1.1
	m._publish_rates()
	Economy.fx = m.fx_rate()
	var v1 := sec.bond_value(b)
	check("金券 10%% weaker: the bond worth less in 龙门币 (%.0f → %.0f)" % [v0, v1], v1 < v0 * 0.95)
	book.i /= 1.1
	m._publish_rates()
	# --- Save -----------------------------------------------------------------------------------
	var m2 := MarketState.new()
	m2.load_data(m.to_data())
	check("issues, the register and the funds are saved", m2.issues.issues.size() == iss.issues.size() and m2.funds.funds.size() == fs.funds.size() and m2.clearing.crowd_owner.size() == m.clearing.crowd_owner.size())
	print("TEST_REGISTER: %d failures" % failures)
	MoneyAudit.enabled = false
	BaseState.frozen_clock = 0
	BaseState.clock_offset = 0
	quit(1 if failures > 0 else 0)
