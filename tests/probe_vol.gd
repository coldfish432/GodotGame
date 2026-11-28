extends SceneTree
## Measures realised volatility per kind of book: per 2 s tick, the worst
## 1-minute move, and the daily range. Not a test (prints numbers only).
func _initialize() -> void: call_deferred("run")

func run() -> void:
	BaseState.time_scale = 1
	MarketState.tz_override = 0
	BaseState.frozen_clock = 1791972000
	var game := GameManager.new()
	game.save_enabled = false
	game.fixed_map_seed = 1729
	game.fixed_market_seed = 33
	root.add_child(game)
	for i in range(8): await process_frame
	game.seed_rng(33)
	var m := game.market
	m.advance_to(m.t + 3600)
	var groups := {"fx": [], "line": [], "stock": [], "reg": []}
	for b in m.books.values():
		if b.fx: groups.fx.append(b.id)
	for id in m.lines: groups.line.append(id)
	for id in m.stocks: groups.stock.append("stock:" + id)
	for r in RegionCatalog.ORDER: groups.reg.append("reg:" + r)
	var price := func(id: String) -> float:
		if id.begins_with("stock:"): return m.stocks[id.substr(6)].i
		return m.index(id)
	var hist := {}
	for g in groups:
		for id in groups[g]: hist[id] = [price.call(id)]
	var steps := int(OS.get_environment("HOURS") if OS.get_environment("HOURS") != "" else "24") * 1800
	for k in range(steps):
		var before := {}
		for id in groups.fx: before[id] = price.call(id)
		var nv := m.news.size()
		m.advance_to(m.t + 2)
		for id in hist: hist[id].append(price.call(id))
		for id in groups.fx:
			var r := absf(log(price.call(id) / float(before[id])))
			if r > 0.003:
				var b: MarketState.Book = m.books[id]
				print("JUMP %s %.3f%% at %d  pj %.4f sh %.4f mult %s  news: %s" % [id, r * 100, k, b.pj, b.sh, str(m._mods.get(id, {}).get("mult", 1.0)), str(m.news.slice(-2).map(func(n): return n.title))])
	for g in groups:
		var tick_sd := 0.0
		var worst_tick := 0.0
		var worst_min := 0.0
		var range_d := 0.0
		var n := 0
		for id in groups[g]:
			var h: Array = hist[id]
			var s := 0.0
			var c := 0
			for i in range(1, h.size()):
				var r := log(float(h[i]) / float(h[i - 1]))
				s += r * r
				c += 1
				worst_tick = maxf(worst_tick, absf(r))
				if i >= 30: worst_min = maxf(worst_min, absf(log(float(h[i]) / float(h[i - 30]))))
			tick_sd += sqrt(s / maxf(c, 1))
			range_d += (h.max() - h.min()) / float(h[0])
			n += 1
		print("%-6s n=%2d  tick sd %.4f%%  worst tick %.3f%%  worst 1min %.3f%%  range/period %.2f%%" % [g, n, 100 * tick_sd / maxf(n, 1), 100 * worst_tick, 100 * worst_min, 100 * range_d / maxf(n, 1)])
	for id in groups.fx:
		var h: Array = hist[id]
		var s := 0.0
		for i in range(1, h.size()): s += pow(log(float(h[i]) / float(h[i - 1])), 2)
		print("  %-8s tick sd %.4f%%  range %.2f%%" % [id, 100 * sqrt(s / (h.size() - 1)), 100 * (h.max() - h.min()) / float(h[0])])
	# Survival: open long or short at a random tick; closed at 50% of the margin gone.
	for lev in [888, 500, 200, 100, 50]:
		var cut: float = 0.5 / float(lev)
		var alive := {30: 0, 300: 0, 1800: 0}
		var tries := 0
		for id in groups.fx:
			var h: Array = hist[id]
			for st in range(0, h.size() - 1800, 97):
				for dir in [1, -1]:
					tries += 1
					var dead := 1801
					for k in range(1, 1801):
						if dir * (float(h[st + k]) / float(h[st]) - 1.0) < -cut:
							dead = k
							break
					for w in alive:
						if dead > w: alive[w] += 1
		print("FX %d×: still open after 1 min %d%%, 10 min %d%%, 1 h %d%%" % [lev, 100 * alive[30] / tries, 100 * alive[300] / tries, 100 * alive[1800] / tries])
	quit()
