class_name MarketFxFlows
extends RefCounted

## 货币与资金流修订案 v0.2 F1 (用户 2026-11-26: 赤金对照黄金，龙门币对照美元，
## 市场自主模拟出避险货币; 能走出极端，不能一路狂飙或在极端里走不出来).
##
## Money moves between the ten currencies and 赤金 (gold). A macro fund holds
## a portfolio and every round leans it toward a target set by the carry (rate
## gaps, worth more when risk appetite is high), safety (stable regions, low
## volatility, 龙门币 the reserve, 赤金 in a panic; worth more when it is low),
## the recent trend and — the brake — valuation against each book's anchor,
## stronger the further it is off (§12.2). Its rebalancing is order flow on the
## rate books (MarketState.add_flow), so havens, carry unwinds, the dash for
## 龙门币 and gold's swings come out of it. Regional central banks lean against
## a currency far off its anchor with finite reserves; gold's own supply grows
## as it gets dear; a currency stuck far off gets an emergency intervention.
##
## Books are units per 赤金: a currency bought pushes its book down (it gets
## stronger); 赤金 bought pushes every book up.

const ROUND := 900
const GOLD := "gold"
## The fund: WORLD_SCALE deep like the rest (§12.2: the brake must outweigh it).
static var FUND_CASH := 1000000.0 * MarketState.SCALE_DEFAULT
## How far it moves toward its target a round.
const FUND_SPEED := 0.08
const MAX_WEIGHT := 0.35
## Target scores: carry × appetite, safety × (1 − appetite), trend, valuation.
const W_CARRY := 30.0
const W_SAFETY := 3.0
const W_TREND := 15.0
const TREND_CAP := 1.0
const W_VALUE := 6.0
const VALUE_BAND := 0.10
## Priors: 龙门币 is the reserve, 赤金 a store.
const PRIOR := {"lmd": 1.0, GOLD: 0.3}
## Risk appetite: down fast (1 h half-life), up more slowly (12 h). The
## market's panic factor swings either side of 0 all the time; only past
## PANIC_FLOOR is it a panic (复测 2026-11-26: else appetite stayed near 0).
const RISK_DOWN_HALF := 3600.0
const RISK_UP_HALF := 12.0 * 3600.0
const PANIC_FLOOR := 0.2
## Central banks: past ±8% off the anchor they trade against it, harder the
## further; reserves (in depth units) refill by a base income a day.
const CB_BAND := 0.08
const CB_STRENGTH := 0.6
const CB_RESERVES := 3.0
const CB_INCOME := 0.05
const CB_DAY_DROP := 0.02
## Gold's supply and demand: past its anchor, mines and scrap sell; under it, buyers.
const GOLD_ELASTIC := 0.4
## A currency 25% off for 3 days: an emergency intervention, half the way back.
const EXTREME := 0.25
const EXTREME_DAYS := 3.0
const EXTREME_COOL := 14.0 * 86400.0
## News: a day's flow over this share of the book's depth.
const NEWS_FLOW := 0.3

var risk := 0.7
var w := {}            # asset -> weight
var trend := {}        # asset -> recent strength (ema of log returns)
var last_i := {}       # book -> index at the last round
var reserves := {}     # currency -> reserves, in depth units
var off_since := {}    # currency -> when it went past EXTREME
var cool := {}         # currency -> no intervention before
var day_flow := {}     # currency -> today's fund flow (lmd)
var day_open := {}     # currency -> index at the day's start (護盤)
var _round := -1
var _day := -1
## The rate books' move size, slow: what "calm" is for this world.
var wild_slow := 0.0

static func assets() -> Array:
	var out: Array = Currencies.ORDER.duplicate()
	out.append(GOLD)
	return out

func start(m: MarketState) -> void:
	risk = 0.7
	w.clear()
	var target := _target(m)
	for a in target: w[a] = target[a]
	trend.clear()
	last_i.clear()
	for c in Currencies.ORDER:
		last_i[c] = m.index(Currencies.book(c))
		reserves[c] = CB_RESERVES
		day_open[c] = last_i[c]
	_round = int(m.t / ROUND)
	_day = MarketState.day_key(m.t)

