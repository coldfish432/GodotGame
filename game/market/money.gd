class_name MarketMoney
extends RefCounted

## 地区本币计价修订案 v0.2（方案 A，用户 2026-11-27：选A；换汇点差归本币地区的
## 财政；改用本币的用本币，玩家可视的地方用龙门币换算后显示；按本币报价）.
## Everyone keeps their money in their own currency: a region's households,
## its treasury, its firms (`cur`), its factions; the pools in theirs; the
## crowds and the world accounts in 龙门币. The amounts stay written in 龙门币
## (what the screens show and every price is worked in), and each step they are
## revalued by their currency's move (`begin`) — holding 维多利亚镑 *is* holding a
## sum whose 龙门币 worth follows the pound. Money that crossed currencies
## shows as a currency's holdings changing by more than what was created in it
## (credit, bonds, the opening savings): that is real exchange, put on the
## currency's book (`end`, FX_FLOW of it), its spread paid to the currency's
## region's treasury. The factions' books are quoted in their currency
## (`Book.lq`): a fall of the currency makes the book cheaper in 龙门币 at
## once; local prices catch up over LQ_HALF.

## Of a step's net exchange, the share put on the currency's book (the
## calibration, 待拍板 Q4).
const FX_FLOW := 0.35
## The exchange reaches the books over this many seconds (a big day's trades
## arrived in one step and jumped a small currency 35%).
const FX_SPREAD_SECS := 6.0 * 3600.0
## A book quoted in its currency: its local price catches up with a move of
## the currency over this many seconds (half-life).
const LQ_HALF := 30.0 * 86400.0
## A currency's holdings are revalued once it has moved this much since the last time.
const REVALUE_MIN := 0.001

var last_rate := {}   # currency -> 龙门币 a unit at the last step
var created := {}     # currency -> 龙门币 created in it this step (credit, bonds, the opening savings)
var _start := {}      # currency -> 龙门币 held in it at the step's start (revalued)
var reval := 0.0      # this step's revaluation, 龙门币 (the audit's "fx")
var flow_day := {}    # probes: currency -> net exchange today, 龙门币 (+ bought)
var pending := {}     # currency -> exchange still to reach its book, 龙门币 (+ bought)

# --- Who keeps what ----------------------------------------------------------------------------

static var _rcur := {}
static var _fcur := {}

static func cur_of_region(r: String) -> String:
	var c: Variant = _rcur.get(r)
	if c == null:
		c = str(RegionCatalog.info(r).get("cur", "lmd")) if not r.is_empty() else "lmd"
		_rcur[r] = c
	return c

## A faction's currency: its region's (待拍板 Q2 默认).
static func cur_of_faction(f: String) -> String:
	var c: Variant = _fcur.get(f)
	if c == null:
		var r := RegionCatalog.of_faction(f)
		c = cur_of_region(r) if not r.is_empty() else "lmd"
		_fcur[f] = c
	return c

## 龙门币 a unit of `cur` on this market's own books (not Currencies.live,
## which every market shares: a replay or a second market read the last one's).
static func lmd_per(m: MarketState, cur: String) -> float:
	if cur == "lmd" or cur.is_empty(): return 1.0
	var fx := m.fx_rate()
	if cur == "gold": return fx
	if not Currencies.LIST.has(cur): return 1.0
	return fx / maxf(m.rate_of(cur), 0.0001)

## Today's 龙门币 a unit against the base (1 at the opening rates): what a
## region's sticky local prices (its wages) are worth in 龙门币.
static func q(m: MarketState, cur: String) -> float:
	if cur == "lmd" or cur.is_empty(): return 1.0
	return lmd_per(m, cur) / maxf(Currencies.lmd_per_unit(cur), 1e-12)

## Money created in `cur` (credit, bonds, the opening savings): not exchange.
func create(cur: String, lmd: float) -> void:
	if lmd != 0.0 and cur != "lmd": created[cur] = float(created.get(cur, 0.0)) + lmd

