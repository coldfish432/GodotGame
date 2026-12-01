class_name Securities
extends RefCounted

## §3.1 / §3.3: what Rhodes holds besides money. Shares of the listed firms
## (paid and valued in the firm's currency at the live rate, dividends in cash
## or in kind), bonds (sovereign in a currency at its policy rate, corporate
## at a spread; prices move against the rate; defaults), the two funds (赤金,
## NAV over a basket, payout and fee follow the cycle) and 赤金存单 (earns the
## 赤金 demand rate, redeemable as bars for 0.5%).

const FX_SPREAD := 0.005
const BOND_DURATION := 3.0
## A year's coupon = the policy rate + BOND_PREMIUM (+ CORP_SPREAD for a firm),
## paid a 365th a day: 0.05–0.09% a day (§3.5, calibrated 2026-11-14).
const BOND_PREMIUM := 0.16
const CORP_SPREAD := 0.06
## 用户 2026-11-14 "时间太长了", then "3 / 7天": 3 / 7 days (was 30 / 90).
const BOND_TERMS := [3, 7]
const SOVEREIGN_DEFAULT_RATE := 0.15
const SOVEREIGN_DEFAULT_ODDS := 0.02
const DEFAULT_HAIRCUT := 0.4
const FUND_PAYOUT := 0.0004
const FUND_FEE := 0.0002
const FUNDS := {
	"karlan_fund": {"name": "喀兰稳健基金", "issuer": "karlan", "basket": ["swire", "penguin", "longitudinal", "sunherb", "blacksteel", "fengchi"], "bond": 0.4},
	"kaz_fund": {"name": "卡西米尔骑士基金", "issuer": "kazimierz", "basket": ["mieszko", "sunherb", "rose", "raythean", "venezia", "sunvalley"], "bond": 0.1},
}

var ex: Exchange
var shares := {}      # firm -> {n, cost} (cost: 龙门币 paid)
var bonds: Array = [] # {id, issuer (cur or firm), cur, face, coupon, rate0, due, corp}
var funds := {}       # fund -> {units, cost}
var fund_nav := {}    # fund -> NAV in 赤金
var fund_base := {}   # fund -> {firm: index at the base}
var cert := 0.0       # 赤金存单, in 赤金
var dividends: Array = []  # last payouts [day, firm, 龙门币, kind]
var _next_id := 1

func _init(p_ex: Exchange = null) -> void:
	ex = p_ex

func m() -> MarketState: return ex.market
func today() -> int: return MarketState.day_key(m().t)

# --- Shares -------------------------------------------------------------------------------

func share_price_lmd(firm: String) -> float:
	return m().firms.share_price_lmd(firm, m())

## 龙门币 of the firm's currency a 龙门币 buys, after the change spread.
static func _fx_cost(cur: String) -> float:
	return 1.0 if cur == "lmd" else 1.0 + FX_SPREAD * Currencies.spread_mult(cur)

# --- v0.6 §3.3: Rhodes' securities with their counterparty -----------------------------

## The exchange's 换汇 on a foreign security: to 喀兰贸易 (the exchange, KARLAN TRADE).
const FX_DESK := "karlan"

## Who pays a bond: a region's treasury (its currency's), a firm's cash, else abroad.
func _bond_payer_pay(issuer: String, cur: String, lmd: float) -> void:
	if lmd == 0.0: return
	if issuer.begins_with("firm:"):
		var f: Dictionary = m().firms.f_of(issuer.substr(5))
		if not f.is_empty():
			f.cash = float(f.cash) - lmd
			return
	var r := MarketRegions.of_currency(cur)
	if not r.is_empty() and m().regions != null and m().regions.state.has(r):
		m().regions.state[r].treasury = float(m().regions.state[r].treasury) - lmd
		return
	m().clearing.world_pays(m(), MarketClearing.TERRA, lmd, "bonds_abroad")

## A fund's issuer (a faction) pays `lmd` (+) or takes it (−).
func _fund_issuer_pay(fund: String, lmd: float) -> void:
	ex.to_faction(str(FUNDS[fund].get("issuer", FX_DESK)), -lmd)