func step(m: MarketState, dt: int) -> void:
	if w.is_empty(): start(m)
	_risk_step(m, dt)
	var r := int(m.t / ROUND)
	if r == _round: return
	var rounds := clampi(r - _round, 1, 96)
	_round = r
	var day := MarketState.day_key(m.t)
	if day != _day:
		_day = day
		_day_close(m)
	_trend_step(m)
	_fund(m, rounds)
	_banks(m, rounds)
	# v0.6 第二期 §3.4 I: where demand puts 赤金 (its ledger), then the pull to it.
	m.gold.step(m)
	_gold_supply(m, rounds)
	_extremes(m)

# --- Inputs ------------------------------------------------------------------------------

## Risk appetite: the cycle up, a panic and a wild market down; it falls fast and recovers slowly.
func _risk_step(m: MarketState, dt: int) -> void:
	var e := m.econ.drive() if m.econ != null else 0.0
	var panic := maxf(0.0, m.factor("panic"))
	var target := clampf(0.65 + 0.2 * e - 1.2 * maxf(0.0, panic - PANIC_FLOOR) - 0.3 * maxf(0.0, _wild(m, dt) - 1.0), 0.05, 0.95)
	var half := RISK_DOWN_HALF if target < risk else RISK_UP_HALF
	risk += (target - risk) * (1.0 - pow(0.5, float(dt) / half))

## The rate books' recent move size against their own usual (a slow mean
## over about 10 days): 1 = as usual, so a busy world is not taken for a
## panic for ever (§12.2 第 3 点).
func _wild(m: MarketState, dt: int) -> float:
	var t := 0.0
	var n := 0
	for c in Currencies.ORDER:
		var b: MarketState.Book = m.books.get(Currencies.book(c))
		if b == null: continue
		t += b.ew / maxf(MarketState.FX_CALM * b.noise, 1e-9)
		n += 1
	var now := t / maxf(n, 1)
	if wild_slow <= 0.0: wild_slow = now
	wild_slow += (now - wild_slow) * (1.0 - pow(0.5, float(dt) / (5.0 * 86400.0)))
	return now / maxf(wild_slow, 1e-12)

## Where a currency's anchor is: its book's long-term level (moved by events).
static func anchor(m: MarketState, c: String) -> float:
	var b: MarketState.Book = m.books.get(Currencies.book(c))
	return b.lt if b != null else 1.0

## How far a currency is over its anchor (+ = dearer than it should be); for
## 赤金, how far gold is over its anchor in 龙门币.
static func off(m: MarketState, a: String) -> float:
	# v0.6 第二期 §3.4 I: against where demand puts it (MarketGold.premium), not a fixed anchor.
	if a == GOLD: return m.index(Currencies.book("lmd")) / maxf(anchor(m, "lmd") * exp(m.gold.premium), 1e-6) - 1.0
	return anchor(m, a) / maxf(m.index(Currencies.book(a)), 1e-6) - 1.0

func safety(m: MarketState, a: String) -> float:
	if a == GOLD: return 0.8 + 0.4 * maxf(0.0, m.factor("panic"))
	var stab := 60.0
	for r in RegionCatalog.ORDER:
		if str(RegionCatalog.info(r).get("cur", "")) == a and m.regions != null:
			stab = m.regions.stability(r)
			break
	var vol := float(Currencies.info(a).get("vol", 0.08))
	return 0.5 * stab / 100.0 + 0.3 * (1.0 - clampf(vol / 0.2, 0.0, 1.0)) + (0.3 if a == "lmd" else 0.0)

## The rate gap a year against 龙门币: the policy rates' gap plus a tenth of
## the gap in how tight each currency's credit pool is (F3; the premium runs to
## ±22% a year at the extremes, a credit spread is a point or two), 赤金 none.
const CARRY_CREDIT := 0.1

func carry(m: MarketState, a: String) -> float:
	var gap := (0.0 if a == GOLD else m.policy_rate(a)) - m.policy_rate("lmd")
	if m.credit == null or a == GOLD: return gap
	var prem := func(cur: String) -> float: return CreditPool.PREMIUM * (m.credit.tightness(cur) - CreditPool.NEUTRAL) * 365.0
	return gap + CARRY_CREDIT * (float(prem.call(a)) - float(prem.call("lmd")))

