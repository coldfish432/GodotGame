extends SceneTree
## Probe (not a test): what the two-year run's flags come from. DAYS (120)
## game days at STEP (3600): the news by source, what moves 乌萨斯's and
## 维多利亚's stability (events vs the daily drift), the factions' cash, the
## regions' treasuries, the 第纳尔 and 饰品 lows.
func _initialize() -> void: call_deferred("run")
const T0 := 1791972000

func run() -> void:
	# The game's Rhodes clock (×8): events and their rates are per real day.
	BaseState.time_scale = int(OS.get_environment("TS")) if OS.get_environment("TS") != "" else BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var seed_v := int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 1
	var days := int(OS.get_environment("DAYS")) if OS.get_environment("DAYS") != "" else 120
	var step := int(OS.get_environment("STEP")) if OS.get_environment("STEP") != "" else 3600
	var m := MarketState.new()
	m.start(T0, seed_v)
	var by_src := {}
	var seen_t := T0
	var ev_shake := {"ursus": 0.0, "victoria": 0.0}
	var drift := {"ursus": 0.0, "victoria": 0.0}
	var ev_hits := {"ursus": {}, "victoria": {}}
	var black := {"ursus": 0.0, "victoria": 0.0}
	var sar_low := 0.0
	var sar_low_day := 0
	var tri_low := 9.0
	var tri_low_day := 0
	for d in range(days):
		var end := T0 + (d + 1) * 86400
		while m.t + step <= end:
			var st0 := {"ursus": m.regions.stability("ursus"), "victoria": m.regions.stability("victoria")}
			var day0 := MarketState.day_key(m.t)
			var nfx := m.effects.size()
			m._step(step)
			var crossed := MarketState.day_key(m.t) != day0
			# A stability change in a step with no day close is an event's.
			for r in st0:
				var dlt := m.regions.stability(r) - float(st0[r])
				if absf(dlt) < 1e-9: continue
				if crossed: drift[r] += dlt
				else:
					ev_shake[r] += dlt
					for e in m.effects.slice(nfx):
						ev_hits[r][str(e.id)] = int(ev_hits[r].get(str(e.id), 0)) + 1
		for n in m.news:
			if int(n.t) <= seen_t: continue
			var key := str(n.id) if str(n.id) != "" else str(n.title)
			# Strip names and numbers to group the computed ones.
			for w in ["龙门", "哥伦比亚", "卡西米尔", "叙拉古", "乌萨斯", "谢拉格", "萨米", "雷姆必拓", "维多利亚"]:
				key = key.replace(w, "R")
			var rx := RegEx.create_from_string("[0-9.%]+")
			key = rx.sub(key, "#", true)
			if str(n.id) == "": key = "~" + key.substr(0, 14)
			else: key = str(n.kind) + ":" + key.substr(0, 3)
			by_src[key] = int(by_src.get(key, 0)) + 1
		if not m.news.is_empty(): seen_t = maxi(seen_t, int(m.news[-1].t))
		for r in black:
			var dd: Array = m.regions.days_of(r)
			if not dd.is_empty(): black[r] += float(dd[-1].black) / maxf(float(dd[-1].gdp), 1.0)
		var so := MarketFxFlows.off(m, "sar")
		if so < sar_low:
			sar_low = so
			sar_low_day = d + 1
		var ti := m.index("trinket")
		if ti < tri_low:
			tri_low = ti
			tri_low_day = d + 1
	print("=== seed %d, %d days, step %d" % [seed_v, days, step])
	var keys := by_src.keys()
	keys.sort_custom(func(a, b): return int(by_src[a]) > int(by_src[b]))
	var total := 0
	for k in keys: total += int(by_src[k])
	print("news %d (%.1f a day); top sources:" % [total, float(total) / days])
	var kinds := {}
	for k in keys:
		var kind := str(k).get_slice(":", 0) if not str(k).begins_with("~") else "computed/plain"
		kinds[kind] = int(kinds.get(kind, 0)) + int(by_src[k])
	print("  by kind %s" % str(kinds))
	for k in keys.slice(0, 30): print("  %5d  %s" % [int(by_src[k]), k])
	for r in ev_shake:
		var hits: Dictionary = ev_hits[r]
		var hk := hits.keys()
		hk.sort_custom(func(a, b): return int(hits[a]) > int(hits[b]))
		print("%s stability: events %+.1f, day drift %+.1f, mean black share %.3f; events: %s" % [r, ev_shake[r], drift[r], black[r] / days, str(hk.slice(0, 12).map(func(x): return "%s×%d" % [x, hits[x]]))])
		print("  rest %.0f now %.1f" % [float(RegionCatalog.info(r).stability), m.regions.stability(r)])
	for f in m.actors.factions:
		var fa: Dictionary = m.actors.factions[f]
		print("faction %s cash %.2f of start, debt %s, worth/start %.2f" % [f, float(fa.cash) / float(fa.start), String.num_scientific(float(fa.debt)), m.actors.worth(m, f) / float(fa.start)])
	for r in RegionCatalog.ORDER:
		var s: Dictionary = m.regions.state[r]
		var dd: Array = s.days
		var last: Dictionary = dd[-1] if not dd.is_empty() else {}
		var g := maxf(float(last.get("gdp", 0)), 1.0)
		print("region %s treasury/gdp %.1f debt/gdp %.2f  tax/gdp %.3f spend/gdp %.3f services/gdp %.3f" % [r, float(s.treasury) / g, float(s.debt) / g, float(last.get("tax", 0)) / g, float(last.get("spend", 0)) / g, float(last.get("services", 0)) / g])
	print("第纳尔 lowest %.2f on day %d; 饰品 line lowest %.3f on day %d" % [sar_low, sar_low_day, tri_low, tri_low_day])
	BaseState.frozen_clock = 0
	quit()
