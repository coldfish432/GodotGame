class_name MarketGold
extends RefCounted

## 玩家资金闭环修订案 v0.6 第二期 §3.4 I（用户 2026-11-29：都按默认）: 赤金's
## ledger. The world's stock above ground and who holds it — the central
## banks' reserves, 雷姆必拓 (its money is 赤金), Rhodes' bars, abroad the rest
## (jewellers, hoards, other worlds' banks). Mines add GOLD_MINE of the stock a
## year, more when the price has paid well for a while (GOLD_LAG), none under
## the cost; jewellery and industry use GOLD_USE of it. 雷姆必拓's miners are
## paid in new money (a gold standard: its money grows with what it mines).
##
## The price: every currency is quoted in 赤金, so 赤金 dearer is every rate
## book up together. Before, it was pushed back to a fixed anchor ("past it,
## mines and scrap sell"); now the anchor is where demand puts it (`premium`,
## a log): the real rates of 龙门币 and 金券 (dearer to hold gold when they
## pay), panic and unrest (a haven), the central banks buying or selling with
## their reserves, and the stock against what the mines were expected to add.
## Amounts in bars; the price in 龙门币 a bar (MarketState.fx_rate).

const STOCK_SHARE := 0.2         # of the money, at the start (Q49)
const GOLD_MINE := 0.02          # of the stock a year (Q39)
const GOLD_USE := 0.01           # used a year (Q42)
const GOLD_LAG := 90.0           # days (Q39)
const GOLD_COST := 0.7           # of the opening price, the mines' cost (Q40)
const CB_GOLD_SHARE := {"kje": 0.4, "sar": 0.3}   # the rest CB_GOLD_DEFAULT (Q41)
const CB_GOLD_DEFAULT := 0.2
## A central bank's reserves are this share of its currency's money (for the gold part).
const CB_RESERVE_SHARE := 0.1
## Of what is mined, 雷姆必拓's; abroad the rest.
const RIM_MINE := 0.4
## The premium: a point of real rate −K_REAL; panic past the floor +K_HAVEN a
## unit; 10 points less mean stability +K_STAB/10; the stock 1% over what was
## expected −K_STOCK %; the central banks' net buying of 1% of the stock a
## month +K_CB %. At most ±PREMIUM_MAX, reached over PREMIUM_HALF.
const K_REAL := 3.0
const K_HAVEN := 0.15
const PANIC_FLOOR := 0.2
const K_STAB := 0.3
const K_STOCK := 2.0
const K_CB := 2.0
const PREMIUM_MAX := 0.5
const PREMIUM_HALF := 3.0 * 86400.0
## Events: a find (F35) lowers the outlook and, slowly, raises the output; an accident (F36) the other way.
const EVENTS := {"F35": {"expect": -0.05, "prod": 0.3}, "F36": {"expect": 0.04, "prod": -0.4}}
const EXPECT_HALF_DAYS := 60.0
const PROD_EVENT_HALF_DAYS := 120.0

var started := false
var stock := 0.0            # bars above ground (the holders' sum)
var expected := 0.0         # what the stock was expected to be (the usual mining and use)
var cb := {}                # currency -> bars in its central bank
var cb0 := {}               # currency -> at the start (at full reserves)
var rim := 0.0              # 雷姆必拓's bars (its money's backing)
var abroad := 0.0
var rhodes := 0.0           # Rhodes' bars at the last count
var prod := 1.0             # the mines' output against the usual
var prod_event := 0.0       # an event's lasting change to the output
var expect := 0.0           # an event's change to the outlook (log)
var p0 := 0.0               # the opening price
var p_lag := 0.0            # the price, slow (GOLD_LAG)
var real0 := NAN            # the real rate at the start
var stab0 := NAN
var premium := 0.0          # log; MarketFxFlows.off reads it
var cb_month: Array = []    # [day, the central banks' bars]
var mined_day := 0.0
var used_day := 0.0
var _day := -1
var _t := -1

## Rhodes' bars now: the warehouse, and what is carried in the field.
static func rhodes_bars(m: MarketState) -> float:
	if m.rhodes == null or m.rhodes.get("game") == null: return 0.0
	var g: Object = m.rhodes.game
	if g == null: return 0.0
	var n := 0.0
	if g.has_method("material_count"): n += float(g.material_count(Economy.GOLD_ID))
	if not bool(g.get("in_base")) and g.has_method("gold_bars"): n += float(g.gold_bars())
	return n

