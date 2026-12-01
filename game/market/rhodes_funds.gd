class_name RhodesFunds
extends RefCounted

## 玩家资金闭环修订案 v0.6 第六期 §3.8（用户 2026-11-29：都按默认）: a fund
## Rhodes runs. Its money is its investors' (the crowds of a country, a
## country's households, the factions, Rhodes' own seed), kept by units on its
## register; it trades through up to FUND_STRATEGIES of the strategy templates
## at their weights (not Rhodes' own slots), their orders real orders on the
## books, rebalanced weekly. Rhodes takes a management fee a day and a share of
## the gain over the high-water mark a week. Investors come and go weekly by its
## 30- and 90-day return against the regions' indices, Rhodes' standing with the
## factions, its size and its fees; past RUN_DD of a drawdown most of them go at
## once (a run). Trading against it from her own account, or ahead of it, is
## caught FUND_CATCH of the time: everyone leaves, it is frozen, the factions mind.

const FUND_SEED_MIN := 1000000
const FUND_MAX := 2
const FUND_STRATEGIES := 4
const MGMT_MAX := 0.03
const PERF_MAX := 0.3
const REDEEM_DAYS := 7
const INVESTOR_CAP := 0.25
const RUN_DD := 0.25
const RUN_SHARE := 0.8
const FUND_CATCH := 0.2
const FREEZE_DAYS := 7
const SCANDAL_REL := 200
const KEEP := 240
## Investors: a week's flow is FLOW_K × the fund's score of its size (at most
## FLOW_MAX either way), and SEED_DRAW of its seed a week while it is young and doing
## no worse than the indices.
const FLOW_K := 2.0
const FLOW_MAX := 0.3
const SEED_DRAW := 0.05
## The investor kinds' weights in a subscription: the crowds, the households, the factions.
const KIND_SHARE := {"crowd": 0.5, "hh": 0.3, "faction": 0.2}
## A personal trade on the same market within this long of the fund's: 对倒 (the
## other way) or 抢跑 (the same way, before it).
const SELF_DEAL_SECS := 3600

var ex: Exchange
var list: Array = []
var _next := 1
var _day := -1
var personal := {}     # market -> [t, sign] of Rhodes' own last trade there

func _init(p_ex: Exchange = null) -> void:
	ex = p_ex

func m() -> MarketState: return ex.market
func sts() -> Strategies: return ex.strategies

# --- Setting up ------------------------------------------------------------------------------

func create_refusal(seed: float, picks: Array) -> String:
	if ex.game.base.facility_level("exchange") < BaseCatalog.facility_max("exchange"): return "交易所未满级"
	if list.size() >= FUND_MAX: return "基金已满"
	if seed < FUND_SEED_MIN: return "种子资金不足 %s" % Economy.format(FUND_SEED_MIN)
	if ex.game.gold < seed: return "龙门币不足"
	if picks.is_empty() or picks.size() > FUND_STRATEGIES: return "策略 1–%d 个" % FUND_STRATEGIES
	return ""

## picks: [[template, weight], …]; mgmt and perf a year / of the gain.
func create(seed: float, picks: Array, mgmt: float, perf: float) -> bool:
	if ex.blocked() or not create_refusal(seed, picks).is_empty(): return false
	var f := {"id": _next, "name": "罗德岛基金 %d 号" % _next, "mgmt": clampf(mgmt, 0.0, MGMT_MAX), "perf": clampf(perf, 0.0, PERF_MAX),
		"units": 0.0, "hwm": 1.0, "peak": 1.0, "cash": 0.0, "subs": [], "holders": {}, "fees_in": 0.0, "flows": [], "nav_hist": [], "bench_hist": [],
		"frozen_until": 0, "run_due": false, "start_day": MarketState.day_key(m().t), "week": MarketState.day_key(m().t)}
	_next += 1
	var total_w := 0.0
	for p in picks: total_w += maxf(0.0, float(p[1]))
	for p in picks:
		var st := sts().make_sub(str(p[0]), 0.0)
		f.subs.append({"tpl": str(p[0]), "weight": maxf(0.0, float(p[1])) / maxf(total_w, 1e-9), "st": st})
	list.append(f)
	# Rhodes' seed: a unit at 1 龙门币.
	RhodesLedger.begin()
	ex.game.gold -= ceili(seed)
	RhodesLedger.end()
	f.cash = float(ceili(seed))
	f.units = float(ceili(seed))
	f.holders["rhodes"] = float(ceili(seed))
	_rebalance(f)
	ex._say("%s 成立，种子资金 %s" % [f.name, Economy.format(ceili(seed))], "strategy")
	return true