func buy_stock_refusal(firm: String, lmd: float) -> String:
	if not FirmCatalog.FIRMS.has(firm): return "无效"
	if lmd < 1000.0: return "最少 1,000"
	if ex.game.gold < ceili(lmd * _fx_cost(FirmCatalog.currency(firm))): return "龙门币不足"
	return ""

func buy_stock(firm: String, lmd: float) -> bool:
	if ex.blocked() or not buy_stock_refusal(firm, lmd).is_empty(): return false
	# v0.6 第五期: no more than the float has (the rest not spent).
	var room := m().firms.float_room(firm) * share_price_lmd(firm)
	if room < 1000.0: return false
	lmd = minf(lmd, room)
	var paid := ceili(lmd * _fx_cost(FirmCatalog.currency(firm)))
	RhodesLedger.begin()
	ex.game.gold -= paid
	var n: float = m().firms.buy_shares(m(), firm, lmd, "rhodes")
	ex.to_faction(FX_DESK, float(paid) - lmd)
	RhodesLedger.end()
	var h: Dictionary = shares.get(firm, {"n": 0.0, "cost": 0.0})
	h.n = float(h.n) + n
	h.cost = float(h.cost) + lmd
	shares[firm] = h
	ex._log({"kind": "buy", "what": "%s ×%.1f 股" % [FirmCatalog.name_of(firm), n], "faction": "", "amount": lmd, "currency": "lmd"})
	return true

func sell_stock(firm: String, n: float) -> bool:
	if ex.blocked(): return false
	var h: Dictionary = shares.get(firm, {})
	if h.is_empty() or n <= 0.0: return false
	n = minf(n, float(h.n))
	RhodesLedger.begin()
	var got: float = m().firms.sell_shares(m(), firm, n, "rhodes")
	if got <= 0.0:
		RhodesLedger.end()
		return false
	h.cost = float(h.cost) * (1.0 - n / maxf(float(h.n), 1e-9))
	h.n = float(h.n) - n
	if float(h.n) <= 1e-6: shares.erase(firm)
	var back := roundi(got / _fx_cost(FirmCatalog.currency(firm)))
	ex.credit("lmd", back)
	ex.to_faction(FX_DESK, got - float(back))
	RhodesLedger.end()
	ex._log({"kind": "sell", "what": "%s ×%.1f 股" % [FirmCatalog.name_of(firm), n], "faction": "", "amount": got, "currency": "lmd"})
	return true

func held(firm: String) -> float: return float((shares.get(firm, {}) as Dictionary).get("n", 0.0))

## A firm's dividend (Firms._pay_holders): cash into the firm's currency, or in kind (§3.3).
## `lmd` in `cur` at the live rate (2026-11-30: the opening rate made a bond
## bought in a currency stronger than at the start worth more than was paid at
## once — 金券 +3.4%, bought and sold back for a sure gain — and dividends paid
## in one off by the same).
static func _in_cur(cur: String, lmd: float) -> float:
	return lmd / maxf(Currencies.live_lmd_per_unit(cur), 1e-12)

func on_dividend(firm: String, per_share_lmd: float) -> float:
	var n := held(firm)
	if n <= 0.0: return 0.0
	RhodesLedger.begin()
	var gold0 := ex.game.gold
	# A quarter is 7 trading days: ÷ scale of the design's (时间缩放策划案 v0.2 §6.3).
	var total := n * per_share_lmd * BaseState.day_share()
	var kind := str(FirmCatalog.info(firm).get("dividend", "cash"))
	var cur := FirmCatalog.currency(firm)
	if kind == "gold":
		# Whole bars; what is short of a bar comes as 龙门币 (货币精简与取整修订案 v1.0).
		var bars := int(total / Economy.GOLD_BAR_LMD)
		var rest := total - bars * Economy.GOLD_BAR_LMD
		if bars > 0: ex._deliver_goods(Economy.GOLD_ID, bars)
		ex.credit("lmd", rest)
	elif kind.begins_with("material:"):
		var mat := str(FirmCatalog.DIVIDEND_MATERIALS.get(kind.substr(9), ""))
		var each := RhodesFinance.unit_lmd(mat) if MaterialCatalog.MATERIALS.has(mat) else 0.0
		var count := int(total / each) if each > 0.0 else 0
		if count > 0: ex._deliver_goods(mat, count)
		ex.credit(cur, _in_cur(cur, total - count * each))
	elif kind != "none":
		ex.credit(cur, _in_cur(cur, total))
	ex.fin.today_in += total
	dividends.append([today(), firm, roundi(total), kind])
	if dividends.size() > 30: dividends = dividends.slice(dividends.size() - 30)
	# v0.6: the cash she got, and the goods (bars, materials) bought abroad for the rest.
	var cash := float(ex.game.gold - gold0)
	var goods := maxf(0.0, total - cash)
	if goods > 0.0: m().clearing.world_pays(m(), MarketClearing.TERRA, -goods, "dividend_goods")
	RhodesLedger.end()
	return total

