extends SceneTree
## Probe (not a test): why a few listed firms lose ~90% in their first two
## weeks. Per firm in FIRMS, each day: price, the fair index and its parts
## (EPS a year × P/E, half the book a share), and each closed quarter's P&L
## (revenue, inputs, SG&A, R&D, wages, depreciation, interest, net), capacity
## use and demand against capacity. SEED, FIRMS, DAYS from the environment.
func _initialize() -> void: call_deferred("run")
const T0 := 1791972000

static func y(v: float) -> String:
	return "%.2f亿" % (v / 1e8)

func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var seed_v := int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 19
	var days := int(OS.get_environment("DAYS")) if OS.get_environment("DAYS") != "" else 16
	var ids: Array = (OS.get_environment("FIRMS") if OS.get_environment("FIRMS") != "" else "swire,penguin,rose,mieszko").split(",")
	var m := MarketState.new()
	m.start(T0, seed_v)
	var seen := {}
	for id in ids:
		var info := FirmCatalog.info(str(id))
		var f := m.firms.f_of(str(id))
		print("%s %s: revenue/day %s input %.2f sga %.2f rd %.2f; cap %s cash %s capital %s debt %s shares %.1f亿 base %.1f" % [id, FirmCatalog.name_of(str(id)), y(float(info.revenue)), float(info.input), float(info.sga), float(info.rd),
			y(float(f.cap)), y(float(f.cash)), y(float(f.capital)), y(float(f.debt)), float(f.shares) / 1e8, m.firms.base_lmd(str(id))])
	for d in range(days):
		while m.t + 3600 <= T0 + (d + 1) * 86400: m._step(3600)
		for id in ids:
			var f := m.firms.f_of(str(id))
			var r := m.firms.cached_ratios(str(id))
			var pe := MarketMonetary.pe_at(float(Firms.FAIR_PE.get(str(r.class_id), 15.0)), 0.0)
			print("day %2d %-8s price %7.1f fair %.3f | eps/yr %.3f × pe %.1f = %.2f  vs ½book %.2f  base %.1f | util %.2f demand/cap %.2f quarters %d" % [d + 1, id, m.firms.share_price_lmd(str(id), m), m.firms.fair_index(str(id)),
				float(r.eps_year), pe, float(r.eps_year) * pe, 0.5 * float(r.book_ps), m.firms.base_lmd(str(id)), float(f.util), m.firms.demand(m, str(id)) / maxf(float(f.cap), 1.0), (f.quarters as Array).size()])
			var q: Array = f.quarters
			if q.size() > int(seen.get(id, 0)):
				seen[id] = q.size()
				var x: Dictionary = q[-1]
				print("    quarter %d: rev %s cogs %s sga %s rd %s wages %s dep %s interest %s ni %s eps %.3f" % [q.size(), y(float(x.get("rev", 0.0))), y(float(x.get("cogs", 0.0))), y(float(x.get("sga", 0.0))), y(float(x.get("rd", 0.0))),
					y(float(x.get("wages", 0.0))), y(float(x.get("dep", 0.0))), y(float(x.get("interest", 0.0))), y(float(x.get("ni", 0.0))), float(x.get("eps", 0.0))])
	BaseState.frozen_clock = 0
	quit()