func get_fund(id: int) -> Dictionary:
	for f in list:
		if int(f.id) == id: return f
	return {}

# --- Value ------------------------------------------------------------------------------------

func value(f: Dictionary) -> float:
	var v := float(f.cash)
	for s in f.subs: v += sts().equity(s.st)
	return v

func nav(f: Dictionary) -> float:
	return value(f) / maxf(float(f.units), 1e-9) if float(f.units) > 0.0 else 1.0

## The money in all of them (a holder in the audit: it is its investors').
func cash_all() -> float:
	var t := 0.0
	for f in list:
		t += float(f.cash)
		for s in f.subs: t += float(s.st.cash)
	return t

## What a holder has in `f`, 龙门币.
func holding(f: Dictionary, who: String) -> float:
	return float(f.holders.get(who, 0.0)) * nav(f)

# --- Trading ---------------------------------------------------------------------------------

## Every round (Exchange): each sub-strategy decides and trades as a strategy does.
var _round := -1

func step() -> void:
	if list.is_empty(): return
	var r := int(m().t / Strategies.ROUND)
	if r == _round: return
	_round = r
	if ex.fin.facility_stopped("strategies"): return
	var ctx := sts().live_ctx()
	for f in list:
		if int(f.frozen_until) > m().t: continue
		for s in f.subs:
			var w: Variant = sts().decide(s.st, ctx)
			if w is Dictionary: sts()._apply(s.st, w, "rhodes_fund", self)

## A fund's trade on `market` of `delta` 龙门币 (Strategies._trade_to): Rhodes' own
## account against it, the other way or ahead of it, may be caught.
func on_trade(market: String, delta: float) -> void:
	var p: Array = personal.get(market, [])
	if p.is_empty() or m().t - int(p[0]) > SELF_DEAL_SECS: return
	var against := signf(float(p[1])) != signf(delta)
	if m().rng.randf() < FUND_CATCH:
		for f in list:
			if f.subs.any(func(s): return (s.st.pos as Dictionary).has(market)): scandal(f, "对倒" if against else "抢跑")

## Rhodes' own trade on `market` (Exchange's buys and sells, her strategies).
func note_personal(market: String, delta: float) -> void:
	if market.is_empty() or delta == 0.0: return
	personal[market] = [m().t, signf(delta)]

# --- The day and the week ---------------------------------------------------------------------

func new_day() -> void:
	if list.is_empty(): return
	var day := MarketState.day_key(m().t)
	if day == _day: return
	_day = day
	var share := BaseState.day_share()
	for f in list.duplicate():
		# The management fee, out of its money to Rhodes.
		var fee := value(f) * float(f.mgmt) / 365.0 * share
		if fee > 0.0:
			_take(f, fee)
			_pay_rhodes(f, fee)
		var n := nav(f)
		f.peak = maxf(float(f.peak), n)
		(f.nav_hist as Array).append(snappedf(n, 0.0001))
		(f.bench_hist as Array).append(_bench())
		if f.nav_hist.size() > KEEP:
			f.nav_hist = (f.nav_hist as Array).slice(f.nav_hist.size() - KEEP)
			f.bench_hist = (f.bench_hist as Array).slice(f.bench_hist.size() - KEEP)
		if 1.0 - n / maxf(float(f.peak), 1e-9) > RUN_DD and not bool(f.run_due):
			f.run_due = true
			m().post_news("%s回撤超过 %d%%，投资人准备赎回" % [f.name, roundi(RUN_DD * 100.0)], "罗德岛", [], {})
		if day - int(f.week) >= REDEEM_DAYS:
			f.week = day
			_week(f)

## The regions' indices' mean, for the investors' comparison.
func _bench() -> float:
	var t := 0.0
	var n := 0
	if m().regions == null: return 1.0
	for id in m().regions.books:
		t += (m().regions.books[id] as MarketState.Book).i
		n += 1
	return t / maxf(1.0, n)

