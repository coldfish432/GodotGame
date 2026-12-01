class_name MarketRegions
extends RefCounted

## 势力与企业经济模型策划案 v0.2 §1–§2 (E1): each region's ledger, a day at
## a time. GDP = its firms' revenue + its factions' industries + what its
## authorities buy; taxes come from its firms (carved out of their overheads,
## so a firm's profit and Rhodes' dividends stay as calibrated on 2026-11-13)
## and its factions' industries; the authorities buy packs on the books, run
## a treasury and a debt, and the region's stability and its central bank's
## rate follow from growth, prices, debt and the black market.
## Rhodes pays no tax (Q3). Amounts are 龙门币.

const DAY := 86400
const KEEP_DAYS := 30
## §2.2: wages as a share of an industry's gross.
const WAGE := 0.35
## Stability: how fast it returns to its rest, and what moves it a day.
const STAB_BACK := 0.05
const STAB_GROWTH := 40.0
const STAB_BLACK := 6.0
const STAB_DEBT := 10.0
## G2: what a point of unemployment over its usual and a year's inflation past INFL_OK cost a day.
const STAB_JOBLESS := 150.0
const STAB_INFL := 40.0
const INFL_OK := 0.10
const STAB_MIN := 5.0
const STAB_MAX := 95.0
## What the authorities buy in austerity.
const AUSTERITY := 0.6
## 经济系统总策划案 v0.1 G1: the budget, set a quarter at a time against the
## last four quarters' revenue × the region's target; revenue swings with the
## economy, spending does not, so a slump runs a deficit, financed by bonds.
const QUARTER_DAYS := 7
const REV_QUARTERS := 4
## Debt against a year's revenue: austerity past AUST_ON until back under
## AUST_OFF; the premium on its bonds; a default past DEFAULT_R with the yield
## past DEFAULT_YIELD, at DEFAULT_ODDS a quarter, written down by DEFAULT_CUT.
const AUST_ON := 0.6
const AUST_OFF := 0.5
const PREM_BASE := 0.01
const PREM_DEBT := 0.04
const PREM_FREE := 0.3
const PREM_STAB := 0.05
const DEFAULT_R := 1.5
const DEFAULT_YIELD := 0.18
const DEFAULT_ODDS := 0.25
const DEFAULT_CUT := 0.4
const DEFAULT_STAB := -15.0
const DEFAULT_FX := 0.15
## Gold has no central bank: 雷姆必拓's bonds pay this base.
const GOLD_RATE := 0.03
## Emergencies (事件钩子 "spend") are spent over this many days on 建材 and 医疗.
const EMERGENCY_DAYS := 7.0
## Each hostile neighbour adds this share to the weapons and armour it buys.
const MILITARY_PER_FOE := 0.15
## 资金闭环: the least share of the authorities' services that is pay, short of hands (of GOV_WAGE).
const GOV_WAGE_MIN := 0.3
## 资金闭环: an overheated region's budget against its revenue.
const OVERHEAT_TARGET := 0.95
const OVERHEAT_INFL := 0.10
## A quarter's deficit over this share of its revenue makes the news (by odds).
const NEWS_DEFICIT := 0.1
const NEWS_DEFICIT_ODDS := 0.5
## §1.3: every RATE_DAYS the policy rate moves RATE_STEP of the way to its target.
const RATE_DAYS := 7
const RATE_STEP := 0.25
const RATE_INFL := 0.5
const RATE_GROWTH := 0.3
const RATE_STAB := 0.04
const RATE_BAND := 0.05
## 用户 2026-11-25: no region page — only what matters reaches the news.
## A policy move this large, and stability's unrest / calm thresholds.
const NEWS_RATE := 0.0025
const UNREST := 35.0
## 事件与模拟对接修订案 v0.2 §3.11: the odds these reach the news.
const NEWS_RATE_ODDS := 0.5
const NEWS_STAB := 0.5
const NEWS_FISCAL := 0.5
const CALM := 45.0

## A faction's industries grow with what its home spends (cap 1.5), a little a day.
const CAP_MAX := 1.5
const CAP_PER_SPEND := 1.0 / 200.0

var state := {}   # region -> {stability, debt, treasury, factor, today, days, basket}
var caps := {}    # faction -> industry capacity (1 at the start)
var _day := -1

func start(m: MarketState) -> void:
	state.clear()
	caps.clear()
	for r in RegionCatalog.ORDER:
		state[r] = {"stability": float(RegionCatalog.info(r).stability), "debt": 0.0, "treasury": 0.0, "factor": 1.0,
			"today": _blank(), "days": [], "basket": _basket(m, r)}
	_day = MarketState.day_key(m.t - DAY_OFFSET)

static func _blank() -> Dictionary:
	return {"gdp": 0.0, "tax": 0.0, "spend": 0.0, "services": 0.0, "black": 0.0, "firms": 0.0, "industry": 0.0}

## The region's prices: its authorities' basket on the pack lines.
func _basket(m: MarketState, r: String) -> float:
	var procure: Dictionary = RegionCatalog.info(r).get("procure", {})
	var total := 0.0
	var w := 0.0
	for cat in procure:
		total += float(procure[cat]) * MarketActors.cat_price(m, str(cat))
		w += float(procure[cat])
	return total / maxf(w, 1.0)

const DAY_OFFSET := 160

