class_name MarketTrade
extends RefCounted

## 货币与资金流修订案 v0.2 F2 (= 势力与企业经济模型策划案 v0.2 E4 §7): the
## regions trade. Each day every region's supply and demand of each pack
## category (its factions' make and use, its firms' outputs and inputs, its
## authorities' buying) leaves a surplus or a shortage; surpluses go to
## shortages, less what tariffs (by the regions' relations) and embargoes
## stop. What is left unmet leans the region's faction books' basis (short:
## dearer, glutted: cheaper); the net exports, paid in 龙门币 and changed back
## home, buy the region's currency (经常账户); its inflation against 龙门's
## moves the currency's anchor (购买力平价) and 赤金's with 龙门's own.
## Amounts are 龙门币 of base price a day (index 1), as MarketLedgers.

const DAY := 86400
const ROUND := 900
## The share of the world's surplus that finds a buyer elsewhere in a day.
const REACH := 0.5
## Tariffs by the regions' relation tier (§7.2); a 贸易协定 halves it.
const TARIFF := {"friendly": 0.01, "neutral": 0.04, "cool": 0.08, "hostile": 0.15}
const EMBARGO_AT := -700.0
## 事件与模拟对接修订案 v0.2 §3.11: the odds a pact reaches the news.
const NEWS_PACT := 0.6
const AGREEMENT_AT := 600.0
## How hard a day's unmet share leans the basis, spread over the day's rounds.
const BASIS_LEAN := 0.04
## The fare between regions, of the goods' worth, paid by the importer to the
## carriers (Firms.carry_trade; 用户 2026-11-26: 运费计入物流企业的营收).
const FREIGHT := 0.02
## The share of net exports changed back into the home currency (§7.3).
const FX_SHARE := 0.5
## Purchasing power drifts slowly: the measured inflation gap is a pack
## basket's week (it swings with the lines), so the anchor takes PPP_SHARE of
## it, at most PPP_MAX a day (复测 2026-11-26: taken whole, the anchors swung).
const PPP_DAYS := 7.0
const PPP_SHARE := 0.1
const PPP_MAX := 0.001

var _day := -1
var _round := -1
## region -> {category -> unmet share (−1..1, + short)} from the last close.
var unmet := {}
## region -> today's accounts {exports, imports, tariffs, ca} (龙门币).
var accounts := {}
## "a|b" (sorted) -> "embargo" / "agreement" / "".
var pacts := {}

static func pair(a: String, b: String) -> String:
	return "%s|%s" % [a, b] if a < b else "%s|%s" % [b, a]

func start(m: MarketState) -> void:
	_day = MarketState.day_key(m.t - DAY_OFFSET)
	_round = int(m.t / ROUND)
	unmet.clear()
	accounts.clear()
	pacts.clear()

const DAY_OFFSET := 320

func step(m: MarketState) -> void:
	if _day < 0: start(m)
	# 资金闭环与帧数策划案 H5: its day closes DAY_OFFSET after the others' (online, twenty steps on).
	var day := MarketState.day_key(m.t - DAY_OFFSET)
	if day != _day:
		_day = day
		_close(m)
	var r := int(m.t / ROUND)
	if r != _round:
		var rounds := clampi(r - _round, 1, 96)
		_round = r
		_lean(m, rounds)

# --- Who is where ----------------------------------------------------------------------------

static func factions_in(r: String) -> Array:
	var out: Array = []
	for f in FactionCatalog.trading():
		if RegionCatalog.of_faction(f) == r: out.append(f)
	return out

## The regions' relation: their factions' mean relation, 0 with no faction to ask.
func relation(m: MarketState, a: String, b: String) -> float:
	var fa := factions_in(a)
	var fb := factions_in(b)
	if fa.is_empty() or fb.is_empty() or m.actors == null: return 0.0
	var t := 0.0
	var n := 0
	for x in fa:
		for y in fb:
			if not m.actors.factions.has(x) or not m.actors.factions.has(y): continue
			t += m.actors.relation(str(x), str(y))
			n += 1
	return t / maxf(n, 1)

## `cat` "" for any category. 事件与模拟对接修订案 v0.2 §3.3: an event's
## embargo or tariff on top (MarketEventHooks).
func tariff(m: MarketState, a: String, b: String, cat: String = "") -> float:
	if a == b: return 0.0
	var p := str(pacts.get(pair(a, b), ""))
	if p == "embargo" or m.hooks.embargoed(a, b, cat): return INF
	var rel := relation(m, a, b)
	var tier := "neutral"
	if rel <= FactionAICatalog.HOSTILE: tier = "hostile"
	elif rel <= FactionAICatalog.COOL: tier = "cool"
	elif rel > FactionAICatalog.FRIENDLY: tier = "friendly"
	return float(TARIFF[tier]) * (0.5 if p == "agreement" else 1.0) + m.hooks.tariff_add(a, b, cat)

# --- Supply and demand -----------------------------------------------------------------------

