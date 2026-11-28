extends SceneTree
## 势力与企业经济模型策划案 v0.2 E2: ten residents, the small firms of the
## game's own text, listing (with 打新), *ST and delisting, consolidating under
## 1 龙门币 a share, splitting, a save from before.
var game: GameManager
var failures := 0
const T0 := 1791972000
func _initialize() -> void: call_deferred("run")
func step(n: int = 1) -> void:
	for i in range(n):
		await physics_frame
		await process_frame
func check(label: String, passed: bool, detail: Variant = null) -> void:
	print(("PASS " if passed else "FAIL ") + label + ("" if passed or detail == null else "  " + str(detail)))
	if not passed: failures += 1

## A quarter of numbers that pass (or fail) the listing checks.
func quarters(id: String, rev_share: float, ni: float) -> Array:
	var out: Array = []
	var rev := float(FirmCatalog.info(id).revenue) * Firms.QUARTER_DAYS * rev_share
	for k in range(4):
		var q := Firms._blank()
		q.merge({"rev": rev, "ni": ni, "shares": 1.0, "eps": 0.0, "cash": 0.0, "debt": 0.0, "capital": 1.0, "equity": 1.0, "retained": 0.0, "cfo": ni, "current_liab": 1.0, "day": 0}, true)
		out.append(q)
	return out