func step(m: MarketState, dt: int = 16) -> void:
	if state.is_empty(): start(m)
	# 资金闭环与帧数策划案 H5: the regions' day closes DAY_OFFSET after the factions'
	# and the firms' (online, ten steps on, clear of the round's slices).
	var day := MarketState.day_key(m.t - DAY_OFFSET)
	if day != _day:
		_day_close(m)
		_day = day
	# The indices move with the shares and the books, every minute (用户 2026-11-28:
	# a round's 15 minutes drew stairs on the 1-minute chart).
	_step_indices(m, dt)

# --- The factions' industries (§2) --------------------------------------------------------

## 资金闭环与帧数策划案 H2 (用户 2026-11-27: 都默认): a faction's industries
## sell what they make. Their revenue is what the faction sold since the last
## day (its book's buyers, the households' shops, the services its region had no
## firm for: MarketClearing.take_sales), already in its cash. It pays its staff —
## rigid, the old gross (`base` × `share` × capacity × calm) × WAGE, the
## households' wage bill — and its region's tax on the rest. Returns the cash
## that goes out (pay and tax); before, the whole gross came from nowhere.
func faction_income(f: String, base: float, share: float, m: MarketState = null) -> float:
	var r := RegionCatalog.of_faction(f)
	var black := bool(FactionCatalog.info(f).get("black", false))
	var t := 0.0 if black or r.is_empty() else float(RegionCatalog.info(r).corp)
	var stab := float(state.get(r, {}).get("stability", 50.0))
	var gross := base * share * float(caps.get(f, 1.0)) * (0.85 + 0.3 * stab / 100.0) / ((1.0 - WAGE) * (1.0 - t))
	# 地区本币计价 v0.2: its staff are paid in its currency.
	var wages := gross * WAGE * (MarketMoney.q(m, MarketMoney.cur_of_faction(f)) if m != null else 1.0)
	# A carrier (企鹅物流) has no industries of its own: its staff are its firm's.
	if m != null and bool(FactionAICatalog.info(f).get("carrier", false)): wages = 0.0
	# What its industries served today, paid out of the region's services at its day.
	elif m != null: m.clearing.serve_industry(f, gross)
	var revenue := m.clearing.take_sales(f) if m != null else gross
	var tax := maxf(0.0, revenue - wages) * t
	if state.has(r):
		var today: Dictionary = state[r].today
		today.gdp = float(today.gdp) + revenue
		today.industry = float(today.industry) + revenue
		today.tax = float(today.tax) + tax
		# The wage bill: the households take it and pay its income tax (G2).
		today["wages"] = float(today.get("wages", 0.0)) + wages
		if black: today.black = float(today.black) + revenue
	elif m != null: m.clearing.world_pays(m, MarketClearing.TERRA, -(wages + tax), "faction_pay")
	if m == null: return gross - wages - tax
	# For the probes: what it sold, paid, and what the old formula would have left it.
	if m.actors != null and m.actors.factions.has(f):
		var a: Dictionary = m.actors.factions[f]
		a["sales_day"] = revenue
		a["pay_day"] = wages + tax
		a["old_day"] = gross - gross * WAGE - (gross - gross * WAGE) * t
	return -wages - tax

## What a faction's home spends of its surplus (MarketActors HOME_SPEND): it
## counts in the region's GDP and grows the faction's industries a little.
func home_spend(f: String, lmd: float, base: float, m: MarketState = null) -> void:
	var r := RegionCatalog.of_faction(f)
	if state.has(r): state[r].today.gdp = float(state[r].today.gdp) + lmd
	# 资金闭环 H2: it is handed to the region (its levy on what piled up).
	if state.has(r): state[r].treasury = float(state[r].treasury) + lmd
	elif m != null: m.clearing.world_pays(m, MarketClearing.TERRA, -lmd, "home_spend")
	if base > 0.0: caps[f] = minf(CAP_MAX, float(caps.get(f, 1.0)) + lmd / base * CAP_PER_SPEND)

## A dividend paid to a faction or firm holder: the withholding the firm's region keeps.
func withhold(firm: String, amount: float) -> float:
	var r := RegionCatalog.of_firm(firm)
	if not state.has(r) or amount <= 0.0: return 0.0
	var tax := amount * float(RegionCatalog.info(r).wht)
	state[r].today.tax = float(state[r].today.tax) + tax
	return tax

## An event naming a region (MarketState.fire): a catastrophe shakes it.
func on_event(id: String, place: String) -> void:
	var r := RegionCatalog.by_name(place)
	if not state.has(r) or not RegionCatalog.EVENT_STABILITY.has(id): return
	state[r].stability = clampf(float(state[r].stability) + float(RegionCatalog.EVENT_STABILITY[id]), STAB_MIN, STAB_MAX)

## 事件与模拟对接修订案 v0.2 §3.4: an event shakes (or steadies) a region.
func shake(r: String, delta: float) -> void:
	if not state.has(r): return
	state[r].stability = clampf(float(state[r].stability) + delta, STAB_MIN, STAB_MAX)

# --- The day ----------------------------------------------------------------------------------