## The fund's return over `days` against the indices' (0 while younger).
func score(f: Dictionary, days: int) -> float:
	var h: Array = f.nav_hist
	var b: Array = f.bench_hist
	if h.size() <= days: return 0.0
	var r := float(h[-1]) / maxf(float(h[-1 - days]), 1e-9) - 1.0
	var rb := float(b[-1]) / maxf(float(b[-1 - days]), 1e-9) - 1.0
	return r - rb

## Rhodes' standing: the trading factions' mean relation, 0–1.
func standing() -> float:
	var t := 0.0
	var fs := FactionCatalog.trading()
	for x in fs: t += float(ex.standing(x)) / float(Exchange.RELATION_MAX)
	return t / maxf(1.0, fs.size())

func _week(f: Dictionary) -> void:
	# The performance fee over the high-water mark.
	var n := nav(f)
	if n > float(f.hwm):
		var others := float(f.units) - float(f.holders.get("rhodes", 0.0))
		var fee := (n - float(f.hwm)) * others * float(f.perf)
		if fee > 0.0:
			_take(f, fee)
			_pay_rhodes(f, fee)
		f.hwm = nav(f)
	if int(f.frozen_until) > m().t: return
	# A run: most investors leave together.
	if bool(f.run_due):
		f.run_due = false
		for who in (f.holders as Dictionary).keys():
			if str(who) != "rhodes": _redeem(f, str(who), float(f.holders[who]) * RUN_SHARE)
		m().post_news("%s遭挤兑，被迫卖出" % f.name, "罗德岛", [], {})
		_rebalance(f)
		return
	# The investors' flow: the score, the standing, the fees, the size.
	# (Its showing counts once it has a month behind it; till then, and while it
	# does no worse than the indices, its seed draws a little.)
	var showing := score(f, 30) + 0.5 * score(f, 90)
	var s := showing + 0.1 * (standing() - 0.5) - float(f.mgmt) - float(f.perf) * 0.1
	var v := value(f)
	var flow := clampf(FLOW_K * s, -FLOW_MAX, FLOW_MAX) * v if (f.nav_hist as Array).size() > 30 else 0.0
	if showing >= 0.0: flow += float(f.holders.get("rhodes", 0.0)) * SEED_DRAW
	if flow > 0.0: _inflow(f, flow)
	elif flow < 0.0:
		var others := v - holding(f, "rhodes")
		if others > 0.0:
			for who in (f.holders as Dictionary).keys():
				if str(who) != "rhodes": _redeem(f, str(who), float(f.holders[who]) * minf(1.0, -flow / others))
	_rebalance(f)

## New money: by kind (the crowds of each country, its households, the factions),
## no investor past INVESTOR_CAP of the fund.
func _inflow(f: Dictionary, lmd: float) -> void:
	var mm := m()
	var w := mm.clearing.crowd_weights(mm)
	var asks := {}
	for r in w:
		asks["crowd:" + str(r)] = lmd * float(KIND_SHARE.crowd) * float(w[r])
		asks["hh:" + str(r)] = lmd * float(KIND_SHARE.hh) * float(w[r])
	var fs := FactionCatalog.trading()
	for x in fs: asks["faction:" + x] = lmd * float(KIND_SHARE.faction) / maxf(1.0, fs.size())
	for who in asks:
		var cap := (value(f) + lmd) * INVESTOR_CAP - holding(f, str(who))
		var x := minf(float(asks[who]), cap)
		if x <= 1.0: continue
		x = _draw(str(who), x)
		if x <= 1.0: continue
		var units := x / nav(f)
		f.cash = float(f.cash) + x
		f.units = float(f.units) + units
		f.holders[who] = float(f.holders.get(who, 0.0)) + units
		_flow(f, str(who), x)

## Takes `lmd` from an investor (what it has).
func _draw(who: String, lmd: float) -> float:
	var mm := m()
	var kind := who.get_slice(":", 0)
	var id := who.get_slice(":", 1)
	match kind:
		"crowd":
			mm.clearing.crowds_take(mm, lmd)
			return lmd
		"hh":
			if not mm.households.state.has(id): return 0.0
			var c: Dictionary = mm.households.state[id].cash
			var have := maxf(0.0, float(c.clerk)) + maxf(0.0, float(c.rich))
			var x := minf(lmd, have * 0.01)
			for s in ["clerk", "rich"]: c[s] = float(c[s]) - x * (maxf(0.0, float(c[s])) / have if have > 0.0 else 0.5)
			return x
		"faction":
			if not mm.actors.factions.has(id): return 0.0
			var a: Dictionary = mm.actors.factions[id]
			var x2 := minf(lmd, maxf(0.0, float(a.cash)) * 0.02)
			a.cash = float(a.cash) - x2
			return x2
	return 0.0

