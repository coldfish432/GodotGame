extends SceneTree
## 经济系统总策划案 v0.1 G2: the households. Jobs from the wage bill, the
## relief the region pays, income tax by class, spending as orders on the
## region's books, saving into the credit pool, a price index that does not
## swing with a pack line, stability from jobs, wages following unemployment,
## people leaving a region in turmoil, the save. Exits non-zero on a failure.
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
	m.start(T0, 31)
	# Past the wage's opening calibration (MarketHouseholds.CPI_WINDOW days).
	for i in range(MarketHouseholds.CPI_WINDOW + 2): m.advance_to(m.t + 86400)
	var hh := m.households
	check("three classes in each of the nine regions", hh.state.size() == 9 and hh.state.values().all(func(h): return (h.cash as Dictionary).size() == 3))
	var h: Dictionary = hh.state.columbia
	check("unemployment near its usual after the first days: %.3f" % float(h.u), float(h.u) > 0.02 and float(h.u) < 0.2)
	check("乌萨斯's infected give it a higher usual unemployment than 谢拉格's", hh.natural("ursus") > hh.natural("kjerag") + 0.04)
	# A day with half the wage bill: more out of work, a relief owed, less income tax.
	var today := MarketRegions._blank()
	today.tax = 0.0
	today.wages = 0.0
	today.firms = 0.0
	var bill := hh.wage_bill(m.regions.state.columbia.days[-1], 0.0)
	today.wages = bill
	var relief_full := hh.day_close(m, "columbia", today, 0.0)
	var u_full := float(h.u)
	var tax_full := float(today.income_tax)
	var cons_full := float(today.consumption)
	# A week of half the wage bill (jobs follow a week's bills).
	var today2 := MarketRegions._blank()
	var relief_half := 0.0
	for i in range(7):
		today2 = MarketRegions._blank()
		today2.wages = bill * 0.5
		relief_half = hh.day_close(m, "columbia", today2, 0.0)
	check("a week of half the wage bill: unemployment up (%.2f → %.2f)" % [u_full, float(h.u)], float(h.u) > u_full + 0.2)
	check("the relief owed rises", relief_half > relief_full)
	check("income tax falls, spending falls less (relief, savings)", float(today2.income_tax) < tax_full * 0.6 and float(today2.consumption) > cons_full * 0.5)
	# Progressive tax.
	var rate := float(RegionCatalog.info("columbia").income)
	var expect := 0.0
	for s in MarketHouseholds.STRATA: expect += bill * float(MarketHouseholds.WAGE_SPLIT[s]) * rate * float(MarketHouseholds.PROGRESSIVE[s])
	check("income tax by class, progressive", is_equal_approx(tax_full, expect), [tax_full, expect])
	# Spending as orders on the region's books.
	m.actors.pending.clear()
	var today3 := MarketRegions._blank()
	today3.wages = bill
	hh.day_close(m, "columbia", today3, 0.0)
	var crop := m.regions._book_for(m, "columbia", "crop")
	check("the households buy 作物 on 哥伦比亚's book", m.actors.pending.has("b|" + crop) and float(m.actors.pending["b|" + crop].left) > 0.0)
	# Saving into the pool.
	var dep: Dictionary = hh.deposits()
	check("deposits lend in their currency", float(dep.get("col", 0.0)) > 0.0)
	var sup0 := float(m.credit.pools.get("col", {}).get("supply", 0.0))
	m.credit.add_pools({"col": 1.0e9}, {})
	check("and add to the pool's supply", float(m.credit.pools.col.supply) > sup0)
	# A pack line jumps: the price index barely does.
	var cpi_before: Array = (h.cpi as Array).duplicate()
	var infl0 := hh.infl_week("columbia")
	(m.lines["crop"] as MarketState.Book).i *= 1.5
	for i in range(3): hh.day_close(m, "columbia", today3, 0.0)
	var infl1 := hh.infl_week("columbia")
	check("作物 +50%%: a week's inflation moves %.4f → %.4f, a fraction" % [infl0, infl1], absf(infl1 - infl0) < 0.03)
	(m.lines["crop"] as MarketState.Book).i /= 1.5
	# Stability: joblessness costs.
	var r := "kazimierz"
	m.regions.state[r].stability = 60.0
	hh.state[r].u = 0.06 + float(hh.state[r].infected) * MarketHouseholds.INFECTED_JOBLESS
	var keep_bill := 0.0
	m.regions._day_close(m)
	var calm := m.regions.stability(r)
	m.regions.state[r].stability = 60.0
	# Next close sets u from the wage bill; force a high one through the wage.
	hh.state[r].wage = float(hh.state[r].wage) * 3.0
	m.regions._day_close(m)
	check("three times the wage, a third of the jobs: stability falls faster (%.2f vs %.2f)" % [m.regions.stability(r), calm], m.regions.stability(r) < calm - 0.3)
	hh.state[r].wage = float(hh.state[r].wage) / 3.0
	# Wages follow unemployment.
	hh.state[r].u = 0.25
	var w0 := float(hh.state[r].wage)
	hh.quarter()
	check("unemployment high: wages down, at most 3%% a quarter", float(hh.state[r].wage) < w0 and float(hh.state[r].wage) >= w0 * 0.97 - 1e-9)
	# People leave a region in turmoil.
	m.regions.state.victoria.stability = 15.0
	hh.state.victoria.u = 0.3
	var pop0 := float(hh.state.victoria.pop)
	hh.month(m)
	check("维多利亚 in turmoil loses 1%% of its people", is_equal_approx(float(hh.state.victoria.pop), pop0 * 0.99))
	# The region pays the relief.
	var rs: Dictionary = m.regions.state.columbia
	var day := MarketRegions._blank()
	day.tax = 1000.0
	day.relief_due = 400.0
	rs.budget = 0.0
	rs.debt = 0.0
	rs.treasury = 0.0
	rs.em_left = 0.0
	m.regions._fiscal_day(m, "columbia", rs, day)
	check("the relief is on top of the budget", is_equal_approx(float(day.balance), 600.0), day.balance)
	# H6 (资金闭环与帧数策划案 §9A): the infected's share moves.
	var hs: Dictionary = hh.state.siracusa
	var usual := MarketHouseholds.usual_infected("siracusa")
	hs.infected = usual
	hs["inf_hist"] = []
	hh.on_event(m, "X7", "siracusa", "")
	check("天灾直击 adds 2 points to its region (%.3f → %.3f)" % [usual, float(hs.infected)], is_equal_approx(float(hs.infected), usual + 0.02))
	for i in range(10): hh.on_event(m, "X7", "siracusa", "")
	check("at most 3 × the usual", is_equal_approx(float(hs.infected), usual * MarketHouseholds.INFECTED_MAX_X))
	var nat_high := hh.natural("siracusa")
	var over := float(hs.infected) - usual
	for i in range(int(MarketHouseholds.INFECTED_HALF_DAYS)): hh._infected_day(m, "siracusa", hs)
	check("the excess fades by half in %d days" % int(MarketHouseholds.INFECTED_HALF_DAYS), is_equal_approx(float(hs.infected) - usual, over * 0.5))
	hs.infected = usual
	check("more infected: a higher usual unemployment", nat_high > hh.natural("siracusa") + 0.01)
	hh.on_event(m, "X14", "", "true")
	check("缓解药 confirmed: fewer of the infected out of work for 60 days", hh.jobless_share(m, "siracusa") < MarketHouseholds.INFECTED_JOBLESS)
	for rr in hh.state: hh.state[rr].erase("drug_until")
	# Save.
	var d := m.to_data()
	var m2 := MarketState.new()
	m2.load_data(d)
	check("the households are saved", is_equal_approx(float(m2.households.state.columbia.wage), float(h.wage)) and (m2.households.state.columbia.cpi as Array).size() == (h.cpi as Array).size())
	print("TEST_HOUSEHOLDS: %d failures" % failures)
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