# --- The step ----------------------------------------------------------------------------------

var _round := -1

## Before the world's step, once a round (15 minutes; a catch-up step each
## time): the exchange since the last (the holdings' change past what was
## created), then everything held in a currency revalued by its move since.
## Lumped by the round, it comes to the same as step by step, at a fraction
## of the cost (every step it cost the offline catch-up a third more).
func begin(m: MarketState) -> void:
	var r := int(m.t / MarketActors.ROUND)
	if r == _round: return
	_round = r
	if not _start.is_empty(): _exchange(m)
	reval = 0.0
	# A currency is revalued once it moved REVALUE_MIN since its last (its last
	# rate kept till then, so the moves add up exactly).
	var ratio := {}
	for cur in _currencies(m):
		var now := lmd_per(m, str(cur))
		if not last_rate.has(cur):
			last_rate[cur] = now
			continue
		var x := now / maxf(float(last_rate[cur]), 1e-12)
		if absf(x - 1.0) < REVALUE_MIN: continue
		last_rate[cur] = now
		ratio[cur] = x
	if not ratio.is_empty(): _revalue(m, ratio)
	elif m.audit != null: MoneyAudit.note(m, "fx", 0.0)
	_start = totals(m)

## After the world's step: what is waiting reaches the books a share at a time.
func end(m: MarketState, dt: int = 16) -> void:
	var share := clampf(float(dt) / FX_SPREAD_SECS, 0.0, 1.0)
	for cur in pending.keys():
		var part := float(pending[cur]) * share
		pending[cur] = float(pending[cur]) - part
		if absf(part) >= 1.0: m.add_flow(Currencies.book(str(cur)), -part * FX_FLOW, "money")

## The round's exchange: queued for the books, its spread to the treasuries.
func _exchange(m: MarketState) -> void:
	var now := totals(m)
	for cur in now:
		if cur == "lmd" or cur == "gold" or not Currencies.LIST.has(str(cur)): continue
		var bought := float(now[cur]) - float(_start.get(cur, 0.0)) - float(created.get(cur, 0.0))
		if absf(bought) < 1.0: continue
		flow_day[cur] = float(flow_day.get(cur, 0.0)) + bought
		# A small economy's currency moves less for the same exchange (谢拉格法郎 and
		# 萨米克朗 swung 35% on a few big days): by its region's GDP against the mean.
		pending[cur] = float(pending.get(cur, 0.0)) + bought * _size(m, str(cur))
		# The spread on what was changed: its region's treasury (its banks).
		var spread := absf(bought) * float(Currencies.info(str(cur)).get("spread", 0.005)) * Currencies.spread_mult(str(cur))
		var home := _home(str(cur))
		if m.regions != null and m.regions.state.has(home):
			m.regions.state[home].treasury = float(m.regions.state[home].treasury) + spread
			m.clearing.world_pays(m, MarketClearing.TERRA, spread, "fx_spread")
	created.clear()

## A currency's weight on its book: its region's GDP against the regions' mean,
## between SMALL_MIN and 1.
const SMALL_MIN := 0.3

func _size(m: MarketState, cur: String) -> float:
	if m.regions == null: return 1.0
	var home := _home(cur)
	var total := 0.0
	var n := 0
	var mine := 0.0
	for r in m.regions.state:
		var days: Array = m.regions.state[r].get("days", [])
		if days.is_empty(): continue
		var g := float(days[-1].get("gdp", 0.0))
		total += g
		n += 1
		if str(r) == home: mine = g
	if n == 0 or total <= 0.0: return 1.0
	return clampf(mine / (total / n), SMALL_MIN, 1.0)

static func _home(cur: String) -> String:
	for r in RegionCatalog.ORDER:
		if cur_of_region(r) == cur: return r
	return ""

static var _curs: Array = []