## Pays an investor `lmd`.
func _give(who: String, lmd: float) -> void:
	var mm := m()
	var kind := who.get_slice(":", 0)
	var id := who.get_slice(":", 1)
	match kind:
		"crowd": mm.clearing.crowds_take(mm, -lmd)
		"hh":
			if not mm.households.pay_savers(id, lmd): mm.clearing.world_pays(mm, MarketClearing.TERRA, -lmd)
		"faction":
			if mm.actors.factions.has(id): mm.actors.factions[id].cash = float(mm.actors.factions[id].cash) + lmd
			else: mm.clearing.world_pays(mm, MarketClearing.TERRA, -lmd)
		"rhodes": ex.credit_settled(lmd)

func _redeem(f: Dictionary, who: String, units: float) -> void:
	units = minf(units, float(f.holders.get(who, 0.0)))
	if units <= 0.0: return
	var lmd := units * nav(f)
	_take(f, lmd)
	f.units = float(f.units) - units
	f.holders[who] = float(f.holders[who]) - units
	if float(f.holders[who]) <= 1e-9: f.holders.erase(who)
	_give(who, lmd)
	_flow(f, who, -lmd)

## `lmd` out of the fund's money: its cash, then its strategies' (they sell down next round).
func _take(f: Dictionary, lmd: float) -> void:
	var from_cash := minf(lmd, maxf(0.0, float(f.cash)))
	f.cash = float(f.cash) - from_cash
	var rest := lmd - from_cash
	if rest <= 0.0: return
	var eq := 0.0
	for s in f.subs: eq += maxf(0.0, sts().equity(s.st))
	for s in f.subs:
		var e := maxf(0.0, sts().equity(s.st))
		s.st.cash = float(s.st.cash) - rest * (e / eq if eq > 0.0 else 1.0 / f.subs.size())

func _pay_rhodes(f: Dictionary, lmd: float) -> void:
	f.fees_in = float(f.fees_in) + lmd
	ex.credit_settled(lmd)

func _flow(f: Dictionary, who: String, lmd: float) -> void:
	(f.flows as Array).append([MarketState.day_key(m().t), who, roundi(lmd)])
	if f.flows.size() > 30: f.flows = (f.flows as Array).slice(f.flows.size() - 30)

## To its weights: each strategy's money its weight of the fund's.
func _rebalance(f: Dictionary) -> void:
	var v := value(f)
	for s in f.subs:
		var want := v * float(s.weight)
		var d := want - sts().equity(s.st)
		s.st.cash = float(s.st.cash) + d
		f.cash = float(f.cash) - d

func rebalance(id: int) -> bool:
	var f := get_fund(id)
	if f.is_empty() or ex.blocked(): return false
	_rebalance(f)
	return true

func set_weights(id: int, weights: Array) -> bool:
	var f := get_fund(id)
	if f.is_empty() or weights.size() != f.subs.size(): return false
	var t := 0.0
	for w in weights: t += maxf(0.0, float(w))
	if t <= 0.0: return false
	for i in range(f.subs.size()): f.subs[i].weight = maxf(0.0, float(weights[i])) / t
	_rebalance(f)
	return true

## Winds it up: everything sold, every investor paid.
func liquidate(id: int) -> bool:
	var f := get_fund(id)
	if f.is_empty(): return false
	for s in f.subs:
		sts()._close_all(s.st, "rhodes_fund", self)
		f.cash = float(f.cash) + float(s.st.cash)
		s.st.cash = 0.0
	for who in (f.holders as Dictionary).keys(): _redeem(f, str(who), float(f.holders[who]))
	if absf(float(f.cash)) > 0.5: m().clearing.world_pays(m(), MarketClearing.TERRA, -float(f.cash), "rounding")
	list.erase(f)
	ex._say("%s 已清盘" % f.name, "strategy")
	return true

