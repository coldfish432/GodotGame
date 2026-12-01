extends SceneTree
## 玩家资金闭环修订案 v0.6 第二期 §3.4 J: the opening money. On day SEED_DAY the
## households' savings are topped up so the money (cash and deposits) is about
## M2_GDP of a year's GDP, most of it theirs; the pool lends the deposits less
## the reserve (no made-up supply); against a market without the top-up, GDP,
## prices and unemployment stay close; an old save is topped up on its next day
## and its prices do not jump. Exits non-zero on a failure.
var failures := 0
const T0 := 1791972000
const COMPARE_SEEDS := [7, 23]
func _initialize() -> void: call_deferred("run")
func check(label: String, passed: bool, detail: Variant = null) -> void:
	print(("PASS " if passed else "FAIL ") + label + ("" if passed or detail == null else "  " + str(detail)))
	if not passed: failures += 1

static func money(m: MarketState) -> float:
	var h := MoneyAudit.holdings(m)
	var t := 0.0
	for k in h: t += float(h[k])
	return t

static func hh(m: MarketState) -> float:
	return float(MoneyAudit.holdings(m).households)

## Days d0..d1: the means of GDP a day, the pack lines, unemployment.
static func run_days(m: MarketState, d0: int, d1: int) -> Dictionary:
	var g := 0.0
	var px := 0.0
	var u := 0.0
	var n := 0
	for d in range(d0, d1):
		while m.t + 3600 <= T0 + (d + 1) * 86400: m._step(3600)
		if d < d0 + 0: continue
		g += MoneyAudit.gdp_day(m)
		var lines := 0.0
		for c in m.lines: lines += m.index(str(c))
		px += lines / m.lines.size()
		var uu := 0.0
		for r in RegionCatalog.ORDER: uu += m.households.unemployment(r)
		u += uu / RegionCatalog.ORDER.size()
		n += 1
	return {"gdp": g / n, "px": px / n, "u": u / n}

