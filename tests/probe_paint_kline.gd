extends SceneTree
## Probe (not a test): can a big buyer draw a K line? SCALE (200000) world, seed
## 19, day 10: BUY 龙门币 (5亿) bought into the thinnest listed stock over HOURS
## (5) hours, then nothing for a day; the price each hour against the same world
## with no buying (two runs on one random stream).
func _initialize() -> void: call_deferred("run")
const T0 := 1791972000

func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var sc := float(OS.get_environment("SCALE")) if OS.get_environment("SCALE") != "" else 200000.0
	var buy := float(OS.get_environment("BUY")) if OS.get_environment("BUY") != "" else 5e8
	var hours := int(OS.get_environment("HOURS")) if OS.get_environment("HOURS") != "" else 5
	MarketState.set_scale(sc)
	var m := MarketState.new()
	m.start(T0, 19)
	for d in range(10):
		while m.t + 3600 <= T0 + (d + 1) * 86400: m._step(3600)
	var firm := ""
	var lo := INF
	for id in m.stocks:
		if m.stock_depth(str(id)) < lo:
			lo = m.stock_depth(str(id))
			firm = str(id)
	var data := m.to_data()
	var paths := []
	for buying in [false, true]:
		var x := MarketState.new()
		x.load_data(data)
		var p0 := x.firms.share_price_lmd(firm, x)
		var path := []
		for h in range(30):
			if buying and h < hours: x.add_stock_flow(firm, buy / hours / x.firms.base_lmd(firm) / maxf((x.stocks[firm] as MarketState.Book).i, 0.01) * x.firms.base_lmd(firm))
			x._step(3600)
			path.append(x.firms.share_price_lmd(firm, x) / p0 - 1.0)
		paths.append(path)
	print("scale %d, %s (depth %.1f亿), %.1f亿 over %d hours" % [int(sc), FirmCatalog.name_of(firm), lo / 1e8, buy / 1e8, hours])
	for h in [0, 2, 4, 6, 9, 14, 19, 24, 29]:
		print("hour %2d: no buying %+.1f%%  buying %+.1f%%  gap %+.1f points" % [h + 1, paths[0][h] * 100.0, paths[1][h] * 100.0, (paths[1][h] - paths[0][h]) * 100.0])
	BaseState.frozen_clock = 0
	quit()