## A currency's (or gold's) strength since the last round, into an ema over about 3 days.
func _trend_step(m: MarketState) -> void:
	var keep := pow(0.5, float(ROUND) / (1.5 * 86400.0))
	var gold_r := 0.0
	for c in Currencies.ORDER:
		var i := m.index(Currencies.book(c))
		var was := float(last_i.get(c, i))
		var r := -log(i / maxf(was, 1e-9))     # the currency stronger: its book down
		trend[c] = float(trend.get(c, 0.0)) * keep + r
		last_i[c] = i
		if c == "lmd": gold_r = -r
	trend[GOLD] = float(trend.get(GOLD, 0.0)) * keep + gold_r

# --- The fund ----------------------------------------------------------------------------

## The valuation brake: proportional near the anchor, cubic far from it (§12.2).
static func brake(dev: float) -> float:
	return dev * (1.0 + (dev / VALUE_BAND) * (dev / VALUE_BAND))

func _target(m: MarketState) -> Dictionary:
	var scores := {}
	var top := -INF
	for a in assets():
		var s := float(PRIOR.get(a, 0.0))
		s += W_CARRY * carry(m, a) * risk
		s += W_SAFETY * safety(m, a) * (1.0 - risk)
		s += clampf(W_TREND * float(trend.get(a, 0.0)), -TREND_CAP, TREND_CAP)
		s -= W_VALUE * brake(off(m, a))
		scores[a] = s
		top = maxf(top, s)
	var total := 0.0
	var out := {}
	for a in scores:
		out[a] = exp(float(scores[a]) - top)
		total += float(out[a])
	for a in out: out[a] = float(out[a]) / total
	# No asset over MAX_WEIGHT: the excess spread over the rest.
	for k in range(4):
		var over := 0.0
		var free := 0.0
		for a in out:
			if float(out[a]) > MAX_WEIGHT:
				over += float(out[a]) - MAX_WEIGHT
				out[a] = MAX_WEIGHT
			else: free += float(out[a])
		if over <= 0.0: break
		for a in out:
			if float(out[a]) < MAX_WEIGHT: out[a] = float(out[a]) + over * float(out[a]) / maxf(free, 1e-9)
	return out

func _fund(m: MarketState, rounds: int) -> void:
	var target := _target(m)
	var speed := 1.0 - pow(1.0 - FUND_SPEED, rounds)
	for a in target:
		var was := float(w.get(a, 0.0))
		var now := was + (float(target[a]) - was) * speed
		w[a] = now
		if a == GOLD:
			day_flow[GOLD] = float(day_flow.get(GOLD, 0.0)) + (now - was) * FUND_CASH
			continue
		# Bought (weight up): its book down.
		var lmd := (now - was) * FUND_CASH
		if absf(lmd) < 1.0: continue
		m.add_flow(Currencies.book(str(a)), -lmd, "fund")
		day_flow[a] = float(day_flow.get(a, 0.0)) + lmd

# --- The brakes ----------------------------------------------------------------------------

## Central banks lean against their currency past CB_BAND, with what reserves
## they have; a day's fall past CB_DAY_DROP calls for a stronger hand. 龙门币
## has no reserve to spend (it is the reserve), 第纳尔 its peg.
func _banks(m: MarketState, rounds: int) -> void:
	for c in Currencies.ORDER:
		if c == "lmd": continue
		if m.pegged(Currencies.book(c)):
			_defend_peg(m, c)
			continue
		var book := Currencies.book(c)
		var dev := off(m, c)       # + overvalued, − undervalued
		var push := 0.0
		if absf(dev) > CB_BAND: push = -signf(dev) * CB_STRENGTH * (absf(dev) - CB_BAND) / CB_BAND
		var fall := m.index(book) / maxf(float(day_open.get(c, m.index(book))), 1e-9) - 1.0
		# 经济系统总策划案 v0.1 G1 (P5): a fall is "sharp" against the currency's own
		# daily swings, not a flat 2% (卢布 swings twice what 金券 does).
		var drop := day_drop(c)
		if fall > drop: push += CB_STRENGTH * (fall - drop) / drop
		if push == 0.0: continue
		# Buying its own currency spends reserves; selling it adds to them.
		var res := float(reserves.get(c, CB_RESERVES))
		var amount := push * float(rounds) * 0.1      # depth units this step
		if amount > 0.0: amount = minf(amount, res * 0.25)
		reserves[c] = maxf(0.0, res - amount)
		m.add_flow(book, -amount * m.depth(book), "bank")