func _day_close(m: MarketState) -> void:
	for r in RegionCatalog.ORDER:
		var s: Dictionary = state[r]
		var info := RegionCatalog.info(r)
		var today: Dictionary = s.today
		# Its firms: yesterday's revenue; the profit tax and turnover tax are part
		# of the overheads their books already carry.
		if m.firms != null:
			for id in FirmCatalog.ORDER:
				if RegionCatalog.of_firm(id) != r: continue
				var days: Array = m.firms.f_of(id).get("days", [])
				if days.is_empty(): continue
				# A firm sells in lumps on the books: its last 7 days' mean, not one day.
				var n := mini(7, days.size())
				var rev := 0.0
				var ni := 0.0
				for k in range(n):
					rev += float(days[days.size() - 1 - k].rev)
					ni += float(days[days.size() - 1 - k].ni)
				rev /= n
				ni /= n
				today.gdp = float(today.gdp) + rev
				today.firms = float(today.firms) + rev
				# 资金闭环 H3: the firm pays it out of its cash (before, the region's tax came from nowhere).
				var firm_tax := maxf(0.0, ni) * float(info.corp) + rev * float(info.turnover)
				today.tax = float(today.tax) + firm_tax
				m.firms.f_of(id).cash = float(m.firms.f_of(id).cash) - firm_tax
		# G2: the households — jobs, income tax, spending, saving; the relief they are owed.
		today["relief_due"] = m.households.day_close(m, r, today, float(s.get("last_gov_pay", float(s.get("last_services", 0.0)) * MarketHouseholds.GOV_WAGE)))
		# Its authorities buy their basket on the books (§1.2 公共采购); weapons
		# and armour more with every hostile neighbour (G1 军费).
		var procure: Dictionary = info.get("procure", {})
		# G1: what it buys stays within the budget (萨米's clans cannot buy past their levy).
		var want := {}
		var cost := 0.0
		for cat in procure:
			var amount := float(procure[cat]) * float(s.factor)
			if str(cat) == "weapon" or str(cat) == "armor": amount *= 1.0 + MILITARY_PER_FOE * float(s.get("foes", 0))
			want[cat] = amount
			var mk := _book_for(m, r, str(cat))
			if not mk.is_empty(): cost += amount * m.index(mk)
		var cap := float(s.get("budget", INF)) * float(s.factor)
		var fit := clampf(cap / cost, 0.0, 1.0) if cost > 0.0 else 1.0
		for cat in procure:
			var amount := float(want[cat]) * fit
			var market := _book_for(m, r, str(cat))
			if market.is_empty(): continue
			var done := m.actors.place(m, market, amount, "region:" + r) if m.actors != null else 0.0
			var lmd := amount * m.index(market)
			# 资金闭环 H1: past what the books take this round, it buys abroad.
			m.clearing.world_goods(m, r, str(cat), -(amount - done), m.index(market), "procure")
			today.spend = float(today.spend) + lmd
			today.gdp = float(today.gdp) + lmd
		_fiscal_day(m, r, s, today)
		m.clearing.pay_services(m, r)
		today.stability = float(s.stability)
		var days_kept: Array = s.days
		days_kept.append(today)
		if days_kept.size() > KEEP_DAYS: s.days = days_kept.slice(days_kept.size() - KEEP_DAYS)
		s.today = _blank()
		m.clearing.take_local(m, r)
		var ratio := debt_ratio(r)
		var was := float(s.factor)
		# G1: austerity past AUST_ON of a year's revenue, until back under AUST_OFF.
		if ratio > AUST_ON: s.factor = AUSTERITY
		elif ratio < AUST_OFF: s.factor = 1.0
		if not is_equal_approx(was, float(s.factor)):
			var moves := {}
			for cat in procure:
				var book := _book_for(m, r, str(cat))
				if not book.is_empty(): moves[book] = -1 if float(s.factor) < 1.0 else 1
			m.post_computed("fiscal:" + r, NEWS_FISCAL, 1.0, ("%s财政紧缩，削减公共采购" if float(s.factor) < 1.0 else "%s恢复公共采购") % RegionCatalog.name_of(r), RegionCatalog.name_of(r), moves.keys(), moves)
		# Stability: back to its rest, up with growth, down with the black market and debt.
		var rest := float(info.stability)
		# G2: real income per head instead of GDP growth; unemployment and inflation besides.
		var g := clampf(m.households.real_growth(r), -0.2, 0.2)
		var jobless := m.households.unemployment(r) - MarketHouseholds.U_NAT - float(m.households.state.get(r, {}).get("infected", 0.0)) * m.households.jobless_share(m, r)
		var dear := maxf(0.0, m.households.infl_week(r) * 52.0 - INFL_OK)
		var black := float(today.black) / maxf(float(today.gdp), 1.0)
		var stab := float(s.stability) + (rest - float(s.stability)) * STAB_BACK + g * STAB_GROWTH * STAB_BACK \
			- black * STAB_BLACK * STAB_BACK - maxf(0.0, ratio / AUST_ON - 1.0) * STAB_DEBT * STAB_BACK \
			- (STAB_DEBT * STAB_BACK * 0.5 if float(s.factor) < 1.0 else 0.0) \
			- STAB_JOBLESS * maxf(0.0, jobless) * STAB_BACK - STAB_INFL * dear * STAB_BACK
		s.stability = clampf(stab, STAB_MIN, STAB_MAX)
		# Unrest and calm make the news once each way.
		if not bool(s.get("unrest", false)) and float(s.stability) < UNREST:
			s.unrest = true
			m.post_computed("stab:" + r, NEWS_STAB, 1.0, "%s局势动荡" % RegionCatalog.name_of(r), RegionCatalog.name_of(r), _fx_of(r), _fx_move(r, 1))
		elif bool(s.get("unrest", false)) and float(s.stability) > CALM:
			s.unrest = false
			m.post_computed("stab:" + r, NEWS_STAB, 1.0, "%s局势趋稳" % RegionCatalog.name_of(r), RegionCatalog.name_of(r), _fx_of(r), _fx_move(r, -1))
	if _day >= 0 and _day % RATE_DAYS == 0: _set_rates(m)
	if _day >= 0 and _day % QUARTER_DAYS == 0:
		_quarter(m)
		m.households.quarter()
		m.ratings.review(m)
	if _day >= 0 and _day % MarketHouseholds.MIGRATE_DAYS == 0: m.households.month(m)

