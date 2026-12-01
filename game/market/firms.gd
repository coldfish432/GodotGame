class_name Firms
extends RefCounted

## §3.2 / §3.8.4: the listed firms as actors. Each produces (capacity × use,
## use drifting toward demand), buys its inputs and sells its output as flow
## on the factions' books, books the result every day, closes a quarter
## every 7 days (8 kept), pays dividends, buys back or issues, expands or
## shrinks, and is restructured (never delisted) when its equity goes below 0.
## Money inside is 龙门币 at the fixed base rate; screens show the firm's own
## currency. Share prices live on MarketState.stocks.

const ROUND := 900
const DAY := 86400
const QUARTER_DAYS := 7
const KEEP_QUARTERS := 8
const KEEP_DAYS := 14
const UTIL_STEP := 0.1
const EXPAND_UTIL := 0.85
const SHRINK_UTIL := 0.5
const STREAK := 5
const FAIR_PE := {"cycle": 8.0, "slow": 11.0, "stable": 15.0, "fast": 22.0}
const TONE_GROWTH := {"cycle": -0.02, "slow": 0.05, "stable": 0.12, "fast": 0.3}
## ratios()' growth: the first quarter's EPS counts as at least this share of
## the latest, and the rate is held to −50%…+100%.
const GROWTH_BASE_FLOOR := 0.25
const GROWTH_MIN := -0.5
const GROWTH_MAX := 1.0
const PUBLIC_SHARE := 0.05
const SMALL_ROUNDS := 4

var firms := {}
var news_day := 0     # headlines in the last day (玫瑰报业)
var freight := 0.0    # 企鹅物流's carried fees since the last round
var volume := 0.0     # the market's traded value since the last round
var _round := -1
var _day := -1

func start(m: MarketState) -> void:
	firms.clear()
	m.stocks.clear()
	for id in FirmCatalog.ORDER:
		_add_firm(m, id, FirmCatalog.is_resident(id) or id in FirmCatalog.DEMOTED)
	_round = int(m.t / ROUND)
	_day = MarketState.day_key(m.t)

## v0.2 §3.3: a firm into the market — listed (a share book) or private.
func _add_firm(m: MarketState, id: String, listed: bool) -> void:
	var info := FirmCatalog.info(id)
	var ni_day := _start_ni_day(info)
	var shares := float(info.shares)
	var eps_year := maxf(ni_day, float(info.revenue) * 0.02) * FirmCatalog.YEAR_DAYS / shares
	var f := {"cash": float(info.revenue) * 30.0, "debt": float(info.capital) * 0.2, "capital": float(info.capital), "cap": float(info.revenue),
		"util": 0.8, "shares": shares, "base": eps_year * FirmCatalog.START_PE, "holders": {}, "today": _blank(), "days": [], "quarters": [],
		"retained": 0.0, "payout": float(info.payout), "hi": 0, "lo": 0, "boost": 1.0, "boost_until": 0, "up_q": 0, "cur": str(info.cur), "restructured": 0,
		"listed": listed, "st": 0, "issue_price": 0.0, "listed_at": 0, "private_until": 0}
	firms[id] = f
	_stock_up(id)
	if listed: _open_book(m, id, 1.0)

## A share book for a firm at index `i` (listing, or the start).
func _open_book(m: MarketState, id: String, i: float) -> void:
	var b := MarketState.Book.new()
	b.setup_stock(id)
	b.i = i
	b.mu = i
	b.wp = i
	b.w0 = m.t
	m.stocks[id] = b

func is_listed(id: String) -> bool:
	return bool(f_of(id).get("listed", false))

## The listed firms, residents first (FirmCatalog.ORDER).
func listed_ids() -> Array[String]:
	var out: Array[String] = []
	for id in FirmCatalog.ORDER:
		if is_listed(id): out.append(id)
	return out

## A firm's news only while it is listed (a private firm makes none).
func _fire(m: MarketState, ev: String, id: String) -> void:
	if is_listed(id): m.fire(ev, {"firm": id})

## 统一行情 v0.3 §2.1: a firm starts with its target stock of what it makes.
func _stock_up(id: String) -> void:
	var f: Dictionary = firms[id]
	if f.has("inv"): return
	var info := FirmCatalog.info(id)
	var inv := {}
	for cat in info.get("out", {}): inv[cat] = float(f.cap) * float(f.util) * float(info.out[cat]) * MarketLedgers.PRODUCER_DAYS
	f["inv"] = inv
	f["cost"] = {}

static func _start_ni_day(info: Dictionary) -> float:
	var rev := float(info.revenue) * 0.8
	return rev * (1.0 - float(info.input) - float(info.sga) - float(info.rd)) - float(info.capital) * float(info.get("depreciation", FirmCatalog.DEPRECIATION))

static func _blank() -> Dictionary:
	return {"rev": 0.0, "cogs": 0.0, "sga": 0.0, "rd": 0.0, "wages": 0.0, "dep": 0.0, "interest": 0.0, "ni": 0.0, "capex": 0.0, "div": 0.0, "buyback": 0.0, "issued": 0.0}

## 经济系统总策划案 v0.1 G3: the staff. Of the overheads (sga) and R&D, these
## shares are wages, paid on the firm's capacity, not its sales (rigid: a slump
## is a loss until the quarter's layoffs), at its region's wage level, to its
## region's households.
const WAGE_SGA := 0.6
const WAGE_RD := 0.5
## The firms that sell to the households (their demand follows the households' spending).
const HOUSEHOLD_SERVICES := ["rent", "hotel", "liquor", "food", "retail", "telecom", "film", "games", "detective"]
## Price competition: a cut sells this much more of a good (×cut) or a service (×cut).
const CUT_GOODS := 3.0
const CUT_SERVICE := 2.0
const CUT_RANGE := Vector2(-0.05, 0.10)
## A shortfall: borrow up to DEBT_CAP × capital, else (listed, solvent) issue, else default.
const DEBT_CAP := 1.5
const DEFAULT_WRITE := 0.5
const DEFAULT_CAP := 0.7
const DEFAULT_SHOCK := -0.5

static func wage_share(info: Dictionary) -> float:
	return float(info.get("sga", 0.0)) * WAGE_SGA + float(info.get("rd", 0.0)) * WAGE_RD

# --- Prices ---------------------------------------------------------------------------------

func f_of(id: String) -> Dictionary: return firms.get(id, {})

## 龙门币 a share at the index's base.
func base_lmd(id: String) -> float: return float(f_of(id).get("base", 1.0))

func share_price_lmd(id: String, m: MarketState = null) -> float:
	var b: MarketState.Book = (m.stocks.get(id) if m != null else null)
	return base_lmd(id) * (b.i if b != null else _index_cache.get(id, 1.0))

var _index_cache := {}

## A share's price in 龙门币 (用户 2026-11-26: 股值全换算为龙门币).
func price_from_index(id: String, i: float) -> float:
	_index_cache[id] = i
	return base_lmd(id) * i

func market_cap_lmd(id: String) -> float:
	var f := f_of(id)
	return base_lmd(id) * float(_index_cache.get(id, 1.0)) * float(f.get("shares", 1.0))

## Where its price is pulled: earnings at the class's fair multiple, never
## under half its book value a share (§3.2, the crowd's value side reads it too).
func fair_index(id: String) -> float:
	var f := f_of(id)
	if f.is_empty(): return 1.0
	# Worked out once at each round's start and kept with the firm (a save
	# loaded mid-round goes on with the same number).
	if int(f.get("fair_round", -1)) == _round: return float(f.fair_i)
	var r := cached_ratios(id)
	var e := _e
	# v0.6 第二期 §3.4 D: 1 ÷ (the policy rate + premium − growth); a rise cheapens it.
	var pe := MarketMonetary.pe_at(float(FAIR_PE.get(str(r.class_id), 15.0)), float(_rate_shift.get(str(f.get("cur", "lmd")), 0.0))) * (1.0 + 0.2 * e)
	var fair := maxf(float(r.eps_year) * pe, 0.5 * float(r.book_ps))
	if (f.quarters as Array).size() < 2: fair = lerpf(base_lmd(id), fair, 0.3)
	var v := clampf(fair / maxf(base_lmd(id), 0.01), 0.05, 20.0)
	f["fair_round"] = _round
	f["fair_i"] = v
	return v

var _e := 0.0
## v0.6 第二期: each currency's policy rate less its opening rate, at the round's start.
var _rate_shift := {}
var _shift_round := -1
var _fair_cache := {}
var _ratio_cache := {}

## ratios() at the round's price, worked out once a round (the AI reads it often).
func cached_ratios(id: String) -> Dictionary:
	var c: Array = _ratio_cache.get(id, [])
	if not c.is_empty() and int(c[0]) == _round: return c[1]
	var r := ratios(id, base_lmd(id) * float(_index_cache.get(id, 1.0)))
	_ratio_cache[id] = [_round, r]
	return r

# --- The round -------------------------------------------------------------------------------

func step(m: MarketState, dt: int) -> void:
	if firms.is_empty(): start(m)
	if not _pending_new.is_empty():
		for id in _pending_new: _add_firm(m, str(id), false)
		_pending_new = []
	_e = m.econ.drive() if m.econ != null else 0.0
	if int(m.t / ROUND) != _shift_round:
		_shift_round = int(m.t / ROUND)
		for c in Currencies.ORDER: _rate_shift[c] = m.policy_rate(c) - float(Currencies.info(c).get("rate", 0.02))
	for id in firms: _index_cache[id] = (m.stocks[id] as MarketState.Book).i if m.stocks.has(id) else 1.0
	_ratio_cache.clear()
	var day := MarketState.day_key(m.t)
	if day != _day:
		_day = day
		_day_close(m)
	# 资金闭环与帧数策划案 H5: the round's production two steps after the factions decide (online).
	var r := int((m.t - ROUND_OFFSET) / ROUND)
	if r == _round: return
	# The rounds since the last (a coarse step spans several; before, it made one).
	var rounds := clampi(r - _round, 1, 96) if _round >= 0 else 1
	_round = r
	news_day = 0
	for n in m.news:
		if int(n.t) > m.t - DAY: news_day += 1
	for id in firms:
		firms[id]["fair_round"] = -1
		fair_index(str(id))
	# v0.2 §8: the small firms book once an hour (SMALL_ROUNDS rounds at a time).
	_small_due += rounds
	var small := _small_due >= SMALL_ROUNDS
	for id in firms:
		if FirmCatalog.is_resident(str(id)): _produce(m, str(id), rounds)
		elif small: _produce(m, str(id), _small_due)
	if small: _small_due = 0
	freight = 0.0
	volume = 0.0

