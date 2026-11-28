extends SceneTree
## Probe (not a test): 货币与资金流修订案 v0.2 §12.2 验证. Days of a world with
## the money flowing: each currency's (and 赤金's) worst distance off its
## anchor, the share of days past 15%, how long back to within 5%, the books'
## bounds, the realised yearly volatility, risk appetite, interventions.
func _initialize() -> void: call_deferred("run")

func run() -> void:
	BaseState.time_scale = 1
	MarketState.tz_override = 0
	var T0 := 1791972000
	BaseState.frozen_clock = T0
	var seed_v := int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 5
	var days := int(OS.get_environment("DAYS")) if OS.get_environment("DAYS") != "" else 180
	var m := MarketState.new()
	m.start(T0, seed_v)
	var assets := MarketFxFlows.assets()
	var offs := {}
	var rets := {}
	var last := {}
	for a in assets:
		offs[a] = []
		rets[a] = []
	var risk_min := 1.0
	var risk_sum := 0.0
	var bound_hits := 0
	for d in range(days):
		m.advance_to(T0 + (d + 1) * 86400)
		risk_min = minf(risk_min, m.fxflows.risk)
		risk_sum += m.fxflows.risk
		for a in assets:
			offs[a].append(MarketFxFlows.off(m, str(a)))
			var px: float = m.index(Currencies.book("lmd")) if a == "gold" else 1.0 / m.index(Currencies.book(str(a)))
			if last.has(a): rets[a].append(log(px / float(last[a])))
			last[a] = px
		for c in Currencies.ORDER:
			var i := m.index(Currencies.book(c))
			if i <= 0.051 or i >= 19.9: bound_hits += 1
	print("seed %d, %d days: risk min %.2f mean %.2f, bound hits %d" % [seed_v, days, risk_min, risk_sum / days, bound_hits])
	for a in assets:
		var o: Array = offs[a]
		var worst := 0.0
		var far := 0
		var trips: Array = []
		var out_at := -1
		for k in range(o.size()):
			var v := absf(float(o[k]))
			worst = maxf(worst, v)
			if v > 0.15:
				far += 1
				if out_at < 0: out_at = k
			elif v < 0.05 and out_at >= 0:
				trips.append(k - out_at)
				out_at = -1
		var stuck := (o.size() - out_at) if out_at >= 0 else 0
		var sd := 0.0
		for r in rets[a]: sd += float(r) * float(r)
		sd = sqrt(sd / maxf(1, (rets[a] as Array).size()))
		var vol_target := 0.0 if a == "gold" else float(Currencies.info(str(a)).get("vol", 0.0))
		var mean_back := 0.0
		for t in trips: mean_back += float(t)
		mean_back = mean_back / trips.size() if not trips.is_empty() else 0.0
		print("  %-5s worst %5.1f%%  past15%% %4.1f%% of days  back<5%% after %4.1f d (%d trips)  still out %d d  vol %5.1f%% (target %4.1f%%)" % [a, worst * 100, 100.0 * far / o.size(), mean_back, trips.size(), stuck, sd * sqrt(365.0) * 100, vol_target * 100])
	for r in RegionCatalog.ORDER:
		var ac: Dictionary = m.trade.accounts.get(r, {})
		var un: Dictionary = m.trade.unmet.get(r, {})
		var worst_c := ""
		var worst_v := 0.0
		for c in un:
			if absf(float(un[c])) > absf(worst_v):
				worst_v = float(un[c])
				worst_c = str(c)
		print("  trade %-9s exp/depth %.4f imp/depth %.4f ca/depth %+.4f  most unmet %s %+.2f  lt %s" % [r, float(ac.get("exports", 0.0)) / MarketState.DEPTH_LMD, float(ac.get("imports", 0.0)) / MarketState.DEPTH_LMD, float(ac.get("ca", 0.0)) / MarketState.DEPTH_LMD, worst_c, worst_v, str(snappedf(MarketFxFlows.anchor(m, str(RegionCatalog.info(r).cur)), 0.001)) if Currencies.LIST.has(str(RegionCatalog.info(r).cur)) else "-"])
	print("  pacts %s" % str(m.trade.pacts))
	var news := m.news.filter(func(n): return str(n.title).contains("资金") or str(n.title).contains("紧急干预") or str(n.title).contains("套息") or str(n.title).contains("禁运") or str(n.title).contains("贸易协定"))
	print("  flow news %d: %s" % [news.size(), ", ".join(news.slice(-6).map(func(n): return str(n.title)))])
	quit()