# --- Listings (势力与企业经济模型策划案 v0.2 §3.4–§3.6) ------------------------------------

## 打新: 龙门币 held against a listing on the calendar until its day.
func ipo_refusal(firm: String, lmd: float) -> String:
	var e: Dictionary = m().firms.ipo_of(firm)
	if e.is_empty(): return "无效"
	if lmd < 1000.0: return "最少 1,000"
	if ex.game.gold < ceili(lmd): return "龙门币不足"
	return ""

func subscribe(firm: String, lmd: float) -> bool:
	if ex.blocked() or not ipo_refusal(firm, lmd).is_empty(): return false
	RhodesLedger.begin()
	ex.game.gold -= ceili(lmd)
	var e: Dictionary = m().firms.ipo_of(firm)
	e.rhodes = float(e.rhodes) + ceili(lmd)
	RhodesLedger.end()
	ex._log({"kind": "buy", "what": "申购 %s" % FirmCatalog.name_of(firm), "faction": "", "amount": ceili(lmd), "currency": "lmd"})
	return true

## The lot drawn: `n` shares for `cost`, `refund` back.
func on_ipo(firm: String, n: float, cost: float, refund: float) -> void:
	if n > 0.0:
		var h: Dictionary = shares.get(firm, {"n": 0.0, "cost": 0.0})
		h.n = float(h.n) + n
		h.cost = float(h.cost) + cost
		shares[firm] = h
		ex._say("%s 中签 %.1f 股" % [FirmCatalog.name_of(firm), n], "fill")
	if refund > 0.5:
		RhodesLedger.begin()
		ex.credit("lmd", refund)
		m().clearing.world_pays(m(), MarketClearing.TERRA, roundi(refund) - refund, "rounding")
		RhodesLedger.end()

## Delisted: what Rhodes held paid out at `per` 龙门币 a share.
func on_delist(firm: String, per: float) -> void:
	var n := held(firm)
	shares.erase(firm)
	if n <= 0.0: return
	RhodesLedger.begin()
	ex.credit("lmd", n * per)
	m().clearing.world_pays(m(), MarketClearing.TERRA, roundi(n * per) - n * per, "rounding")
	RhodesLedger.end()
	ex._log({"kind": "sell", "what": "%s 退市清算 ×%.1f 股" % [FirmCatalog.name_of(firm), n], "faction": "", "amount": n * per, "currency": "lmd"})
	ex._say("%s 退市清算 %s 龙门币" % [FirmCatalog.name_of(firm), Economy.format(roundi(n * per))], "fill")

## G4 要约收购: Rhodes tendered its shares at `per` 龙门币 a share (accepted in full).
func on_tender(firm: String, per: float) -> void:
	var n := held(firm)
	if n <= 0.0: return
	shares.erase(firm)
	RhodesLedger.begin()
	ex.credit("lmd", n * per)
	m().clearing.world_pays(m(), MarketClearing.TERRA, roundi(n * per) - n * per, "rounding")
	RhodesLedger.end()
	ex._log({"kind": "sell", "what": "%s 要约收购 ×%.1f 股" % [FirmCatalog.name_of(firm), n], "faction": "", "amount": n * per, "currency": "lmd"})
	ex._say("%s 要约收购成交 %s 龙门币" % [FirmCatalog.name_of(firm), Economy.format(roundi(n * per))], "fill")

## Consolidated or split: Rhodes' shares × r.
func on_ratio(firm: String, r: float) -> void:
	if shares.has(firm): shares[firm].n = float(shares[firm].n) * r

# --- Bonds --------------------------------------------------------------------------------

