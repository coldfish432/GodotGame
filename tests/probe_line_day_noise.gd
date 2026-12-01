extends SceneTree
## Probe (not a test): how far the pack lines' mean moves in a day by noise
## alone. test_money_seed's control (seed 19, no top-up) run 9 days, saved, then
## the same day continued with the random stream reseeded 8 ways; prints each
## run's move of the lines' mean and the largest gap between two of them.
func _initialize() -> void: call_deferred("run")
const T0 := 1791972000

func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var ctl := MarketState.new()
	ctl.start(T0, 19)
	ctl.monetary.seeded = true
	for d in range(9):
		while ctl.t + 3600 <= T0 + (d + 1) * 86400: ctl._step(3600)
	var data := ctl.to_data()
	var px0 := 0.0
	for c in ctl.lines: px0 += ctl.index(str(c)) / ctl.lines.size()
	var lo := 1e9
	var hi := -1e9
	var diff := 0.0
	for s in range(8):
		var x := MarketState.new()
		x.load_data(data)
		x.rng.seed = 1000 + s
		x.advance_to(x.t + 86400 + 3600)
		var px := 0.0
		for c in x.lines: px += x.index(str(c)) / x.lines.size()
		var mv := px / px0 - 1.0
		lo = minf(lo, mv)
		hi = maxf(hi, mv)
		var d2 := data.duplicate(true)
		d2.erase("monetary")
		d2.erase("gold")
		var y := MarketState.new()
		y.load_data(d2)
		y.rng.seed = 1000 + s
		y.advance_to(y.t + 86400 + 3600)
		var py := 0.0
		for c in y.lines: py += y.index(str(c)) / y.lines.size()
		diff += py / px0 - 1.0 - mv
		print("reseed %d: lines' mean %+.1f%%, an old save topped up %+.1f%%" % [s, mv * 100.0, (py / px0 - 1.0) * 100.0])
	print("the top-up's mean effect: %+.1f points" % (diff / 8.0 * 100.0))
	print("largest gap between two runs: %.1f points" % ((hi - lo) * 100.0))
	BaseState.frozen_clock = 0
	quit()