# --- The public finances (经济系统总策划案 v0.1 G1) ----------------------------------------

## The day's budget: wages and services up to the quarter's budget (the goods
## it bought count against it), an emergency's spending and the interest on
## top; revenue less all that into the treasury, a deficit into bonds.
func _fiscal_day(m: MarketState, r: String, s: Dictionary, today: Dictionary) -> void:
	var rev := float(today.tax)
	if not s.has("budget"): s["budget"] = rev * float(RegionCatalog.info(r).get("budget", 1.0))
	s["q_rev"] = float(s.get("q_rev", 0.0)) + rev
	var budget := float(s.budget) * float(s.factor)
	# G5: the relief at the usual unemployment is part of the budget; only the
	# excess in a slump comes on top (the automatic stabiliser).
	var relief := float(today.get("relief_due", 0.0))
	var in_budget := minf(relief, m.households.usual_relief(r))
	var services := maxf(0.0, budget - float(today.spend) - in_budget)
	today.services = services
	today.gdp = float(today.gdp) + services
	# An emergency: 建材 and 医疗 bought over EMERGENCY_DAYS.
	var em := minf(float(s.get("em_left", 0.0)), float(s.get("em_day", 0.0)))
	if em > 0.0:
		s.em_left = float(s.em_left) - em
		for cat in ["build", "medical"]:
			var market := _book_for(m, r, cat)
			var done := m.actors.place(m, market, em * 0.5 / maxf(m.index(market), 0.05), "region:" + r) if not market.is_empty() and m.actors != null else 0.0
			var em_price := maxf(m.index(market) if not market.is_empty() else m.index(cat), 0.05)
			m.clearing.world_goods(m, r, cat, -(em * 0.5 / em_price - done), em_price, "emergency")
		today.gdp = float(today.gdp) + em
	today["emergency"] = em
	var interest := float(s.debt) * yield_of(m, r) / 365.0
	today["interest"] = interest
	s["last_services"] = services
	var balance := rev - float(today.spend) - services - em - interest - relief
	today["balance"] = balance
	# 资金闭环 H3: the services' non-pay part bought from the region's services;
	# the interest to the bondholders — the households, the banks, abroad.
	# 资金闭环 (压测: 维多利亚's export profits taxed, its budget hiring past its
	# people, wages up 3% a quarter for good): short of hands (unemployment
	# under its usual) the authorities hire fewer and buy the rest of their
	# services — GOV_WAGE × the share of the usual out of work, at least GOV_WAGE_MIN.
	var gov_share := MarketHouseholds.GOV_WAGE
	if m.households.state.has(r):
		gov_share *= clampf(m.households.unemployment(r) / maxf(m.households.natural(r), 1e-6), GOV_WAGE_MIN, 1.0)
	s["last_gov_pay"] = services * gov_share
	m.clearing.spend_services(r, services * (1.0 - gov_share))
	_pay_bondholders(m, r, interest)
	s["q_bal"] = float(s.get("q_bal", 0.0)) + balance
	s.treasury = float(s.treasury) + balance
	if float(s.treasury) < 0.0:
		MoneyAudit.note(m, "bonds", -float(s.treasury), MarketMoney.cur_of_region(r))
		s.debt = float(s.debt) - float(s.treasury)
		s.treasury = 0.0
	elif float(s.debt) > 0.0:
		# A surplus goes on the debt first.
		var repay := minf(float(s.debt), float(s.treasury))
		s.debt = float(s.debt) - repay
		s.treasury = float(s.treasury) - repay
		MoneyAudit.note(m, "bonds", -repay, MarketMoney.cur_of_region(r))

## 资金闭环 H3: a region's bond interest — HH_BONDS to its 职员 / 富裕 households,
## BONDS_BANKED to its currency's pool (paid on to the depositors), abroad the rest.
func _pay_bondholders(m: MarketState, r: String, lmd: float) -> void:
	if lmd <= 0.0: return
	# v0.6 第五期 §3.7 A: by the register (it starts at the split below).
	if m.issues != null:
		m.issues.pay(m, r, lmd)
		return
	var left := lmd
	if m.households.pay_savers(r, lmd * HH_BONDS): left -= lmd * HH_BONDS
	m.clearing.pay_interest(CreditPool.home_of_firm(str(RegionCatalog.info(r).get("cur", "lmd"))), lmd * BONDS_BANKED)
	left -= lmd * BONDS_BANKED
	m.clearing.world_pays(m, r, -left, "bonds_abroad")