## region -> {category -> [supply, demand]} a day.
func balances(m: MarketState) -> Dictionary:
	var out := {}
	for r in RegionCatalog.ORDER: out[r] = {}
	var add := func(r: String, cat: String, s: float, d: float):
		if r.is_empty() or not out.has(r) or not m.lines.has(cat): return
		var row: Array = out[r].get(cat, [0.0, 0.0])
		row[0] = float(row[0]) + s
		row[1] = float(row[1]) + d
		out[r][cat] = row
	for f in FactionCatalog.trading():
		var r := RegionCatalog.of_faction(f)
		var info := FactionAICatalog.info(f)
		for cat in info.get("make", {}): add.call(r, str(cat), float(info.make[cat]) * m.hooks.supply(r, str(cat)), 0.0)
		for cat in info.get("use", {}): add.call(r, str(cat), 0.0, float(info.use[cat]))
	for id in FirmCatalog.ORDER:
		var r := RegionCatalog.of_firm(id)
		var info := FirmCatalog.info(id)
		var rev := float(info.get("revenue", 0.0))
		var input := rev * float(info.get("input", 0.0))
		for cat in info.get("in", {}): add.call(r, str(cat), 0.0, input * float(info["in"][cat]))
		for cat in info.get("out", {}): add.call(r, str(cat), rev * float(info.out[cat]) * m.hooks.supply(r, str(cat)), 0.0)
	if m.regions != null:
		for r in RegionCatalog.ORDER:
			var procure: Dictionary = RegionCatalog.info(r).get("procure", {})
			var factor := float((m.regions.state.get(r, {}) as Dictionary).get("factor", 1.0))
			for cat in procure: add.call(r, str(cat), 0.0, float(procure[cat]) * factor)
	return out

# --- The day's trade ---------------------------------------------------------------------------

func _close(m: MarketState) -> void:
	var bal := balances(m)
	var acc := {}
	for r in RegionCatalog.ORDER: acc[r] = {"exports": 0.0, "imports": 0.0, "tariffs": 0.0, "ca": 0.0}
	var left := {}     # region -> {cat -> net after trade}
	for r in RegionCatalog.ORDER: left[r] = {}
	for cat in m.lines:
		var px := m.index(str(cat))
		var sellers := {}
		var buyers := {}
		for r in bal:
			var row: Array = (bal[r] as Dictionary).get(cat, [0.0, 0.0])
			var net := float(row[0]) - float(row[1])
			left[r][cat] = net
			if net > 0.0: sellers[r] = net
			elif net < 0.0: buyers[r] = -net
		if sellers.is_empty() or buyers.is_empty(): continue
		# Each pair by the seller's share of the surplus and the buyer's of the
		# shortage, weighed down by the tariff; an embargo none.
		var weights := {}
		var total_w := 0.0
		for s in sellers:
			for b in buyers:
				var t := tariff(m, str(s), str(b), str(cat))
				if is_inf(t): continue
				# A dearer fare (an event's) weighs like a tariff.
				var fm := m.hooks.freight(str(s), str(b))
				var wgt := float(sellers[s]) * float(buyers[b]) / (1.0 + (t + FREIGHT * (fm - 1.0)) * 10.0)
				weights["%s|%s" % [s, b]] = [wgt, t, fm]
				total_w += wgt
		if total_w <= 0.0: continue
		var volume := minf(sellers.values().reduce(func(a, x): return a + x, 0.0), buyers.values().reduce(func(a, x): return a + x, 0.0)) * REACH
		for k in weights:
			var s := str(k).get_slice("|", 0)
			var b := str(k).get_slice("|", 1)
			var q := volume * float(weights[k][0]) / total_w
			q = minf(q, minf(float(sellers[s]), float(buyers[b])))
			var value := q * px
			var duty := value * float(weights[k][1])
			acc[s].exports = float(acc[s].exports) + value
			acc[b].imports = float(acc[b].imports) + value + duty
			acc[b].tariffs = float(acc[b].tariffs) + duty
			# The fare: the importer pays it, the carriers' regions earn it (a service export).
			var fare := value * FREIGHT * float(weights[k][2])
			if m.firms != null and fare > 0.0:
				acc[b].imports = float(acc[b].imports) + fare
				acc[b].freight = float(acc[b].get("freight", 0.0)) + fare
				var earned := m.firms.carry_trade(m, s, b, fare)
				for er in earned:
					if acc.has(er): acc[er].services = float(acc[er].get("services", 0.0)) + float(earned[er])
			left[s][cat] = float(left[s][cat]) - q
			left[b][cat] = float(left[b][cat]) + q
	# What is unmet leans the basis; the net exports buy the currency; the
	# tariffs are the importer's revenue.
	# Against the world's own: a shortage everywhere is the line's price, not
	# any region's basis (复测 2026-11-26: 燃料 short in every region pinned
	# every 燃料 basis at its cap).
	var world := {}
	for cat in m.lines:
		var gap := 0.0
		var size := 0.0
		for r in RegionCatalog.ORDER:
			var row: Array = (bal[r] as Dictionary).get(cat, [0.0, 0.0])
			gap += -float((left[r] as Dictionary).get(cat, 0.0))
			size += float(row[0]) + float(row[1])
		world[cat] = gap / size if size > 0.0 else 0.0
	unmet.clear()
	for r in RegionCatalog.ORDER:
		unmet[r] = {}
		for cat in left[r]:
			var row: Array = (bal[r] as Dictionary).get(cat, [0.0, 0.0])
			var size := float(row[0]) + float(row[1])
			if size <= 0.0: continue
			unmet[r][cat] = clampf(-float(left[r][cat]) / size - float(world.get(cat, 0.0)), -1.0, 1.0)
		var a: Dictionary = acc[r]
		a.ca = float(a.exports) + float(a.get("services", 0.0)) - (float(a.imports) - float(a.tariffs))
		if m.regions != null and m.regions.state.has(r):
			var today: Dictionary = m.regions.state[r].today
			today.tax = float(today.get("tax", 0.0)) + float(a.tariffs)
			# 资金闭环 H0: the regions' trade is kept as flows between economies; the duty comes from abroad.
			m.clearing.world_pays(m, r, float(a.tariffs))
			today["exports"] = float(today.get("exports", 0.0)) + float(a.exports)
			today["imports"] = float(today.get("imports", 0.0)) + float(a.imports)
			today["tariffs"] = float(today.get("tariffs", 0.0)) + float(a.tariffs)
		var cur := str(RegionCatalog.info(r).get("cur", ""))
		# Exports paid in 龙门币 are changed home over the next day (§7.3, in _lean).
	accounts = acc
	_ppp(m)
	_pacts(m)