## The bonds on offer: every currency's sovereign, every firm's corporate.
func bond_issuers() -> Array:
	var out: Array = ["lmd"]
	out.append_array(Currencies.foreign())
	for f in m().firms.listed_ids(): out.append("firm:" + f)
	return out

func bond_currency(issuer: String) -> String:
	return FirmCatalog.currency(issuer.substr(5)) if issuer.begins_with("firm:") else issuer

func bond_coupon(issuer: String) -> float:
	var cur := bond_currency(issuer)
	# v0.6 第五期 §3.7 D: a sovereign pays what its issues price at: the open
	# one's range middle, else the last one's rate.
	if not issuer.begins_with("firm:") and m().issues != null:
		var open: Variant = m().issues.open_in(cur)
		if open != null: return (float(open.lo) + float(open.hi)) * 0.5
		var last: Variant = m().issues.last_in(cur)
		if last != null: return float(last.rate)
	# 经济系统总策划案 v0.1 G1: a region's own bonds carry its debt and unrest premium.
	var region := MarketRegions.of_currency(cur) if not issuer.begins_with("firm:") else ""
	var prem := m().regions.premium(region) if not region.is_empty() and m().regions != null else 0.0
	# G4: a firm's bonds carry its grade's spread.
	if issuer.begins_with("firm:"): prem = MarketRatings.firm_spread(m(), issuer.substr(5))
	return maxf(0.0, m().policy_rate(cur) + BOND_PREMIUM + prem + (CORP_SPREAD if issuer.begins_with("firm:") else 0.0))

## Price per 1 of face: down as the rate rises since it was bought (duration 3 years).
func bond_price(b: Dictionary) -> float:
	var r := m().policy_rate(str(b.cur))
	return clampf(1.0 - BOND_DURATION * (r - float(b.rate0)), 0.3, 1.5)

## v0.6 第五期 §3.7 D: a region's bonds are its issues — subscribed while one is
## open (held back till it closes, allotted pro rata), else bought from the
## float (the crowds sell it at its price). A firm's are still on demand.
var subs: Array = []   # {issue, lmd, paid, cur}

func buy_bond(issuer: String, lmd: float, days: int) -> bool:
	if ex.blocked() or lmd < 1000.0 or not days in BOND_TERMS: return false
	var cur := bond_currency(issuer)
	if ex.game.gold < ceili(lmd * _fx_cost(cur)): return false
	var paid := ceili(lmd * _fx_cost(cur))
	var sovereign := not issuer.begins_with("firm:") and m().issues != null and not MarketRegions.of_currency(cur).is_empty()
	if sovereign:
		var open: Variant = m().issues.open_in(cur)
		if open != null:
			RhodesLedger.begin()
			ex.game.gold -= paid
			RhodesLedger.end()
			m().issues.subscribe(int(open.id), "rhodes", lmd)
			var mine := subs.filter(func(x): return int(x.issue) == int(open.id))
			if mine.is_empty(): subs.append({"issue": int(open.id), "lmd": lmd, "paid": paid, "cur": cur})
			else:
				mine[0].lmd = float(mine[0].lmd) + lmd
				mine[0].paid = int(mine[0].paid) + paid
			ex._say("已认购%s国债 %s" % [RegionCatalog.name_of(str(open.region)), Economy.format(roundi(lmd))], "fill")
			return true
	RhodesLedger.begin()
	ex.game.gold -= paid
	# v0.6 §3.3 G: the principal to the issuer (a firm's), or to the float that
	# sells it (a region's, 第五期); the 换汇 to the desk.
	if sovereign: m().clearing.crowds_take(m(), -lmd)
	else: _bond_payer_pay(issuer, cur, -lmd)
	ex.to_faction(FX_DESK, float(paid) - lmd)
	RhodesLedger.end()
	bonds.append({"id": _next_id, "issuer": issuer, "cur": cur, "face": _in_cur(cur, lmd), "coupon": bond_coupon(issuer), "rate0": m().policy_rate(cur),
		"due": today() + days, "corp": issuer.begins_with("firm:"), "t0": m().t, "held": true, "cost": paid})
	_next_id += 1
	return true

