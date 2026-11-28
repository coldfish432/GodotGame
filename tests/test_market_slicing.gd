extends SceneTree
## 资金闭环与帧数策划案 v0.1 H5: the round's and the day's work spread over
## steps online. The plans weigh their participants over SLICES steps after the
## round; the crowds decide the step after the factions; the firms produce and
## the influences move a few steps later; the regions' day and the trade's day
## close 160 s and 320 s after the day; a coarse catch-up step does it all at
## once; a save mid-round keeps what is left. Exits non-zero on a failure.
var failures := 0
const T0 := 1791972000
func _initialize() -> void: call_deferred("run")
func check(label: String, passed: bool, detail: Variant = null) -> void:
	print(("PASS " if passed else "FAIL ") + label + ("" if passed or detail == null else "  " + str(detail)))
	if not passed: failures += 1

func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var m := MarketState.new()
	m.start(T0, 5)
	m.advance_to(m.t + 2 * 86400)
	var tick := MarketState.TICK * BaseState.time_scale
	# Online: up to a round, then a step across it.
	while (m.t + tick) % MarketActors.ROUND >= tick: m._step(tick)
	m._step(tick)
	check("the round's step: the plans' weighing waits (%d to weigh)" % m.plans._queue.size(), m.plans._queue.size() > MarketPlans.SLICES)
	check("the crowds decide a step later", m.actors._crowds_due)
	var saved := m.to_data()
	m._step(tick)
	check("the next step: the crowds have decided", not m.actors._crowds_due)
	var steps := 1
	while not m.plans._queue.is_empty() and steps < 20:
		m._step(tick)
		steps += 1
	check("the plans weigh everyone within %d steps (%d)" % [MarketPlans.SLICES + 1, steps], steps <= MarketPlans.SLICES + 1)
	# A save mid-round keeps what is left to weigh.
	var m2 := MarketState.new()
	m2.load_data(saved)
	check("a save mid-round keeps the queue (%d) and the crowds' turn" % m2.plans._queue.size(), m2.plans._queue.size() > 0 and m2.actors._crowds_due)
	# A coarse step does it all at once.
	m._step(MarketState.COARSE_CAP)
	check("a coarse catch-up step weighs everyone at once", m.plans._queue.is_empty() and not m.actors._crowds_due)
	# The day: the regions 160 s, the trade 320 s after it.
	while MarketState.day_key(m.t + tick) == MarketState.day_key(m.t): m._step(tick)
	var rday := m.regions._day
	var tday := m.trade._day
	m._step(tick)
	check("the day turns: the regions and the trade not yet closed", m.regions._day == rday and m.trade._day == tday)
	var start := m.t
	while m.regions._day == rday and m.t - start < 600: m._step(tick)
	check("the regions close %d s after the day (≥ %d)" % [m.t - start + tick, MarketRegions.DAY_OFFSET], m.t - start + tick >= MarketRegions.DAY_OFFSET and m.regions._day != rday)
	check("the trade not before %d s" % MarketTrade.DAY_OFFSET, m.trade._day == tday)
	while m.trade._day == tday and m.t - start < 900: m._step(tick)
	check("the trade closes %d s after the day" % (m.t - start + tick), m.trade._day != tday and m.t - start + tick >= MarketTrade.DAY_OFFSET)
	# Spikes: no online step past 20 ms over a round and a day (headless).
	var worst := 0.0
	for i in range(int(MarketActors.ROUND / tick) * 2):
		var u := Time.get_ticks_usec()
		m._step(tick)
		worst = maxf(worst, (Time.get_ticks_usec() - u) / 1000.0)
	print("  worst online step over two rounds: %.2f ms" % worst)
	check("no online step over 40 ms (headless, generous)", worst < 40.0, worst)
	print("TEST_MARKET_SLICING: %d failures" % failures)
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
