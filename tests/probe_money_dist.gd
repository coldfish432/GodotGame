extends SceneTree
## Probe (not a test): v0.6 第二期 — where the money is. At days in AT (default
## "3,30,90"): the money by holder kind and currency, the credit pools
## (supply, demand, tightness, base rate), policy rates, GDP, 赤金, the
## households' consumption against GDP. SEED, AT, TS from the environment.
func _initialize() -> void: call_deferred("run")

const T0 := 1791972000

static func w(v: float) -> String:
	return "%.2f万亿" % (v / 1e12)

func run() -> void:
	BaseState.time_scale = int(OS.get_environment("TS")) if OS.get_environment("TS") != "" else BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var seed_v := int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 19
	var at: Array = []
	for s in (OS.get_environment("AT") if OS.get_environment("AT") != "" else "3,30,90").split(","): at.append(int(s))
	var m := MarketState.new()
	m.start(T0, seed_v)
	var d := 0
	for target in at:
		while d < int(target):
			while m.t + 3600 <= T0 + (d + 1) * 86400: m._step(3600)
			d += 1
		snapshot(m, d)
	BaseState.frozen_clock = 0
	quit()

func snapshot(m: MarketState, day: int) -> void:
	var gdp := MoneyAudit.gdp_day(m)
	print("=== day %d: GDP a day %s, a year %s; 1 赤金 = %.0f 龙门币 ===" % [day, w(gdp), w(gdp * 365.0), m.fx_rate()])
	var kinds := {"factions": 0.0, "faction_bills": 0.0, "firms": 0.0, "firm_bills": 0.0, "households": 0.0, "hh_bills": 0.0, "treasuries": 0.0, "crowds": 0.0, "pools": 0.0, "services": 0.0, "world": 0.0}
	for f in m.actors.factions:
		kinds.factions += float(m.actors.factions[f].cash)
		kinds.faction_bills += float(m.actors.factions[f].get("bills", 0.0))
	for id in m.firms.firms:
		kinds.firms += float(m.firms.firms[id].cash)
		kinds.firm_bills += float(m.firms.firms[id].get("bills", 0.0))
	var by_class := {"labor": 0.0, "clerk": 0.0, "rich": 0.0}
	var cons := 0.0
	for r in m.households.state:
		var h: Dictionary = m.households.state[r]
		for s in h.cash:
			kinds.households += float(h.cash[s])
			by_class[s] = float(by_class[s]) + float(h.cash[s])
		for s in h.get("cb_bills", {}): kinds.hh_bills += float(h.cb_bills[s])
		cons += float(h.get("cons", 0.0))
	for r in m.regions.state: kinds.treasuries += float(m.regions.state[r].treasury)
	for g in m.actors.groups: kinds.crowds += float(m.actors.groups[g].cash)
	for p in m.clearing.pools: kinds.pools += float(m.clearing.pools[p])
	for r in m.clearing.services: kinds.services += float(m.clearing.services[r])
	for r in m.clearing.world: kinds.world += float(m.clearing.world[r])
	var total := 0.0
	for k in kinds:
		if not str(k).ends_with("bills") and k != "world": total += float(kinds[k])
	for k in kinds: print("  %-14s %s" % [k, w(float(kinds[k]))])
	print("  money (cash, no bills, no world) %s = %.2f × a year's GDP; households %.0f%% (labor %s clerk %s rich %s)" % [w(total), total / maxf(gdp * 365.0, 1.0), 100.0 * kinds.households / maxf(total, 1.0), w(by_class.labor), w(by_class.clerk), w(by_class.rich)])
	print("  households' consumption a day %s (%.0f%% of GDP)" % [w(cons), 100.0 * cons / maxf(gdp, 1.0)])
	print("  audit holdings: ", MoneyAudit.holdings(m))
	print("  pools:")
	var curs: Array = ["lmd"]
	curs.append_array(m.credit.pools.keys())
	for c in curs:
		var sup := m.credit.supply if c == "lmd" else float(m.credit.pools[c].supply)
		var dem := m.credit.demand if c == "lmd" else float(m.credit.pools[c].demand)
		print("    %-4s supply %s demand %s tight %.3f base %.2f%%/yr policy %.2f%% money_of %s" % [c, w(sup), w(dem), m.credit.tightness(str(c)), m.credit.base_rate(m, str(c)) * 36500.0, m.policy_rate(str(c)) * 100.0 if Currencies.LIST.has(str(c)) else 0.0, w(m.money.money_of(m, str(c)))])
	var u := ""
	var infl := ""
	for r in RegionCatalog.ORDER:
		u += "%s %.1f%% " % [r, 100.0 * m.households.unemployment(r)]
		infl += "%s %.1f%% " % [r, 100.0 * m.households.infl_week(r) * 52.0]
	print("  unemployment: " + u)
	print("  inflation/yr: " + infl)
	var lines := ""
	for c in m.lines: lines += "%s %.2f " % [c, m.index(str(c))]
	print("  lines: " + lines)
	# Who holds the most.
	var big: Array = []
	for f in m.actors.factions: big.append(["faction:" + str(f), float(m.actors.factions[f].cash)])
	for id in m.firms.firms: big.append(["firm:" + str(id), float(m.firms.firms[id].cash)])
	for r in m.regions.state: big.append(["treasury:" + str(r), float(m.regions.state[r].treasury)])
	for r in m.households.state:
		var c: Dictionary = m.households.state[r].cash
		big.append(["hh:" + str(r), float(c.labor) + float(c.clerk) + float(c.rich)])
	for id in m.funds.funds: big.append(["fund:" + str(id), float(m.funds.funds[id].cash)])
	for g in m.actors.groups: big.append(["crowd:" + str(g), float(m.actors.groups[g].cash)])
	big.sort_custom(func(a, b): return absf(float(a[1])) > absf(float(b[1])))
	var top := ""
	for i in range(8): top += "%s %.1f万亿  " % [big[i][0], float(big[i][1]) / 1e12]
	print("  top holders: " + top)
	var fd := ""
	for id in m.funds.funds:
		var f: Dictionary = m.funds.funds[id]
		fd += "%s nav %.3f units %.1f亿 cash %.1f亿 bonds %d  " % [id, m.funds.nav(m, str(id)), float(f.units) / 1e8, float(f.cash) / 1e8, (f.bonds as Array).size()]
	print("  funds: " + fd)
	var debts := ""
	for r in m.regions.state: debts += "%s %.1f万亿 " % [r, float(m.regions.state[r].debt) / 1e12]
	print("  region debt: " + debts)