static func cb_share(cur: String) -> float:
	return float(CB_GOLD_SHARE.get(cur, CB_GOLD_DEFAULT))

func start(m: MarketState) -> void:
	started = true
	var price := maxf(m.fx_rate(), 1.0)
	p0 = price
	p_lag = price
	var money := 0.0
	var curs: Array = Currencies.ORDER.duplicate()
	for cur in curs: money += maxf(0.0, m.money.money_of(m, str(cur)))
	var rim_money := maxf(0.0, m.money.money_of(m, "gold"))
	money += rim_money
	stock = STOCK_SHARE * money / price
	cb.clear()
	cb0.clear()
	var cb_total := 0.0
	for cur in curs:
		var c := str(cur)
		cb0[c] = maxf(0.0, m.money.money_of(m, c)) * CB_RESERVE_SHARE * cb_share(c) / price
		cb[c] = float(cb0[c]) * _reserve_level(m, c)
		cb_total += float(cb[c])
	rim = rim_money / price
	rhodes = rhodes_bars(m)
	abroad = maxf(0.0, stock - cb_total - rim - rhodes)
	stock = cb_total + rim + rhodes + abroad
	expected = stock
	real0 = _real(m)
	stab0 = _stability(m)
	_day = MarketState.day_key(m.t)
	_t = m.t

static func _reserve_level(m: MarketState, cur: String) -> float:
	return clampf(float(m.fxflows.reserves.get(cur, MarketFxFlows.CB_RESERVES)) / MarketFxFlows.CB_RESERVES, 0.0, 2.0)

## The real rate of the two reserve currencies: the policy rate less long-run inflation.
static func _real(m: MarketState) -> float:
	var t := 0.0
	for cur in ["lmd", "col"]:
		var li := float(m.monetary.long_infl.get(cur, float(Currencies.info(cur).get("rate", 0.02)) - MarketMonetary.REAL0))
		t += m.policy_rate(cur) - li
	return t / 2.0

static func _stability(m: MarketState) -> float:
	if m.regions == null: return 60.0
	var t := 0.0
	for r in RegionCatalog.ORDER: t += m.regions.stability(r)
	return t / RegionCatalog.ORDER.size()

## A round (MarketFxFlows): the premium toward where demand puts it.
func step(m: MarketState) -> void:
	if not started:
		if m.monetary.seeded: start(m)
		return
	var day := MarketState.day_key(m.t)
	if day != _day:
		var n := clampi(day - _day, 1, 30)
		_day = day
		for i in range(n): _day_step(m)
	var dt := maxi(0, m.t - _t)
	_t = m.t
	var aim := clampf(_aim(m), -PREMIUM_MAX, PREMIUM_MAX)
	premium += (aim - premium) * (1.0 - pow(0.5, float(dt) / PREMIUM_HALF))

func _aim(m: MarketState) -> float:
	var x := -K_REAL * (_real(m) - real0)
	x += K_HAVEN * maxf(0.0, m.factor("panic") - PANIC_FLOOR)
	x += K_STAB * (stab0 - _stability(m)) / 100.0
	x -= K_STOCK * log(maxf(stock, 1.0) / maxf(expected, 1.0))
	x += K_CB * cb_flow()
	return x + expect

## The central banks' net buying over the last month, as a share of the stock.
func cb_flow() -> float:
	if cb_month.size() < 2 or stock <= 0.0: return 0.0
	return (float(cb_month[-1][1]) - float(cb_month[0][1])) / stock

