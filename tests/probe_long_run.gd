extends SceneTree
## Probe (not a test): the whole world run for DAYS (default 730) game days,
## every system together. A row a day to evidence/long_run/seed_<n>.csv, then a
## summary with flags for what looks like a design bug: drift, runaway debt,
## a currency stuck far off, prices pinned, firms dying out, NaN.
## SEED, DAYS from the environment.
func _initialize() -> void: call_deferred("run")

const T0 := 1791972000
var STEP := int(OS.get_environment("STEP")) if OS.get_environment("STEP") != "" else MarketState.COARSE_CAP

## A short number (GDScript has no %g).
static func _g(v: float) -> String:
	if v == 0.0: return "0"
	var a := absf(v)
	if a >= 1e6 or a < 1e-3: return "%.3e" % v if false else ("%.2fe%d" % [v / pow(10.0, floorf(log(a) / log(10.0))), int(floorf(log(a) / log(10.0)))])
	if a >= 100.0: return "%.1f" % v
	return "%.4f" % v

func run() -> void:
	# The game's Rhodes clock (×8): events and their rates are per real day.
	BaseState.time_scale = int(OS.get_environment("TS")) if OS.get_environment("TS") != "" else BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var seed_v := int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 1
	var days := int(OS.get_environment("DAYS")) if OS.get_environment("DAYS") != "" else 730
	var m := MarketState.new()
	# SCALE: the world's scale (用户 2026-11-30, the new-save page).
	if OS.get_environment("SCALE") != "": MarketState.set_scale(float(OS.get_environment("SCALE")))
	m.start(T0, seed_v)
	var started := Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://evidence/long_run"))
	var csv := FileAccess.open("res://evidence/long_run/%sseed_%d_step%d_ts%d.csv" % [OS.get_environment("TAG"), seed_v, STEP, BaseState.time_scale], FileAccess.WRITE)
	var regions: Array = RegionCatalog.ORDER
	var curs: Array = Currencies.ORDER
	var cats: Array = m.lines.keys()
	var head := ["day", "risk", "listed", "st", "firm_cash_neg", "faction_cash_min", "faction_debt_max", "news", "events", "firm_defaults", "subsidiaries", "region_defaults", "factions_borrowing", "world_sum_q", "money", "world_stock"]
	for r in regions: head += ["stab_" + r, "debtd_" + r, "debtr_" + r, "yield_" + r, "bal_" + r, "u_" + r, "cpi_" + r, "rate_" + r, "infl_" + r, "aust_" + r, "rich_" + r, "worldq_" + r, "inf_" + r]
	for c in curs: head += ["off_" + c, "res_" + c, "tight_" + c]
	head.append("off_gold")
	for c in cats: head.append("line_" + str(c))
	csv.store_line(",".join(head))
	var series := {}
	for h in head: series[h] = []
	var events_fired := 0
	var last_news := 0
	var news_total := 0
	var nan := false
	for d in range(days):
		var before := m.effects.size()
		# The offline catch-up's coarse step (MarketState.COARSE_CAP): a day in 96.
		while m.t + STEP <= T0 + (d + 1) * 86400: m._step(STEP)
		var row := {}
		row.day = d + 1
		row.risk = m.fxflows.risk
		row.listed = m.firms.listed_ids().size()
		var st := 0
		var neg := 0
		for id in m.firms.firms:
			var f: Dictionary = m.firms.firms[id]
			if int(f.get("st", 0)) > 0: st += 1
			if float(f.get("cash", 0.0)) < 0.0: neg += 1
		row.st = st
		row.firm_cash_neg = neg
		var cmin := INF
		var dmax := 0.0
		for fid in m.actors.factions:
			var fa: Dictionary = m.actors.factions[fid]
			cmin = minf(cmin, float(fa.cash) / maxf(float(fa.get("start", 1.0)), 1.0))
			dmax = maxf(dmax, float(fa.get("debt", 0.0)) / maxf(float(fa.get("start", 1.0)), 1.0))
		row.faction_cash_min = cmin
		# G3 / G4: defaults, subsidiaries taken private, factions in debt.
		var fd := 0
		var subs := 0
		for id in m.firms.firms:
			var ff: Dictionary = m.firms.firms[id]
			if ff.has("defaulted"): fd += 1
			if ff.has("parent"): subs += 1
		row.firm_defaults = fd
		row.subsidiaries = subs
		row.region_defaults = m.regions.state.values().filter(func(x): return (x as Dictionary).has("defaulted")).size()
		row.factions_borrowing = m.actors.factions.values().filter(func(x): return float((x as Dictionary).get("debt", 0.0)) > 0.0).size()
		# 外部世界注资修订案: abroad's accounts summed, in quarters of the world's GDP; all the money held; abroad's stock (base 龙门币).
		var wsum := 0.0
		for wr in m.clearing.world: wsum += float(m.clearing.world[wr])
		var wg := MoneyAudit.gdp_day(m) * 91.0
		row.world_sum_q = wsum / maxf(wg, 1.0)
		row.money = MoneyAudit.total(m)
		var wst := 0.0
		for wc in m.clearing.world_stock: wst += float(m.clearing.world_stock[wc])
		row.world_stock = wst
		row.faction_debt_max = dmax
		# News: count those added since yesterday (NEWS_KEEP trims the list).
		var n := m.news.size()
		var added := 0
		for k in range(n - 1, -1, -1):
			if int(m.news[k].t) > T0 + d * 86400: added += 1
			else: break
		news_total += added
		row.news = added
		row.events = m.hooks.last_fired.values().filter(func(x): return int(x) > T0 + d * 86400).size()
		for r in regions:
			var s: Dictionary = m.regions.state.get(r, {})
			var cur := str(RegionCatalog.info(r).cur)
			row["stab_" + r] = float(s.get("stability", 0.0))
			row["debtd_" + r] = m.regions.debt_days(r)
			# 经济系统总策划案 G1: debt against a year's revenue, the bond yield, the day's balance over revenue.
			row["debtr_" + r] = m.regions.debt_ratio(r) if m.regions.has_method("debt_ratio") else 0.0
			row["yield_" + r] = m.regions.yield_of(m, r) if m.regions.has_method("yield_of") else 0.0
			# G2: unemployment, the price index's inflation a year.
			row["u_" + r] = m.households.unemployment(r)
			row["cpi_" + r] = m.households.infl_week(r) * 52.0
			var last_day: Array = m.regions.days_of(r)
			row["bal_" + r] = float(last_day[-1].get("balance", 0.0)) / maxf(float(last_day[-1].get("tax", 0.0)), 1.0) if not last_day.is_empty() else 0.0
			row["rate_" + r] = m.policy_rate(cur) if Currencies.LIST.has(cur) else 0.0
			row["infl_" + r] = float(s.get("infl", 0.0))
			row["aust_" + r] = 1 if float(s.get("factor", 1.0)) < 1.0 else 0
			# 资金闭环: the rich's income share (§7.1), the world account in quarters of the region's GDP (§11), the infected (§9A).
			row["rich_" + r] = float(m.households.state[r].get("rich_share", 0.15))
			var gd: Array = s.get("days", [])
			var gq := float(gd[-1].get("gdp", 0.0)) * 91.0 if not gd.is_empty() else 1.0
			row["worldq_" + r] = float(m.clearing.world.get(r, 0.0)) / maxf(gq, 1.0)
			row["inf_" + r] = float(m.households.state[r].infected)
		for c in curs:
			row["off_" + c] = MarketFxFlows.off(m, str(c)) if c != "lmd" else 0.0
			row["res_" + c] = float(m.fxflows.reserves.get(c, 0.0))
			row["tight_" + c] = m.credit.tightness(str(c))
		row.off_gold = MarketFxFlows.off(m, "gold")
		for c in cats: row["line_" + str(c)] = m.index(str(c))
		var vals: Array = []
		for h in head:
			var v = row.get(h, 0.0)
			if (v is float) and (is_nan(v) or is_inf(v)): nan = true
			series[h].append(float(v))
			vals.append(_g(v) if v is float else str(v))
		csv.store_line(",".join(vals))
		if (d + 1) % 30 == 0:
			print("day %d  %.0fs  risk %.2f listed %d news/day %.1f" % [d + 1, (Time.get_ticks_msec() - started) / 1000.0, m.fxflows.risk, row.listed, float(news_total) / (d + 1)])
	csv.close()
	print("=== seed %d, %d days, step %d, time scale %d, in %.0fs ===" % [seed_v, days, STEP, BaseState.time_scale, (Time.get_ticks_msec() - started) / 1000.0])
	if nan: print("FLAG NaN/inf somewhere in the series")
	# Summary: for each series min / max / last, and the last quarter's mean against the first quarter's.
	var flags: Array = []
	for h in head:
		if h == "day": continue
		var s: Array = series[h]
		var lo := INF
		var hi := -INF
		for v in s:
			lo = minf(lo, v)
			hi = maxf(hi, v)
		var q := maxi(1, s.size() / 4)
		var first := 0.0
		var last := 0.0
		for k in range(q):
			first += float(s[k])
			last += float(s[s.size() - 1 - k])
		first /= q
		last /= q
		print("%-22s min %10s  max %10s  q1 %10s  q4 %10s  last %10s" % [h, _g(lo), _g(hi), _g(first), _g(last), _g(float(s[-1]))])
		# Flags.
		if h.begins_with("off_") and absf(last) > 0.25: flags.append("%s: last-quarter mean %.2f off its anchor" % [h, last])
		if h.begins_with("off_"):
			var far := s.filter(func(v): return absf(float(v)) > 0.3).size()
			if far > s.size() * 0.1: flags.append("%s: %d days past 30%%" % [h, far])
		if h.begins_with("debtr_") and last > 2.0: flags.append("%s: debt %.1f× a year's revenue at the end" % [h, last])
		if h.begins_with("u_") and (last > 0.3 or last < 0.01): flags.append("%s: unemployment %.2f in the last quarter" % [h, last])
		if h.begins_with("cpi_") and absf(last) > 0.4: flags.append("%s: inflation %.2f a year in the last quarter" % [h, last])
		if h.begins_with("yield_") and last > 0.25: flags.append("%s: bond yield %.2f" % [h, last])
		if h.begins_with("stab_") and last < 20.0: flags.append("%s: stability stuck low %.0f" % [h, last])
		if h.begins_with("stab_") and last > 98.0: flags.append("%s: stability pinned high %.0f" % [h, last])
		if h.begins_with("aust_") and last > 0.9: flags.append("%s: in austerity almost all the last quarter" % h)
		if h.begins_with("line_") and (last > 3.0 or last < 0.33): flags.append("%s: line drifted to %.2f" % [h, last])
		if h.begins_with("tight_") and last > 1.8: flags.append("%s: credit pinned tight %.2f" % [h, last])
		if h.begins_with("res_") and last < 0.05 and not h.ends_with("lmd"): flags.append("%s: reserves spent %.2f" % [h, last])
		if h.begins_with("rate_") and (last > 0.15 or last < -0.005): flags.append("%s: policy rate %.3f" % [h, last])
		if h == "listed" and last < first * 0.6: flags.append("listed firms %.0f → %.0f" % [first, last])
		if h == "faction_cash_min" and lo < 0.0: flags.append("a faction's cash went negative (%.2f of its start)" % lo)
		if h == "faction_debt_max" and last > 5.0: flags.append("a faction owes %.1f× its start" % last)
		if h == "risk" and (last < 0.2 or last > 0.9): flags.append("risk appetite stuck at %.2f" % last)
		if h == "news" and (last > 60.0 or last < 1.0): flags.append("news a day %.1f" % last)
	# G1 gate: some region runs a deficit and a surplus; austerity, if it comes, ends.
	var fiscal := []
	for r in regions:
		var bal: Array = series["bal_" + r]
		var neg := bal.filter(func(v): return float(v) < -0.05).size()
		var pos := bal.filter(func(v): return float(v) > 0.05).size()
		var aust: Array = series["aust_" + r]
		var on := 0
		var ends := 0
		for k in range(1, aust.size()):
			if float(aust[k]) > 0.5 and float(aust[k - 1]) < 0.5: on += 1
			if float(aust[k]) < 0.5 and float(aust[k - 1]) > 0.5: ends += 1
		var dr: Array = series["debtr_" + r]
		var top := 0.0
		for v in dr: top = maxf(top, float(v))
		fiscal.append("%s deficit days %d surplus days %d, austerity %d (ended %d), debt peak %.2f, end %.2f" % [r, neg, pos, on, ends, top, float(dr[-1])])
	# G5 gate: firms come and go; some defaults; factions borrow at times.
	var listed: Array = series["listed"]
	var drops := 0
	for k in range(1, listed.size()):
		if float(listed[k]) < float(listed[k - 1]): drops += 1
	print("CHURN listed %d → %d, %d drops; firm defaults %d, subsidiaries %d, region defaults %d, factions ever borrowing %d" % [int(listed[0]), int(listed[-1]), drops,
		int(series["firm_defaults"][-1]), int(series["subsidiaries"][-1]), int(series["region_defaults"][-1]), int((series["factions_borrowing"] as Array).max())])
	print("FISCAL")
	for x in fiscal: print("  " + x)
	print("FLAGS %d" % flags.size())
	for f in flags: print("FLAG " + f)
	BaseState.frozen_clock = 0
	quit()
