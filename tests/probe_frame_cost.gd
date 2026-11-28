extends SceneTree
## Probe (not a test): what the economy costs a frame (经济系统总策划案 G1–G5,
## 用户 2026-11-27: 看全部完成后的经济模型对帧数的影响). Run it rendered (no
## --headless) for part C.
##  A. Online: the market advanced the way the game does (one step of 2 s × 8
##     Rhodes seconds), 3 real hours (5400 steps, a Rhodes day close inside):
##     the cost of each step, its spread and its spikes.
##  B. The day close and the round, system by system.
##  C. Rendered, in the base: frame times with the market running on the real
##     clock, frozen, and stressed (a step every frame).
func _initialize() -> void: call_deferred("run")
func find_game(node: Node) -> GameManager:
	if node is GameManager: return node
	for child in node.get_children():
		var found := find_game(child)
		if found != null: return found
	return null

static func stats(a: Array) -> String:
	var s := a.duplicate()
	s.sort()
	var n := s.size()
	var mean := 0.0
	for v in s: mean += float(v)
	mean /= maxf(1, n)
	return "n %d mean %.3f p50 %.3f p99 %.3f max %.3f ms" % [n, mean, float(s[n / 2]), float(s[mini(n - 1, int(n * 0.99))]), float(s[-1])]

func run() -> void:
	MarketState.tz_override = 0
	BaseState.set_time_scale(BaseState.TIME_SCALE)
	var t0_clock := 1791972000
	BaseState.frozen_clock = t0_clock
	var rig: Node = load("res://game/main.tscn").instantiate()
	rig.persist_sessions = false
	root.add_child(rig)
	for i in range(15): await process_frame
	var game := find_game(rig)
	game.save_enabled = false
	if is_instance_valid(game.system_screens): game.system_screens.hide()
	game.start_finance()
	for i in range(30): await process_frame
	var m := game.market
	print("renderer: %s, %s" % [RenderingServer.get_video_adapter_name(), "headless" if DisplayServer.get_name() == "headless" else DisplayServer.get_name()])
	# Warm the world up: 10 Rhodes days (coarse catch-up).
	var w0 := Time.get_ticks_msec()
	m.advance_to(m.t + 10 * 86400)
	print("warm-up 10 Rhodes days: %d ms" % (Time.get_ticks_msec() - w0))
	# A. Online steps.
	var tick := MarketState.TICK * BaseState.time_scale
	var costs: Array = []
	var round_costs: Array = []
	var day_costs: Array = []
	var other: Array = []
	for i in range(5400):
		var day0 := MarketState.day_key(m.t)
		var r0 := int(m.t / MarketActors.ROUND)
		var u := Time.get_ticks_usec()
		m.advance_to(m.t + tick)
		var ms := (Time.get_ticks_usec() - u) / 1000.0
		costs.append(ms)
		if MarketState.day_key(m.t) != day0: day_costs.append(ms)
		elif int(m.t / MarketActors.ROUND) != r0: round_costs.append(ms)
		else: other.append(ms)
	print("A. online step (every 2 s real): all     %s" % stats(costs))
	print("   ordinary steps                       %s" % stats(other))
	print("   steps crossing a 15-min round        %s" % stats(round_costs))
	print("   steps crossing a Rhodes day close    %s" % stats(day_costs))
	print("   per 60 fps frame on average: %.4f ms (the step every 120 frames)" % (float(costs.reduce(func(a, b): return a + b, 0.0)) / costs.size() / 120.0))
	# B. System by system.
	var timeit := func(label: String, f: Callable, n: int = 5):
		var best := INF
		for k in range(n):
			var u := Time.get_ticks_usec()
			f.call()
			best = minf(best, (Time.get_ticks_usec() - u) / 1000.0)
		print("   %-36s %.3f ms" % [label, best])
	print("B. a day close and a round, by system (best of 5)")
	timeit.call("households, 9 regions (G2)", func():
		for r in RegionCatalog.ORDER: m.households.day_close(m, r, (m.regions.state[r].today as Dictionary).duplicate(), 0.0))
	timeit.call("regions day close (G1 fiscal + G2)", func(): m.regions._day_close(m), 3)
	timeit.call("regions quarter (G1)", func(): m.regions._quarter(m))
	timeit.call("ratings review (G4)", func(): m.ratings.review(m))
	timeit.call("firms quarter finance (G3 stakes, G4 bids)", func(): m.firms._quarter_finance(m))
	timeit.call("trade day close (F2)", func(): m.trade._close(m), 3)
	timeit.call("firms production, all (G3 wages)", func():
		for id in m.firms.firms: m.firms._produce(m, str(id)))
	timeit.call("one market step of 900 s (whole world)", func(): m._step(900), 3)
	# C. Rendered frames.
	if DisplayServer.get_name() == "headless":
		print("C. skipped (headless)")
		quit()
		return
	game.player.global_position = game.base_map.station("exchange").position + Vector3(0, 0, 6)
	for i in range(60): await process_frame
	# The game advances the market to BaseState.now() every frame: line the clock up with it.
	BaseState.rhodes_offset += m.t - BaseState.now()
	var real := BaseState.frozen_clock
	var runs := [["market frozen", 0], ["market on the clock (2 s real = a step)", 1], ["stress: a market step every frame", 2]]
	for row in runs:
		var frames: Array = []
		var started := Time.get_ticks_msec()
		for i in range(900):
			match int(row[1]):
				1: BaseState.frozen_clock = real + int((Time.get_ticks_msec() - started) / 1000.0)
				2: BaseState.frozen_clock += 2
			var u := Time.get_ticks_usec()
			await process_frame
			frames.append((Time.get_ticks_usec() - u) / 1000.0)
		real = BaseState.frozen_clock
		var slow := frames.filter(func(x): return float(x) > 33.4).size()
		print("C. %-40s %s  fps≈%.1f  frames over 33 ms: %d  market t +%d s" % [str(row[0]), stats(frames), 1000.0 / maxf(float(frames.reduce(func(a, b): return a + b, 0.0)) / frames.size(), 0.001), slow, 0])
	quit()