func _day_step(m: MarketState) -> void:
	var price := maxf(m.fx_rate(), 1.0)
	# The mines: output toward what the slow price pays over the cost.
	var k := 1.0 - pow(0.5, 1.0 / GOLD_LAG)
	p_lag += (price - p_lag) * k
	var cost := p0 * GOLD_COST * (m.households.wage_index("rim") if m.households != null else 1.0)
	var aim := clampf((p_lag - cost) / maxf(p0 - cost, 1.0), 0.0, 2.0) * (1.0 + prod_event)
	prod += (maxf(0.0, aim) - prod) * k
	prod_event *= pow(0.5, 1.0 / PROD_EVENT_HALF_DAYS)
	expect *= pow(0.5, 1.0 / EXPECT_HALF_DAYS)
	var mined := stock * GOLD_MINE / 365.0 * prod
	var used := stock * GOLD_USE / 365.0 * _income(m)
	mined_day = mined
	used_day = used
	var at_rim := mined * RIM_MINE
	rim += at_rim
	abroad += mined - at_rim - used
	# 雷姆必拓's miners: paid in new money (its money is 赤金).
	if at_rim > 0.0 and m.households.state.has("rim"):
		var lmd := at_rim * price
		var cash: Dictionary = m.households.state["rim"].cash
		cash.labor = float(cash.labor) + lmd * 0.6
		cash.clerk = float(cash.clerk) + lmd * 0.4
		MoneyAudit.note(m, "gold_mine", lmd, "gold")
	expected *= 1.0 + (GOLD_MINE - GOLD_USE) / 365.0
	# The central banks: the gold part of their reserves.
	var cb_total := 0.0
	for cur in cb0:
		var want := float(cb0[cur]) * _reserve_level(m, str(cur))
		abroad -= want - float(cb.get(cur, 0.0))
		cb[cur] = want
		cb_total += want
	cb_month.append([_day, cb_total])
	while cb_month.size() > 30: cb_month.pop_front()
	# Rhodes' bars: what she brought out of the field is new to the stock (mined,
	# §3.6); the rest of a rise she bought, out of abroad's; what she sold or
	# spent (the field's merchants, 可露希尔) went abroad.
	var now_r := rhodes_bars(m)
	var diff := now_r - rhodes
	var found_now := minf(found_bars, maxf(diff, 0.0))
	rhodes_mined += found_now
	found_bars = 0.0
	abroad -= diff - found_now
	rhodes = now_r
	abroad = maxf(0.0, abroad)
	stock = cb_total + rim + rhodes + abroad

## The world's income against the start (jewellery and industry follow it).
func _income(m: MarketState) -> float:
	if m.households == null: return 1.0
	var t := 0.0
	var n := 0
	for r in m.households.state:
		t += m.households.demand_index(str(r))
		n += 1
	return t / maxf(1.0, n)

## 赤金 Rhodes brought home from a run (GameManager's settlement): mined.
var found_bars := 0.0
var rhodes_mined := 0.0
func found(bars: int) -> void:
	found_bars += maxf(0.0, float(bars))

func holders() -> Dictionary:
	var out := {"abroad": abroad, "rim": rim, "rhodes": rhodes}
	for cur in cb: out["cb:" + str(cur)] = float(cb[cur])
	return out

func on_event(id: String) -> void:
	var e: Dictionary = EVENTS.get(id, {})
	if e.is_empty(): return
	expect += float(e.expect)
	prod_event += float(e.prod)

func to_data() -> Dictionary:
	return {"started": started, "stock": stock, "expected": expected, "cb": cb.duplicate(), "cb0": cb0.duplicate(), "rim": rim, "abroad": abroad, "rhodes": rhodes,
		"prod": prod, "prod_event": prod_event, "expect": expect, "p0": p0, "p_lag": p_lag, "real0": real0 if not is_nan(real0) else 0.0, "stab0": stab0 if not is_nan(stab0) else 60.0,
		"premium": premium, "found": found_bars, "rhodes_mined": rhodes_mined, "cb_month": cb_month.duplicate(true), "day": _day, "t": _t}

func load_data(d: Dictionary) -> void:
	started = bool(d.get("started", false))
	stock = float(d.get("stock", 0.0))
	expected = float(d.get("expected", 0.0))
	cb = (d.get("cb", {}) as Dictionary).duplicate() if d.get("cb") is Dictionary else {}
	cb0 = (d.get("cb0", {}) as Dictionary).duplicate() if d.get("cb0") is Dictionary else {}
	rim = float(d.get("rim", 0.0))
	abroad = float(d.get("abroad", 0.0))
	rhodes = float(d.get("rhodes", 0.0))
	prod = float(d.get("prod", 1.0))
	prod_event = float(d.get("prod_event", 0.0))
	expect = float(d.get("expect", 0.0))
	p0 = float(d.get("p0", 0.0))
	p_lag = float(d.get("p_lag", 0.0))
	real0 = float(d.get("real0", NAN)) if started else NAN
	stab0 = float(d.get("stab0", NAN)) if started else NAN
	premium = float(d.get("premium", 0.0))
	found_bars = float(d.get("found", 0.0))
	rhodes_mined = float(d.get("rhodes_mined", 0.0))
	cb_month = (d.get("cb_month", []) as Array).duplicate(true) if d.get("cb_month") is Array else []
	_day = int(d.get("day", -1))
	_t = int(d.get("t", -1))
