extends SceneTree
## Probe (not a test): v0.6 第三期 — the goods. At days in AT: per pack line,
## the world's stock and target (the factions' and firms' ledgers), what is
## made and used a day, what abroad sold in (imports) and bought, the line's
## index; abroad's stock. SEED, AT from the environment.
func _initialize() -> void: call_deferred("run")
const T0 := 1791972000
func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var seed_v := int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 19
	var at: Array = []
	for s in (OS.get_environment("AT") if OS.get_environment("AT") != "" else "3,30,90").split(","): at.append(int(s))
	var m := MarketState.new()
	m.start(T0, seed_v)
	var d := 0
	var ws0 := m.clearing.world_stock.duplicate()
	for target in at:
		var ws_a := m.clearing.world_stock.duplicate()
		var d_a := d
		while d < int(target):
			while m.t + 3600 <= T0 + (d + 1) * 86400: m._step(3600)
			d += 1
		print("=== day %d (abroad's net sales a day since day %d)" % [d, d_a])
		for cat in m.lines:
			var tot := MarketLedgers.totals(m, str(cat))
			var tgt := 0.0
			for pid in MarketLedgers.participants(m): tgt += MarketLedgers.target(m, pid, str(cat))
			var sold := -(float(m.clearing.world_stock.get(cat, 0.0)) - float(ws_a.get(cat, 0.0))) / maxf(1.0, d - d_a)
			print("  %-10s line %.2f  stock %8.1f亿 target %8.1f亿 (%.2f)  made %7.1f亿 used %7.1f亿 a day  abroad sold in %7.1f亿 a day (%.0f%% of use)  abroad holds %8.1f亿  fair %.2f scarcity %.2f cost %.2f" % [cat, m.index(str(cat)), float(tot.inv) / 1e8, tgt / 1e8, tgt / maxf(float(tot.inv), 1.0), float(tot.prod) / 1e8, float(tot.use) / 1e8, sold / 1e8, 100.0 * sold / maxf(float(tot.use), 1.0), float(m.clearing.world_stock.get(cat, 0.0)) / 1e8, m.corner.fair_of(str(cat)), float(m.corner.scarcity.get(cat, 1.0)), float(m.corner.cost.get(cat, 1.0))])
		var w := ""
		for r in RegionCatalog.ORDER: w += "%s %.2f " % [r, m.households.wage_index(r)]
		print("  wage index: " + w)
	BaseState.frozen_clock = 0
	quit()