## Demand a day (龙门币 of revenue) now (§3.8.4).
func demand(m: MarketState, id: String) -> float:
	var info := FirmCatalog.info(id)
	var f := f_of(id)
	var base := float(info.revenue) * (m.econ.demand_mult() if m.econ != null else 1.0) * float(f.get("svc_k", 1.0))
	if int(f.boost_until) > m.t: base *= float(f.boost)
	match str(info.get("service", "")):
		"defense": base *= 1.0 + 0.3 * maxf(0.0, m.factor("war") if m.factors.has("war") else 0.0)
		"news": base *= 0.6 + 0.4 * clampf(news_day / 40.0, 0.0, 2.0)
		"rent": base *= _composite(m, "lungmen") * (1.0 - clampf((m.policy_rate("lmd") - 0.02) * 5.0, -0.3, 0.3))
		# 用户 2026-11-26 (运费计入物流企业的营收): the fares are booked as they
		# are paid (freight_income); the rest of the business is half its book.
		"freight_penguin", "freight": base *= FREIGHT_BASE
		"vehicles": base *= m.econ.demand_mult() if m.econ != null else 1.0
		"telecom", "liquor": pass
	# G3: the firms that serve the households follow their spending; a cut wins custom.
	if str(info.get("service", "")) in HOUSEHOLD_SERVICES and m.households != null: base *= m.households.demand_index(RegionCatalog.of_firm(id))
	if str(info.get("service", "")) != "": base *= 1.0 + CUT_SERVICE * float(f.get("cut", 0.0))
	# 资金闭环 H3: a service firm's custom is what its region paid it for what it
	# served (the week's ratio), not what it could serve.
	if (info.get("out", {}) as Dictionary).is_empty() and f.has("paid_ratio"): base *= clampf(float(f.paid_ratio), 0.1, 1.5)
	return base

## 运费 (用户 2026-11-26: 势力间、公司间和罗德岛的运费计入物流企业的营收).
const FREIGHT_BASE := 0.5
## A fare's margin; the rest is the fuel it burns, bought on the 燃料 line.
const FREIGHT_MARGIN := 0.4

static func carriers() -> Array:
	return FirmCatalog.ORDER.filter(func(id): return str(FirmCatalog.info(id).get("service", "")).begins_with("freight"))

## A fare paid to carrier `id`, 龙门币: revenue, its fuel, its profit and cash.
## `payer`: who paid the fare (资金闭环 H0): Rhodes at the terminal, the world
## for the regions' own trade (MarketTrade, flows between economies we keep as accounts).
func freight_income(m: MarketState, id: String, lmd: float, payer := "rhodes") -> void:
	var f := f_of(id)
	if f.is_empty() or lmd <= 0.0: return
	var fuel := lmd * (1.0 - FREIGHT_MARGIN)
	var t: Dictionary = f.today
	t.rev = float(t.rev) + lmd
	t.cogs = float(t.cogs) + fuel
	t.ni = float(t.ni) + lmd * FREIGHT_MARGIN
	t["freight"] = float(t.get("freight", 0.0)) + lmd
	# A firm's books are in 龙门币 (FirmCatalog); the fare was converted twice before.
	# v0.6 §3.1: all the fare reaches the world: the margin and the fuel it buys;
	# what it cannot buy this round stays with the firm.
	var bought := 0.0
	if m.actors != null and m.lines.has("fuel"):
		var market := MarketActors.best_seller(m, "", "fuel")
		if not market.is_empty(): bought = m.actors.place(m, market, fuel / maxf(m.index(market), 0.05), "firm:" + id) * m.index(market)
	f.cash = float(f.cash) + lmd - bought
	if payer == "world": m.clearing.world_pays(m, RegionCatalog.of_firm(id) if not RegionCatalog.of_firm(id).is_empty() else MarketClearing.TERRA, lmd)
	elif payer == "rhodes": RhodesLedger.boundary(m, lmd)
	else: MoneyAudit.note(m, payer, lmd)
	if id == "penguin": freight += lmd

## Freight between two regions shared among the carriers by capacity, those
## based at either end counting twice; what each got, by its region.
func carry_trade(m: MarketState, from: String, to: String, lmd: float) -> Dictionary:
	var got := {}
	if lmd <= 0.0: return got
	var weights := {}
	var total := 0.0
	for id in carriers():
		var f := f_of(id)
		if f.is_empty(): continue
		var r := RegionCatalog.of_firm(id)
		var w := float(f.cap) * (2.0 if r == from or r == to else 1.0)
		weights[id] = w
		total += w
	if total <= 0.0: return got
	for id in weights:
		var share := lmd * float(weights[id]) / total
		freight_income(m, str(id), share, "world")
		var r := RegionCatalog.of_firm(str(id))
		got[r] = float(got.get(r, 0.0)) + share
	return got

## 统一行情 v0.3 §2.1: a plan's sale of its stock is the firm's revenue.
## 资金闭环 H3 §7: the overheads that are not pay — half bought from the region's
## services, half rent and fees to its 富裕 households.
func _overheads(m: MarketState, region: String, lmd: float) -> void:
	if lmd <= 0.0: return
	if not m.households.state.has(region):
		m.clearing.world_pays(m, MarketClearing.TERRA, -lmd, "overheads")
		return
	m.clearing.spend_services(region, lmd * 0.5)
	var hh: Dictionary = m.households.state[region]
	hh.cash.rich = float(hh.cash.rich) + lmd * 0.5
	hh["capital_in"] = float(hh.get("capital_in", 0.0)) + lmd * 0.5
	hh["capital_all"] = float(hh.get("capital_all", 0.0)) + lmd * 0.5

## A service firm paid `lmd` for what it served (MarketClearing.pay_services):
## its revenue, the overheads on it.
func book_service(m: MarketState, id: String, lmd: float) -> void:
	var f := f_of(id)
	if f.is_empty() or lmd <= 0.0: return
	var info := FirmCatalog.info(id)
	var sga := lmd * float(info.sga) * (1.0 - WAGE_SGA)
	var rd := lmd * float(info.rd) * (1.0 - WAGE_RD)
	f.cash = float(f.cash) + lmd - sga - rd
	f.today.rev = float(f.today.rev) + lmd
	# What it was paid against what it served (a week's ease): its custom (demand).
	var served := float(f.get("served_day", 0.0))
	if served > 0.0: f["paid_ratio"] = float(f.get("paid_ratio", 1.0)) * (6.0 / 7.0) + (lmd / served) / 7.0
	f.today.sga = float(f.today.sga) + sga
	f.today.rd = float(f.today.rd) + rd
	f.today.ni = float(f.today.ni) + lmd - sga - rd
	_overheads(m, RegionCatalog.of_firm(id), sga + rd)

func book_sale(id: String, lmd: float) -> void:
	var f := f_of(id)
	if f.is_empty(): return
	f.today.rev = float(f.today.rev) + lmd
	f.today.ni = float(f.today.ni) + lmd

static func _composite(m: MarketState, faction: String) -> float:
	var t := 0.0
	var n := 0
	for b: MarketState.Book in m.books.values():
		if b.faction == faction and not b.thin:
			t += b.i
			n += 1
	return t / maxf(1.0, n) if n > 0 else 1.0

## The mean index of the books trading these categories.
static func _cat_index(m: MarketState, cats: Dictionary) -> float:
	if cats.is_empty(): return 1.0
	var total := 0.0
	var w := 0.0
	for cat in cats:
		if not m.lines.has(cat): continue
		total += float(cats[cat]) * m.index(str(cat))
		w += float(cats[cat])
	return total / w if w > 0.0 else 1.0

