extends SceneTree
## 经济系统总策划案 v0.1 G1: the public finances. Income tax on wages, the
## quarterly budget against trailing revenue, a slump's deficit into debt and a
## surplus paying it back, interest at the region's yield, the premium, austerity
## on and off, a default, an emergency's spending, the 卢布 bank's threshold,
## the save. Exits non-zero on a failure.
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
	m.start(T0, 21)
	m.advance_to(T0 + 600)
	var g := m.regions
	# An industry's wages are booked for the households (G2), its profit taxed.
	var today: Dictionary = g.state.columbia.today
	var tax0 := float(today.tax)
	var w0 := float(today.get("wages", 0.0))
	g.faction_income("rhine", 10000.0, 1.0)
	var wages := float(today.wages) - w0
	check("an industry's wages are booked", wages > 0.0)
	var corp := (wages / MarketRegions.WAGE - wages) * float(RegionCatalog.info("columbia").corp)
	check("its profit taxed (the wages' income tax is the households')", is_equal_approx(float(today.tax) - tax0, corp), [float(today.tax) - tax0, corp])
	var sami_tax := float(g.state.sami.today.tax)
	g.faction_income("sami", 10000.0, 1.0)
	check("萨米 takes no profit tax", is_equal_approx(float(g.state.sami.today.tax), sami_tax))
	# Run three quarters for history.
	for i in range(21): m.advance_to(m.t + 86400)
	var s: Dictionary = g.state.ursus
	check("quarters of revenue are kept", (s.get("rev_hist", []) as Array).size() >= 2, s.get("rev_hist"))
	var hist: Array = s.rev_hist
	var mean_q := 0.0
	for x in hist: mean_q += float(x)
	mean_q /= hist.size()
	var target := float(RegionCatalog.info("ursus").budget)
	# (or the overheated target, 资金闭环: unemployment under half its usual or prices up past 10% a year)
	check("the budget: trailing revenue × 乌萨斯's target %.2f (or %.2f overheated)" % [target, MarketRegions.OVERHEAT_TARGET], target > 1.0 and (is_equal_approx(float(s.budget), mean_q / MarketRegions.QUARTER_DAYS * target) or is_equal_approx(float(s.budget), mean_q / MarketRegions.QUARTER_DAYS * MarketRegions.OVERHEAT_TARGET)), [s.budget, mean_q])
	# 资金闭环: overheated (nobody out of work), next quarter it budgets OVERHEAT_TARGET.
	var u_keep := float(m.households.state.ursus.u)
	m.households.state.ursus.u = 0.0
	g._quarter(m)
	var hist2: Array = s.rev_hist
	var mean2 := 0.0
	for x in hist2: mean2 += float(x)
	mean2 /= hist2.size()
	check("overheated: the budget at %.2f × revenue" % MarketRegions.OVERHEAT_TARGET, is_equal_approx(float(s.budget), mean2 / MarketRegions.QUARTER_DAYS * MarketRegions.OVERHEAT_TARGET))
	m.households.state.ursus.u = u_keep
	# A day with half the revenue: spending holds, a deficit, the debt up.
	s.treasury = 0.0
	s.debt = 0.0
	s.factor = 1.0
	s.em_left = 0.0
	var day := MarketRegions._blank()
	day.tax = float(s.budget) * 0.5
	day.spend = float(s.budget) * 0.2
	g._fiscal_day(m, "ursus", s, day)
	check("a slump: spending holds at the budget, the gap borrowed", is_equal_approx(float(day.services), float(s.budget) * 0.8) and is_equal_approx(float(s.debt), float(s.budget) * 0.5), [day.services, s.debt, s.budget])
	# A good day pays half its surplus off.
	var debt1 := float(s.debt)
	day = MarketRegions._blank()
	day.tax = float(s.budget) * 2.0
	g._fiscal_day(m, "ursus", s, day)
	var interest := float(day.interest)
	check("interest at the region's yield", is_equal_approx(interest, debt1 * g.yield_of(m, "ursus") / 365.0))
	check("a surplus pays the debt down", float(s.debt) < debt1)
	# The premium: debt and unrest.
	s.debt = 0.0
	s.stability = 60.0
	var p0 := g.premium("ursus")
	s.debt = g.year_revenue("ursus") * 1.0
	var p1 := g.premium("ursus")
	s.stability = 20.0
	var p2 := g.premium("ursus")
	check("the premium rises with debt and unrest: %.3f → %.3f → %.3f" % [p0, p1, p2], p0 == MarketRegions.PREM_BASE and p1 > p0 + 0.02 and p2 > p1)
	s.stability = 45.0
	# Austerity, with a gap between on and off.
	s.debt = g.year_revenue("ursus") * 0.7
	g._day_close(m)
	check("past 60%% of a year's revenue: austerity", float(s.factor) == MarketRegions.AUSTERITY)
	s.debt = g.year_revenue("ursus") * 0.55
	g._day_close(m)
	check("at 55%% it holds", float(s.factor) == MarketRegions.AUSTERITY)
	s.debt = g.year_revenue("ursus") * 0.3
	g._day_close(m)
	check("under 50%% it lifts", float(s.factor) == 1.0)
	# A default: unpayable and dear.
	s.debt = g.year_revenue("ursus") * 2.0
	s.stability = 10.0
	var book := Currencies.book("urs")
	var b: MarketState.Book = m.books[book]
	var pj0 := b.pj
	var debt2 := float(s.debt)
	var news0 := m.news.size()
	var tries := 0
	while not s.has("defaulted") and tries < 200:
		g._quarter(m)
		s.debt = maxf(float(s.debt), debt2) if not s.has("defaulted") else float(s.debt)
		tries += 1
	check("it defaults within a few quarters (%d)" % tries, s.has("defaulted") and tries < 40)
	check("the debt written down by 40%%", absf(float(s.debt) / debt2 - (1.0 - MarketRegions.DEFAULT_CUT)) < 0.05, [s.debt, debt2])
	check("卢布 falls (its book jumps up), in the news", b.pj > pj0 and m.news.slice(-12).any(func(n): return str(n.title) == "乌萨斯政府债务违约"), [pj0, b.pj])
	# No default when it can borrow: the test is the debt and the yield, not luck.
	var k: Dictionary = g.state.kjerag
	k.debt = g.year_revenue("kjerag") * 0.5
	k.stability = 80.0
	check("a region with room to borrow cannot default (%.2f of revenue, yield %.3f)" % [g.debt_ratio("kjerag"), g.yield_of(m, "kjerag")], g.debt_ratio("kjerag") < MarketRegions.DEFAULT_R and g.yield_of(m, "kjerag") < MarketRegions.DEFAULT_YIELD)
	k.debt = 0.0
	# An emergency.
	var col: Dictionary = g.state.columbia
	col.em_left = 0.0
	# (the default loop above closed empty quarters: a budget of its own here)
	col.budget = 1.0e9
	m.fire("X7", {"region": "哥伦比亚"})
	var em := float(col.get("em_left", 0.0))
	check("a catastrophe: thirty days of 哥伦比亚's budget to spend", em > 0.0 and is_equal_approx(em, 30.0 * float(col.budget)), [em, col.budget])
	for i in range(8): m.advance_to(m.t + 86400)
	# (a random catastrophe may add to it meanwhile: the check is that it is spent day by day)
	check("spent day by day over the week", g.days_of("columbia").slice(-8).filter(func(d): return float(d.get("emergency", 0.0)) > 0.0).size() >= 7)
	# P5: the 卢布 bank's sharp fall is its own.
	var f := m.fxflows
	f.day_var["urs"] = 0.0168 * 0.0168
	f.day_var["col"] = 0.0074 * 0.0074
	check("卢布's threshold wider than 金券's (%.3f / %.3f)" % [f.day_drop("urs"), f.day_drop("col")], f.day_drop("urs") > 0.04 and f.day_drop("col") == MarketFxFlows.CB_DAY_DROP)
	# Save.
	var d := m.to_data()
	var m2 := MarketState.new()
	m2.load_data(d)
	check("budgets and debts are saved", is_equal_approx(float(m2.regions.state.ursus.budget), float(s.budget)) and is_equal_approx(float(m2.regions.state.ursus.debt), float(s.debt)) and is_equal_approx(float(m2.fxflows.day_var.urs), float(f.day_var.urs)))
	print("TEST_FISCAL: %d failures" % failures)
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