## The currencies anyone keeps (the regions', the firms'), but 龙门币.
func _currencies(_m: MarketState) -> Array:
	if not _curs.is_empty(): return _curs
	for r in RegionCatalog.ORDER:
		var c := cur_of_region(r)
		if c != "lmd" and not _curs.has(c): _curs.append(c)
	for id in FirmCatalog.FIRMS:
		var c := str(FirmCatalog.info(str(id)).get("cur", "lmd"))
		if c != "lmd" and not _curs.has(c): _curs.append(c)
	return _curs

## What each currency's holders have, in 龙门币.
func totals(m: MarketState) -> Dictionary:
	var t := {}
	var c := ""
	if m.actors != null:
		for f in m.actors.factions:
			c = cur_of_faction(str(f))
			if c != "lmd": t[c] = float(t.get(c, 0.0)) + float(m.actors.factions[f].cash)
	if m.firms != null:
		for id in m.firms.firms:
			var fd: Dictionary = m.firms.firms[id]
			c = str(fd.get("cur", "lmd"))
			if c != "lmd": t[c] = float(t.get(c, 0.0)) + float(fd.cash)
	for r in m.households.state:
		c = cur_of_region(str(r))
		if c == "lmd": continue
		var cash: Dictionary = m.households.state[r].cash
		t[c] = float(t.get(c, 0.0)) + float(cash.labor) + float(cash.clerk) + float(cash.rich)
	if m.regions != null:
		for r in m.regions.state:
			c = cur_of_region(str(r))
			if c == "lmd": continue
			var st: Dictionary = m.regions.state[r]
			var td: Dictionary = st.today
			t[c] = float(t.get(c, 0.0)) + float(st.treasury) + float(td.get("wages", 0.0)) + float(td.get("firm_wages", 0.0)) + float(td.get("tax", 0.0)) + float(st.get("last_gov_pay", 0.0))
	for p in m.clearing.pools:
		if str(p) != "lmd": t[p] = float(t.get(p, 0.0)) + float(m.clearing.pools[p])
	for r in m.clearing.services:
		c = cur_of_region(str(r))
		if c != "lmd": t[c] = float(t.get(c, 0.0)) + float(m.clearing.services[r])
	for r in m.clearing.local_due:
		c = cur_of_region(str(r))
		if c != "lmd": t[c] = float(t.get(c, 0.0)) + float(m.clearing.local_due[r])
	return t

