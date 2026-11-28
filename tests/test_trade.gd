extends SceneTree
## 货币与资金流修订案 v0.2 F2: the regions' supply and demand, trade with
## tariffs and embargoes, the unmet lean on the basis, the current account on
## the currency, the purchasing-power drift, pacts and their news, the save.
var failures := 0
const T0 := 1791972000
func _initialize() -> void: call_deferred("run")
func check(label: String, passed: bool, detail: Variant = null) -> void:
	print(("PASS " if passed else "FAIL ") + label + ("" if passed or detail == null else "  " + str(detail)))
	if not passed: failures += 1

func run() -> void:
	BaseState.time_scale = 1
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var m := MarketState.new()
	m.start(T0, 9)
	m.advance_to(T0 + 3600)
	var tr := m.trade
	var bal := tr.balances(m)
	check("every region has a balance of its packs", RegionCatalog.ORDER.all(func(r): return bal.has(r)) and (bal.lungmen as Dictionary).size() > 0)
	check("龙门 makes 建材 (its faction, its firms)", float((bal.lungmen as Dictionary).get("build", [0.0, 0.0])[0]) > 0.0)
	# Tariffs by relation.
	var a := "lungmen"
	var b := "kazimierz"
	m.actors.factions.lungmen.rel = m.actors.factions.lungmen.get("rel", {})
	check("no tariff at home", tr.tariff(m, a, a) == 0.0)
	var t := tr.tariff(m, a, b)
	check("a tariff between two regions by their relation: %.2f" % t, t in [0.01, 0.04, 0.08, 0.15])
	check("a region with no faction trades at the neutral rate", tr.tariff(m, "victoria", "siracusa") == 0.04)
	tr.pacts[MarketTrade.pair(a, b)] = "agreement"
	check("a 贸易协定 halves it", is_equal_approx(tr.tariff(m, a, b), t * 0.5))
	tr.pacts[MarketTrade.pair(a, b)] = "embargo"
	check("an embargo stops it", is_inf(tr.tariff(m, a, b)))
	tr.pacts.clear()
	# A day's trade (no event's freight or embargo in the way; the carriers' day clean).
	m.hooks.trade_mods.clear()
	for id in Firms.carriers(): m.firms.f_of(id).today["freight"] = 0.0
	tr._close(m)
	var acc: Dictionary = tr.accounts
	var exports := 0.0
	var imports := 0.0
	for r in acc:
		exports += float(acc[r].exports)
		imports += float(acc[r].imports) - float(acc[r].tariffs) - float(acc[r].get("freight", 0.0))
	check("the day's exports are the day's imports, the world over", exports > 0.0 and absf(exports - imports) / exports < 1e-6)
	check("tariffs are paid by the importers", RegionCatalog.ORDER.any(func(r): return float(acc[r].tariffs) > 0.0))
	# 用户 2026-11-26: 运费计入物流企业的营收.
	var fares := 0.0
	var services := 0.0
	for r in acc:
		fares += float(acc[r].get("freight", 0.0))
		services += float(acc[r].get("services", 0.0))
	check("the importers pay 2%% freight, the carriers' regions earn it all", fares > 0.0 and absf(fares - exports * MarketTrade.FREIGHT) / fares < 1e-6 and absf(services - fares) / fares < 1e-6)
	var carried := 0.0
	for id in Firms.carriers(): carried += float(m.firms.f_of(id).today.get("freight", 0.0))
	check("booked as the six carriers' revenue: %d carriers" % Firms.carriers().size(), Firms.carriers().size() == 6 and absf(carried - fares) / fares < 1e-6)
	var rev0 := float(m.firms.f_of("courier").today.rev)
	var one := m.firms.carry_trade(m, "kjerag", "sami", 1000.0)
	var two := m.firms.carry_trade(m, "lungmen", "victoria", 1000.0)
	check("a carrier at either end gets more (讯使物流 on a 谢拉格 route)", float(one.get("kjerag", 0.0)) > float(two.get("kjerag", 0.0)) and float(m.firms.f_of("courier").today.rev) > rev0)
	var pg: Dictionary = m.firms.f_of("penguin")
	var cash0 := float(pg.cash)
	var ni0 := float(pg.today.ni)
	m.firms.freight_income(m, "penguin", 10000.0)
	check("a fare: revenue in full, 40% of it profit and cash, the rest fuel", is_equal_approx(float(pg.today.ni) - ni0, 4000.0) and is_equal_approx(float(pg.cash) - cash0, 4000.0))
	check("the current accounts add to nothing", absf(RegionCatalog.ORDER.reduce(func(s, r): return s + float(acc[r].ca), 0.0)) / exports < 1e-6)
	# Embargo everyone with 龙门: it trades with nobody.
	for r in RegionCatalog.ORDER:
		if r != "lungmen": tr.pacts[MarketTrade.pair("lungmen", r)] = "embargo"
	tr._close(m)
	check("under embargo by all, 龙门 neither exports nor imports", float(tr.accounts.lungmen.exports) == 0.0 and float(tr.accounts.lungmen.imports) == 0.0)
	tr.pacts.clear()
	tr._close(m)
	# The unmet lean: a region short of a category, its faction books' basis up.
	var short_r := ""
	var short_c := ""
	var most := 0.0
	for r in tr.unmet:
		var fs := MarketTrade.factions_in(str(r))
		for c in tr.unmet[r]:
			var has_book := fs.any(func(f): var bk: MarketState.Book = m.books.get("%s:%s" % [f, c]); return bk != null and not bk.thin)
			if has_book and float(tr.unmet[r][c]) > most:
				most = float(tr.unmet[r][c])
				short_r = str(r)
				short_c = str(c)
	check("some region is short of something it trades: %s %s %+.2f" % [short_r, short_c, most], most > 0.0)
	var book_id := ""
	for f in MarketTrade.factions_in(short_r):
		var bk: MarketState.Book = m.books.get("%s:%s" % [f, short_c])
		if bk != null and not bk.thin: book_id = bk.id
	var bs0 := (m.books[book_id] as MarketState.Book).bs
	tr._lean(m, 96)
	check("its book's basis leans up over a day", (m.books[book_id] as MarketState.Book).bs > bs0)
	# The current account: a surplus region's currency bought (its book's flow down).
	var surplus := ""
	for r in tr.accounts:
		var cur := str(RegionCatalog.info(str(r)).get("cur", ""))
		if Currencies.LIST.has(cur) and cur != "lmd" and float(tr.accounts[r].ca) > 0.0: surplus = str(r)
	if not surplus.is_empty():
		var bk2: MarketState.Book = m.books[Currencies.book(str(RegionCatalog.info(surplus).cur))]
		bk2.fl = 0.0
		tr._lean(m, 1)
		# 地区本币计价 v0.2: the currencies move with the money that really crossed them (MarketMoney, test_local_currency), not an estimate here.
		check("the net exports no longer estimated onto %s's currency" % surplus, is_zero_approx(bk2.fl))
	else: check("some region with a currency runs a surplus", false)
	# Purchasing power: faster prices, a weaker anchor, slowly.
	var col: MarketState.Book = m.books[Currencies.book("col")]
	var lt0 := col.lt
	m.regions.state.columbia.infl = 0.5
	m.regions.state.lungmen.infl = 0.0
	tr._ppp(m)
	check("prices rising faster in 哥伦比亚: 金券's anchor weakens, at most 0.1%% a day", col.lt > lt0 and col.lt / lt0 - 1.0 <= exp(MarketTrade.PPP_MAX) - 1.0 + 1e-9)
	# Pacts and their news.
	var news0 := m.news.size()
	tr.pacts.clear()
	m.hooks.news_cool.clear()
	m.actors.factions.lungmen.rel["kazimierz"] = {"conflict": -2000.0, "event": 0.0}
	m.actors.factions.rat.rel["kazimierz"] = {"conflict": -2000.0, "event": 0.0}
	m.actors.factions.penguin.rel["kazimierz"] = {"conflict": -2000.0, "event": 0.0} if m.actors.factions.has("penguin") else {}
	tr._pacts(m)
	# 事件与模拟对接修订案 v0.2 §3.11: computed, so it makes the news by odds.
	var shown: bool = m.hooks.news_cool.has("pact:" + MarketTrade.pair("lungmen", "kazimierz"))
	check("relations past −700: an embargo, in the news when its odds come up", str(tr.pacts.get(MarketTrade.pair("lungmen", "kazimierz"), "")) == "embargo" and m.news.any(func(n): return str(n.title) == "龙门与卡西米尔互相禁运") == shown)
	# Save and load.
	var d := m.to_data()
	var m2 := MarketState.new()
	m2.load_data(d)
	check("accounts, unmet and pacts are saved", m2.trade.pacts.size() == tr.pacts.size() and m2.trade.accounts.size() == tr.accounts.size() and m2.trade.unmet.size() == tr.unmet.size())
	print("TEST_TRADE: %d failures" % failures)
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