## A quarter: the next budget from the last REV_QUARTERS, hostile neighbours,
## a deficit in the news, and a default if it cannot borrow.
func _quarter(m: MarketState) -> void:
	for r in RegionCatalog.ORDER:
		var s: Dictionary = state[r]
		var hist: Array = s.get("rev_hist", [])
		hist.append(float(s.get("q_rev", 0.0)))
		if hist.size() > REV_QUARTERS: hist = hist.slice(hist.size() - REV_QUARTERS)
		s["rev_hist"] = hist
		var mean_q := 0.0
		for x in hist: mean_q += float(x)
		mean_q /= maxf(1.0, hist.size())
		# 资金闭环 (压测: 维多利亚 at 1.08 × its revenue, its spending all coming
		# back as revenue, grew 8% a quarter for good — no one out of work, prices
		# up 130% a year): an overheated region (unemployment under half its usual,
		# or prices up more than OVERHEAT_INFL a year) budgets OVERHEAT_TARGET.
		var target := float(RegionCatalog.info(r).get("budget", 1.0))
		if m.households.unemployment(r) < m.households.natural(r) * 0.5 or m.households.infl_week(r) * 52.0 > OVERHEAT_INFL: target = minf(target, OVERHEAT_TARGET)
		s["budget"] = mean_q / QUARTER_DAYS * target
		var q_rev := float(s.get("q_rev", 0.0))
		var q_bal := float(s.get("q_bal", 0.0))
		s["q_rev"] = 0.0
		s["q_bal"] = 0.0
		s["foes"] = _foes(m, r)
		if q_rev > 0.0 and -q_bal > q_rev * NEWS_DEFICIT:
			m.post_computed("deficit:" + r, NEWS_DEFICIT_ODDS, -q_bal / (q_rev * NEWS_DEFICIT), "%s财政赤字扩大，增发国债" % RegionCatalog.name_of(r), RegionCatalog.name_of(r), _fx_of(r), _fx_move(r, 1))
		if debt_ratio(r) > DEFAULT_R and yield_of(m, r) > DEFAULT_YIELD and m.rng.randf() < DEFAULT_ODDS: _default(m, r)

func _foes(m: MarketState, r: String) -> int:
	var n := 0
	for o in RegionCatalog.ORDER:
		if o == r or MarketTrade.factions_in(o).is_empty() or MarketTrade.factions_in(r).is_empty(): continue
		if m.trade.relation(m, r, o) <= FactionAICatalog.HOSTILE: n += 1
	return n

## A sovereign default: the debt written down, the currency and the region shaken.
func _default(m: MarketState, r: String) -> void:
	var s: Dictionary = state[r]
	# G4 违约连锁: the households held HH_BONDS of it, the lenders BONDS_BANKED (their loss tightens the pool).
	var lost := float(s.debt) * DEFAULT_CUT
	# v0.6 第五期: each holder loses its register's share.
	var by := m.issues.lose(r, lost) if m.issues != null else {"households": lost * HH_BONDS, "pool": lost * BONDS_BANKED}
	if m.households.state.has(r):
		for c in ["clerk", "rich"]:
			var cash: Dictionary = m.households.state[r].cash
			var before := float(cash[c])
			cash[c] = maxf(0.0, float(cash[c]) - float(by.get("households", 0.0)) * (0.4 if c == "clerk" else 0.6))
			MoneyAudit.note(m, "bonds", float(cash[c]) - before, MarketMoney.cur_of_region(r))
	if m.credit != null: m.credit.loss(CreditPool.home_of_firm(str(RegionCatalog.info(r).get("cur", "lmd"))), float(by.get("pool", 0.0)))
	s.debt = float(s.debt) * (1.0 - DEFAULT_CUT)
	if m.funds != null: m.funds.write_down(r, DEFAULT_CUT)
	s["defaulted"] = m.t
	s.stability = clampf(float(s.stability) + DEFAULT_STAB, STAB_MIN, STAB_MAX)
	for b in _fx_of(r): m.jump_book(b, DEFAULT_FX)
	m.post_news("%s政府债务违约" % RegionCatalog.name_of(r), RegionCatalog.name_of(r), _fx_of(r), _fx_move(r, 1))

## A year's revenue: the last quarters' mean × the quarters in a year.
func year_revenue(r: String) -> float:
	var s: Dictionary = state.get(r, {})
	var hist: Array = s.get("rev_hist", [])
	if hist.is_empty(): return float(s.get("budget", 0.0)) * 365.0
	var mean_q := 0.0
	for x in hist: mean_q += float(x)
	return mean_q / hist.size() * 365.0 / QUARTER_DAYS

## Debt against a year's revenue (a region that raises almost nothing is
## measured against REV_FLOOR of its GDP instead).
const REV_FLOOR := 0.03

func debt_ratio(r: String) -> float:
	var dd := days_of(r)
	var gdp_year := float(dd[-1].gdp) * 365.0 if not dd.is_empty() else 0.0
	return float(state.get(r, {}).get("debt", 0.0)) / maxf(maxf(year_revenue(r), gdp_year * REV_FLOOR), 1.0)

## The premium its bonds pay over the policy rate: debt and unrest.
func premium(r: String) -> float:
	return PREM_BASE + PREM_DEBT * maxf(0.0, debt_ratio(r) - PREM_FREE) + PREM_STAB * maxf(0.0, 50.0 - stability(r)) / 50.0

## The yield on its bonds, a year.
func yield_of(m: MarketState, r: String) -> float:
	var cur := str(RegionCatalog.info(r).get("cur", ""))
	var base := m.policy_rate(cur) if Currencies.LIST.has(cur) else GOLD_RATE
	return maxf(0.0, base + premium(r))

## G4: what the regions owe, by the currency of their bonds (the pools' demand).
func borrowing(issues: MarketIssues = null) -> Dictionary:
	var out := {}
	for r in RegionCatalog.ORDER:
		var cur := CreditPool.home_of_firm(str(RegionCatalog.info(r).get("cur", "lmd")))
		# v0.6 第五期: the pool's share of the register.
		var banked := issues.share(r, "pool") if issues != null else BONDS_BANKED
		out[cur] = float(out.get(cur, 0.0)) + float(state.get(r, {}).get("debt", 0.0)) * banked
	return out