func _revalue(m: MarketState, ratio: Dictionary) -> void:
	# Nothing moved (a frozen market, a step with no rate change): nothing to do.
	var moved := false
	for cur in ratio:
		if float(ratio[cur]) != 1.0:
			moved = true
			break
	if not moved:
		if m.audit != null: MoneyAudit.note(m, "fx", 0.0)
		return
	if m.actors != null:
		for f in m.actors.factions:
			var x: float = float(ratio.get(cur_of_faction(str(f)), 1.0))
			if x == 1.0: continue
			var a: Dictionary = m.actors.factions[f]
			reval += float(a.cash) * (x - 1.0)
			a.cash = float(a.cash) * x
			if a.has("bills"): a.bills = float(a.bills) * x
			var lmd_debt := float(a.get("debt_lmd", 0.0))
			a.debt = (float(a.debt) - lmd_debt) * x + lmd_debt
	if m.firms != null:
		for id in m.firms.firms:
			var f: Dictionary = m.firms.firms[id]
			var x: float = float(ratio.get(str(f.get("cur", "lmd")), 1.0))
			if x == 1.0: continue
			reval += float(f.cash) * (x - 1.0)
			f.cash = float(f.cash) * x
			f.capital = float(f.capital) * x
			if f.has("bills"): f.bills = float(f.bills) * x
			# Its goods are priced in its currency too (Firms._produce).
			f["lq"] = clampf(float(f.get("lq", 1.0)) * x, 0.3, 3.0)
			var lmd_debt := float(f.get("debt_lmd", 0.0))
			f.debt = (float(f.debt) - lmd_debt) * x + lmd_debt
	for r in m.households.state:
		var x: float = float(ratio.get(cur_of_region(str(r)), 1.0))
		if x == 1.0: continue
		var h: Dictionary = m.households.state[r]
		for s in h.cash:
			reval += float(h.cash[s]) * (x - 1.0)
			h.cash[s] = float(h.cash[s]) * x
		if h.has("cb_bills"):
			for s in h.cb_bills: h.cb_bills[s] = float(h.cb_bills[s]) * x
		# Their wages are a local price (sticky in the currency), and so are the
		# week's wage bills the jobs are read from, and what they spent.
		if h.has("wage"): h.wage = float(h.wage) * x
		if h.has("wage0"): h.wage0 = float(h.wage0) * x
		for key in ["bills"]:
			if h.has(key):
				var arr: Array = h[key]
				for i in range(arr.size()): arr[i] = float(arr[i]) * x
		for key in ["cons", "cons0", "services"]:
			if h.has(key): h[key] = float(h[key]) * x
	if m.regions != null:
		for r in m.regions.state:
			var x: float = float(ratio.get(cur_of_region(str(r)), 1.0))
			if x == 1.0: continue
			var st: Dictionary = m.regions.state[r]
			reval += float(st.treasury) * (x - 1.0)
			st.treasury = float(st.treasury) * x
			st.debt = float(st.debt) * x
			for key in ["budget", "em_left", "em_day", "last_services", "q_rev", "q_bal"]:
				if st.has(key): st[key] = float(st[key]) * x
			if st.has("rev_hist"):
				var rh: Array = st.rev_hist
				for i in range(rh.size()): rh[i] = float(rh[i]) * x
			if st.has("last_gov_pay"):
				reval += float(st.last_gov_pay) * (x - 1.0)
				st.last_gov_pay = float(st.last_gov_pay) * x
			var td: Dictionary = st.get("today", {})
			for key in ["wages", "firm_wages", "tax"]:
				if td.has(key):
					reval += float(td[key]) * (x - 1.0)
					td[key] = float(td[key]) * x
	for p in m.clearing.pools.keys():
		var x: float = float(ratio.get(str(p), 1.0))
		reval += float(m.clearing.pools[p]) * (x - 1.0)
		m.clearing.pools[p] = float(m.clearing.pools[p]) * x
	for d in [m.clearing.services, m.clearing.local_due]:
		for r in d.keys():
			var x: float = float(ratio.get(cur_of_region(str(r)), 1.0))
			reval += float(d[r]) * (x - 1.0)
			d[r] = float(d[r]) * x
	# The factions' books, quoted in their currency: cheaper (dearer) in 龙门币 at once.
	for b: MarketState.Book in m.books.values():
		if b.fx or b.faction.is_empty(): continue
		var x: float = float(ratio.get(cur_of_faction(b.faction), 1.0))
		if x != 1.0:
			b.lq = clampf(b.lq * x, 0.3, 3.0)
			m._derive(b)
	if m.audit != null: MoneyAudit.note(m, "fx", reval)

# --- 货币锚修订案 v0.1 §3.2: the central banks ---------------------------------------------

## Each currency's money (its holders' cash) is steered along a path of
## ANCHOR_GROWTH a year (365 Rhodes days) from what it was on day ANCHOR_START:
## past the path, its central bank sells bills to the holders of its cash
## (OMO_SPEED of the gap a day: the crowds, the clerks and the rich, the
## factions, by their cash), taking the cash in; under it, it buys them
## back. Bills are their holders' asset and earn the currency's policy rate.
## (用户 2026-11-27：都按默认.)
const ANCHOR_GROWTH := 0.06
const ANCHOR_START := 30
const OMO_SPEED := 0.05

var anchor_ref := {}     # currency -> money on the path's first day
var anchor_t0 := -1      # that day (MarketState.day_key)
var _cb_day := -1

