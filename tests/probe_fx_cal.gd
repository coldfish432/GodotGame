extends SceneTree
## Calibration probe (not a test): each currency's realised daily volatility,
## annualised ×√365, against Currencies.vol; and the 1-minute move.
func _initialize() -> void: call_deferred("run")

func run() -> void:
	BaseState.time_scale = 1
	print("knobs %.3f %.3f %.3f" % [MarketState.FX_CALM, MarketState.FX_DAY, MarketState.FX_JUMP])
	MarketState.tz_override = 0
	BaseState.frozen_clock = 1791972000
	var game := GameManager.new()
	game.save_enabled = false
	game.fixed_map_seed = 1729
	game.fixed_market_seed = int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 33
	root.add_child(game)
	for i in range(8): await process_frame
	var m := game.market
	m.advance_to(m.t + 3600)
	# Intraday: 2 hours at 2 s.
	var mins := {}
	for c in Currencies.ORDER: mins[c] = [m.index(Currencies.book(c))]
	for k in range(3600):
		m.advance_to(m.t + 2)
		if k % 30 == 29:
			for c in Currencies.ORDER: mins[c].append(m.index(Currencies.book(c)))
	var days := {}
	for c in Currencies.ORDER: days[c] = [m.index(Currencies.book(c))]
	var n := int(OS.get_environment("DAYS")) if OS.get_environment("DAYS") != "" else 90
	for d in range(n):
		m.advance_to(m.t + 86400)
		for c in Currencies.ORDER: days[c].append(m.index(Currencies.book(c)))
	for c in Currencies.ORDER:
		var sd := func(h: Array) -> float:
			var s := 0.0
			for i in range(1, h.size()): s += pow(log(float(h[i]) / float(h[i - 1])), 2)
			return sqrt(s / (h.size() - 1))
		var dsd: float = sd.call(days[c])
		print("%-4s target %4.1f%%  annualised %5.1f%%  daily %.3f%%  1-min %.4f%%  range %d d %.1f%%" % [c, 100 * float(Currencies.info(c).vol), 100 * dsd * sqrt(365.0), 100 * dsd, 100 * float(sd.call(mins[c])), n, 100 * (days[c].max() - days[c].min()) / float(days[c][0])])
	quit()
