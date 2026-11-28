extends SceneTree
## Probe (not a test): 资金闭环与帧数策划案 H0 — the money audit over DAYS
## (default 30) game days at ×8, steps of STEP (default 3600). Prints each
## bucket's daily mean (+ into the books from nowhere, − out to nowhere) against
## the world's GDP a day, the residual (money that moved with no note), the
## holders' totals at the start and the end, the world accounts.
func _initialize() -> void: call_deferred("run")

const T0 := 1791972000

func run() -> void:
	BaseState.time_scale = int(OS.get_environment("TS")) if OS.get_environment("TS") != "" else BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var seed_v := int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 1
	var days := int(OS.get_environment("DAYS")) if OS.get_environment("DAYS") != "" else 30
	var step := int(OS.get_environment("STEP")) if OS.get_environment("STEP") != "" else 3600
	MoneyAudit.enabled = true
	var m := MarketState.new()
	m.start(T0, seed_v)
	var h0 := MoneyAudit.holdings(m)
	var f0 := {}
	for f in m.actors.factions: f0[f] = m.actors.worth(m, str(f))
	var fsales := {}
	var fpay := {}
	var gdp := 0.0
	var gdp_n := 0
	for d in range(days):
		while m.t + step <= T0 + (d + 1) * 86400: m._step(step)
		for f in m.actors.factions:
			fsales[f] = float(fsales.get(f, 0.0)) + float(m.actors.factions[f].get("sales_day", 0.0))
			fpay[f] = float(fpay.get(f, 0.0)) + float(m.actors.factions[f].get("pay_day", 0.0))
		if d >= 7:
			gdp += MoneyAudit.gdp_day(m)
			gdp_n += 1
	gdp /= maxf(1.0, gdp_n)
	var s := m.audit.summary()
	var n := maxf(1.0, float(s.days))
	print("=== money audit: seed %d, %d days, step %d, ×%d ===" % [seed_v, days, step, BaseState.time_scale])
	print("world GDP a day (from day 8): %.0f" % gdp)
	var rows: Array = []
	for b in s.buckets: rows.append([str(b), float(s.buckets[b]) / n])
	rows.sort_custom(func(x, y): return absf(float(x[1])) > absf(float(y[1])))
	var leak_total := 0.0
	for row in rows:
		var reg := MoneyAudit.REGISTERED.has(str(row[0]))
		if not reg: leak_total += float(row[1])
		print("  %-18s %14.0f a day  %7.2f%% of GDP  %s" % [str(row[0]), float(row[1]), 100.0 * float(row[1]) / maxf(gdp, 1.0), "registered" if reg else "LEAK"])
	print("unregistered net a day: %.0f (%.2f%% of GDP)" % [leak_total, 100.0 * leak_total / maxf(gdp, 1.0)])
	print("residual (unnoted) total %.0f, |residual| total %.0f, per day %.0f (%.3f%% of GDP)" % [float(s.residual), float(s.abs_residual), float(s.abs_residual) / n, 100.0 * float(s.abs_residual) / n / maxf(gdp, 1.0)])
	var h1 := MoneyAudit.holdings(m)
	for k in h0: print("  holder %-10s %14.0f → %14.0f" % [k, float(h0[k]), float(h1[k])])
	var w := ""
	for r in m.clearing.world: w += "%s %.0f  " % [r, float(m.clearing.world[r])]
	print("world accounts: " + w)
	for k in m.clearing.why:
		if not "@" in str(k) or str(k).ends_with("@" + OS.get_environment("REGION")): print("  world paid in via %-30s %14.0f a day" % [str(k), float(m.clearing.why[k]) / n])
	print("factions: worth (cash + stock + shares − debt) start → end; sales and pay a day; old income a day")
	for f in m.actors.factions:
		var a: Dictionary = m.actors.factions[f]
		print("  %-10s %16.0f → %16.0f  cash %16.0f debt %14.0f  sales %13.0f pay %13.0f old %13.0f" % [str(f), float(f0[f]), m.actors.worth(m, str(f)), float(a.cash), float(a.get("debt", 0.0)), float(fsales.get(f, 0.0)) / days, float(fpay.get(f, 0.0)) / days, float(a.get("old_day", 0.0))] + "  out_k %.2f" % float(a.get("out_k", 1.0)))
	var worst := 0.0
	var worst_day := {}
	for hd in m.audit.history:
		if absf(float(hd.residual)) > absf(worst):
			worst = float(hd.residual)
			worst_day = hd
	print("worst residual day %s: %.0f" % [str(worst_day.get("day", "")), worst])
	quit()
