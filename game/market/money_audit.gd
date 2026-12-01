class_name MoneyAudit
extends RefCounted

## 资金闭环与帧数策划案 v0.1 H0 (用户 2026-11-27: 都默认，开始实现): the
## money audit. Off in the game; tests and probes turn it on (`enabled` before
## MarketState.start). Every day it sums the money the world holds — the
## factions', the crowds', the firms', the households', the regions' treasuries,
## the pools' interest waiting to be paid on — and every place money comes from,
## or goes to, nowhere notes the amount in a bucket (+ in, − out). The day's
## change in the total less the notes is the residual: a leak nobody noted.
## Buckets in REGISTERED are allowed sources (the plan §3.2); the rest are leaks
## (the plan §2, L1–L13) that the closing (H1–H3) removes.
## Amounts are 龙门币 (a firm's books are kept in 龙门币, FirmCatalog).

static var enabled := false

## v0.6 §3.1: "rhodes" is Rhodes at the boundary when she is not in the books
## (the market's own tests); "rhodes_game" the balance's changes no phase has
## closed yet; "gold_bars" 赤金 bars passing between her and a holder's cash.
## v0.6 第二期: "gold_mine", 雷姆必拓's miners paid in new money (its money is 赤金).
const REGISTERED := ["credit", "bonds", "world", "rhodes", "central", "fx", "rhodes_game", "gold_bars", "gold_mine"]

var buckets := {}      # bucket -> total since the start
var today := {}        # bucket -> since the last close
var history: Array = []   # {day, total, delta, noted, residual, leaks, buckets}
var _last_total := NAN
var _day := -1
var _rhodes_in := false

## `cur`: the currency money was created in (credit, bonds, the opening
## savings: 地区本币计价 v0.2, not exchange); noted for the exchange whether
## the audit is on or not.
static func note(m: Object, bucket: String, lmd: float, cur: String = "") -> void:
	if m == null or lmd == 0.0: return
	if not cur.is_empty() and m.get("money") != null: (m.get("money") as MarketMoney).create(cur, lmd)
	var a: MoneyAudit = m.get("audit")
	if a == null: return
	a.today[bucket] = float(a.today.get(bucket, 0.0)) + lmd
	a.buckets[bucket] = float(a.buckets.get(bucket, 0.0)) + lmd

## The money held, by holder.
static func holdings(m: MarketState) -> Dictionary:
	var out := {"factions": 0.0, "crowds": 0.0, "firms": 0.0, "households": 0.0, "regions": 0.0, "pools": 0.0, "pending": 0.0}
	if m.actors != null:
		for f in m.actors.factions: out.factions += float(m.actors.factions[f].get("cash", 0.0))
		for g in m.actors.groups: out.crowds += float(m.actors.groups[g].get("cash", 0.0))
	if m.firms != null:
		for id in m.firms.firms: out.firms += float(m.firms.firms[id].get("cash", 0.0))
	for r in m.households.state:
		for s in m.households.state[r].cash: out.households += float(m.households.state[r].cash[s])
	if m.regions != null:
		for r in m.regions.state:
			var st: Dictionary = m.regions.state[r]
			out.regions += float(st.get("treasury", 0.0))
			# In flight: the day's pay and taxes, booked at the region's close; the
			# authorities' pay of yesterday's services, which the households take at it.
			var td: Dictionary = st.get("today", {})
			out.pending += float(td.get("wages", 0.0)) + float(td.get("firm_wages", 0.0)) + float(td.get("tax", 0.0))
			out.pending += float(st.get("last_gov_pay", float(st.get("last_services", 0.0)) * MarketHouseholds.GOV_WAGE))
	if m.clearing != null: out.pools = m.clearing.pool_total()
	# v0.6 §3.1: Rhodes and 可露希尔.
	out["rhodes"] = RhodesLedger.holdings(m) if RhodesLedger.inside(m) else 0.0
	out["closure"] = float(m.clearing.closure.get("cash", 0.0)) if m.clearing != null else 0.0
	# v0.6 第六期: Rhodes' funds' money (their investors').
	out["rhodes_funds"] = 0.0
	if RhodesLedger.inside(m) and (m.rhodes as Exchange).rfunds != null: out.rhodes_funds = (m.rhodes as Exchange).rfunds.cash_all()
	# v0.6 第五期: the funds' cash.
	out["funds"] = 0.0
	if m.funds != null:
		for id in m.funds.funds: out.funds += float(m.funds.funds[id].get("cash", 0.0))
	return out

static func total(m: MarketState) -> float:
	var t := 0.0
	var h := holdings(m)
	for k in h: t += float(h[k])
	return t

## Once a day (MarketState._step): the residual since the last close.
func close(m: MarketState) -> void:
	var day := MarketState.day_key(m.t)
	if day == _day: return
	_day = day
	var now := total(m)
	# v0.6 §3.1: Rhodes joining the books (the game's start) starts the count afresh.
	var rin := RhodesLedger.inside(m)
	if rin != _rhodes_in:
		_rhodes_in = rin
		_last_total = NAN
	if is_nan(_last_total):
		_last_total = now
		today.clear()
		return
	var noted := 0.0
	var leaks := 0.0
	for b in today:
		noted += float(today[b])
		if not REGISTERED.has(str(b)): leaks += float(today[b])
	var delta := now - _last_total
	history.append({"day": day, "total": now, "delta": delta, "noted": noted, "residual": delta - noted, "leaks": leaks, "buckets": today.duplicate()})
	if history.size() > 800: history = history.slice(history.size() - 800)
	_last_total = now
	today.clear()

## The world's GDP a day (the regions' last close), the yardstick for the leaks.
static func gdp_day(m: MarketState) -> float:
	var g := 0.0
	if m.regions == null: return 0.0
	for r in m.regions.state:
		var days: Array = m.regions.state[r].get("days", [])
		if not days.is_empty(): g += float(days[-1].get("gdp", 0.0))
	return g

## Sums over the history: bucket -> total, and the residual.
func summary() -> Dictionary:
	var by := {}
	var residual := 0.0
	var abs_res := 0.0
	for h in history:
		residual += float(h.residual)
		abs_res += absf(float(h.residual))
		for b in h.buckets: by[b] = float(by.get(b, 0.0)) + float(h.buckets[b])
	return {"days": history.size(), "buckets": by, "residual": residual, "abs_residual": abs_res}
