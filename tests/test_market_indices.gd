extends SceneTree
## 用户 2026-11-28: a region with no listed firm follows its private firms and
## its factions' industries, and moves within the day; each faction's composite
## is a book of its own (its industries and its books), not the pack lines, so
## two factions' composites do not move as one; both chain without a jump;
## every step moves them; the save keeps them. Exits non-zero on a failure.
var failures := 0
const T0 := 1791972000
func _initialize() -> void: call_deferred("run")
func check(label: String, passed: bool, detail: Variant = null) -> void:
	print(("PASS " if passed else "FAIL ") + label + ("" if passed or detail == null else "  " + str(detail)))
	if not passed: failures += 1

## Log returns of a book's last `n` 1-minute closes.
func rets(m: MarketState, id: String, n: int) -> Array:
	var c := m.candles(id, "1m", n + 1)
	var out: Array = []
	for k in range(1, c.size()): out.append(log(float(c[k][3]) / maxf(float(c[k - 1][3]), 1e-9)))
	return out

func corr(a: Array, b: Array) -> float:
	var n := mini(a.size(), b.size())
	if n < 3: return 1.0
	var ma := 0.0
	var mb := 0.0
	for k in range(n):
		ma += float(a[a.size() - n + k])
		mb += float(b[b.size() - n + k])
	ma /= n
	mb /= n
	var sab := 0.0
	var saa := 0.0
	var sbb := 0.0
	for k in range(n):
		var x := float(a[a.size() - n + k]) - ma
		var y := float(b[b.size() - n + k]) - mb
		sab += x * y
		saa += x * x
		sbb += y * y
	return sab / maxf(sqrt(saa * sbb), 1e-18)

func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var m := MarketState.new()
	m.start(T0, 19)
	# Before the first step a composite reads its old mean (no jump for open positions).
	var f0 := str(m.actors.factions.keys()[0])
	for i in range(3): m.advance_to(m.t + 86400)
	# Then two online hours, step by step.
	var t_end := m.t + 7200
	while m.t < t_end: m.advance_to(m.t + 16)
	var vols := []
	for id in m.regions.books:
		var rr := rets(m, str(id), 120)
		var ss := 0.0
		for x in rr: ss += float(x) * float(x)
		vols.append("%s %.3f%%" % [id, sqrt(ss / maxf(rr.size(), 1)) * 100.0])
	for cat in ["build", "crop", "medical"]:
		var rr := rets(m, cat, 120)
		var ss := 0.0
		for x in rr: ss += float(x) * float(x)
		vols.append("%s %.3f%%" % [cat, sqrt(ss / maxf(rr.size(), 1)) * 100.0])
	print("  minute vol: ", ", ".join(vols))
	# 1. The regions with no listed firm.
	var unlisted: Array = []
	for r in RegionCatalog.ORDER:
		var vk: Array = m.regions._index_value(m, r)
		if str(vk[1]).begins_with("gdp:"): check("%s has firms or factions to follow" % r, false, vk[1])
		elif str(vk[1]).begins_with("idx:|"): unlisted.append(r)
	print("  regions with no listed firm: ", unlisted)
	check("some region has no listed firm (the rule is exercised)", not unlisted.is_empty())
	# Its factions are in its index (用户 2026-11-28).
	var parts: Array = str(m.regions._index_value(m, "lungmen")[1]).split("|")
	check("龙门's index holds 龙门商会, the 下城区 and 企鹅物流", parts.size() == 3 and Array(parts[2].split(",")).has("lungmen") and Array(parts[2].split(",")).has("rat") and Array(parts[2].split(",")).has("penguin"), parts)
	check("哥伦比亚's holds 莱茵生命", Array(str(m.regions._index_value(m, "columbia")[1]).split("|")[2].split(",")).has("rhine"))
	var keep: float = m.regions.comp_state.lungmen.acct
	m.regions.comp_state.lungmen.acct = -1.0
	var lv: float = m.regions._index_value(m, "lungmen")[0]
	var add := float(m.actors.factions.lungmen.cash) * 0.1
	m.actors.factions.lungmen.cash = float(m.actors.factions.lungmen.cash) + add
	m.regions.comp_state.lungmen.acct = -1.0
	var lv2: float = m.regions._index_value(m, "lungmen")[0]
	m.actors.factions.lungmen.cash = float(m.actors.factions.lungmen.cash) - add
	m.regions.comp_state.lungmen.acct = keep
	check("and its index moves with 龙门商会's worth (+10%% of its cash: %.4f of it)" % ((lv2 - lv) / add), absf((lv2 - lv) / add - 1.0) < 1e-6)
	for r in unlisted:
		var c := m.candles(MarketRegions.index_id(r), "1m", 120)
		var moved := 0
		for k in range(1, c.size()):
			if absf(float(c[k][3]) - float(c[k - 1][3])) > 1e-9: moved += 1
		var big := 0.0
		for x in rets(m, MarketRegions.index_id(r), 120): big = maxf(big, absf(float(x)))
		check("%s index moves within the day (%d of %d minutes moved, largest %.3f%%)" % [r, moved, c.size() - 1, big * 100.0], moved > (c.size() - 1) * 0.5 and big < 0.02)
	# 2. Composites: books of their own.
	var facs: Array = []
	for f in m.actors.factions:
		if not FactionCatalog.info(str(f)).get("field_only", false): facs.append(str(f))
	var own := true
	for f in facs:
		if m.shown_book("comp:" + f) != m.regions.books.get("comp:" + f): own = false
	check("each composite's chart is its own book", own)
	var worst := -1.0
	var pair := ""
	var high := 0
	var n_pairs := 0
	for i in range(facs.size()):
		for j in range(i + 1, facs.size()):
			var cc := corr(rets(m, "comp:" + str(facs[i]), 120), rets(m, "comp:" + str(facs[j]), 120))
			n_pairs += 1
			if cc > 0.95: high += 1
			if cc > worst:
				worst = cc
				pair = "%s/%s" % [facs[i], facs[j]]
	print("  most alike composites: %s %.2f; pairs above 0.95: %d of %d" % [pair, worst, high, n_pairs])
	check("composites do not move as one (no pair's minute returns correlate above 0.95)", high == 0, "%s %.2f" % [pair, worst])
	var changes := {}
	for f in facs: changes["%.5f" % m.change("comp:" + f)] = true
	check("their day changes differ", changes.size() >= facs.size() - 1, changes.size())
	check("a composite's contract price is 100 × its index", is_equal_approx(m.price("comp:" + f0), m.index("comp:" + f0) * 100.0))
	# 3. A new composite chains at the old mean: no jump.
	var b0: MarketState.Book = m.regions.books["comp:" + f0]
	m.regions.books.erase("comp:" + f0)
	m.regions.comp_state.erase(f0)
	var mean := m.composite(f0)
	m.advance_to(m.t + 64)
	check("a composite (re)starts at its faction's mean price", absf(m.index("comp:" + f0) / mean - 1.0) < 0.01, [m.index("comp:" + f0), mean])
	# 4. Save.
	var m2 := MarketState.new()
	m2.load_data(m.to_data())
	check("the composites and their state are saved", m2.regions.books.has("comp:" + f0) and m2.regions.comp_state.has(f0) and is_equal_approx(m2.index("comp:" + f0), m.index("comp:" + f0)))
	m2.advance_to(m2.t + 64)
	m.advance_to(m.t + 64)
	check("and go on alike after loading", absf(m2.index("comp:" + f0) / m.index("comp:" + f0) - 1.0) < 0.01)
	print("TEST_MARKET_INDICES: %d failures" % failures)
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
