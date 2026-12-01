class_name MarketFunds
extends RefCounted

## 玩家资金闭环修订案 v0.6 第五期 §3.7 E（用户 2026-11-29：都按默认）: the
## funds hold what they say. 喀兰稳健基金 (its basket, 40% in bonds) and
## 卡西米尔骑士基金 (10%), and an index fund for each region with firms listed
## (by market value, 10% in its own bonds). A fund has cash, shares (on the
## firms' registers as "fund:<id>", bought and sold on the books), bonds (from
## the issues, paid by the treasury) and units; its NAV is what it holds over
## its units, quoted in 赤金 (as Rhodes buys and sells it). Rebalanced weekly;
## its fee a day to its issuer. The crowds put CROWD_FUND_SHARE of their money
## into their own countries' index funds (by who put the money in: the
## households that funded them), moving REBALANCE_STEP of the way a week.

const OLD := {
	"karlan_fund": {"name": "喀兰稳健基金", "issuer": "karlan", "basket": ["swire", "penguin", "longitudinal", "sunherb", "blacksteel", "fengchi"], "bond": 0.4, "bond_region": "kjerag"},
	"kaz_fund": {"name": "卡西米尔骑士基金", "issuer": "kazimierz", "basket": ["mieszko", "sunherb", "rose", "raythean", "venezia", "sunvalley"], "bond": 0.1, "bond_region": "kazimierz"},
}
const INDEX_BOND := 0.1
## A day's fee (Securities.FUND_FEE before), of the NAV.
const FEE_DAY := 0.0002
const REBALANCE_DAYS := 7
const CROWD_FUND_SHARE := 0.1
const REBALANCE_STEP := 0.1
## A holding is traded back to its weight once it is this share of the fund off.
const REBALANCE_BAND := 0.02
## A fund's opening size: this share of the crowds' money, from them.
const SEED_SHARE := 0.002
## A redemption past this share of a fund forces it to sell, in the news.
const BIG_REDEEM := 0.1

var funds := {}       # id -> {name, issuer, basket, index (region or ""), bond, bond_region, units, cash, crowd_units, bonds: []}
var _day := -1
var _week := -1

static func index_id(r: String) -> String:
	return "idx_" + r

# --- Setting up --------------------------------------------------------------------------------

func start(m: MarketState) -> void:
	if m.firms == null or m.actors == null: return
	funds.clear()
	for id in OLD:
		var o: Dictionary = OLD[id]
		funds[id] = {"name": o.name, "issuer": o.issuer, "basket": (o.basket as Array).duplicate(), "index": "", "bond": o.bond, "bond_region": o.bond_region,
			"units": 0.0, "cash": 0.0, "crowd_units": 0.0, "bonds": []}
	_add_index_funds(m)
	for id in funds: _seed(m, str(id))

## The days of NAV a fund keeps for its line.
const NAV_KEEP := 240

## Its NAV a day, oldest first (empty before its first close).
func nav_history(id: String) -> Array:
	return (funds.get(id, {}) as Dictionary).get("nav_hist", [])

func _add_index_funds(m: MarketState) -> void:
	for r in RegionCatalog.ORDER:
		var id := index_id(r)
		if funds.has(id): continue
		if _listed_in(m, r).size() < 2: continue
		var issuer := "karlan"
		for f in FactionCatalog.trading():
			if RegionCatalog.of_faction(f) == r:
				issuer = f
				break
		funds[id] = {"name": "%s指数基金" % RegionCatalog.index_name(r), "issuer": issuer, "basket": [], "index": r, "bond": INDEX_BOND, "bond_region": r,
			"units": 0.0, "cash": 0.0, "crowd_units": 0.0, "bonds": []}

static func _listed_in(m: MarketState, r: String) -> Array:
	var out: Array = []
	for id in m.firms.listed_ids():
		if RegionCatalog.of_firm(str(id)) == r: out.append(str(id))
	return out

## The crowds put the opening money in (a unit at 1 赤金).
func _seed(m: MarketState, id: String) -> void:
	var f: Dictionary = funds[id]
	var lmd := m.actors._crowd_total() * SEED_SHARE if m.actors.has_method("_crowd_total") else 0.0
	if lmd <= 0.0: return
	m.clearing.crowds_take(m, lmd)
	f.cash = float(f.cash) + lmd
	var units := lmd / maxf(m.fx_rate(), 1.0)
	f.units = float(f.units) + units
	f.crowd_units = float(f.crowd_units) + units
	_rebalance(m, id, 1.0)

# --- Value ------------------------------------------------------------------------------------

func value_lmd(m: MarketState, id: String) -> float:
	var f: Dictionary = funds.get(id, {})
	if f.is_empty(): return 0.0
	var v := float(f.cash)
	for firm in m.firms.firms:
		var n := m.firms.holding(str(firm), "fund:" + id)
		if n > 0.0: v += n * m.firms.share_price_lmd(str(firm), m)
	for b in f.bonds: v += float(b.face)
	return v