## The share of a region's bonds its currency's lenders hold (the rest: the
## households, the macro fund, abroad).
const BONDS_BANKED := 0.05
## G4: the share of a region's bonds its own households hold (what a default takes from their savings).
const HH_BONDS := 0.3

## The region whose bonds are in `cur`, "" if none keeps a ledger.
static func of_currency(cur: String) -> String:
	for r in RegionCatalog.ORDER:
		if str(RegionCatalog.info(r).get("cur", "")) == cur: return r
	return ""

## 事件钩子 "spend": an emergency of `days` of the region's budget (of its
## budget, not its GDP: a region that raises little cannot spend a GDP).
func emergency(r: String, days: float) -> void:
	if not state.has(r): return
	var s: Dictionary = state[r]
	s["em_left"] = float(s.get("em_left", 0.0)) + float(s.get("budget", 0.0)) * days
	s["em_day"] = float(s.em_left) / EMERGENCY_DAYS

## Where the authorities buy a category: a book of a faction at home, else the cheapest.
func _book_for(m: MarketState, r: String, cat: String) -> String:
	for f in FactionCatalog.trading():
		if RegionCatalog.of_faction(f) == r and m.books.has("%s:%s" % [f, cat]): return "%s:%s" % [f, cat]
	return MarketActors.best_seller(m, "", cat)

## §1.3: the policy rate moves toward neutral + prices + growth + stability.
func _set_rates(m: MarketState) -> void:
	for r in RegionCatalog.ORDER:
		var cur := str(RegionCatalog.info(r).cur)
		if not Currencies.LIST.has(cur) or Currencies.info(cur).has("peg"): continue
		var s: Dictionary = state[r]
		# G2: the households' price index (4-week means), not the pack basket's week;
		# 事件与模拟对接修订案 v0.2 §3.5: an inflation event's extra rise on top.
		var infl := m.households.infl_week(r) + m.hooks.take_infl(r)
		s.basket = _basket(m, r)
		# Kept for the purchasing-power drift of the currency's anchor (MarketTrade._ppp).
		s.infl = infl
		# v0.6 第二期 §3.4 A: the neutral rate moves with long-run inflation and
		# real growth; the money's growth over its target is one more input.
		m.monetary.observe(m, cur, r)
		m.monetary.currency_week(m, cur, r)
		var neutral := m.monetary.neutral_of(cur)
		var target := clampf(neutral + RATE_INFL * infl + RATE_GROWTH * clampf(growth(r), -0.2, 0.2) + RATE_STAB * (60.0 - float(s.stability)) / 60.0 + m.monetary.money_term(cur),
			neutral - RATE_BAND, neutral + RATE_BAND)
		var now := float(m.policy.get(cur, neutral))
		m.policy[cur] = maxf(-0.01, now + (target - now) * RATE_STEP)
		var moved := float(m.policy[cur]) - now
		# A rise strengthens the currency: fewer units to the 赤金, the book down.
		if absf(moved) >= NEWS_RATE:
			m.post_computed("rate:" + r, NEWS_RATE_ODDS, absf(moved) / NEWS_RATE, "%s央行%s政策利率至 %.2f%%" % [RegionCatalog.name_of(r), "上调" if moved > 0.0 else "下调", float(m.policy[cur]) * 100.0],
				RegionCatalog.name_of(r), _fx_of(r), _fx_move(r, -1 if moved > 0.0 else 1))

	m.monetary.neutral_quarter(m)

## The region's currency book, if it has one (赤金 has none).
func _fx_of(r: String) -> Array:
	var cur := str(RegionCatalog.info(r).cur)
	return [Currencies.book(cur)] if Currencies.LIST.has(cur) else []

func _fx_move(r: String, sign: int) -> Dictionary:
	var out := {}
	for b in _fx_of(r): out[b] = sign
	return out

# --- Regional indices (v0.2 §5.5, 用户 2026-11-25: 做地区指数) ------------------------------

## "reg:<region>" -> Book: listed firms' market value, chained by a divisor so
## a listing or delisting never jumps it; a region with none listed follows its
## economy at book value — its private firms' equity and its factions'
## industries (用户 2026-11-28: 用当地的小企业和势力实业算; before, GDP ×
## stability, which only moved at the day close and on news). Shown as 1000 ×
## the index. "comp:<faction>" -> Book: the faction's composite (below).
var books := {}
## Book values move at the day close (wages, tax, the day's sales paid in) and
## would step there: they are followed over ACCT_HALF instead.
const ACCT_HALF := 86400.0
## A faction's industries are worth INDUSTRY_DAYS of what they make.
const INDUSTRY_DAYS := 90.0
## Capital is worth less than in proportion to its goods' spot price: valued at
## price^PRICE_ELASTIC (at 1, Sami's thin books moved its index 0.45% a minute,
## three times a listed region's).
const PRICE_ELASTIC := 0.4
var comp_state := {}     # faction -> {div, acct, t}

static func index_id(r: String) -> String:
	return "reg:" + r

static func region_of_index(id: String) -> String:
	return id.substr(4) if id.begins_with("reg:") else ""