func _produce(m: MarketState, id: String, rounds := 1) -> void:
	var info := FirmCatalog.info(id)
	var f := f_of(id)
	var frac := float(ROUND) * rounds / DAY
	var units := float(f.cap) * float(f.util) * frac
	var out_cats: Dictionary = info.out
	var in_cats: Dictionary = info.get("in", {})
	var cogs := units * float(info.input) * _cat_index(m, in_cats)
	# Inputs bought and output sold as flow on the books. 资金闭环 H1: what the
	# books could not take this round (past the order cap) it imports, at the same price.
	var region := RegionCatalog.of_firm(id)
	# Its local price catches up with a move of its currency (MarketMoney.LQ_HALF).
	if f.has("lq") and float(f.lq) != 1.0: f.lq = 1.0 + (float(f.lq) - 1.0) * pow(0.5, float(ROUND) * rounds / MarketMoney.LQ_HALF)
	# A firm with no packs to buy buys its supplies from the region's services.
	if in_cats.is_empty():
		if m.households.state.has(region): m.clearing.spend_services(region, cogs)
		else: m.clearing.world_pays(m, MarketClearing.TERRA, -cogs, "supplies")
	if not in_cats.is_empty():
		cogs = 0.0
		for cat in in_cats:
			var want := units * float(info.input) * float(in_cats[cat])
			var market := MarketActors.best_seller(m, "", str(cat))
			var price := m.index(market) if not market.is_empty() else m.index(str(cat))
			var done := m.actors.place(m, market, want, "firm:" + id) if not market.is_empty() else 0.0
			cogs += want * price
			if want > done: m.clearing.world_goods(m, region if not region.is_empty() else MarketClearing.TERRA, str(cat), -(want - done), price, "imports")
	# 统一行情 v0.3 §2.1: what it makes goes into its stock first; it sells
	# what is over its target unless a plan holds it back (B4 / B7). What it
	# sells is the revenue; a firm with nothing to sell books what it serves.
	var rev := 0.0
	var pid := "c:" + id
	for cat in out_cats:
		var made := units * float(out_cats[cat]) * MarketLedgers.pm(m, pid, str(cat))
		MarketLedgers.add_inv(m, pid, str(cat), made, m.index(str(cat)) * MarketLedgers.OWN_COST)
		if MarketLedgers.held(m, pid, str(cat)): continue
		var extra := MarketLedgers.inv(m, pid, str(cat)) - MarketLedgers.target(m, pid, str(cat))
		if extra <= 0.0: continue
		var market := MarketActors.best_buyer(m, "", str(cat))
		if market.is_empty(): continue
		# G3: a price cut sells more of what it has.
		var cut := float(f.get("cut", 0.0))
		# 地区本币计价 v0.2（用户 2026-11-27：做，所有企业）: its price is in its own
		# currency (`lq`, like a faction's book): a weaker currency, cheaper abroad
		# and more of it bought there; a stronger one, dearer and less.
		var lq := float(f.get("lq", 1.0))
		var sell := minf(MarketLedgers.inv(m, pid, str(cat)), extra * (1.0 + CUT_GOODS * maxf(cut, 0.0)))
		if lq > 1.0: sell /= pow(lq, EXPORT_ELASTIC)
		var done := m.actors.place(m, market, -sell, "firm:" + id, false, (1.0 - cut) * lq)
		MarketLedgers.add_inv(m, pid, str(cat), done, m.index(market))
		rev += -done * m.index(market) * (1.0 - cut) * lq
		if lq < 1.0:
			# Abroad takes the more its cheapness wins (paid in 龙门币).
			var more := minf(MarketLedgers.inv(m, pid, str(cat)), -done * (pow(1.0 / lq, EXPORT_ELASTIC) - 1.0))
			if more > 0.0:
				var price := m.index(market) * (1.0 - cut) * lq
				MarketLedgers.add_inv(m, pid, str(cat), -more, price)
				rev += more * price
				m.clearing.world_goods(m, region if not region.is_empty() else MarketClearing.TERRA, str(cat), more, price, "firm_exports")
	# 资金闭环 H3: a service firm is paid out of what its region spent on services
	# (MarketClearing.pay_services, at the region's day), for what it served now.
	if out_cats.is_empty():
		f["served"] = float(f.get("served", 0.0)) + units * _cat_index(m, out_cats) * (1.0 - float(f.get("cut", 0.0)))
	# G3: the staff on the capacity, at the region's wage level; the rest of the overheads on the sales.
	# 地区本币计价 v0.2: the staff are paid in the firm's currency (a local price):
	# worth more or less 龙门币 as the currency moves.
	var wages := float(f.cap) * frac * wage_share(info) * (m.households.wage_index(region) if m.households != null else 1.0) * MarketMoney.q(m, str(f.cur))
	var sga := rev * float(info.sga) * (1.0 - WAGE_SGA)
	var rd := rev * float(info.rd) * (1.0 - WAGE_RD)
	if m.regions != null and m.regions.state.has(region):
		var rt: Dictionary = m.regions.state[region].today
		rt["firm_wages"] = float(rt.get("firm_wages", 0.0)) + wages
	var dep := float(f.capital) * float(info.get("depreciation", FirmCatalog.DEPRECIATION)) * frac
	var rate := m.credit.debt_rate(m, CreditPool.home_of_firm(str(f.cur)), float(f.debt), float(f.get("debt_lmd", 0.0))) if m.credit != null else 0.001
	# G4: its grade's spread on top.
	rate += float(f.get("spread", MarketRatings.FIRM_BASE)) / FirmCatalog.YEAR_DAYS
	var interest := float(f.debt) * rate * frac
	var ni := rev - cogs - sga - rd - wages - dep - interest
	var t: Dictionary = f.today
	t.rev = float(t.rev) + rev
	t.cogs = float(t.cogs) + cogs
	t.sga = float(t.sga) + sga
	t.rd = float(t.rd) + rd
	t["wages"] = float(t.get("wages", 0.0)) + wages
	t.dep = float(t.dep) + dep
	t.interest = float(t.interest) + interest
	t.ni = float(t.ni) + ni
	f.cash = float(f.cash) + rev - cogs - sga - rd - wages - interest
	_overheads(m, region, sga + rd)
	m.clearing.pay_interest(CreditPool.home_of_firm(str(f.cur)), interest)
	# v0.6 §3.1: a firm with no region pays its staff abroad (was lost).
	if not (m.regions != null and m.regions.state.has(region)): m.clearing.world_pays(m, MarketClearing.TERRA, -wages, "firm_wages")

# --- The day and the quarter -----------------------------------------------------------------

func _day_close(m: MarketState) -> void:
	for id in firms:
		var f: Dictionary = firms[id]
		var info := FirmCatalog.info(id)
		# Use toward demand, at most 10% a day.
		var want := clampf(demand(m, str(id)) / maxf(float(f.cap), 1.0), 0.0, 1.0)
		f.util = clampf(float(f.util) + clampf(want - float(f.util), -UTIL_STEP, UTIL_STEP), 0.05, 1.0)
		f.hi = int(f.hi) + 1 if float(f.util) > EXPAND_UTIL else 0
		f.lo = int(f.lo) + 1 if float(f.util) < SHRINK_UTIL else 0
		var home := CreditPool.home_of_firm(str(f.cur))
		var rate := m.credit.base_rate(m, home) * FirmCatalog.YEAR_DAYS if m.credit != null else 0.056
		var roi := _roi(str(id))
		# 资金闭环: no hands to hire while fewer than the usual are out of work in
		# its region (its staff cost follows the region's wage, so jobs it adds
		# never drew anyone in: 维多利亚 sat under its usual unemployment, wages up a
		# quarter at a time, for good).
		var region_r := RegionCatalog.of_firm(str(id))
		var hands := m.households.unemployment(region_r) >= m.households.natural(region_r) if m.households.state.has(region_r) else true
		if int(f.hi) >= STREAK and roi > rate and hands:
			# Expanding: cash first, then the pool, then new shares (credit tight).
			var cost := float(f.capital) * 0.1
			# 资金闭环 H3: the money raised is spent — half the builders' pay, half 建材 on the books.
			if float(f.cash) >= cost: pass
			elif m.credit != null and m.credit.tightness(home) < 1.0 and not m.credit.lender(cost, home).is_empty():
				# 货币与资金流修订案 v0.2 F3: its own currency's pool, else 龙门币's.
				# (v0.6 第二期: a firm's amounts are 龙门币 already; no second conversion.)
				var from := m.credit.lender(cost, home)
				f.debt = float(f.debt) + cost
				if from != home: f.debt_lmd = float(f.get("debt_lmd", 0.0)) + cost
				m.credit.borrowed(cost, from)
				f.cash = float(f.cash) + cost
				MoneyAudit.note(m, "credit", cost, str(f.cur))
			else: _issue(m, str(id), cost)
			_spend_capex(m, str(id), cost)
			f.capital = float(f.capital) + cost
			f.cap = float(f.cap) * 1.1
			f.today.capex = float(f.today.capex) + cost
			f.hi = 0
		elif int(f.lo) >= STREAK:
			f.cap = float(f.cap) * 0.92
			f.capital = float(f.capital) * 0.95
			f.lo = 0
		# Buy back when flush and cheap; issue when short of cash.
		var price := share_price_lmd(str(id), m)
		var costs_day := float(info.revenue) * (float(info.input) + float(info.sga) + float(info.rd))
		if is_listed(str(id)) and float(f.cash) > costs_day * 60.0 and price < base_lmd(str(id)) * fair_index(str(id)) * 0.9:
			var spend := float(f.cash) * 0.02
			var n := spend / maxf(price, 0.01)
			f.cash = float(f.cash) - spend
			f.shares = maxf(float(f.shares) * 0.5, float(f.shares) - n)
			f.today.buyback = float(f.today.buyback) + spend
			_place_share(m, str(id), n * base_lmd(str(id)), "firm:" + str(id))
			if m.rng.randf() < 0.3: _fire(m, "AE3", str(id))
		elif float(f.cash) < 0.0:
			_shortfall(m, str(id), -float(f.cash) + costs_day * 10.0)
		f.retained = float(f.retained) + float(f.today.ni)
		f.days.append(f.today)
		if f.days.size() > KEEP_DAYS: f.days = f.days.slice(f.days.size() - KEEP_DAYS)
		f.today = _blank()
		if _day % QUARTER_DAYS == 0: _close_quarter(m, str(id))
		# §3.8.4 困境: equity below zero — a resident is restructured and stays
		# listed; a private small firm restarts smaller (v0.2 Q19); a listed small
		# one is left to the quarter's *ST and delisting checks.
		if equity(str(id)) < 0.0:
			if FirmCatalog.is_resident(str(id)): _restructure(m, str(id))
			elif not is_listed(str(id)): _restart_private(m, str(id))
	_check_splits(m)
	_tick_ipos(m)
	if _day % QUARTER_DAYS == 0:
		_quarter_listings(m)
		_quarter_finance(m)
	_tick_tenders(m)
	_research_note(m)


# --- 经济系统总策划案 v0.1 G4: grades, stakes, tender offers ----------------------------------

## A stake: flush firms buy STAKE_SPEND of their cash a quarter into a listed
## firm of their region or one they buy from; no holder past STAKE_CAP of a
## resident (49%, as Rhodes), none circular past STAKE_CIRCULAR.
const STAKE_CASH_DAYS := 90.0
const STAKE_SPEND := 0.03
const STAKE_CAP := 0.49
const STAKE_CIRCULAR := 0.10
## Tender offers: a resident with cash past TENDER_CASH × the target's value
## bids TENDER_PREMIUM over the price, at TENDER_ODDS a quarter; 3 days to
## accept; 90% takes it private, 50% buys what was tendered, less fails.
const TENDER_CASH := 1.5
const TENDER_ODDS := 0.15
const TENDER_PREMIUM := Vector2(0.2, 0.4)
const TENDER_DAYS := 3
const TENDER_TAKE := 0.9
const TENDER_MIN := 0.5

## What a firm's stakes are worth (listed at their price, private at book).
func stakes_value(id: String) -> float:
	var v := 0.0
	for t in f_of(id).get("stakes", {}):
		var tf := f_of(str(t))
		if tf.is_empty(): continue
		var per := share_price_lmd(str(t)) if is_listed(str(t)) else (float(tf.capital) + float(tf.cash) - float(tf.debt)) / maxf(float(tf.shares), 1.0)
		v += float(f_of(id).stakes[t]) * maxf(per, 0.0)
	return v

func _quarter_finance(m: MarketState) -> void:
	for id in firms:
		var f: Dictionary = firms[id]
		f["spread"] = MarketRatings.firm_spread(m, str(id))
		_stake(m, str(id))
	_bid(m)

func _stake(m: MarketState, id: String) -> void:
	var f := f_of(id)
	var info := FirmCatalog.info(id)
	var costs_day := float(info.revenue) * (float(info.input) + float(info.sga) + float(info.rd))
	if float(f.cash) < costs_day * STAKE_CASH_DAYS: return
	var region := str(info.region)
	var inputs: Dictionary = info.get("in", {})
	var best := ""
	var best_score := 0.0
	for t in listed_ids():
		if t == id or str(f.get("parent", "")) == t: continue
		var ti := FirmCatalog.info(t)
		var score := 0.0
		if str(ti.region) == region: score += 1.0
		for c in ti.get("out", {}):
			if inputs.has(c): score += 2.0
		if score <= 0.0: continue
		var tf := f_of(t)
		var mine := float(tf.holders.get("firm:" + id, 0.0)) / maxf(float(tf.shares), 1.0)
		if mine >= STAKE_CAP: continue
		var theirs := float(f.holders.get("firm:" + t, 0.0)) / maxf(float(f.shares), 1.0)
		if theirs > STAKE_CIRCULAR: continue
		score *= 1.0 + m.rng.randf() * 0.5
		if score > best_score:
			best_score = score
			best = t
	if best.is_empty(): return
	var spend := float(f.cash) * STAKE_SPEND
	var n := buy_shares(m, best, spend, "firm:" + id)
	if n <= 0.0: return
	f.cash = float(f.cash) - n * share_price_lmd(best, m)
	if not f.has("stakes"): f["stakes"] = {}
	f.stakes[best] = float(f.stakes.get(best, 0.0)) + n