## 事件与模拟对接修订案 v0.2 §3.8: a pegged currency's bank spends its reserves
## to hold the band: the pressure the band built is bought off, PEG_COST
## reserves a full pressure. With nothing left the pressure stays and the band
## breaks (MarketState._peg_step).
const PEG_COST := 1.0

func _defend_peg(m: MarketState, c: String) -> void:
	var peg: Dictionary = m.pegs.get(Currencies.book(c), {})
	var p := float(peg.get("pressure", 0.0))
	var res := float(reserves.get(c, CB_RESERVES))
	if p <= 0.0 or res <= 0.0: return
	var spend := minf(res, p * PEG_COST)
	reserves[c] = res - spend
	peg.pressure = maxf(0.0, p - spend / PEG_COST)

## The day's fall that calls a bank in: CB_DAY_DROP or DROP_SDS of the
## currency's own daily moves, whichever is larger.
const DROP_SDS := 2.5
const DROP_HALF_DAYS := 20.0
var day_var := {}      # currency -> mean square of its daily log move

func day_drop(c: String) -> float:
	return maxf(CB_DAY_DROP, DROP_SDS * sqrt(float(day_var.get(c, 0.0))))

## 赤金's supply: dear against where demand puts it (off reads MarketGold's
## premium), it is sold out of hoards and scrap; cheap, it is bought.
func _gold_supply(m: MarketState, rounds: int) -> void:
	var dev := off(m, GOLD)
	if absf(dev) < 0.01: return
	for c in Currencies.ORDER:
		var book := Currencies.book(c)
		# Gold sold: every book down by the same share.
		m.add_flow(book, -dev * GOLD_ELASTIC * float(rounds) * 0.1 * m.depth(book), "gold")

## Past EXTREME for EXTREME_DAYS: an emergency intervention, half the way
## back, once in EXTREME_COOL (§12.2 第 7 点).
func _extremes(m: MarketState) -> void:
	for c in Currencies.ORDER:
		if c == "lmd": continue
		var dev := off(m, c)
		if absf(dev) < EXTREME:
			off_since.erase(c)
			continue
		if not off_since.has(c): off_since[c] = m.t
		if m.t - int(off_since[c]) < int(EXTREME_DAYS * 86400.0 * BaseState.time_scale): continue
		if m.t < int(cool.get(c, 0)): continue
		cool[c] = m.t + int(EXTREME_COOL * BaseState.time_scale)
		off_since.erase(c)
		var book := Currencies.book(c)
		# Half the gap back: the book moves by −dev/2 of the currency's value.
		var back := pow(1.0 + dev, 0.5) - 1.0
		m.jump_book(book, back)
		var region := str(Currencies.info(c).get("region", ""))
		m.post_computed("extreme:" + c, NEWS_EXTREME, absf(dev) / EXTREME, "%s央行紧急干预，%s%s" % [region, Currencies.name_of(c), "大幅反弹" if dev < 0.0 else "大幅回落"], region, [book], {book: 1 if dev > 0.0 else -1})

## The day's close: reserves refill; big flows may make the news (事件与模拟对接
## 修订案 v0.2 §3.1 / §3.11: by odds; F16 / F21 / F28 are their special cases).
func _day_close(m: MarketState) -> void:
	var safest := _safest(m)
	for c in Currencies.ORDER:
		reserves[c] = minf(CB_RESERVES * 2.0, float(reserves.get(c, CB_RESERVES)) + CB_INCOME)
		var book := Currencies.book(c)
		var flow := float(day_flow.get(c, 0.0))
		var size := absf(flow) / maxf(m.depth(book) * NEWS_FLOW, 1e-9)
		if size > 1.0: _flow_news(m, c, book, flow, size, safest)
		var mv := log(m.index(book) / maxf(float(day_open.get(c, m.index(book))), 1e-9))
		var k := 1.0 - pow(0.5, 1.0 / DROP_HALF_DAYS)
		day_var[c] = float(day_var.get(c, mv * mv)) * (1.0 - k) + mv * mv * k
		day_open[c] = m.index(book)
	# 赤金: bought by the fund, every book up; F16 in a panic.
	var gold_flow := float(day_flow.get(GOLD, 0.0))
	var gold_size := absf(gold_flow) / maxf(m.depth(Currencies.book("lmd")) * NEWS_FLOW, 1e-9)
	if gold_size > 1.0:
		if gold_flow > 0.0 and risk < HAVEN_GOLD_RISK:
			if m.hooks.news_roll(m, "flow:gold", NEWS_FLOW_ODDS, gold_size): m.fire("F16", {}, "", 0, 1.0, false)
		else:
			m.post_computed("flow:gold", NEWS_FLOW_ODDS, gold_size, "资金涌入赤金" if gold_flow > 0.0 else "赤金遭资金抛售", "泰拉", [], {})
	day_flow.clear()