func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	MoneyAudit.enabled = true
	var seed_v := int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 19
	var m := MarketState.new()
	m.start(T0, seed_v)
	var ctl := MarketState.new()
	ctl.start(T0, seed_v)
	# The control never tops up (as before this phase).
	ctl.monetary.seeded = true
	run_days(m, 0, 6)
	run_days(ctl, 0, 6)
	var before := money(m)
	var hh0 := hh(m)
	run_days(m, 6, 9)
	run_days(ctl, 6, 9)
	var gdp_year := MoneyAudit.gdp_day(m) * 365.0
	var after := money(m)
	check("the top-up ran once (%s → %s, a year's GDP %s)" % [str(snappedf(before / 1e12, 0.1)), str(snappedf(after / 1e12, 0.1)), str(snappedf(gdp_year / 1e12, 0.1))], m.monetary.seeded and after > before * 2.0)
	var ratio := after / maxf(gdp_year, 1.0)
	check("the money is about %.1f× a year's GDP (%.2f)" % [MarketMonetary.M2_GDP, ratio], ratio > MarketMonetary.M2_GDP * 0.75 and ratio < MarketMonetary.M2_GDP * 1.25)
	var share := hh(m) / after
	check("the households hold at least %d%% of it (%.0f%%)" % [int(MarketMonetary.HH_DEPOSIT_SHARE * 100), share * 100.0], share >= MarketMonetary.HH_DEPOSIT_SHARE - 0.01 and hh(m) > hh0)
	var cl := 0.0
	var ri := 0.0
	var la := 0.0
	for r in m.households.state:
		cl += float(m.households.state[r].cash.clerk)
		ri += float(m.households.state[r].cash.rich)
		la += float(m.households.state[r].cash.labor)
	check("clerks and the rich hold most, the workers a little", cl > la * 2.0 and ri > la * 2.0)
	check("the top-up is booked as the central banks'", float(m.audit.buckets.get("central", 0.0)) > (after - before) * 0.9)
	# The pool lends the deposits less the reserve.
	m.credit.rebuild(m.actors, m.firms, 0.0, 0.0)
	m.credit.add_pools(m.households.deposits(m), m.regions.borrowing(), {})
	var dep := 0.0
	for c in ["lmd"] + m.credit.pools.keys(): dep += m.credit.deposits_of(str(c))
	var cash := 0.0
	for f in m.actors.factions: cash += maxf(0.0, float(m.actors.factions[f].cash))
	for g in m.actors.groups: cash += maxf(0.0, float(m.actors.groups[g].cash))
	for id in m.firms.firms: cash += maxf(0.0, float(m.firms.firms[id].cash))
	for r in m.households.state:
		var keep := MarketMonetary.RIM_RESERVE if r == "rim" else MarketMonetary.POOL_RESERVE
		var c := 0.0
		for s in m.households.state[r].cash: c += maxf(0.0, float(m.households.state[r].cash[s]))
		c += maxf(0.0, float(m.regions.state[r].treasury))
		cash += c * (1.0 - keep) / (1.0 - MarketMonetary.POOL_RESERVE)
	check("the pools lend the deposits less the reserve (%.2f万亿 of %.2f万亿)" % [dep / 1e12, cash * (1.0 - MarketMonetary.POOL_RESERVE) / 1e12], absf(dep - cash * (1.0 - MarketMonetary.POOL_RESERVE)) < cash * 0.001)
	check("the 龙门币 pool is not made up (%.1f万亿 under the money %.1f万亿)" % [m.credit.deposits_of("lmd") / 1e12, after / 1e12], m.credit.deposits_of("lmd") < after)
	# Against the control: a month on. One run against its control swings either
	# way by as much as the tolerance (two worlds part ways within a day): the
	# means over COMPARE_SEEDS are what is checked.
	var sum := {"gdp": 0.0, "px": 0.0, "u": 0.0}
	var pairs: Array = [[m, ctl]]
	for sv in COMPARE_SEEDS:
		var x := MarketState.new()
		x.start(T0, int(sv))
		var y := MarketState.new()
		y.start(T0, int(sv))
		y.monetary.seeded = true
		run_days(x, 0, 9)
		run_days(y, 0, 9)
		pairs.append([x, y])
	for pr in pairs:
		var a := run_days(pr[0], 9, 40)
		var b := run_days(pr[1], 9, 40)
		print("  with the top-up: GDP %.3f万亿 lines %.3f unemployment %.3f; without: %.3f万亿 %.3f %.3f" % [a.gdp / 1e12, a.px, a.u, b.gdp / 1e12, b.px, b.u])
		sum.gdp = float(sum.gdp) + a.gdp / b.gdp - 1.0
		sum.px = float(sum.px) + a.px / b.px - 1.0
		sum.u = float(sum.u) + a.u - b.u
	var k := float(pairs.size())
	check("GDP within 5%% on average over %d seeds (%.1f%%)" % [pairs.size(), 100.0 * float(sum.gdp) / k], absf(float(sum.gdp) / k) < 0.05)
	check("the pack lines within 5%% (%.1f%%)" % (100.0 * float(sum.px) / k), absf(float(sum.px) / k) < 0.05)
	check("unemployment within 2 points (%.1f)" % (100.0 * float(sum.u) / k), absf(float(sum.u) / k) < 0.02)
	# An old save: no monetary state; topped up on its next day, the lines do not jump.
	var d := ctl.to_data()
	d.erase("monetary")
	d.erase("gold")
	var old := MarketState.new()
	old.load_data(d)
	var cons0 := 0.0
	for r in old.households.state: cons0 += float(old.households.state[r].get("cons", 0.0))
	var px0 := 0.0
	for c in old.lines: px0 += old.index(str(c)) / old.lines.size()
	var hh_old := hh(old)
	var same := MarketState.new()
	same.load_data(ctl.to_data())
	old.advance_to(old.t + 86400 + 3600)
	same.advance_to(same.t + 86400 + 3600)
	var cons_same := 0.0
	for r in same.households.state: cons_same += float(same.households.state[r].get("cons", 0.0))
	print("  the same day without the top-up: spending %.0f%%" % (100.0 * (cons_same / cons0 - 1.0)))
	var cons1 := 0.0
	for r in old.households.state: cons1 += float(old.households.state[r].get("cons", 0.0))
	check("an old save is topped up on its next day (%.1f万亿 → %.1f万亿)" % [hh_old / 1e12, hh(old) / 1e12], old.monetary.seeded and hh(old) > hh_old * 2.0)
	# (Two runs part ways within a day — the lines' noise — so the check is the
	# households' spending, what the top-up would move, and the lines' mean.)
	# A save from before spent DRAW of its savings a day; now WEALTH_DRAW of the
	# topped-up savings: the two come to about the same.
	var old_draw := hh_old * MarketHouseholds.DRAW
	var new_draw := hh(old) * MarketMonetary.WEALTH_DRAW
	check("what its households spend of their savings stays about the same (%.0f亿 → %.0f亿, %.0f%% of their spending)" % [old_draw / 1e8, new_draw / 1e8, 100.0 * (new_draw - old_draw) / cons0], absf(new_draw - old_draw) < cons0 * 0.1)
	# The lines' mean: one pair of runs parts by up to ±5 points in a day by noise
	# alone (probe_line_day_noise, 2026-11-30), so the top-up's effect is the mean
	# of the gap over LINE_SEEDS pairs, each pair on one random stream.
	var gap := 0.0
	var line_seeds := 6
	for s in range(line_seeds):
		var pair: Array = []
		for top_up in [true, false]:
			var dd := ctl.to_data()
			if top_up:
				dd.erase("monetary")
				dd.erase("gold")
			var x := MarketState.new()
			x.load_data(dd)
			x.rng.seed = 1000 + s
			x.advance_to(x.t + 86400 + 3600)
			var p := 0.0
			for c in x.lines: p += x.index(str(c)) / x.lines.size()
			pair.append(p / px0 - 1.0)
		gap += (float(pair[0]) - float(pair[1])) / line_seeds
	check("nor the lines' mean, against the same day without it (%+.1f points over %d pairs)" % [100.0 * gap, line_seeds], absf(gap) < 0.04)
	print("TEST_MONEY_SEED: %d failures" % failures)
	MoneyAudit.enabled = false
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