## A resident with cash to spare bids for a listed small firm of its region or trade.
func _bid(m: MarketState) -> void:
	if not tenders.is_empty() or m.rng.randf() >= TENDER_ODDS: return
	var pairs: Array = []
	for b in FirmCatalog.ORDER:
		if not FirmCatalog.is_resident(b): continue
		var bf := f_of(b)
		var bi := FirmCatalog.info(b)
		for t in listed_ids():
			if FirmCatalog.is_resident(t) or t == b: continue
			var ti := FirmCatalog.info(t)
			var same := str(ti.region) == str(bi.region) or str(ti.get("service", "x")) == str(bi.get("service", "y"))
			for c in ti.get("out", {}):
				if (bi.get("out", {}) as Dictionary).has(c) or (bi.get("in", {}) as Dictionary).has(c): same = true
			if not same: continue
			if float(bf.cash) < market_cap_lmd(t) * TENDER_CASH: continue
			pairs.append([b, t])
	if pairs.is_empty(): return
	var pick: Array = pairs[m.rng.randi() % pairs.size()]
	var premium := m.rng.randf_range(TENDER_PREMIUM.x, TENDER_PREMIUM.y)
	var price := share_price_lmd(str(pick[1]), m) * (1.0 + premium)
	tenders.append({"firm": str(pick[1]), "bidder": str(pick[0]), "price": price, "premium": premium, "at": m.t, "until": m.t + TENDER_DAYS * DAY, "rhodes_in": false})
	m.post_news("%s 对 %s 发起要约收购，溢价 %d%%" % [FirmCatalog.name_of(str(pick[0])), FirmCatalog.name_of(str(pick[1])), roundi(premium * 100.0)], str(FirmCatalog.info(str(pick[1])).region), ["stock:" + str(pick[1])], {"stock:" + str(pick[1]): 1})

func _tick_tenders(m: MarketState) -> void:
	for e in tenders.duplicate():
		if m.t >= int(e.until): _settle_tender(m, e)

## The holders decide: the crowds by the premium (and luck), factions and firms
## past 25%, Rhodes by its card. Then private, partial, or failed.
func _settle_tender(m: MarketState, e: Dictionary) -> void:
	tenders.erase(e)
	var id := str(e.firm)
	var bidder := str(e.bidder)
	var f := f_of(id)
	var bf := f_of(bidder)
	if f.is_empty() or bf.is_empty() or not is_listed(id): return
	var shares := maxf(float(f.shares), 1.0)
	var premium := float(e.premium)
	var named := 0.0
	var accepted := 0.0
	for who in f.holders:
		var n := float(f.holders[who])
		named += n
		var w := str(who)
		if w == "rhodes": accepted += n if bool(e.get("rhodes_in", false)) else 0.0
		elif w == "firm:" + bidder: accepted += n
		elif premium >= 0.25: accepted += n
	var crowd := maxf(0.0, shares - named)
	var crowd_yes := clampf(0.45 + 1.5 * (premium - 0.2) + m.rng.randf_range(-0.15, 0.15), 0.0, 1.0)
	accepted += crowd * crowd_yes
	var share := accepted / shares
	var name_b := FirmCatalog.name_of(bidder)
	var name_t := FirmCatalog.name_of(id)
	var region := str(FirmCatalog.info(id).region)
	var price := float(e.price)
	if share >= TENDER_TAKE:
		# Private: everyone paid at the offer (the rest squeezed out), a subsidiary.
		bf.cash = float(bf.cash) - price * (shares - float(f.holders.get("firm:" + bidder, 0.0)))
		for who in f.holders:
			var w := str(who)
			var n := float(f.holders[who])
			if w.begins_with("faction:"):
				var a: Dictionary = m.actors.factions.get(w.substr(8), {})
				if not a.is_empty():
					a.cash = float(a.cash) + n * price
					(a.get("shares", {}) as Dictionary).erase(id)
			elif w.begins_with("firm:") and w != "firm:" + bidder:
				var h := f_of(w.substr(5))
				if not h.is_empty():
					h.cash = float(h.cash) + n * price
					(h.get("stakes", {}) as Dictionary).erase(id)
			else: _pay_fund(m, w, n * price)
		if m.rhodes != null: m.rhodes.on_delist(id, price)
		# 资金闭环 H1: Rhodes and the float are paid too, out of the bidder's cash.
		RhodesLedger.boundary(m, -float(f.holders.get("rhodes", 0.0)) * price)
		m.clearing.crowds_take(m, -crowd * price)
		f.holders = {"firm:" + bidder: shares}
		if not bf.has("stakes"): bf["stakes"] = {}
		bf.stakes[id] = shares
		f["parent"] = bidder
		f.listed = false
		f.st = 0
		f.private_until = m.t + PRIVATE_COOLDOWN
		m.stocks.erase(id)
		m.post_news("%s 完成对 %s 的收购并私有化" % [name_b, name_t], region)
	elif share >= TENDER_MIN:
		# Partial: what was tendered is bought; the rest stays listed.
		var bought := 0.0
		for who in f.holders.keys():
			var w := str(who)
			var n := float(f.holders[who])
			if w == "firm:" + bidder: continue
			var take := w == "rhodes" and bool(e.get("rhodes_in", false)) or (w != "rhodes" and premium >= 0.25)
			if not take: continue
			bought += n
			if w == "rhodes":
				if m.rhodes != null and m.rhodes.securities != null: m.rhodes.securities.on_tender(id, price)
				RhodesLedger.boundary(m, -n * price)
			elif w.begins_with("faction:"):
				var a: Dictionary = m.actors.factions.get(w.substr(8), {})
				if not a.is_empty():
					a.cash = float(a.cash) + n * price
					(a.get("shares", {}) as Dictionary).erase(id)
			elif w.begins_with("firm:"):
				var h := f_of(w.substr(5))
				if not h.is_empty():
					h.cash = float(h.cash) + n * price
					(h.get("stakes", {}) as Dictionary).erase(id)
			else: _pay_fund(m, w, n * price)
			f.holders.erase(who)
		bought += crowd * crowd_yes
		m.clearing.crowds_take(m, -crowd * crowd_yes * price)
		bf.cash = float(bf.cash) - price * bought
		f.holders["firm:" + bidder] = float(f.holders.get("firm:" + bidder, 0.0)) + bought
		if not bf.has("stakes"): bf["stakes"] = {}
		bf.stakes[id] = float(bf.stakes.get(id, 0.0)) + bought
		m.post_news("%s 要约收购 %s 部分成交，持股 %d%%" % [name_b, name_t, roundi(float(f.holders["firm:" + bidder]) / shares * 100.0)], region, ["stock:" + id], {})
	else:
		var b: MarketState.Book = m.stocks.get(id)
		if b != null: b.sh -= 0.1
		m.post_news("%s 对 %s 的要约收购失败" % [name_b, name_t], region, ["stock:" + id], {"stock:" + id: -1})

## §3.2 PRTS 研报: one line a trading day, from the numbers, no opinion.
func _research_note(m: MarketState) -> void:
	var with_q: Array = firms.keys().filter(func(id): return (firms[id].quarters as Array).size() >= 2)
	if with_q.is_empty(): return
	var id := str(with_q[_day % with_q.size()])
	var q: Array = firms[id].quarters
	var a := float(q[-2].eps)
	var b := float(q[-1].eps)
	# G5: only a quarter that moved (±RESEARCH_MOVE) is worth a note.
	if absf(b - a) < absf(a) * RESEARCH_MOVE: return
	var r := cached_ratios(id)
	var title := "%s 季报 EPS 环比 %+.0f%%，增长调整市盈率 %s" % [FirmCatalog.name_of(id), (b - a) / maxf(absf(a), 1e-6) * 100.0, ("%.1f" % float(r.peg)) if float(r.peg) < 99.0 else "—"]
	m.news.append({"t": m.t, "id": "PRTS研报", "kind": "announce", "title": title, "region": str(FirmCatalog.info(id).region), "cred": "", "status": "", "unread": true, "markets": [], "moves": {}, "picks": {"firm": id}})  # i18n: skip
	if m.news.size() > MarketState.NEWS_KEEP: m.news = m.news.slice(m.news.size() - MarketState.NEWS_KEEP)

const RESEARCH_MOVE := 0.15

## Capital spending (资金闭环 H3): out of its cash, half the builders' pay
## (the region's wage bill), half 建材 bought on the books (the rest imported).
func _spend_capex(m: MarketState, id: String, cost: float) -> void:
	var f := f_of(id)
	f.cash = float(f.cash) - cost
	var r := RegionCatalog.of_firm(id)
	# The builders' pay is a job done, not staff: to the 劳工 / 职员 households
	# directly (in the wage bill, a burst of it read as jobs for a week).
	if m.households.state.has(r):
		var cash: Dictionary = m.households.state[r].cash
		cash.labor = float(cash.labor) + cost * 0.5 * 0.6
		cash.clerk = float(cash.clerk) + cost * 0.5 * 0.4
	else: m.clearing.world_pays(m, MarketClearing.TERRA, -cost * 0.5, "capex_pay")
	var market := m.regions._book_for(m, r, "build") if m.regions != null and not r.is_empty() else MarketActors.best_seller(m, "", "build")
	var price := maxf(m.index(market), 0.05) if not market.is_empty() else 1.0
	var done := m.actors.place(m, market, cost * 0.5 / price, "firm:" + id) if not market.is_empty() and m.actors != null else 0.0
	m.clearing.world_goods(m, r if not r.is_empty() else MarketClearing.TERRA, "build", -(cost * 0.5 / price - done), price, "capex")