## §3.1: the conditions for the special headlines.
const HAVEN_GOLD_RISK := 0.15
const CARRY_RISK := 0.6
const HAVEN_RISK := 0.4
const NEWS_FLOW_ODDS := 0.35
const NEWS_EXTREME := 0.7

func _flow_news(m: MarketState, c: String, book: String, flow: float, size: float, safest: String) -> void:
	var name := Currencies.name_of(c)
	var region := str(Currencies.info(c).get("region", ""))
	var moves := {book: -1 if flow > 0.0 else 1}
	var subject := "flow:" + c
	if flow > 0.0 and risk > CARRY_RISK and carry(m, c) > 0.02:
		if c == "col":
			if m.hooks.news_roll(m, subject, NEWS_FLOW_ODDS, size): m.fire("F21", {}, "", 0, 1.0, false)
		else: m.post_computed(subject, NEWS_FLOW_ODDS, size, "套息资金涌入%s" % name, region, [book], moves)
		return
	if flow > 0.0 and risk < HAVEN_RISK and c == safest:
		if c == "kje":
			if m.hooks.news_roll(m, subject, NEWS_FLOW_ODDS, size): m.fire("F28", {}, "", 0, 1.0, false)
		else: m.post_computed(subject, NEWS_FLOW_ODDS, size, "避险资金涌入%s" % name, region, [book], moves)
		return
	var title := ""
	if flow > 0.0: title = ("资金涌入%s" % name) if risk < HAVEN_RISK else ("%s获资金追捧" % name)
	else: title = ("套息交易平仓，%s急跌" % name) if carry(m, c) > 0.02 and risk < HAVEN_RISK else ("%s遭资金抛售" % name)
	m.post_computed(subject, NEWS_FLOW_ODDS, size, title, region, [book], moves)

## The safest currency but 龙门币 (the reserve is a haven by its prior already).
func _safest(m: MarketState) -> String:
	var best := ""
	var top := -INF
	for c in Currencies.ORDER:
		if c == "lmd": continue
		var s := safety(m, c)
		if s > top:
			top = s
			best = c
	return best

# --- Save ----------------------------------------------------------------------------------

func to_data() -> Dictionary:
	return {"wild_slow": wild_slow, "risk": risk, "w": w.duplicate(), "trend": trend.duplicate(), "last_i": last_i.duplicate(), "reserves": reserves.duplicate(),
		"off_since": off_since.duplicate(), "cool": cool.duplicate(), "day_flow": day_flow.duplicate(), "day_open": day_open.duplicate(), "day_var": day_var.duplicate(), "round": _round, "day": _day}

func load_data(d: Dictionary) -> void:
	risk = float(d.get("risk", 0.7))
	wild_slow = float(d.get("wild_slow", 0.0))
	w = (d.get("w", {}) as Dictionary).duplicate()
	trend = (d.get("trend", {}) as Dictionary).duplicate()
	last_i = (d.get("last_i", {}) as Dictionary).duplicate()
	reserves = (d.get("reserves", {}) as Dictionary).duplicate()
	off_since = (d.get("off_since", {}) as Dictionary).duplicate()
	cool = (d.get("cool", {}) as Dictionary).duplicate()
	day_flow = (d.get("day_flow", {}) as Dictionary).duplicate()
	day_open = (d.get("day_open", {}) as Dictionary).duplicate()
	day_var = (d.get("day_var", {}) as Dictionary).duplicate() if d.get("day_var") is Dictionary else {}
	_round = int(d.get("round", -1))
	_day = int(d.get("day", -1))
