extends SceneTree
## Probe (not a test): how much money moves a price. Seed 19 after 10 days:
## each pack line's, faction book's, stock's and currency's depth (龙门币 of
## base price), and the 龙门币 a buy needs to move it 1% at once (IMPACT ×
## flow ÷ depth) and 1% more over a day of the fair-value lean.
func _initialize() -> void: call_deferred("run")
const T0 := 1791972000

func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var m := MarketState.new()
	m.start(T0, 19)
	for d in range(10):
		while m.t + 3600 <= T0 + (d + 1) * 86400: m._step(3600)
	var k := 0.01 / MarketState.IMPACT
	var lo := INF
	var hi := 0.0
	for c in m.lines:
		var dp := m.depth(str(c))
		lo = minf(lo, dp)
		hi = maxf(hi, dp)
	print("pack lines: depth %.0f亿–%.0f亿 → 1%% needs %.0f亿–%.0f亿" % [lo / 1e8, hi / 1e8, lo * k / 1e8, hi * k / 1e8])
	lo = INF
	hi = 0.0
	for b in m.books.values():
		if b.fx or b.faction.is_empty(): continue
		var dp := m.depth(b.id)
		lo = minf(lo, dp)
		hi = maxf(hi, dp)
	print("faction books: depth %.0f亿–%.0f亿 → 1%% needs %.0f亿–%.0f亿" % [lo / 1e8, hi / 1e8, lo * k / 1e8, hi * k / 1e8])
	lo = INF
	hi = 0.0
	var lo_id := ""
	for id in m.stocks:
		var dp := m.stock_depth(str(id))
		if dp < lo:
			lo = dp
			lo_id = str(id)
		hi = maxf(hi, dp)
	print("stocks: depth %.0f亿 (%s)–%.0f亿 → 1%% needs %.0f亿–%.0f亿" % [lo / 1e8, FirmCatalog.name_of(lo_id), hi / 1e8, lo * k / 1e8, hi * k / 1e8])
	for c in Currencies.ORDER:
		var b = m.books.get(Currencies.book(c))
		if b == null: continue
		print("currency %s: depth %.0f亿 → 1%% needs %.0f亿 (calm %.3f)" % [c, m.depth(b.id) / 1e8, m.depth(b.id) * k / 1e8 / maxf(MarketState.FX_CALM * b.noise, 1e-9), MarketState.FX_CALM * b.noise])
	pass
	BaseState.frozen_clock = 0
	quit()