## A unit in 赤金.
func nav(m: MarketState, id: String) -> float:
	var f: Dictionary = funds.get(id, {})
	if f.is_empty() or float(f.units) <= 0.0: return 1.0
	return value_lmd(m, id) / float(f.units) / maxf(m.fx_rate(), 1.0)

## The weights of its shares (summing to 1 − its bond share).
func weights(m: MarketState, id: String) -> Dictionary:
	var f: Dictionary = funds[id]
	var out := {}
	var list: Array = _listed_in(m, str(f.index)) if not str(f.index).is_empty() else (f.basket as Array).filter(func(x): return m.firms.is_listed(str(x)))
	if list.is_empty(): return out
	var total := 0.0
	for firm in list: total += m.firms.market_cap_lmd(str(firm)) if not str(f.index).is_empty() else 1.0
	for firm in list:
		var w := (m.firms.market_cap_lmd(str(firm)) if not str(f.index).is_empty() else 1.0) / maxf(total, 1e-9)
		out[firm] = w * (1.0 - float(f.bond))
	return out

# --- The day ----------------------------------------------------------------------------------

func step(m: MarketState) -> void:
	if m.firms == null or m.actors == null: return
	if funds.is_empty():
		start(m)
		return
	var day := MarketState.day_key(m.t)
	if day == _day: return
	_day = day
	_add_index_funds(m)
	for id in funds:
		var f: Dictionary = funds[id]
		# 用户 2026-11-30 (加上走势线): its NAV once a day, for the 证券 page's line.
		if not f.has("nav_hist"): f["nav_hist"] = []
		(f.nav_hist as Array).append(snappedf(nav(m, str(id)), 0.0001))
		if (f.nav_hist as Array).size() > NAV_KEEP: f.nav_hist = (f.nav_hist as Array).slice((f.nav_hist as Array).size() - NAV_KEEP)
		# The fee to its issuer.
		var fee := value_lmd(m, str(id)) * FEE_DAY * BaseState.day_share()
		if fee > 0.0 and m.actors.factions.has(str(f.issuer)):
			f.cash = float(f.cash) - fee
			var a: Dictionary = m.actors.factions[str(f.issuer)]
			a.cash = float(a.cash) + fee
		# Its bonds: coupons, maturity (out of the treasury).
		for b in (f.bonds as Array).duplicate():
			var r := str(b.region)
			var st: Dictionary = m.regions.state.get(r, {})
			if st.is_empty():
				(f.bonds as Array).erase(b)
				continue
			var c := float(b.face) * float(b.rate) / 365.0 * BaseState.day_share()
			st.treasury = float(st.treasury) - c
			f.cash = float(f.cash) + c
			if day >= int(b.due):
				st.treasury = float(st.treasury) - float(b.face)
				f.cash = float(f.cash) + float(b.face)
				(f.bonds as Array).erase(b)
	if _week < 0: _week = day
	if day - _week >= REBALANCE_DAYS:
		_week = day
		_crowds(m)
		for id in funds: _rebalance(m, str(id), 1.0)

## The crowds' allocation: CROWD_FUND_SHARE of their money in their countries'
## index funds, by who funded them, a step of the way.
func _crowds(m: MarketState) -> void:
	var total := m.actors._crowd_total()
	if total <= 0.0: return
	var w := m.clearing.crowd_weights(m)
	var fx := maxf(m.fx_rate(), 1.0)
	for r in w:
		var id := index_id(str(r))
		if not funds.has(id): continue
		var f: Dictionary = funds[id]
		var unit := nav(m, id) * fx
		var want := total * CROWD_FUND_SHARE * float(w[r])
		var have := float(f.crowd_units) * unit
		var move := (want - have) * REBALANCE_STEP
		if absf(move) < 1.0: continue
		if move > 0.0:
			m.clearing.crowds_take(m, move)
			f.cash = float(f.cash) + move
			f.units = float(f.units) + move / unit
			f.crowd_units = float(f.crowd_units) + move / unit
		else:
			var units := minf(-move / unit, float(f.crowd_units))
			var paid := _raise(m, id, units * unit)
			f.units = float(f.units) - units
			f.crowd_units = float(f.crowd_units) - units
			m.clearing.crowds_take(m, -paid)