## Every holder's cash and bills in `cur` (the crowds count in 龙门币).
static func _holders(m: MarketState, cur: String) -> Array:
	var out: Array = []
	if m.actors != null:
		for f in m.actors.factions:
			if cur_of_faction(str(f)) == cur: out.append(m.actors.factions[f])
		if cur == "lmd":
			for g in m.actors.groups: out.append(m.actors.groups[g])
	if m.firms != null:
		for id in m.firms.firms:
			if str(m.firms.firms[id].get("cur", "lmd")) == cur: out.append(m.firms.firms[id])
	return out

## The households' clerks and rich of `cur`'s regions: [cash dict, bills dict, class] each.
static func _savers(m: MarketState, cur: String) -> Array:
	var out: Array = []
	for r in m.households.state:
		if cur_of_region(str(r)) != cur: continue
		var h: Dictionary = m.households.state[r]
		if not h.has("cb_bills"): h["cb_bills"] = {"clerk": 0.0, "rich": 0.0}
		for k in ["clerk", "rich"]: out.append([h.cash, h.cb_bills, k])
	return out

## All the money held in `cur`: cash and deposits (v0.6 第二期 §3.4 E: with
## what 可露希尔 deposits for Rhodes; not Rhodes' cash or its 金库).
func money_of(m: MarketState, cur: String) -> float:
	var t := 0.0
	# v0.6 第五期: the funds keep their cash in 龙门币.
	if cur == "lmd" and m.funds != null:
		for id in m.funds.funds: t += float(m.funds.funds[id].get("cash", 0.0))
	if cur == "lmd": t += RhodesLedger.pooled(m)
	for d in _holders(m, cur): t += float(d.get("cash", 0.0))
	for r in m.households.state:
		if cur_of_region(str(r)) != cur: continue
		for k in m.households.state[r].cash: t += float(m.households.state[r].cash[k])
	if m.regions != null:
		for r in m.regions.state:
			if cur_of_region(str(r)) == cur: t += float(m.regions.state[r].treasury)
	return t

## The day (MarketClearing.day_close): the bills' interest, then each bank's operation.
func central_day(m: MarketState) -> void:
	var day := MarketState.day_key(m.t)
	if day == _cb_day: return
	_cb_day = day
	var curs: Array = _currencies(m).duplicate()
	curs.append("lmd")
	for cur in curs:
		var rate := m.policy_rate(str(cur)) / 365.0 if Currencies.LIST.has(str(cur)) else 0.0
		_pay_interest(m, str(cur), rate)
	if anchor_t0 < 0: anchor_t0 = day
	# v0.6 第二期 §3.4 A (改写《货币锚修订案》§3.2 与 Q5): the money's growth is
	# read by the policy rule (MarketMonetary.money_term); the bills are the
	# corridor's tool on the pool's rate (MarketMonetary.corridor_day).
	m.monetary.corridor_day(m)


## The bills out in `cur`.
func bills_of(m: MarketState, cur: String) -> float:
	var held := 0.0
	for d in _holders(m, cur): held += float(d.get("bills", 0.0))
	for e in _savers(m, cur): held += float(e[1][e[2]])
	return held

## v0.6 第二期: the bank buys `lmd` of assets from the clerks and the rich of
## `cur` (by their cash): its money put out (booked as the central bank's).
func buy_assets(m: MarketState, cur: String, lmd: float) -> void:
	var savers := _savers(m, cur)
	var total := 0.0
	for e in savers: total += maxf(0.0, float(e[0][e[2]]))
	if total <= 0.0 or savers.is_empty(): return
	for e in savers: e[0][e[2]] = float(e[0][e[2]]) + lmd * maxf(0.0, float(e[0][e[2]])) / total
	MoneyAudit.note(m, "central", lmd, cur)



func _pay_interest(m: MarketState, cur: String, rate: float) -> void:
	if rate <= 0.0: return
	var paid := 0.0
	for d in _holders(m, cur):
		var x := float(d.get("bills", 0.0)) * rate
		if x <= 0.0: continue
		d.cash = float(d.cash) + x
		paid += x
	for e in _savers(m, cur):
		var x := float(e[1][e[2]]) * rate
		if x <= 0.0: continue
		e[0][e[2]] = float(e[0][e[2]]) + x
		paid += x
	if paid > 0.0: MoneyAudit.note(m, "central", paid, cur)