## A day's share of the unmet lean on the region's own faction books (not the
## thin ones: they are their line).
func _lean(m: MarketState, rounds: int) -> void:
	# 地区本币计价 v0.2: the currencies move with the money that really crossed
	# them (MarketMoney.end); the estimate from the net exports is gone.
	for r in unmet:
		var fs := factions_in(str(r))
		for cat in unmet[r]:
			var x := float(unmet[r][cat]) * BASIS_LEAN * float(rounds) * float(ROUND) / DAY
			if absf(x) < 1e-7: continue
			for f in fs:
				var b: MarketState.Book = m.books.get("%s:%s" % [f, cat])
				if b == null or b.thin: continue
				m._push_basis(b, x)

## Purchasing power: a currency whose region's prices rise faster than 龙门's
## sees its anchor weaken; 赤金's anchor (in 龙门币) rises with 龙门's.
func _ppp(m: MarketState) -> void:
	if m.regions == null: return
	var base := float((m.regions.state.get("lungmen", {}) as Dictionary).get("infl", 0.0))
	for r in RegionCatalog.ORDER:
		var cur := str(RegionCatalog.info(r).get("cur", ""))
		if not Currencies.LIST.has(cur) or Currencies.info(cur).has("peg"): continue
		var b: MarketState.Book = m.books.get(Currencies.book(cur))
		if b == null: continue
		var infl := float((m.regions.state.get(r, {}) as Dictionary).get("infl", 0.0))
		var drift := ((infl - base) if cur != "lmd" else base) / PPP_DAYS * PPP_SHARE
		b.lt = clampf(b.lt * exp(clampf(drift, -PPP_MAX, PPP_MAX)), 0.2, 5.0)

## Embargoes past EMBARGO_AT, 贸易协定 past AGREEMENT_AT, news when one starts or ends.
func _pacts(m: MarketState) -> void:
	var rs := RegionCatalog.ORDER
	for i in range(rs.size()):
		for j in range(i + 1, rs.size()):
			var a := str(rs[i])
			var b := str(rs[j])
			if factions_in(a).is_empty() or factions_in(b).is_empty(): continue
			var rel := relation(m, a, b)
			var key := pair(a, b)
			var was := str(pacts.get(key, ""))
			var now := "embargo" if rel <= EMBARGO_AT else ("agreement" if rel >= AGREEMENT_AT else "")
			if now == was: continue
			pacts[key] = now
			var na := RegionCatalog.name_of(a)
			var nb := RegionCatalog.name_of(b)
			var title := ""
			match now:
				"embargo": title = "%s与%s互相禁运" % [na, nb]
				"agreement": title = "%s与%s签订贸易协定" % [na, nb]
				_: title = ("%s与%s解除禁运" if was == "embargo" else "%s与%s贸易协定到期") % [na, nb]
			m.post_computed("pact:" + key, NEWS_PACT, 1.0, title, na)

func to_data() -> Dictionary:
	return {"day": _day, "round": _round, "unmet": unmet.duplicate(true), "accounts": accounts.duplicate(true), "pacts": pacts.duplicate()}

func load_data(d: Dictionary) -> void:
	_day = int(d.get("day", -1))
	_round = int(d.get("round", -1))
	unmet = (d.get("unmet", {}) as Dictionary).duplicate(true)
	accounts = (d.get("accounts", {}) as Dictionary).duplicate(true)
	pacts = (d.get("pacts", {}) as Dictionary).duplicate()