func sell_bond(id: int) -> bool:
	if ex.blocked(): return false
	for b in bonds:
		if int(b.id) == id:
			bonds.erase(b)
			var value := Exchange.live_lmd(str(b.cur), float(b.face) * bond_price(b))
			var back := roundi(value / _fx_cost(str(b.cur)))
			RhodesLedger.begin()
			ex.credit("lmd", back)
			if bool(b.get("held", false)):
				m().clearing.crowds_take(m(), value)
				ex.to_faction(FX_DESK, value - float(back))
			RhodesLedger.end()
			return true
	return false

func bond_value(b: Dictionary) -> float:
	return Exchange.live_lmd(str(b.cur), float(b.face) * bond_price(b))

# --- Funds and 赤金存单 -------------------------------------------------------------------

## v0.6 第五期 §3.7 E: the funds hold what they say (MarketFunds).
func nav(fund: String) -> float:
	if m().funds != null and m().funds.funds.has(fund): return m().funds.nav(m(), fund)
	return float(fund_nav.get(fund, 1.0))

## 用户 2026-11-30 (浮动线、浮动盈亏): a fund's NAV a day (live funds only).
func nav_history(fund: String) -> Array:
	return m().funds.nav_history(fund) if m().funds != null else []

## A bond's mark against what was paid for it, 龙门币 (NAN for one bought
## before its cost was kept).
func bond_gain(b: Dictionary) -> float:
	return bond_value(b) - float(b.cost) if b.has("cost") else NAN

func fund_ids() -> Array:
	if m().funds != null and not m().funds.funds.is_empty(): return m().funds.funds.keys()
	return FUNDS.keys()

func fund_name(fund: String) -> String:
	if m().funds != null and m().funds.funds.has(fund): return m().funds.name_of(fund)
	return str(FUNDS.get(fund, {}).get("name", fund))

## A bond issue closed: what Rhodes was allotted of what she held back for it;
## the principal into the treasury, the rest of what she paid back.
func on_allotment(e: Dictionary, got: float) -> void:
	for s in subs.duplicate():
		if int(s.issue) != int(e.id): continue
		subs.erase(s)
		var share := clampf(got / maxf(float(s.lmd), 1.0), 0.0, 1.0)
		var take := float(s.lmd) * share
		var back := int(s.paid) - ceili(float(s.paid) * share)
		RhodesLedger.begin()
		if take > 0.0:
			var st: Dictionary = m().regions.state.get(str(e.region), {})
			if not st.is_empty(): st.treasury = float(st.treasury) + take
			ex.to_faction(FX_DESK, float(s.paid) - float(back) - take)
		if back > 0: ex.game.gold += back
		RhodesLedger.end()
		if take > 0.0:
			bonds.append({"id": _next_id, "issuer": str(s.cur), "cur": str(s.cur), "face": _in_cur(str(s.cur), take), "coupon": float(e.rate), "rate0": m().policy_rate(str(s.cur)),
				"due": today() + int(e.term), "corp": false, "t0": m().t, "held": true, "issue": int(e.id), "cost": int(s.paid) - back})
			_next_id += 1
		ex._say("%s国债配售 %s（%.0f%%），利率 %.2f%%" % [RegionCatalog.name_of(str(e.region)), Economy.format(roundi(take)), share * 100.0, float(e.rate) * 100.0], "fill")
		got = 0.0

## What Rhodes holds back for subscriptions (counted as hers, RhodesLedger.holdings).
func subs_held() -> float:
	var t := 0.0
	for s in subs: t += float(s.paid)
	return t

## A save from before 第五期: her units of the old funds at their old NAV, into the new.
func migrate_funds() -> void:
	if m().funds == null or m().funds.funds.is_empty(): return
	for f in funds.keys():
		var h: Dictionary = funds[f]
		if bool(h.get("v2", false)) or not m().funds.funds.has(f): continue
		var value := float(h.units) * float(fund_nav.get(f, 1.0)) * Economy.fx
		MoneyAudit.note(m(), "rhodes", value)
		h.units = m().funds.subscribe(m(), str(f), value)
		h["v2"] = true
		h["held"] = true

