extends SceneTree
## Probe (not a test): the event table and its links (MarketEvents, MarketLinks).
## Dangling references, events nothing can reach, cycles, kinds, and the
## events whose effect the simulated systems now produce by themselves
## (MarketFxFlows, MarketTrade, MarketRegions, Firms, actors).
func _initialize() -> void: call_deferred("run")

func run() -> void:
	var ev: Dictionary = MarketEvents.EVENTS
	var links: Dictionary = MarketLinks.LINKS
	print("events %d (actor events %d), linked sources %d" % [ev.size(), MarketEvents.ACTOR_EVENTS.size(), links.size()])
	var kinds := {}
	var zero := []
	for id in ev:
		var e: Dictionary = ev[id]
		kinds[str(e.get("kind", ""))] = int(kinds.get(str(e.get("kind", "")), 0)) + 1
		if float(e.get("weight", 1.0)) <= 0.0: zero.append(id)
	print("kinds %s" % str(kinds))
	# References.
	var inbound := {}
	var dangling := []
	var follow := 0
	var boost := 0
	for src in links:
		if not ev.has(src) and not MarketEvents.ACTOR_EVENTS.has(src): dangling.append("%s (source)" % src)
		for l in links[src]:
			var to := str(l.get("f", l.get("b", "")))
			if l.has("f"): follow += 1
			else: boost += 1
			if not ev.has(to): dangling.append("%s → %s" % [src, to])
			inbound[to] = int(inbound.get(to, 0)) + 1
	print("links: %d follow-ups, %d odds boosts; dangling %d %s" % [follow, boost, dangling.size(), str(dangling.slice(0, 12))])
	# Weight-0 events that nothing leads to and no season or condition fires.
	var seasonal: Array = MarketEvents.SEASON_EVENTS.values()
	var orphans := zero.filter(func(id): return not inbound.has(id) and not id in seasonal and not str(id).begins_with("AE") and not str(id).begins_with("FE"))
	print("weight-0 events %d, of them unreachable by links/seasons %d: %s" % [zero.size(), orphans.size(), str(orphans.slice(0, 20))])
	# Cycles of follow-ups (f only: those can chain on their own).
	var graph := {}
	for src in links:
		for l in links[src]:
			if l.has("f"):
				if not graph.has(src): graph[src] = []
				graph[src].append(str(l.f))
	var cycles := []
	for start in graph:
		var stack := [[start, [start]]]
		while not stack.is_empty() and cycles.size() < 30:
			var cur: Array = stack.pop_back()
			for nxt in graph.get(cur[0], []):
				if nxt == start and (cur[1] as Array).size() > 1:
					var cyc: Array = (cur[1] as Array).duplicate()
					cyc.sort()
					var key := ",".join(cyc)
					if not cycles.has(key): cycles.append(key)
				elif not nxt in cur[1] and (cur[1] as Array).size() < 6:
					var path: Array = (cur[1] as Array).duplicate()
					path.append(nxt)
					stack.append([nxt, path])
	print("follow-up cycles %d: %s" % [cycles.size(), str(cycles.slice(0, 12))])
	# Overlap with what the simulation now does on its own, by title and effect.
	var themes := {
		"利率/央行": func(e): return str(e.title).contains("利率") or str(e.title).contains("央行") or (e.effects as Array).any(func(x): return x.has("rate") or x.has("rate_range")),
		"入市干预": func(e): return (e.effects as Array).any(func(x): return x.has("revert")) or str(e.title).contains("干预"),
		"资金流/外逃/避险": func(e): return str(e.title).contains("资金") or str(e.title).contains("外逃") or str(e.title).contains("避险"),
		"禁运/关税/贸易": func(e): return str(e.title).contains("禁运") or str(e.title).contains("关税") or str(e.title).contains("贸易协定") or str(e.title).contains("通商"),
		"短缺/抢购/囤积": func(e): return str(e.title).contains("短缺") or str(e.title).contains("抢购") or str(e.title).contains("囤积") or str(e.title).contains("减产"),
		"局势/动荡/政变": func(e): return str(e.title).contains("动荡") or str(e.title).contains("政变") or str(e.title).contains("骚乱") or str(e.title).contains("暴动"),
		"通胀": func(e): return str(e.title).contains("通胀"),
		"挂钩/上限": func(e): return (e.effects as Array).any(func(x): return x.has("peg") or x.has("cap")),
		"倾销/抛售": func(e): return str(e.title).contains("倾销") or str(e.title).contains("抛售"),
		"企业订单/突破": func(e): return e.get("pick_firm", false),
	}
	for t in themes:
		var hits := []
		for id in ev:
			var e: Dictionary = ev[id]
			if not e.has("title") or not e.has("effects"): continue
			if themes[t].call(e): hits.append("%s %s" % [id, str(e.title)])
		print("theme %s: %d  e.g. %s" % [t, hits.size(), " | ".join(hits.slice(0, 6))])
	quit()