func run() -> void:
	BaseState.time_scale = 1
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	BaseState.stall = 0
	game = GameManager.new()
	game.save_enabled = false
	game.fixed_map_seed = 1729
	game.fixed_market_seed = 33
	root.add_child(game)
	await step(8)
	game.seed_rng(33)
	game.base.set_facility("exchange", 1)
	game.gold = 10000000
	var m := game.market
	var fs := m.firms
	var ex := game.exchange
	check("ten residents", FirmCatalog.RESIDENTS.size() == 10 and FirmCatalog.RESIDENTS.all(func(id): return FirmCatalog.is_resident(id)))
	check("47 firms in all, 37 small", FirmCatalog.ORDER.size() == 47 and FirmCatalog.ORDER.filter(func(id): return not FirmCatalog.is_resident(id)).size() == 37)
	check("every firm runs, every one in a region", FirmCatalog.ORDER.all(func(id): return fs.firms.has(id) and not RegionCatalog.of_firm(id).is_empty()))
	check("the ten and the five demoted list at the start, the rest are private",
		fs.listed_ids().size() == 15 and FirmCatalog.DEMOTED.all(func(id): return fs.is_listed(id)) and not fs.is_listed("boris") and not m.stocks.has("boris"))
	check("only the listed have CFDs and bonds", not "stock:boris" in ex.cfd_underlyings() and "stock:brian" in ex.cfd_underlyings())
	# Private firms trade on the books like any other.
	for i in range(4): m.advance_to(m.t + 86400)
	check("a private firm books revenue", (fs.f_of("boris").days as Array).size() > 0 and float(fs.f_of("boris").days[-1].rev) > 0.0)
	# --- Listing ---
	var id := "boris"
	var f := fs.f_of(id)
	f.quarters = quarters(id, 0.8, 50000.0)
	f.debt = 0.0
	m.regions.state.ursus.stability = 60.0
	check("the five checks pass: '%s'" % fs.ipo_refusal(m, id), fs.ipo_refusal(m, id).is_empty())
	f.quarters = quarters(id, 0.3, 50000.0)
	check("too little revenue does not list", fs.ipo_refusal(m, id) == "营收")
	f.quarters = quarters(id, 0.8, -1.0)
	check("losses do not list", fs.ipo_refusal(m, id) == "盈利")
	f.quarters = quarters(id, 0.8, 50000.0)
	m.regions.state.ursus.stability = 20.0
	check("an unstable region does not list", fs.ipo_refusal(m, id) == "稳定度")
	m.regions.state.ursus.stability = 60.0
	fs.announce_ipo(m, id)
	var e: Dictionary = fs.ipo_of(id)
	check("announced: on the calendar at %.1f a share, in 3 days" % float(e.price), not e.is_empty() and float(e.price) >= Firms.IPO_MIN_PRICE and int(e.at) - m.t == Firms.IPO_DAYS * Firms.DAY)
	check("the news says so", m.news.slice(-3).any(func(n): return str(n.title).begins_with("鲍里斯集团 将于")))
	var gold0 := game.gold
	check("Rhodes subscribes", ex.securities.subscribe(id, 200000.0) and game.gold == gold0 - 200000)
	check("not twice the calendar slot", fs.ipo_refusal(m, id) == "无效")
	fs._list(m, e)
	check("listed: a share book, the issue price, a slot taken", fs.is_listed(id) and m.stocks.has(id) and float(fs.f_of(id).issue_price) > 0.0 and fs.listed_small() == 6)
	var got := ex.securities.held(id)
	check("Rhodes got shares by lot and the rest back: %.1f shares" % got, got > 0.0 and game.gold > gold0 - 200000 and is_equal_approx(got, float(fs.f_of(id).holders.rhodes)))
	check("a CFD on it now", "stock:" + id in ex.cfd_underlyings())
	# --- Consolidation ---
	var b: MarketState.Book = m.stocks[id]
	var shares_before := float(fs.f_of(id).shares)
	b.i = 0.5 / float(fs.f_of(id).base)
	ex.add_alert("stock:" + id, ">=", 0.6)
	fs._check_splits(m)
	var price := fs.share_price_lmd(id, m)
	check("under 1 龙门币 a share it must be consolidated: now %.2f" % price, price >= Firms.CONSOLIDATED_AT and float(fs.f_of(id).shares) < shares_before)
	check("Rhodes' shares and alert follow", is_equal_approx(ex.securities.held(id), got * float(fs.f_of(id).shares) / shares_before) and float(ex.alerts[-1].price) > 0.6)
	# --- Split ---
	var s2 := float(fs.f_of(id).shares)
	b.i = 30000.0 / float(fs.f_of(id).base)
	fs.apply_ratio(m, id, 10.0)
	check("a dear share splits 1 to 10", is_equal_approx(float(fs.f_of(id).shares), s2 * 10.0) and fs.share_price_lmd(id, m) < 3001.0)
	# --- *ST and delisting ---
	fs.f_of(id).capital = 0.0
	fs.f_of(id).cash = 0.0
	fs.f_of(id).debt = 1.0e9
	fs._check_st(m, id)
	check("in trouble: *ST first, still listed", int(fs.f_of(id).st) == 1 and fs.is_listed(id))
	var lmd0 := game.gold
	fs.f_of(id).capital = 2.0e9
	fs._check_st(m, id)
	check("recovered, the warning lifts", int(fs.f_of(id).st) == 0)
	fs.f_of(id).capital = 0.0
	fs._check_st(m, id)
	fs._check_st(m, id)
	check("a second failing quarter delists it", not fs.is_listed(id) and not m.stocks.has(id) and ex.securities.held(id) == 0.0)
	check("delisted: back to private with a cooldown", fs.ipo_refusal(m, id) == "冷却")
	check("the alert on it is gone", not ex.alerts.any(func(a): return str(a.market) == "stock:" + id))
	check("residents are never checked", FirmCatalog.RESIDENTS.all(func(r): return fs.is_listed(r)))
	# --- A save from before v0.2 ---
	var data := m.to_data()
	var old_firms: Dictionary = data.firms.firms
	for k in old_firms.keys():
		if not k in ["swire", "raythean", "mieszko", "sunvalley", "blacksteel", "venezia", "sunherb", "volvotech", "penguin", "longitudinal", "brian", "fengchi", "saluzzo", "rose", "fastrun"]: old_firms.erase(k)
		else: old_firms[k].erase("listed")
	var m2 := MarketState.new()
	m2.load_data(data)
	m2.advance_to(m2.t + 3600)
	check("an old save keeps its fifteen listed and adds the small ones private",
		m2.firms.listed_ids().size() == 15 and m2.firms.firms.size() == 47 and not m2.firms.is_listed("boris") and m2.stocks.size() == 15)
	print("TEST_LISTINGS: %d failures" % failures)
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