## The basket's move since the last step, the bond part at the 赤金 rate, less the fee.
func _fund_day(fund: String) -> void:
	var info: Dictionary = FUNDS[fund]
	var base: Dictionary = fund_base.get(fund, {})
	var move := 0.0
	var n := 0
	for firm in info.basket:
		var b: MarketState.Book = m().stocks.get(firm)
		if b == null: continue
		var was := float(base.get(firm, b.i))
		move += b.i / maxf(was, 1e-6) - 1.0
		base[firm] = b.i
		n += 1
	fund_base[fund] = base
	var stock_part := (move / maxf(1.0, n)) * (1.0 - float(info.bond))
	var bond_part := float(info.bond) * ex.fin.demand_rate("gold") * 3.0
	var fee := FUND_FEE * m().econ.fund_fee_mult()
	fund_nav[fund] = maxf(0.05, nav(fund) * (1.0 + stock_part + bond_part - fee))

func fund_payout_rate() -> float:
	return FUND_PAYOUT * m().econ.fund_payout_mult()

## Bought with whole bars from the warehouse, sold back for whole bars (rounded).
func buy_fund(fund: String, gold: float) -> bool:
	var bars := roundi(gold)
	if ex.blocked() or not fund_ids().has(fund) or bars <= 0: return false
	var live := m().funds != null and m().funds.funds.has(fund)
	if live: migrate_funds()
	RhodesLedger.begin()
	var ok := ex.pay("gold", bars)
	var units := 0.0
	if ok:
		if live: units = m().funds.subscribe(m(), fund, float(bars) * Economy.fx)
		else:
			_fund_issuer_pay(fund, -float(bars) * Economy.fx)
			units = bars / nav(fund)
		ex.bars_note("gold", float(bars) * Economy.fx)
	RhodesLedger.end()
	if not ok: return false
	var h: Dictionary = funds.get(fund, {"units": 0.0, "cost": 0.0, "held": true, "v2": live})
	h.units = float(h.units) + units
	h.cost = float(h.cost) + bars
	funds[fund] = h
	return true

func sell_fund(fund: String, units: float) -> bool:
	if ex.blocked(): return false
	var h: Dictionary = funds.get(fund, {})
	if h.is_empty() or units <= 0.0: return false
	units = minf(units, float(h.units))
	h.cost = float(h.cost) * (1.0 - units / maxf(float(h.units), 1e-9))
	h.units = float(h.units) - units
	if float(h.units) <= 1e-6: funds.erase(fund)
	RhodesLedger.begin()
	if m().funds != null and m().funds.funds.has(fund) and bool(h.get("v2", false)):
		# v0.6 第五期: the fund sells to pay her (bars at the live rate).
		var lmd := m().funds.redeem(m(), fund, units)
		ex.credit("gold", lmd / maxf(Economy.fx, 1.0))
		ex.bars_note("gold", -lmd)
	else:
		var got := ex.got_lmd("gold", units * nav(fund))
		ex.credit("gold", units * nav(fund))
		if bool(h.get("held", false)):
			_fund_issuer_pay(fund, got)
			ex.bars_note("gold", -got)
	RhodesLedger.end()
	return true

## 赤金存单 went with the 赤金 deposits (货币精简与取整修订案 v1.0, 拍板 Q1);
## `cert` is only an old save's, paid out as bars by Exchange.migrate_money.

# --- The day ------------------------------------------------------------------------------