## Caught: every investor out, frozen, the factions mind.
func scandal(f: Dictionary, what: String) -> void:
	for who in (f.holders as Dictionary).keys():
		if str(who) != "rhodes": _redeem(f, str(who), float(f.holders[who]))
	f.frozen_until = m().t + FREEZE_DAYS * 86400 * BaseState.time_scale
	for x in FactionCatalog.trading(): ex.add_relation(x, -SCANDAL_REL)
	m().post_news("%s被查出%s，投资人全部赎回" % [f.name, what], "罗德岛", [], {})

# --- What it holds (for hoarding and disclosure) -------------------------------------------------

## Its longs on a pack line, base-price 龙门币.
func pack_value(category: String) -> float:
	var t := 0.0
	for f in list:
		for s in f.subs:
			var p: Dictionary = s.st.pos.get(category, {})
			if not p.is_empty() and float(p.qty) > 0.0: t += float(p.qty)
	return t

func shares_of(firm: String) -> float:
	var t := 0.0
	for f in list:
		for s in f.subs:
			var p: Dictionary = s.st.pos.get("stock:" + firm, {})
			if not p.is_empty() and float(p.qty) > 0.0: t += float(p.qty)
	return t

## By country: the investors' shares of `f` (Rhodes, each country's crowds and households, the factions).
func by_country(f: Dictionary) -> Dictionary:
	var out := {}
	var total := maxf(float(f.units), 1e-9)
	for who in f.holders:
		var w := str(who)
		var key := "罗德岛" if w == "rhodes" else (RegionCatalog.name_of(w.get_slice(":", 1)) if w.begins_with("crowd:") or w.begins_with("hh:") else "势力")
		out[key] = float(out.get(key, 0.0)) + float(f.holders[who]) / total
	return out

# --- The combined backtest ----------------------------------------------------------------------

## picks: [[template, weight]]: each backtested (a backtest each, of the day's),
## then put together: the curve, its worst drawdown, the strategies' correlations.
func backtest(picks: Array, capital: float) -> Dictionary:
	var runs: Array = []
	var total_w := 0.0
	for p in picks: total_w += maxf(0.0, float(p[1]))
	for p in picks:
		var r := sts().backtest(str(p[0]), capital * maxf(0.0, float(p[1])) / maxf(total_w, 1e-9))
		if r.is_empty(): return {}
		runs.append(r)
	var n := 999999
	for r in runs: n = mini(n, (r.equity as Array).size())
	if n <= 1: return {}
	var curve: Array = []
	var peak := 0.0
	var dd := 0.0
	for k in range(n):
		var v := 0.0
		for r in runs: v += float(r.equity[(r.equity as Array).size() - n + k])
		curve.append(v)
		peak = maxf(peak, v)
		dd = maxf(dd, 1.0 - v / maxf(peak, 1.0))
	var rets: Array = []
	for r in runs:
		var e: Array = (r.equity as Array).slice((r.equity as Array).size() - n)
		var x: Array = []
		for k in range(1, n): x.append(float(e[k]) / maxf(float(e[k - 1]), 1e-9) - 1.0)
		rets.append(x)
	var corr: Array = []
	for i in range(rets.size()):
		var row: Array = []
		for j in range(rets.size()): row.append(1.0 if i == j else _corr(rets[i], rets[j]))
		corr.append(row)
	return {"equity": curve, "ret": float(curve[-1]) / maxf(capital, 1.0) - 1.0, "dd": dd, "corr": corr}

static func _corr(a: Array, b: Array) -> float:
	var n := mini(a.size(), b.size())
	if n < 2: return 0.0
	var ma := 0.0
	var mb := 0.0
	for k in range(n):
		ma += float(a[k])
		mb += float(b[k])
	ma /= n
	mb /= n
	var cov := 0.0
	var va := 0.0
	var vb := 0.0
	for k in range(n):
		cov += (float(a[k]) - ma) * (float(b[k]) - mb)
		va += pow(float(a[k]) - ma, 2.0)
		vb += pow(float(b[k]) - mb, 2.0)
	return cov / sqrt(maxf(va * vb, 1e-18))

func to_data() -> Dictionary:
	return {"list": list.duplicate(true), "next": _next, "day": _day, "personal": personal.duplicate(true)}

func load_data(d: Dictionary) -> void:
	list = (d.get("list", []) as Array).duplicate(true) if d.get("list") is Array else []
	_next = maxi(1, int(d.get("next", 1)))
	_day = int(d.get("day", -1))
	personal = (d.get("personal", {}) as Dictionary).duplicate(true) if d.get("personal") is Dictionary else {}