func _issue(m: MarketState, id: String, amount: float) -> void:
	var f := f_of(id)
	# A private firm borrows instead (no shares to sell).
	if not is_listed(id):
		f.debt = float(f.debt) + amount
		f.cash = float(f.cash) + amount
		MoneyAudit.note(m, "credit", amount, str(f.cur))
		return
	var price := maxf(share_price_lmd(id, m), 0.01)
	var n := amount / price
	f.shares = float(f.shares) + n
	f.cash = float(f.cash) + amount
	f.today.issued = float(f.today.issued) + amount
	_place_share(m, id, -n * base_lmd(id), "firm:" + id)
	_fire(m, "AE4", id)

## G3: short of cash — the pool first (up to DEBT_CAP × capital), then new
## shares (listed and solvent), else a default.
func _shortfall(m: MarketState, id: String, amount: float) -> void:
	var f := f_of(id)
	# 货币锚: its central-bank bills first.
	var bills := float(f.get("bills", 0.0))
	if bills > 0.0:
		MarketMoney.cash_in(m, f, str(f.cur))
		amount -= bills
		if amount <= 0.0: return
	# G4: its stakes in other firms go first.
	for t in (f.get("stakes", {}) as Dictionary).keys():
		if amount <= 0.0: return
		var n := float(f.stakes[t])
		var got := sell_shares(m, str(t), n, "firm:" + id)
		f.stakes.erase(t)
		f.cash = float(f.cash) + got
		amount -= got
	if amount <= 0.0: return
	var home := CreditPool.home_of_firm(str(f.cur))
	var lmd := amount
	if m.credit != null and float(f.debt) + amount <= float(f.capital) * DEBT_CAP and m.credit.tightness(home) < 1.5:
		var from := m.credit.lender(lmd, home)
		if not from.is_empty():
			f.debt = float(f.debt) + amount
			if from != home: f.debt_lmd = float(f.get("debt_lmd", 0.0)) + amount
			f.cash = float(f.cash) + amount
			MoneyAudit.note(m, "credit", amount, str(f.cur))
			m.credit.borrowed(lmd, from)
			return
	if is_listed(id) and equity(id) > 0.0 and share_price_lmd(id, m) >= SHARE_FLOOR:
		_issue(m, id, amount)
		return
	_default(m, id)

## A default: half the debt written off (the pool's loss), a third of the staff
## laid off, the shares crash; the holders of its bonds are paid at 60%
## (Securities); a resident is restructured, a private one restarts smaller.
func _default(m: MarketState, id: String) -> void:
	var f := f_of(id)
	var lost := float(f.debt) * DEFAULT_WRITE
	if m.credit != null: m.credit.loss(CreditPool.home_of_firm(str(f.cur)), lost)
	f.debt = float(f.debt) - lost
	if f.has("debt_lmd"): f.debt_lmd = float(f.debt_lmd) * (1.0 - DEFAULT_WRITE)
	f.cap = float(f.cap) * DEFAULT_CAP
	f.capital = float(f.capital) * DEFAULT_CAP
	# The lenders bear the overdraft and put up the fresh money (credit, registered).
	MoneyAudit.note(m, "credit", maxf(float(f.cash), 0.0) + float(f.capital) * 0.02 - float(f.cash), str(f.cur))
	f.cash = maxf(float(f.cash), 0.0) + float(f.capital) * 0.02
	f["defaulted"] = m.t
	var b: MarketState.Book = m.stocks.get(id)
	if b != null: b.sh += DEFAULT_SHOCK
	if is_listed(id): _fire(m, "AE8", id)
	elif equity(id) < 0.0: _restart_private(m, id)

func equity(id: String) -> float:
	var f := f_of(id)
	return float(f.capital) + float(f.cash) + float(f.get("bills", 0.0)) - float(f.debt) + stakes_value(id)

func _roi(id: String) -> float:
	var q: Array = f_of(id).quarters
	if q.is_empty(): return 0.1
	var ni := float(q[-1].ni) * FirmCatalog.YEAR_DAYS / QUARTER_DAYS
	return ni / maxf(float(f_of(id).capital), 1.0)

func _close_quarter(m: MarketState, id: String) -> void:
	var f := f_of(id)
	var days: Array = f.days
	if days.is_empty(): return
	var take := days.slice(maxi(0, days.size() - QUARTER_DAYS))
	var q := _blank()
	for d in take:
		for k in q: q[k] = float(q[k]) + float(d.get(k, 0.0))
	var info := FirmCatalog.info(id)
	# Dividends (§3.3) and the payout's moves (动作即事件).
	var prev: Array = f.quarters
	# 资金闭环 H4 §8.1: past EXCESS_DAYS of costs in cash, EXCESS_PAY of the excess
	# goes out too (a firm with no use for its cash hands it to its holders).
	var costs_day := float(info.revenue) * (float(info.input) + float(info.sga) + float(info.rd))
	var excess := maxf(0.0, float(f.cash) - costs_day * EXCESS_DAYS) * EXCESS_PAY
	if (float(q.ni) > 0.0 and float(f.payout) > 0.0) or excess > 0.0:
		var total := maxf(0.0, float(q.ni)) * float(f.payout) + excess
		q.div = total
		f.cash = float(f.cash) - total
		f.retained = float(f.retained) - total
		var per := total / maxf(float(f.shares), 1.0)
		_pay_holders(m, id, per)
	if not prev.is_empty():
		if float(q.ni) > float(prev[-1].ni) and float(prev[-1].ni) > 0.0: f.up_q = int(f.up_q) + 1
		else: f.up_q = 0
		if int(f.up_q) >= 3 and str(info.dividend) != "none":
			f.payout = minf(0.8, float(f.payout) + 0.05)
			f.up_q = 0
			_fire(m, "AE5", id)
		elif float(q.ni) < 0.0 and float(f.payout) > 0.05:
			f.payout = float(f.payout) * 0.5
			_fire(m, "AE7", id)
	# G3: idle capacity and cash to spare cut the price; a full house raises it; else back toward list.
	var cut := float(f.get("cut", 0.0))
	var costs_q := float(info.revenue) * QUARTER_DAYS * (float(info.input) + float(info.sga) + float(info.rd))
	if float(f.util) < 0.6 and float(f.cash) > costs_q: cut += 0.03
	elif float(f.util) > 0.9: cut -= 0.02
	else: cut -= signf(cut) * minf(absf(cut), 0.01)
	f["cut"] = clampf(cut, CUT_RANGE.x, CUT_RANGE.y)
	q["shares"] = float(f.shares)
	q["eps"] = float(q.ni) / maxf(float(f.shares), 1.0)
	q["cash"] = float(f.cash)
	q["debt"] = float(f.debt)
	q["capital"] = float(f.capital)
	q["equity"] = equity(id)
	q["retained"] = float(f.retained)
	q["cfo"] = float(q.ni) + float(q.dep)
	q["current_liab"] = float(f.debt) * 0.3 + (float(q.cogs) + float(q.sga)) / QUARTER_DAYS * 30.0
	q["day"] = _day
	prev.append(q)
	if prev.size() > KEEP_QUARTERS: f.quarters = prev.slice(prev.size() - KEEP_QUARTERS)
	if float(q.rev) > 0.0 and m.rng.randf() < 0.25: _fire(m, "AE9", id)

## Holders get their share: factions in cash, Rhodes through its account (§3.3).
func _pay_holders(m: MarketState, id: String, per_share: float) -> void:
	var f := f_of(id)
	# (A register that holds more than there are — an old save — is paid by its share of them.)
	var named_all := 0.0
	for who in f.holders: named_all += maxf(0.0, float(f.holders[who]))
	var scale := minf(1.0, float(f.shares) / maxf(named_all, 1e-9))
	for who in f.holders:
		var n := float(f.holders[who]) * scale
		if n <= 0.0: continue
		var w := str(who)
		if w.begins_with("faction:"):
			var a: Dictionary = m.actors.factions.get(w.substr(8), {})
			# Its region withholds a share (经济模型策划案 v0.2 §1.2); Rhodes pays none.
			if not a.is_empty():
				a.cash = float(a.cash) + n * per_share - (m.regions.withhold(id, n * per_share) if m.regions != null else 0.0)
		elif w.begins_with("firm:"):
			# G4 交叉持股: a firm holder takes its dividend, less the withholding.
			var h := f_of(w.substr(5))
			if not h.is_empty(): h.cash = float(h.cash) + n * per_share - (m.regions.withhold(id, n * per_share) if m.regions != null else 0.0)
		elif w.begins_with("fund:") and m.funds != null:
			# v0.6 第五期: a fund holds its shares on the register.
			m.funds.dividend(w.substr(5), n * per_share - (m.regions.withhold(id, n * per_share) if m.regions != null else 0.0))
	var due_rhodes := float(f.holders.get("rhodes", 0.0)) * per_share
	var paid_rhodes := 0.0
	if m.rhodes != null and m.rhodes.securities != null: paid_rhodes = m.rhodes.securities.on_dividend(id, per_share)
	# 资金闭环 §7.1: the float's dividend to the retail (富裕 70% / 职员 30%), Rhodes' to her.
	var named := 0.0
	for who in f.holders:
		if str(who) != "rhodes": named += float(f.holders[who])
	# v0.6: Rhodes in the books took what she was paid (a day's share, 时间缩放);
	# the rest of hers stays with the firm.
	if RhodesLedger.inside(m): f.cash = float(f.cash) + due_rhodes - paid_rhodes
	else: MoneyAudit.note(m, "rhodes", -due_rhodes)
	_retail_paid(m, id, maxf(0.0, float(f.shares) - named - float(f.holders.get("rhodes", 0.0))) * per_share)

## The retail of the firm's region paid `lmd` (a dividend, a tender, a buy-out):
## 富裕 70% / 职员 30% (§7.1), less the withholding its region keeps.
## v0.6 第五期 §3.7 B / F: abroad takes its share of the float (what it bought
## of it); the rest is the crowds', paid to the households of the countries that
## funded them (before, all to the firm's region).
func _retail_paid(m: MarketState, id: String, lmd: float) -> void:
	if lmd <= 0.0: return
	var tax := m.regions.withhold(id, lmd) if m.regions != null else 0.0
	var net := lmd - tax
	var f := f_of(id)
	var named := 0.0
	for who in f.get("holders", {}): named += float(f.holders[who])
	var float_n := maxf(float(f.shares) - named, 1e-9)
	var abroad_n := float(m.clearing.world_shares.get(id, 0.0)) / maxf(share_price_lmd(id, m), 0.01)
	var to_abroad := net * clampf(abroad_n / float_n, 0.0, 1.0)
	if to_abroad > 0.0: m.clearing.world_pays(m, MarketClearing.TERRA, -to_abroad, "float_abroad")
	var w := m.clearing.crowd_weights(m)
	if w.is_empty():
		m.clearing.world_pays(m, MarketClearing.TERRA, -(net - to_abroad))
		return
	for r in w:
		var x := (net - to_abroad) * float(w[r])
		var cash: Dictionary = m.households.state[r].cash
		for s in MarketClearing.RETAIL: cash[s] = float(cash[s]) + x * float(MarketClearing.RETAIL[s])
		var hh: Dictionary = m.households.state[r]
		hh["capital_in"] = float(hh.get("capital_in", 0.0)) + x * float(MarketClearing.RETAIL.rich)
		hh["capital_all"] = float(hh.get("capital_all", 0.0)) + x

