extends SceneTree
## 经济系统总策划案 v0.1 G4: grades (regions, firms, factions) and their news,
## a firm's spread on its debt, a sovereign default's chain (savings, the
## pool), firms holding firms (stakes, dividends, equity, the caps), tender
## offers (private, partial, failed). Exits non-zero on a failure.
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
	m.start(T0, 51)
	for i in range(8): m.advance_to(m.t + 86400)
	var fs := m.firms
	var rt := m.ratings
	# Grades.
	check("spreads to grades", MarketRatings.grade_of(0.01) == "AAA" and MarketRatings.grade_of(0.05) == "BBB" and MarketRatings.grade_of(0.5) == "C")
	rt.review(m)
	check("every region, listed firm and faction graded", rt.grades.has("region:ursus") and rt.grades.has("firm:blacksteel") and rt.grades.has("faction:rhine"))
	var s: Dictionary = m.regions.state.victoria
	# 1.4 × the debt ratio's denominator (a year's revenue, or its floor on GDP).
	s.debt = 1.0
	s.debt = 1.4 / maxf(m.regions.debt_ratio("victoria"), 1e-12)
	s.stability = 15.0
	m.hooks.news_cool.clear()
	var before := rt.grade("region:victoria")
	rt.review(m)
	check("维多利亚 deep in debt and unrest: downgraded (%s → %s)" % [before, rt.grade("region:victoria")], MarketRatings.GRADES.find(rt.grade("region:victoria")) > MarketRatings.GRADES.find(before))
	# A firm's spread.
	var f: Dictionary = fs.f_of("raythean")
	var sp0 := MarketRatings.firm_spread(m, "raythean")
	f.debt = float(f.capital) * 1.3
	var sp1 := MarketRatings.firm_spread(m, "raythean")
	check("leverage widens a firm's spread (%.3f → %.3f)" % [sp0, sp1], sp1 > sp0 + 0.015)
	f.spread = sp1
	f.util = 1.0
	var i0 := float(f.today.interest)
	fs._produce(m, "raythean")
	var paid := float(f.today.interest) - i0
	var rate := m.credit.debt_rate(m, CreditPool.home_of_firm(str(f.cur)), float(f.debt), float(f.get("debt_lmd", 0.0))) + sp1 / FirmCatalog.YEAR_DAYS
	check("and it pays the spread on its debt", is_equal_approx(paid, float(f.debt) * rate * 900.0 / 86400.0), [paid, float(f.debt) * rate * 900.0 / 86400.0])
	f.debt = float(f.capital) * 0.2
	# A sovereign default's chain.
	var hh: Dictionary = m.households.state.victoria
	var rich0 := float(hh.cash.rich)
	hh.cash.rich = maxf(rich0, 1.0e15)
	rich0 = float(hh.cash.rich)
	var loss0 := float(m.credit.losses.get("vic", 0.0))
	m.regions._default(m, "victoria")
	check("a default takes from the households' savings", float(hh.cash.rich) < rich0)
	check("and the lenders' loss tightens 镑's pool", float(m.credit.losses.get("vic", 0.0)) > loss0)
	# Stakes.
	var buyer := "swire"
	var b: Dictionary = fs.f_of(buyer)
	b.cash = 1.0e20
	b.erase("stakes")
	var eq0 := fs.equity(buyer)
	fs._stake(m, buyer)
	var stakes: Dictionary = b.get("stakes", {})
	check("a flush firm takes a stake in a firm of its region or trade", not stakes.is_empty())
	var target := str(stakes.keys()[0]) if not stakes.is_empty() else ""
	check("its equity counts the stake (cash into shares, near even)", absf(fs.equity(buyer) - eq0) < eq0 * 0.01, [eq0, fs.equity(buyer)])
	if target != "":
		var cash0 := float(b.cash)
		fs._pay_holders(m, target, 1.0)
		check("its dividend reaches the holder firm", float(b.cash) > cash0)
		var tf: Dictionary = fs.f_of(target)
		tf.holders["firm:" + buyer] = float(tf.shares) * 0.5
		var n0 := float(tf.holders["firm:" + buyer])
		fs._stake(m, buyer)
		check("no more past 49%%", is_equal_approx(float(tf.holders["firm:" + buyer]), n0) or str((b.stakes as Dictionary).keys()[-1]) != target)
	# Tender offers.
	var small := ""
	for x in fs.listed_ids():
		if not FirmCatalog.is_resident(x):
			small = x
			break
	var t: Dictionary = fs.f_of(small)
	var bidder := "mieszko"
	var bf: Dictionary = fs.f_of(bidder)
	bf.cash = 1.0e20
	var price := fs.share_price_lmd(small, m)
	fs.tenders.clear()
	fs.tenders.append({"firm": small, "bidder": bidder, "price": price * 1.8, "premium": 0.8, "at": m.t, "until": m.t, "rhodes_in": false})
	fs._tick_tenders(m)
	check("80%% premium: %s taken private by %s" % [small, bidder], not fs.is_listed(small) and str(t.get("parent", "")) == bidder and not m.stocks.has(small))
	check("a subsidiary: all its shares the bidder's", is_equal_approx(float(t.holders.get("firm:" + bidder, 0.0)), float(t.shares)) and (bf.stakes as Dictionary).has(small))
	var other := ""
	for x in fs.listed_ids():
		if not FirmCatalog.is_resident(x) and x != small:
			other = x
			break
	if other != "":
		var o: Dictionary = fs.f_of(other)
		var sh0 := (m.stocks[other] as MarketState.Book).sh
		fs.tenders.append({"firm": other, "bidder": bidder, "price": fs.share_price_lmd(other, m) * 1.05, "premium": -0.6, "at": m.t, "until": m.t, "rhodes_in": false})
		fs._tick_tenders(m)
		check("a mean offer fails: %s stays listed, its price slips" % other, fs.is_listed(other) and (m.stocks[other] as MarketState.Book).sh < sh0)
	check("the tender list is empty after", fs.tenders.is_empty())
	# Save.
	var d := m.to_data()
	var m2 := MarketState.new()
	m2.load_data(d)
	check("grades and stakes are saved", m2.ratings.grades.size() == rt.grades.size() and (m2.firms.f_of(bidder).get("stakes", {}) as Dictionary).has(small))
	print("TEST_FINANCE_G4: %d failures" % failures)
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