## Each region's firms in one pass: {region: {cap, listed[], acct, px_w, priv[]}}
## (a private firm's equity, and that equity × its goods' line price).
static var _firm_region := {}
func _firm_groups(m: MarketState) -> Dictionary:
	var out := {}
	if m.firms == null: return out
	for id in m.firms.firms:
		var r: String = _firm_region.get(id, "")
		if r.is_empty():
			r = RegionCatalog.of_firm(str(id))
			_firm_region[id] = r
		if not out.has(r): out[r] = {"cap": 0.0, "listed": [], "acct": 0.0, "px_w": 0.0, "priv": []}
		var g: Dictionary = out[r]
		if m.firms.is_listed(str(id)):
			g.cap += m.firms.market_cap_lmd(str(id))
			g.listed.append(str(id))
			continue
		var e := maxf(0.0, m.firms.equity(str(id)))
		var o: Dictionary = FirmCatalog.info(str(id)).get("out", {})
		var px := 0.0
		var sw := 0.0
		for cat in o:
			px += float(o[cat]) * MarketActors.cat_price(m, str(cat))
			sw += float(o[cat])
		g.acct += e
		g.px_w += e * (px / sw if sw > 0.0 else 1.0)
		g.priv.append(str(id))
	return out

## What the index measures now: its listed firms at market value, its private
## firms at their equity (followed; their goods' prices ^PRICE_ELASTIC) and its
## factions at their value (industries and books: 用户 2026-11-28 "把龙门商会、
## 鼠王下城区归到龙门指数里；莱茵生命归到哥伦比亚，其他同理"); with none of
## them, its GDP × stability. [value, the constituents].
func _index_value(m: MarketState, r: String, groups = null) -> Array:
	if groups == null:
		groups = _firm_groups(m)
		_fv.clear()
	var g: Dictionary = groups.get(r, {"cap": 0.0, "listed": [], "acct": 0.0, "px_w": 0.0, "priv": []})
	var v := float(g.cap)
	var facs: Array = []
	if m.actors != null:
		for f in m.actors.factions:
			if RegionCatalog.of_faction(str(f)) != r: continue
			v += faction_value(m, str(f))
			facs.append(str(f))
	if not g.priv.is_empty():
		var s: Dictionary = state[r]
		s["idx_acct"] = _follow(float(s.get("idx_acct", -1.0)), float(g.acct), m.t - int(s.get("idx_t", m.t)))
		s["idx_t"] = m.t
		var px := pow(maxf(float(g.px_w) / float(g.acct), 0.01), PRICE_ELASTIC) if float(g.acct) > 0.0 else 1.0
		v += float(s.idx_acct) * px
	if not g.listed.is_empty() or not g.priv.is_empty() or not facs.is_empty():
		return [v, "idx:" + ",".join(g.listed) + "|" + ",".join(g.priv) + "|" + ",".join(facs)]
	var d := days_of(r)
	var gdp := 0.0
	var n := mini(7, d.size())
	for k in range(n): gdp += float(d[d.size() - 1 - k].gdp)
	gdp = gdp / n if n > 0 else 1.0
	# The window still filling (the first 7 days) re-chains each day, so it never jumps.
	return [maxf(gdp, 1.0) * (0.8 + 0.4 * stability(r) / 100.0), "gdp:%d" % n]

## At most once in INDEX_GAP seconds (a 1-minute candle; online that is every
## fourth step); catching up in coarse steps, once a round as before (0.6 ms a
## time: every minute put 0.7 s on a week's catch-up).
const INDEX_GAP := 60
var _index_t := -1

func _step_indices(m: MarketState, dt: int = 16) -> void:
	var gap := INDEX_GAP if dt < 120 else MarketActors.ROUND
	if _index_t >= 0 and m.t - _index_t < gap and m.t >= _index_t: return
	_index_t = m.t
	var lt := MarketState.local(m.t)
	var groups := _firm_groups(m)
	_fv.clear()
	for r in RegionCatalog.ORDER:
		var id := index_id(r)
		var b: MarketState.Book = books.get(id)
		var s: Dictionary = state[r]
		var vk := _index_value(m, r, groups)
		if b == null:
			b = MarketState.Book.new()
			b.id = id
			b.i = 1.0
			b.mu = 1.0
			b.wp = 1.0
			b.w0 = m.t
			books[id] = b
			s.idx_div = float(vk[0])
			s.idx_set = str(vk[1])
		# A new constituent (or the switch from GDP to firms): the divisor moves, the index does not.
		if str(s.get("idx_set", "")) != str(vk[1]) or float(s.get("idx_div", 0.0)) <= 0.0:
			s.idx_div = float(vk[0]) / maxf(b.i, 1e-6)
			s.idx_set = str(vk[1])
		var old := b.i
		b.i = clampf(float(vk[0]) / maxf(float(s.idx_div), 1e-6), 0.01, 100.0)
		b.candle(lt, old, 0.0)
	if m.actors != null:
		for f in m.actors.factions: _step_composite(m, str(f), lt)

## `prev` followed toward `now` over ACCT_HALF (`dt` seconds on); the first time, `now`.
static func _follow(prev: float, now: float, dt: int) -> float:
	if prev < 0.0: return now
	return now + (prev - now) * pow(0.5, float(maxi(dt, 0)) / ACCT_HALF)

## A faction's own price for `cat`: its book (its basis and local quote in), else the line.
static func _own_px(m: MarketState, f: String, cat: String) -> float:
	var own := MarketActors.book_of(m, f, cat)
	return m.index(own) if not own.is_empty() else MarketActors.cat_price(m, cat)