func _restructure(m: MarketState, id: String) -> void:
	var f := f_of(id)
	if m.t - int(f.restructured) < 7 * DAY: return
	f.restructured = m.t
	f.shares = float(f.shares) * 1.5
	f.debt = float(f.debt) * 0.6
	if f.has("debt_lmd"): f.debt_lmd = float(f.debt_lmd) * 0.6
	MoneyAudit.note(m, "credit", maxf(float(f.cash), 0.0) + float(f.capital) * 0.05 - float(f.cash), str(f.cur))
	f.cash = maxf(float(f.cash), 0.0) + float(f.capital) * 0.05
	var b: MarketState.Book = m.stocks.get(id)
	if b != null: b.sh -= 0.35
	_fire(m, "AE8", id)

# --- Ratios (§3.2) ---------------------------------------------------------------------------

## Everything the share page and the strategies read, from the last quarters.
## Prices in 龙门币 a share.
func ratios(id: String, price_lmd: float) -> Dictionary:
	var f := f_of(id)
	var info := FirmCatalog.info(id)
	var q: Array = f.get("quarters", [])
	var shares := maxf(float(f.get("shares", 1.0)), 1.0)
	var out := {"pe": INF, "peg": INF, "dpeg": INF, "fcf_yield": 0.0, "net_cash": float(f.get("cash", 0.0)) - float(f.get("debt", 0.0)),
		"growth": float(TONE_GROWTH.get(str(info.get("tone", "stable")), 0.1)), "class_id": str(info.get("tone", "stable")), "eps_year": 0.0,
		"book_ps": equity(id) / shares, "yield": 0.0, "moat": [], "moat_count": 0}
	if q.is_empty():
		var ni_day := _start_ni_day(info)
		out.eps_year = ni_day * FirmCatalog.YEAR_DAYS / shares
	else:
		var eps_sum := 0.0
		var take := q.slice(maxi(0, q.size() - 4))
		for x in take: eps_sum += float(x.eps)
		out.eps_year = eps_sum / take.size() * FirmCatalog.YEAR_DAYS / QUARTER_DAYS
		if q.size() >= 2:
			var first := float(q[maxi(0, q.size() - 5)].eps)
			var last := float(q[-1].eps)
			var n := mini(q.size() - 1, 4)
			# A near-zero first quarter blew this up to +721656% (用户 2026-11-25:
			# 增长是不是 bug): the base is at least a quarter of the latest EPS,
			# and the rate stays within GROWTH_MIN…GROWTH_MAX.
			if first > 0.0 and last > 0.0: out.growth = clampf(pow(last / maxf(first, last * GROWTH_BASE_FLOOR), 3.0 / n) - 1.0, GROWTH_MIN, GROWTH_MAX)
			elif last < first: out.growth = -0.1
		var div_year := 0.0
		var cfo := 0.0
		var capex := 0.0
		for x in take:
			div_year += float(x.div)
			cfo += float(x.cfo)
			capex += float(x.capex)
		var scale := FirmCatalog.YEAR_DAYS / (QUARTER_DAYS * take.size())
		out.yield = div_year * scale / shares / maxf(price_lmd, 0.01)
		out.fcf_yield = (cfo - capex) * scale / maxf(price_lmd * shares, 1.0)
	var g := float(out.growth)
	out.class_id = "cycle" if g < 0.0 else ("slow" if g < 0.08 else ("stable" if g <= 0.2 else "fast"))
	if float(out.eps_year) > 0.0:
		out.pe = price_lmd / float(out.eps_year)
		if g > 0.0: out.peg = float(out.pe) / (g * 100.0)
		if g + float(out.yield) > 0.0: out.dpeg = float(out.pe) / ((g + float(out.yield)) * 100.0)
	out.moat = moat(id)
	out.moat_count = (out.moat as Array).filter(func(x): return bool(x[1])).size()
	return out

## §3.2 护城河 12 条: [name, passed, value] over the kept quarters.
func moat(id: String) -> Array:
	var f := f_of(id)
	var q: Array = f.get("quarters", [])
	var sum := _blank()
	for x in q:
		for k in sum: sum[k] = float(sum[k]) + float(x.get(k, 0.0))
	var rev := maxf(float(sum.rev), 1.0)
	var gross := float(sum.rev) - float(sum.cogs)
	var op := gross - float(sum.sga) - float(sum.rd) - float(sum.dep)
	var eps_up := q.size() >= 2
	var ret_up := q.size() >= 2
	for k in range(1, q.size()):
		if float(q[k].eps) < float(q[k - 1].eps): eps_up = false
		if float(q[k].retained) < float(q[k - 1].retained): ret_up = false
	var last: Dictionary = q[-1] if not q.is_empty() else {"cash": f.get("cash", 0.0), "current_liab": 1.0, "debt": f.get("debt", 0.0), "equity": equity(id)}
	var eq := maxf(float(last.get("equity", 1.0)), 1.0)
	var cfo := float(sum.ni) + float(sum.dep)
	return [
		["毛利率 ≥40%", gross / rev >= 0.4, gross / rev],
		["销售管理费率 ≤30%", float(sum.sga) / maxf(gross, 1.0) <= 0.3, float(sum.sga) / maxf(gross, 1.0)],
		["研发费率 ≤30%", float(sum.rd) / maxf(gross, 1.0) <= 0.3, float(sum.rd) / maxf(gross, 1.0)],
		["折旧率 ≤10%", float(sum.dep) / maxf(gross, 1.0) <= 0.1, float(sum.dep) / maxf(gross, 1.0)],
		["利息负担 ≤15%", float(sum.interest) / maxf(op, 1.0) <= 0.15 and op > 0.0, float(sum.interest) / maxf(op, 1.0)],
		["净利率 ≥20%", float(sum.ni) / rev >= 0.2, float(sum.ni) / rev],
		["EPS 连续增长", eps_up, 1.0 if eps_up else 0.0],
		["现金 > 短期负债", float(last.get("cash", 0.0)) > float(last.get("current_liab", 0.0)), float(last.get("cash", 0.0)) / maxf(float(last.get("current_liab", 1.0)), 1.0)],
		["调整后负债权益比 <0.8", float(last.get("debt", 0.0)) / eq < 0.8, float(last.get("debt", 0.0)) / eq],
		["无优先股", true, 0.0],
		["留存收益持续增长", ret_up, 1.0 if ret_up else 0.0],
		["资本开支率 <25%", float(sum.capex) / maxf(cfo, 1.0) < 0.25, float(sum.capex) / maxf(cfo, 1.0)],
	]

## Mean earnings growth across the firms (the cycle's firm part, §3.6).
func profit_growth() -> float:
	if firms.is_empty(): return 0.0
	var t := 0.0
	for id in firms:
		var q: Array = firms[id].quarters
		if q.size() < 2: continue
		var a := float(q[-2].ni)
		var b := float(q[-1].ni)
		t += clampf((b - a) / maxf(absf(a), 1.0), -1.0, 1.0)
	return t / firms.size()

# --- Shares -----------------------------------------------------------------------------------

## A faction picks what to buy: 卡西米尔's own firms first, else the strongest moat for the price.
func pick_for(faction: String, m: MarketState) -> String:
	var best := ""
	var score := -INF
	var home := str(FactionAICatalog.info(faction).get("investor", ""))
	for id in listed_ids():
		var r := cached_ratios(str(id))
		var s := float(r.moat_count) - minf(float(r.pe), 60.0) / 20.0
		if not home.is_empty() and FirmCatalog.currency(str(id)) == home: s += 4.0
		if s > score:
			score = s
			best = str(id)
	return best

## v0.6 第五期: the float never goes under MIN_FLOAT of the shares (the
## registered holders could hold more than there are: a fund buying week after
## week did, and was paid dividends on shares that did not exist — 压测: the
## money ×10,000 in two years).
const MIN_FLOAT := 0.2

## The shares still to be had on the float (past MIN_FLOAT).
func float_room(id: String) -> float:
	var f := f_of(id)
	if f.is_empty(): return 0.0
	var named := 0.0
	for who in f.get("holders", {}): named += maxf(0.0, float(f.holders[who]))
	return maxf(0.0, float(f.shares) * (1.0 - MIN_FLOAT) - named)

## Buys up to `spend_lmd` of `id` for `who` (no more than the float has);
## returns the shares (orders move the book over the round). The caller pays
## what they cost: the shares × share_price_lmd.
func buy_shares(m: MarketState, id: String, spend_lmd: float, who: String) -> float:
	var f := f_of(id)
	if f.is_empty() or spend_lmd <= 0.0: return 0.0
	var n := minf(spend_lmd / maxf(share_price_lmd(id, m), 0.01), float_room(id))
	if n <= 0.0: return 0.0
	f.holders[who] = float(f.holders.get(who, 0.0)) + n
	_place_share(m, id, n * base_lmd(id), who)
	return n

## Sells `n` shares for `who`; returns the 龙门币 at today's price.
func sell_shares(m: MarketState, id: String, n: float, who: String) -> float:
	var f := f_of(id)
	if f.is_empty() or n <= 0.0: return 0.0
	n = minf(n, float(f.holders.get(who, 0.0)))
	if n <= 0.0: return 0.0
	f.holders[who] = float(f.holders[who]) - n
	if float(f.holders[who]) <= 0.0001: f.holders.erase(who)
	_place_share(m, id, -n * base_lmd(id), who)
	return n * share_price_lmd(id, m)

## A share order booked in full by the caller: the book takes what it can this
## round (the price impact); the retail are paid for all of it (资金闭环 H1).
func _place_share(m: MarketState, id: String, lmd: float, who: String) -> void:
	var done := m.actors.place(m, id, lmd, who, true)
	if absf(lmd - done) > 1e-6:
		if who.begins_with("rhodes"): RhodesLedger.boundary(m, (lmd - done) * ((m.stocks[id] as MarketState.Book).i if m.stocks.has(id) else 1.0), who)
		m.clearing._settle_share(m, id, lmd - done, who)