func new_day() -> void:
	migrate_funds()
	if m().funds == null or m().funds.funds.is_empty():
		for f in FUNDS: _fund_day(f)
	# Fund payouts: a day's is a fraction of a bar, so it comes as 龙门币 at the
	# live rate, rounded (only an old fund: 第五期's grow by what they hold).
	for f in funds:
		if bool(funds[f].get("v2", false)): continue
		var pay := float(funds[f].units) * nav(f) * fund_payout_rate() * Economy.fx * BaseState.day_share()
		RhodesLedger.begin()
		ex.credit("lmd", pay)
		if bool(funds[f].get("held", false)): _fund_issuer_pay(str(f), float(roundi(pay)))
		RhodesLedger.end()
		ex.fin.today_in += pay
	# Coupons, maturity, defaults.
	for b in bonds.duplicate():
		var cur := str(b.cur)
		var coupon := float(b.face) * float(b.coupon) / 365.0 * BaseState.day_share()
		RhodesLedger.begin()
		var got_c := ex.got_lmd(cur, coupon)
		ex.credit(cur, coupon)
		if bool(b.get("held", false)): _bond_payer_pay(str(b.issuer), cur, got_c)
		RhodesLedger.end()
		if bool(b.corp):
			var firm := str(b.issuer).substr(5)
			if m().firms.equity(firm) < 0.0 or int(m().firms.f_of(firm).get("defaulted", 0)) > int(b.get("t0", 0)):
				_default(b)
				continue
		else:
			# G1: a region with a ledger defaults when its finances do (MarketRegions._default);
			# a currency without one (第纳尔, 杜卡特) keeps the old odds.
			var region := MarketRegions.of_currency(cur)
			if not region.is_empty() and m().regions != null:
				if int(m().regions.state.get(region, {}).get("defaulted", 0)) > int(b.get("t0", 0)):
					_default(b)
					continue
			elif m().policy_rate(cur) > SOVEREIGN_DEFAULT_RATE and m().rng.randf() < SOVEREIGN_DEFAULT_ODDS * BaseState.day_share():
				_default(b)
				continue
		if int(b.due) <= today():
			bonds.erase(b)
			RhodesLedger.begin()
			var got_f := ex.got_lmd(cur, float(b.face))
			ex.credit(cur, float(b.face))
			if bool(b.get("held", false)): _bond_payer_pay(str(b.issuer), cur, got_f)
			RhodesLedger.end()

func _default(b: Dictionary) -> void:
	bonds.erase(b)
	RhodesLedger.begin()
	var got := ex.got_lmd(str(b.cur), float(b.face) * (1.0 - DEFAULT_HAIRCUT))
	ex.credit(str(b.cur), float(b.face) * (1.0 - DEFAULT_HAIRCUT))
	if bool(b.get("held", false)): _bond_payer_pay(str(b.issuer), str(b.cur), got)
	RhodesLedger.end()
	ex._say("%s债券违约，按 %d%% 兑付" % [FirmCatalog.name_of(str(b.issuer).substr(5)) if bool(b.corp) else Currencies.name_of(str(b.cur)), roundi((1.0 - DEFAULT_HAIRCUT) * 100)], "default")

func value_lmd() -> float:
	var v := 0.0
	for firm in shares: v += held(str(firm)) * share_price_lmd(str(firm))
	for b in bonds: v += bond_value(b)
	for f in funds: v += float(funds[f].units) * nav(str(f)) * Economy.fx
	v += cert * Economy.fx
	return v

## §3.7.1: shares, bonds, funds, certificates sold until `done` says enough.
func liquidate_until(done: Callable) -> void:
	for firm in shares.keys():
		if done.call(): return
		sell_stock(str(firm), held(str(firm)))
	for b in bonds.duplicate():
		if done.call(): return
		sell_bond(int(b.id))
	for f in funds.keys():
		if done.call(): return
		sell_fund(str(f), float(funds[f].units))

func to_data() -> Dictionary:
	return {"shares": shares.duplicate(true), "bonds": bonds.duplicate(true), "funds": funds.duplicate(true), "fund_nav": fund_nav.duplicate(), "fund_base": fund_base.duplicate(true),
		"cert": cert, "dividends": dividends.duplicate(true), "next_id": _next_id, "subs": subs.duplicate(true)}

func load_data(d: Dictionary) -> void:
	shares = (d.get("shares", {}) as Dictionary).duplicate(true) if d.get("shares") is Dictionary else {}
	bonds = (d.get("bonds", []) as Array).duplicate(true) if d.get("bonds") is Array else []
	funds = (d.get("funds", {}) as Dictionary).duplicate(true) if d.get("funds") is Dictionary else {}
	fund_nav = (d.get("fund_nav", {}) as Dictionary).duplicate() if d.get("fund_nav") is Dictionary else {}
	fund_base = (d.get("fund_base", {}) as Dictionary).duplicate(true) if d.get("fund_base") is Dictionary else {}
	cert = maxf(0.0, float(d.get("cert", 0.0)))
	dividends = (d.get("dividends", []) as Array).duplicate(true) if d.get("dividends") is Array else []
	_next_id = maxi(1, int(d.get("next_id", 1)))
	subs = (d.get("subs", []) as Array).duplicate(true) if d.get("subs") is Array else []