## Cash in, bills out: shared by the holders' cash — the crowds, the factions,
## the clerks and the rich; not the firms (they run on their cash: buying bills
## they defaulted half as often again).
func _sell_bills(m: MarketState, cur: String, lmd: float) -> void:
	var pots: Array = []
	var total := 0.0
	for d in _holders(m, cur):
		if d.has("capital"): continue
		var c := maxf(0.0, float(d.get("cash", 0.0)))
		if c > 0.0:
			pots.append([d, "", c])
			total += c
	for e in _savers(m, cur):
		var c := maxf(0.0, float(e[0][e[2]]))
		if c > 0.0:
			pots.append([e, e[2], c])
			total += c
	if total <= 0.0: return
	lmd = minf(lmd, total * 0.5)
	for p in pots:
		var x := lmd * float(p[2]) / total
		if str(p[1]).is_empty():
			var d: Dictionary = p[0]
			d.cash = float(d.cash) - x
			d["bills"] = float(d.get("bills", 0.0)) + x
		else:
			var e: Array = p[0]
			e[0][p[1]] = float(e[0][p[1]]) - x
			e[1][p[1]] = float(e[1][p[1]]) + x
	MoneyAudit.note(m, "central", -lmd, cur)

## Bills back, cash out: shared by the bills held.
func _redeem(m: MarketState, cur: String, lmd: float) -> void:
	var held := 0.0
	for d in _holders(m, cur): held += float(d.get("bills", 0.0))
	for e in _savers(m, cur): held += float(e[1][e[2]])
	if held <= 0.0: return
	lmd = minf(lmd, held)
	for d in _holders(m, cur):
		var b := float(d.get("bills", 0.0))
		if b <= 0.0: continue
		var x := lmd * b / held
		d.bills = b - x
		d.cash = float(d.cash) + x
	for e in _savers(m, cur):
		var b := float(e[1][e[2]])
		if b <= 0.0: continue
		var x := lmd * b / held
		e[1][e[2]] = b - x
		e[0][e[2]] = float(e[0][e[2]]) + x
	MoneyAudit.note(m, "central", lmd, cur)

## A holder short of cash cashes its bills in at once (a firm in trouble, a faction).
static func cash_in(m: MarketState, d: Dictionary, cur: String) -> void:
	var b := float(d.get("bills", 0.0))
	if b <= 0.0: return
	d.bills = 0.0
	d.cash = float(d.cash) + b
	MoneyAudit.note(m, "central", b, cur)

func to_data() -> Dictionary:
	return {"last_rate": last_rate.duplicate(), "pending": pending.duplicate(), "start": _start.duplicate(), "created": created.duplicate(), "round": _round,
		"anchor_ref": anchor_ref.duplicate(), "anchor_t0": anchor_t0, "cb_day": _cb_day}

func load_data(d: Dictionary) -> void:
	last_rate = (d.get("last_rate", {}) as Dictionary).duplicate() if d.get("last_rate") is Dictionary else {}
	pending = (d.get("pending", {}) as Dictionary).duplicate() if d.get("pending") is Dictionary else {}
	# The round in progress goes on where it was (its start, what was created in it).
	_start = (d.get("start", {}) as Dictionary).duplicate() if d.get("start") is Dictionary else {}
	created = (d.get("created", {}) as Dictionary).duplicate() if d.get("created") is Dictionary else {}
	_round = int(d.get("round", -1))
	anchor_ref = (d.get("anchor_ref", {}) as Dictionary).duplicate() if d.get("anchor_ref") is Dictionary else {}
	anchor_t0 = int(d.get("anchor_t0", -1))
	_cb_day = int(d.get("cb_day", -1))
	flow_day.clear()