## MarketClearing._service_history: region `r`'s service firms sized by `k`
## (capacity, capital, demand); their share's base price by the profit
## expected at that size (the catalog's margin on its revenue × k), the book
## index kept (so the price moves by the base once, in the news).
func size_services(m: MarketState, r: String, k: float) -> void:
	for id in firms:
		var info := FirmCatalog.info(str(id))
		if RegionCatalog.of_firm(str(id)) != r or not (info.get("out", {}) as Dictionary).is_empty(): continue
		var f: Dictionary = firms[id]
		f["svc_k"] = float(f.get("svc_k", 1.0)) * k
		f.cap = float(f.cap) * k
		f.capital = float(f.capital) * k
		# The debt sized with it: what it borrowed past (1 − k) is paid back out of its cash.
		var repay := minf(maxf(0.0, float(f.cash)), float(f.debt) * (1.0 - k))
		if repay > 0.0:
			var lmd_part := minf(repay, float(f.get("debt_lmd", 0.0)))
			f.cash = float(f.cash) - repay
			f.debt = float(f.debt) - repay
			if lmd_part > 0.0: f.debt_lmd = float(f.debt_lmd) - lmd_part
			if m.credit != null:
				m.credit.repaid(lmd_part, CreditPool.LMD)
				m.credit.repaid(repay - lmd_part, CreditPool.home_of_firm(str(f.cur)))
			MoneyAudit.note(m, "credit", -repay, str(f.cur))
		var shares := maxf(float(f.get("shares", 1.0)), 1.0)
		var eps_year := _start_ni_day(info) * float(f.svc_k) * FirmCatalog.YEAR_DAYS / shares
		f.base = maxf(eps_year * FirmCatalog.START_PE, equity(str(id)) / shares * 0.5)
		f["fair_round"] = -1

func holding(id: String, who: String) -> float:
	return float(f_of(id).get("holders", {}).get(who, 0.0))

## §3.8.10 主要持有人: who holds what share — the factions, other firms and
## Rhodes; the crowds (价值型 / 趋势型 / 做市型 / 噪声型, the retail) are not
## shown (用户 2026-11-24: 主要持有人只显示势力和其他公司、散户不显示).
func holders(_m: MarketState, id: String) -> Array:
	var f := f_of(id)
	var total := maxf(float(f.get("shares", 1.0)), 1.0)
	var out: Array = []
	for who in f.get("holders", {}):
		var n := float(f.holders[who])
		var w := str(who)
		var name := w
		if w.begins_with("faction:"): name = FactionCatalog.name_of(w.substr(8))
		elif w.begins_with("firm:"): name = FirmCatalog.name_of(w.substr(5))
		elif FirmCatalog.ORDER.has(w): name = FirmCatalog.name_of(w)
		elif w == "rhodes": name = "罗德岛"
		# 2026-12-01: a fund holds its shares on the register (v0.6 第五期), not the retail.
		elif w.begins_with("fund:") and _m != null and _m.funds != null and _m.funds.funds.has(w.substr(5)): name = _m.funds.name_of(w.substr(5))
		else: continue
		out.append([name, n / total])
	out.sort_custom(func(a, b): return float(a[1]) > float(b[1]))
	return out

## §3.8.8 layer 2: Rhodes' holdings past 5%, in 龙门币 (public).
func public_holders() -> Dictionary:
	var out := {}
	for id in firms:
		var n := holding(str(id), "rhodes")
		if n / maxf(float(firms[id].shares), 1.0) >= PUBLIC_SHARE: out[id] = n * share_price_lmd(str(id))
	return out

# --- News ------------------------------------------------------------------------------------

## The firm events (运营策划案 §3.4): orders lift demand for a while; bad news cuts the price.
func on_event(m: MarketState, id: String, picks: Dictionary) -> void:
	var firm := str(picks.get("firm", ""))
	var f := f_of(firm)
	if f.is_empty(): return
	var b: MarketState.Book = m.stocks.get(firm)
	match id:
		"FE1", "FE3":
			f.boost = 1.5
			f.boost_until = m.t + 5 * DAY
			if b != null: b.sh += 0.08
		"FE2":
			f.boost = 0.7
			f.boost_until = m.t + 3 * DAY
			if b != null: b.sh -= 0.1
		"FE4":
			f.boost = 0.6
			f.boost_until = m.t + 4 * DAY
			if b != null: b.sh -= 0.15
		"FE5", "FE6":
			f.cap = float(f.cap) * 1.08
			if b != null: b.sh += 0.12

# --- Listing, delisting, splits (势力与企业经济模型策划案 v0.2 §3.4–§3.6) ------------

## Announced listings: {firm, at (listing time), price (龙门币 a share), new (shares), rhodes (龙门币 subscribed)}.
var ipos: Array = []
## v0.2 §5.3 tender offers (E3); the firms page shows them.
var tenders: Array = []

const IPO_DAYS := 3
const IPO_SHARE := 0.25
const IPO_PE_CUT := 0.8
const IPO_REV_SHARE := 0.5     # a quarter's revenue against the catalog's 7 days
const IPO_DEBT_MAX := 0.6
const IPO_STABILITY := 40.0
const IPO_MIN_PRICE := 10.0
const DELIST_REV_SHARE := 0.25
const DELIST_PRICE_SHARE := 0.2
const DELIST_LOW_DAYS := 10
const LIQUIDATION := 0.8
const PRIVATE_COOLDOWN := 4 * QUARTER_DAYS * DAY
## §3.6 (用户 2026-11-25): a share worth under 1 龙门币 must be consolidated;
## over SPLIT_ABOVE it is split; a dear firm with a use for money issues.
const SHARE_FLOOR := 1.0
const CONSOLIDATED_AT := 10.0
const SPLIT_ABOVE := 20000.0
const DEAR_PE := 1.5
const ROUND_OFFSET := 32
## 地区本币计价: how much more (less) abroad buys of a firm's goods as its currency makes them cheaper (dearer).
const EXPORT_ELASTIC := 1.0
## The small firms' rounds waiting for their hourly booking.
var _small_due := 0
## 资金闭环 H4 §8.1: cash past EXCESS_DAYS of costs pays EXCESS_PAY of the excess out a quarter.
const EXCESS_DAYS := 120.0
const EXCESS_PAY := 0.25
## 资金闭环 H4: a dear issue only below this many days of costs in cash, up to it.
const DEAR_CASH_DAYS := 60.0

func listed_small() -> int:
	var n := 0
	for id in firms:
		if is_listed(str(id)) and not FirmCatalog.is_resident(str(id)): n += 1
	return n

func ipo_of(id: String) -> Dictionary:
	for e in ipos:
		if str(e.firm) == id: return e
	return {}

## A private small firm whose cash ran out: half its capacity, its debt gone,
## four quarters before it may list (v0.2 Q19).
func _restart_private(m: MarketState, id: String) -> void:
	var f := f_of(id)
	f.cap = float(f.cap) * 0.5
	f.capital = float(f.capital) * 0.5
	f.debt = 0.0
	f.debt_lmd = 0.0
	# New owners' money from abroad.
	m.clearing.world_pays(m, MarketClearing.TERRA, maxf(float(f.cash), 0.0) + float(FirmCatalog.info(id).revenue) * 10.0 - float(f.cash))
	f.cash = maxf(float(f.cash), 0.0) + float(FirmCatalog.info(id).revenue) * 10.0
	f.private_until = m.t + PRIVATE_COOLDOWN

func _quarter_rev(id: String, k: int) -> float:
	var q: Array = f_of(id).quarters
	return float(q[q.size() - 1 - k].rev) if q.size() > k else 0.0

func _quarter_ni(id: String, k: int) -> float:
	var q: Array = f_of(id).quarters
	return float(q[q.size() - 1 - k].ni) if q.size() > k else 0.0

## v0.2 §3.4: the five checks; "" when it may list.
func ipo_refusal(m: MarketState, id: String) -> String:
	var f := f_of(id)
	if f.is_empty() or is_listed(id) or FirmCatalog.is_resident(id) or not ipo_of(id).is_empty(): return "无效"
	if m.t < int(f.get("private_until", 0)): return "冷却"
	var need := float(FirmCatalog.info(id).revenue) * QUARTER_DAYS * IPO_REV_SHARE
	if (f.quarters as Array).size() < 4: return "营收"
	for k in range(4):
		if _quarter_rev(id, k) < need: return "营收"
	if _quarter_ni(id, 0) <= 0.0 or _quarter_ni(id, 1) <= 0.0: return "盈利"
	if float(f.debt) / maxf(float(f.capital) + maxf(float(f.cash), 0.0), 1.0) >= IPO_DEBT_MAX: return "负债"
	if m.regions != null and m.regions.stability(RegionCatalog.of_firm(id)) < IPO_STABILITY: return "稳定度"
	if listed_small() + ipos.size() >= FirmCatalog.SMALL_LISTED_MAX: return "名额"
	return ""

## The quarter's turn: at most one listing announced, then *ST and delisting,
## splits of the dear and issues by the overvalued.
func _quarter_listings(m: MarketState) -> void:
	var best := ""
	var best_ni := -INF
	for id in FirmCatalog.ORDER:
		if not ipo_refusal(m, id).is_empty(): continue
		if _quarter_ni(id, 0) > best_ni:
			best_ni = _quarter_ni(id, 0)
			best = id
	if not best.is_empty(): announce_ipo(m, best)
	for id in listed_ids():
		if FirmCatalog.is_resident(id): continue
		_check_st(m, id)
	for id in listed_ids():
		var price := share_price_lmd(id, m)
		if price > SPLIT_ABOVE: apply_ratio(m, id, 10.0 if price < SPLIT_ABOVE * 5.0 else 100.0)
		_dear_issue(m, id)

## The listing on the calendar: 25% new shares at the sector's P/E × 0.8.
func announce_ipo(m: MarketState, id: String) -> void:
	var f := f_of(id)
	var info := FirmCatalog.info(id)
	var ni_year := 0.0
	for k in range(4): ni_year += _quarter_ni(id, k)
	ni_year *= FirmCatalog.YEAR_DAYS / (4.0 * QUARTER_DAYS)
	# A floor as at its founding (_add_firm): 2% of revenue a year, at any world scale.
	ni_year = maxf(ni_year, float(info.revenue) * 0.02 * FirmCatalog.YEAR_DAYS)
	var price := float(FAIR_PE.get(str(info.tone), 15.0)) * IPO_PE_CUT * ni_year / maxf(float(f.shares), 1.0)
	# Never under IPO_MIN_PRICE a share: fewer, dearer shares before the listing.
	if price < IPO_MIN_PRICE:
		var k := ceilf(IPO_MIN_PRICE / maxf(price, 1e-15))
		f.shares = float(f.shares) / k
		price *= k
	var e := {"firm": id, "announced": m.t, "at": m.t + IPO_DAYS * DAY, "price": price, "new": float(f.shares) * IPO_SHARE, "rhodes": 0.0}
	ipos.append(e)
	m.post_news("%s 将于 %s 上市，发行价 %s" % [FirmCatalog.name_of(id), MarketState.stamp(int(e.at)), KLineChart._fmt(price)], str(info.region))

