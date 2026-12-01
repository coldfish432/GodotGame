extends SceneTree
## Probe (not a test): cornering a pack. SCALE world (1,000,000), seed 19, day 10:
## each pack's world stock (龙门币 of base price); then Rhodes buys SHARE (0.12)
## of the thinnest pack's world stock over a day on its makers' books (the
## keepers sell from their stock) and holds; the pack line each day for a week
## against the same world without it.
func _initialize() -> void: call_deferred("run")
const T0 := 1791972000

func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var sc := float(OS.get_environment("SCALE")) if OS.get_environment("SCALE") != "" else 1000000.0
	var share := float(OS.get_environment("SHARE")) if OS.get_environment("SHARE") != "" else 0.12
	MarketState.set_scale(sc)
	var m := MarketState.new()
	m.start(T0, 19)
	for d in range(10):
		while m.t + 3600 <= T0 + (d + 1) * 86400: m._step(3600)
	var thin := ""
	var lo := INF
	for c in m.lines:
		var st := MarketCorner.world_stock_of(m, str(c))
		print("%-12s world stock %.0f亿 (5%%: %.1f亿, 15%%: %.1f亿 at its price %.2f)" % [c, st / 1e8, st * 0.05 / 0.95 * m.index(str(c)) / 1e8, st * 0.15 / 0.85 * m.index(str(c)) / 1e8, m.index(str(c))])
		if st > 0.0 and st < lo:
			lo = st
			thin = str(c)
	if OS.get_environment("CAT") != "":
		thin = OS.get_environment("CAT")
		lo = MarketCorner.world_stock_of(m, thin)
	var data := m.to_data()
	var paths := []
	var spent := 0.0
	for buying in [false, true]:
		var x := MarketState.new()
		x.load_data(data)
		var p0 := x.index(thin)
		var want := lo * share / (1.0 - share)
		var path := []
		for h in range(24 * 8):
			if buying and h < 24:
				# On the cheapest book of the pack each hour (its keeper sells from stock).
				var market := MarketActors.best_seller(x, "", thin)
				var units := want / 24.0
				spent += units * x.index(market)
				x.add_flow(market, units, "rhodes", units * x.index(market))
			x._step(3600)
			if h % 24 == 23: path.append([x.index(thin) / p0 - 1.0, MarketCorner.world_stock_of(x, thin) / lo])
		paths.append(path)
	print("scale %d: %s, bought %.0f%% of its world stock for %.1f亿 over a day" % [int(sc), thin, share * 100.0, spent / 1e8])
	for d in range(8):
		print("day %d: line no buying %+.1f%%  cornered %+.1f%%  (world stock %.2f× / %.2f×)" % [d + 1, paths[0][d][0] * 100.0, paths[1][d][0] * 100.0, paths[0][d][1], paths[1][d][1]])
	BaseState.frozen_clock = 0
	quit()