## Toward its weights: `step` of the way (1 = all of it).
func _rebalance(m: MarketState, id: String, step: float) -> void:
	var f: Dictionary = funds[id]
	var v := value_lmd(m, id)
	if v <= 0.0: return
	var w := weights(m, id)
	for firm in m.firms.firms:
		var n := m.firms.holding(str(firm), "fund:" + id)
		var price := m.firms.share_price_lmd(str(firm), m)
		var want := v * float(w.get(firm, 0.0))
		var diff := (want - n * price) * step
		# (A small drift waits: trading its own moves back and forth, a fund pumped itself.)
		if absf(diff) < v * REBALANCE_BAND: continue
		if diff > 0.0:
			var spend := minf(diff, maxf(0.0, float(f.cash)))
			if spend <= 0.0: continue
			var n_got := m.firms.buy_shares(m, str(firm), spend, "fund:" + id)
			f.cash = float(f.cash) - n_got * price
		else:
			f.cash = float(f.cash) + m.firms.sell_shares(m, str(firm), -diff / maxf(price, 0.01), "fund:" + id)

## Cash for `lmd`: sells its shares pro rata when its cash is short. Returns what it has for it.
func _raise(m: MarketState, id: String, lmd: float) -> float:
	var f: Dictionary = funds[id]
	var short := lmd - float(f.cash)
	if short > 0.0:
		var stock := value_lmd(m, id) - float(f.cash)
		for b in f.bonds: stock -= float(b.face)
		var share := clampf(short / maxf(stock, 1.0), 0.0, 1.0)
		for firm in m.firms.firms:
			var n := m.firms.holding(str(firm), "fund:" + id)
			if n > 0.0: f.cash = float(f.cash) + m.firms.sell_shares(m, str(firm), n * share, "fund:" + id)
		if lmd > value_lmd(m, id) * BIG_REDEEM: m.post_news("%s遭大额赎回，被迫减仓" % str(f.name), "", [], {})
	var paid := minf(lmd, maxf(0.0, float(f.cash)))
	f.cash = float(f.cash) - paid
	return paid

# --- Rhodes --------------------------------------------------------------------------------

## Rhodes buys `lmd` worth: units at the NAV.
func subscribe(m: MarketState, id: String, lmd: float) -> float:
	var f: Dictionary = funds.get(id, {})
	if f.is_empty() or lmd <= 0.0: return 0.0
	var unit := nav(m, id) * maxf(m.fx_rate(), 1.0)
	f.cash = float(f.cash) + lmd
	f.units = float(f.units) + lmd / unit
	_rebalance(m, id, 1.0)
	return lmd / unit

## Rhodes redeems `units`: the 龙门币 they are worth (it sells to pay).
func redeem(m: MarketState, id: String, units: float) -> float:
	var f: Dictionary = funds.get(id, {})
	if f.is_empty() or units <= 0.0: return 0.0
	var lmd := units * nav(m, id) * maxf(m.fx_rate(), 1.0)
	var paid := _raise(m, id, lmd)
	f.units = maxf(0.0, float(f.units) - units)
	return paid

## A dividend on its shares (Firms._pay_holders).
func dividend(id: String, lmd: float) -> void:
	if funds.has(id): funds[id].cash = float(funds[id].cash) + lmd

# --- Bonds (MarketIssues) ----------------------------------------------------------------------

## What it bids on `r`'s issue: its bond share's room, if it buys that region's.
func bond_bid(m: MarketState, id: String, r: String) -> float:
	var f: Dictionary = funds[id]
	if str(f.bond_region) != r or float(f.bond) <= 0.0: return 0.0
	var held := 0.0
	for b in f.bonds: held += float(b.face)
	return clampf(value_lmd(m, id) * float(f.bond) - held, 0.0, maxf(0.0, float(f.cash)))

func on_allotment(m: MarketState, id: String, r: String, lmd: float, rate: float = -1.0, term: int = 7) -> void:
	var f: Dictionary = funds.get(id, {})
	if f.is_empty() or lmd <= 0.0 or not m.regions.state.has(r): return
	lmd = minf(lmd, maxf(0.0, float(f.cash)))
	if lmd <= 0.0: return
	f.cash = float(f.cash) - lmd
	m.regions.state[r].treasury = float(m.regions.state[r].treasury) + lmd
	(f.bonds as Array).append({"region": r, "face": lmd, "rate": rate if rate >= 0.0 else m.regions.yield_of(m, r), "due": MarketState.day_key(m.t) + term})

## A region's default: its bonds written down.
func write_down(r: String, cut: float) -> void:
	for id in funds:
		for b in funds[id].bonds:
			if str(b.region) == r: b.face = float(b.face) * (1.0 - cut)

func name_of(id: String) -> String:
	return str(funds.get(id, {}).get("name", id))

func to_data() -> Dictionary:
	return {"funds": funds.duplicate(true), "day": _day, "week": _week}

func load_data(d: Dictionary) -> void:
	funds = (d.get("funds", {}) as Dictionary).duplicate(true) if d.get("funds") is Dictionary else {}
	_day = int(d.get("day", -1))
	_week = int(d.get("week", -1))