func _tick_ipos(m: MarketState) -> void:
	for e in ipos.duplicate():
		if m.t >= int(e.at): _list(m, e)

## Listing day: shares sold at the issue price, Rhodes' subscription filled by
## lot against the crowd's (oversubscribed 2–15×), the rest refunded.
func _list(m: MarketState, e: Dictionary) -> void:
	ipos.erase(e)
	var id := str(e.firm)
	var f := f_of(id)
	var price := float(e.price)
	var fresh := float(e.new)
	var value := fresh * price
	var crowd := value * m.rng.randf_range(2.0, 15.0)
	var want := float(e.rhodes)
	var ratio := minf(1.0, value / maxf(crowd + want, 1.0))
	var got := want * ratio / price
	f.shares = float(f.shares) + fresh
	f.cash = float(f.cash) + value
	# 资金闭环 H1: Rhodes paid for hers; the retail of its region (and abroad) the rest.
	RhodesLedger.boundary(m, got * price)
	m.clearing.crowds_take(m, value - got * price)
	f.listed = true
	f.st = 0
	f.low_days = 0
	f.issue_price = price
	f.listed_at = m.t
	f.base = price
	f.holders = {}
	if got > 0.0: f.holders["rhodes"] = got
	_open_book(m, id, 1.0)
	(m.stocks[id] as MarketState.Book).sh = m.rng.randf_range(0.05, 0.25)
	if m.rhodes != null and m.rhodes.securities != null: m.rhodes.securities.on_ipo(id, got, got * price, want - got * price)
	m.post_news("%s 今日上市" % FirmCatalog.name_of(id), str(FirmCatalog.info(id).region), ["stock:" + id], {"stock:" + id: 1})

## v0.2 §3.5: one quarter under *ST, then delisted if it still fails.
func _check_st(m: MarketState, id: String) -> void:
	var f := f_of(id)
	if float(f.get("issue_price", 0.0)) <= 0.0: f.issue_price = share_price_lmd(id, m)
	var fail := equity(id) < 0.0 or int(f.get("low_days", 0)) >= DELIST_LOW_DAYS
	if (f.quarters as Array).size() >= 4:
		# 资金闭环: against what it can serve now (its capacity), not the catalog's
		# revenue — closed, a region spends what its people earn, and the firms
		# shrink to it; a firm whose sales fall far under its own size goes.
		var floor_rev := minf(float(FirmCatalog.info(id).revenue), float(f.cap)) * QUARTER_DAYS * DELIST_REV_SHARE
		var low := true
		for k in range(4):
			if _quarter_rev(id, k) >= floor_rev: low = false
		fail = fail or low
	if not fail:
		if int(f.get("st", 0)) > 0:
			f.st = 0
			m.post_news("%s 撤销风险警示" % FirmCatalog.name_of(id), str(FirmCatalog.info(id).region), ["stock:" + id], {"stock:" + id: 1})
		return
	if int(f.get("st", 0)) == 0:
		f.st = 1
		m.post_news("%s 被实施风险警示" % FirmCatalog.name_of(id), str(FirmCatalog.info(id).region), ["stock:" + id], {"stock:" + id: -1})
		return
	delist(m, id)

## Off the market: holders get 80% of the book value a share, then it is private.
func delist(m: MarketState, id: String) -> void:
	var f := f_of(id)
	MarketMoney.cash_in(m, f, str(f.cur))
	var per := maxf(0.0, equity(id) / maxf(float(f.shares), 1.0)) * LIQUIDATION
	# 资金闭环 H1: paid out of its cash, what its assets fetch abroad the rest;
	# the float (the retail) and Rhodes paid as the named holders are.
	var total := per * float(f.shares)
	var from_cash := clampf(float(f.cash), 0.0, total)
	f.cash = float(f.cash) - from_cash
	m.clearing.world_pays(m, MarketClearing.TERRA, total - from_cash)
	var named := 0.0
	for who in f.holders: named += float(f.holders[who])
	m.clearing.crowds_take(m, -maxf(0.0, float(f.shares) - named) * per)
	RhodesLedger.boundary(m, -float(f.holders.get("rhodes", 0.0)) * per)
	for who in f.holders:
		var w := str(who)
		if w.begins_with("faction:"):
			var a: Dictionary = m.actors.factions.get(w.substr(8), {})
			if not a.is_empty():
				a.cash = float(a.cash) + float(f.holders[who]) * per
				(a.get("shares", {}) as Dictionary).erase(id)
		elif w.begins_with("firm:"):
			var h := f_of(w.substr(5))
			if not h.is_empty():
				h.cash = float(h.cash) + float(f.holders[who]) * per
				(h.get("stakes", {}) as Dictionary).erase(id)
		else: _pay_fund(m, w, float(f.holders[who]) * per)
	if m.rhodes != null: m.rhodes.on_delist(id, per)
	f.holders = {}
	f.listed = false
	f.st = 0
	f.private_until = m.t + PRIVATE_COOLDOWN
	m.stocks.erase(id)
	m.post_news("%s 退市" % FirmCatalog.name_of(id), str(FirmCatalog.info(id).region))

## A fund on the register paid for its shares (a tender, a delisting): the
## bidder or the firm paid for all of them, and before this a fund's part was
## paid to no one (the audit's one-day residual, 2026-11-30).
func _pay_fund(m: MarketState, who: String, lmd: float) -> void:
	if who.begins_with("fund:") and m.funds != null: m.funds.dividend(who.substr(5), lmd)

## Every close: under 1 龙门币 a share it must be consolidated (10, 100 or 1000
## to 1, whichever first lifts it to 10); the days under 20% of the issue price count.
func _check_splits(m: MarketState) -> void:
	for id in listed_ids():
		var f := f_of(id)
		var price := share_price_lmd(id, m)
		# 资金闭环: counted once it has four quarters behind it (as the revenue
		# rule), time to fit its size to what its region spends.
		if float(f.get("issue_price", 0.0)) > 0.0 and (f.quarters as Array).size() >= 4:
			f.low_days = int(f.get("low_days", 0)) + 1 if price < float(f.issue_price) * DELIST_PRICE_SHARE else 0
		if price >= SHARE_FLOOR: continue
		for k in [10.0, 100.0, 1000.0]:
			if price * k >= CONSOLIDATED_AT or k == 1000.0:
				apply_ratio(m, id, 1.0 / k)
				break

## Shares × r for everyone (r < 1 consolidates, > 1 splits); the price a share
## moves by 1 / r, the index and its candles do not.
func apply_ratio(m: MarketState, id: String, r: float) -> void:
	var f := f_of(id)
	f.shares = float(f.shares) * r
	f.base = float(f.base) / r
	f.issue_price = float(f.get("issue_price", 0.0)) / r
	for who in f.holders: f.holders[who] = float(f.holders[who]) * r
	if m.actors != null:
		for fa in m.actors.factions.values():
			var sh: Dictionary = fa.get("shares", {})
			if sh.has(id): sh[id] = float(sh[id]) * r
	for q in f.quarters:
		q.shares = float(q.get("shares", 0.0)) * r
		q.eps = float(q.get("eps", 0.0)) / r
	if m.rhodes != null: m.rhodes.on_stock_ratio(id, r)
	var title := ("%s %d 股并 1 股" % [FirmCatalog.name_of(id), roundi(1.0 / r)]) if r < 1.0 else ("%s 1 股拆 %d 股" % [FirmCatalog.name_of(id), roundi(r)])
	m.post_news(title, str(FirmCatalog.info(id).region), ["stock:" + id], {})

## §3.6: dear (P/E over 1.5× the sector's) and with a use for money (running
## hot, or in debt): issues 5–15% at 90% of the price.
func _dear_issue(m: MarketState, id: String) -> void:
	var f := f_of(id)
	var r := cached_ratios(id)
	var fair := float(FAIR_PE.get(str(FirmCatalog.info(id).tone), 15.0))
	if float(r.get("pe", 0.0)) < fair * DEAR_PE or float(r.get("pe", 0.0)) > 900.0: return
	if float(f.util) < EXPAND_UTIL and float(f.debt) < float(f.capital) * 0.3: return
	# 资金闭环 H4: only a firm that needs the money sells dear shares (before, every
	# rich listed firm raised 5–15% of its value a quarter, from nowhere, and none
	# ever ran short); and no more than it needs.
	var info := FirmCatalog.info(id)
	var costs_day := float(info.revenue) * (float(info.input) + float(info.sga) + float(info.rd))
	if float(f.cash) >= costs_day * DEAR_CASH_DAYS: return
	_issue(m, id, minf(float(f.shares) * m.rng.randf_range(0.05, 0.15) * share_price_lmd(id, m) * 0.9, costs_day * DEAR_CASH_DAYS - float(f.cash)))

## Firms a save did not have, added at the next step (they need the market).
var _pending_new: Array = []

func to_data() -> Dictionary:
	return {"firms": firms.duplicate(true), "round": _round, "small_due": _small_due, "day": _day, "news_day": news_day, "freight": freight, "volume": volume,
		"ipos": ipos.duplicate(true), "tenders": tenders.duplicate(true)}

func load_data(d: Dictionary) -> void:
	firms = (d.get("firms", {}) as Dictionary).duplicate(true) if d.get("firms") is Dictionary else {}
	_round = int(d.get("round", -1))
	_small_due = int(d.get("small_due", 0))
	_day = int(d.get("day", -1))
	news_day = int(d.get("news_day", 0))
	freight = float(d.get("freight", 0.0))
	volume = float(d.get("volume", 0.0))
	ipos = (d.get("ipos", []) as Array).duplicate(true) if d.get("ipos") is Array else []
	tenders = (d.get("tenders", []) as Array).duplicate(true) if d.get("tenders") is Array else []
	# A save from before v0.2: its fifteen were all listed; the small ones join private.
	for id in firms:
		if not (firms[id] as Dictionary).has("listed"):
			for k in ["st", "issue_price", "listed_at", "private_until"]: firms[id][k] = 0
			firms[id]["listed"] = true
	_pending_new = []
	if not firms.is_empty():
		for id in FirmCatalog.ORDER:
			if not firms.has(id): _pending_new.append(id)
	for id in firms: _stock_up(str(id))