## Its industries' worth: INDUSTRY_DAYS of what they make (its output and
## capacity in), at its own prices.
func industry_value(m: MarketState, f: String) -> float:
	var a: Dictionary = m.actors.factions.get(f, {})
	if a.is_empty(): return 0.0
	var make: Dictionary = FactionAICatalog.info(f).get("make", {})
	var k := float(a.get("out_k", 1.0)) * float(caps.get(f, 1.0))
	var v := 0.0
	for cat in make: v += float(make[cat]) * k * pow(maxf(_own_px(m, f, str(cat)), 0.01), PRICE_ELASTIC)
	return v * INDUSTRY_DAYS

# --- Faction composites (用户 2026-11-28: 龙门、下城区等指数线高度一致) ---------------------

## A faction's value: its industries plus its books (cash, bills, goods at its
## own prices, shares, less debt — followed over ACCT_HALF). Once a step.
var _fv := {}
func faction_value(m: MarketState, f: String) -> float:
	if _fv.has(f): return float(_fv[f])
	var a: Dictionary = m.actors.factions[f]
	var acct := float(a.cash) + float(a.get("bills", 0.0)) - float(a.debt)
	for cat in a.inv: acct += float(a.inv[cat]) * _own_px(m, f, str(cat))
	if m.firms != null:
		for firm in a.shares: acct += float(a.shares[firm]) * m.firms.share_price_lmd(str(firm))
	if not comp_state.has(f): comp_state[f] = {"div": 0.0, "acct": -1.0, "t": m.t}
	var cs: Dictionary = comp_state[f]
	cs.acct = _follow(float(cs.acct), acct, m.t - int(cs.t))
	cs.t = m.t
	var ind := industry_value(m, f)
	var v := maxf(float(cs.acct) + ind, maxf(ind * 0.1, 1.0))
	_fv[f] = v
	return v

## "comp:<faction>": its value, chained to start where MarketState.composite
## (the mean of its books' prices, which every faction's shared nearly — the
## pack lines) stood. Before, its chart, its sparkline and its day change were
## all read off the pack lines. A faction that is also a listed firm (企鹅物流:
## no industries of its own, its staff are the firm's) adds the firm at its
## market value (in its region's index the firm counts once, as a listed firm).
func _comp_value(m: MarketState, f: String) -> float:
	var v := faction_value(m, f)
	if m.firms != null and m.firms.firms.has(f) and m.firms.is_listed(f): v += m.firms.market_cap_lmd(f)
	return v

func _step_composite(m: MarketState, f: String, lt: int) -> void:
	var id := "comp:" + f
	var v := _comp_value(m, f)
	var cs: Dictionary = comp_state[f]
	var b: MarketState.Book = books.get(id)
	if b == null:
		b = MarketState.Book.new()
		b.id = id
		b.i = maxf(m.composite(f), 0.05)
		b.mu = 1.0
		b.wp = 1.0
		b.w0 = m.t
		books[id] = b
		cs.div = 0.0
	if float(cs.div) <= 0.0: cs.div = v / maxf(b.i, 1e-6)
	var old := b.i
	b.i = clampf(v / maxf(float(cs.div), 1e-6), 0.01, 100.0)
	b.candle(lt, old, 0.0)

# --- Reading -----------------------------------------------------------------------------------

func days_of(r: String) -> Array:
	return state.get(r, {}).get("days", [])

## The last closed day's value of `key` (gdp, tax, spend…).
func last(r: String, key: String) -> float:
	var d := days_of(r)
	return float(d[-1].get(key, 0.0)) if not d.is_empty() else 0.0

## GDP over the last 7 days against the 7 before (0 until there are 14).
func growth(r: String) -> float:
	var d := days_of(r)
	if d.size() < 14: return 0.0
	var a := 0.0
	var b := 0.0
	for i in range(7):
		a += float(d[d.size() - 1 - i].gdp)
		b += float(d[d.size() - 8 - i].gdp)
	return a / maxf(b, 1.0) - 1.0

## Debt in days of GDP (the last 7 days' mean).
func debt_days(r: String) -> float:
	var d := days_of(r)
	if d.is_empty(): return 0.0
	var n := mini(7, d.size())
	var sum := 0.0
	for i in range(n): sum += float(d[d.size() - 1 - i].gdp)
	return float(state[r].debt) / maxf(sum / n, 1.0)

func stability(r: String) -> float:
	return float(state.get(r, {}).get("stability", 50.0))

func to_data() -> Dictionary:
	var b_data := {}
	for id in books: b_data[id] = (books[id] as MarketState.Book).to_data()
	return {"state": state.duplicate(true), "caps": caps.duplicate(), "day": _day, "books": b_data, "comp": comp_state.duplicate(true)}

func load_data(d: Dictionary) -> void:
	state = (d.get("state", {}) as Dictionary).duplicate(true) if d.get("state") is Dictionary else {}
	caps = (d.get("caps", {}) as Dictionary).duplicate() if d.get("caps") is Dictionary else {}
	_day = int(d.get("day", -1))
	comp_state = (d.get("comp", {}) as Dictionary).duplicate(true) if d.get("comp") is Dictionary else {}
	for r in RegionCatalog.ORDER:
		if not state.has(r): state.clear()
	books.clear()
	var b_data: Dictionary = d.get("books", {}) if d.get("books") is Dictionary else {}
	for id in b_data:
		var b := MarketState.Book.new()
		b.id = str(id)
		b.load(b_data[id])
		books[id] = b
