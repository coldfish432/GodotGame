class_name MarketHouseholds
extends RefCounted

## 经济系统总策划案 v0.1 G2 (用户 2026-11-26: 都按默认): the households, three
## classes a region (劳工 / 职员 / 富裕), the infected a share of the workers.
## Every day (from MarketRegions._day_close, before the region spends):
## the wage bill its employers paid (factions' industries, firms, the
## authorities) is the jobs at the going wage, so unemployment; the classes
## take their share of it, the unemployed a relief the region pays; income tax
## by class; they spend by class on packs (orders on the region's books) and
## services, and save the rest (deposits: part of the currency's credit pool,
## paid interest). A consumer price index from their basket (4-week means, so
## not the pack lines' swings) is what the central bank reads; unemployment,
## prices and real income move stability. Wages follow unemployment a quarter
## at a time; people drift from a region in turmoil to a calm one.
## Amounts are 龙门币 a day, as MarketRegions.

const STRATA := ["labor", "clerk", "rich"]
## People, 百万 (relative sizes after the original: 乌萨斯 and 哥伦比亚 large,
## 谢拉格 and 萨米 small, 龙门 dense on its city).
const POP := {"lungmen": 6.0, "columbia": 30.0, "kazimierz": 12.0, "siracusa": 8.0, "ursus": 40.0,
	"kjerag": 1.5, "sami": 1.0, "rim": 5.0, "victoria": 25.0}
const SHARE := {"labor": 0.6, "clerk": 0.3, "rich": 0.1}
## Of the wage bill, each class's share; the rich take most dividends and interest besides.
const WAGE_SPLIT := {"labor": 0.45, "clerk": 0.40, "rich": 0.15}
const PARTICIPATION := 0.6
## What a class spends of what it keeps, and of its savings a day.
## v0.6 第二期 §3.4 J (Q48: 工资的 85%): the classes' shares, by the wage split a
## mean of 0.85 (before 0.9 / 0.75 / 0.5, a mean of 0.78, with 1% of savings
## spent a day on top; with the savings spent at WEALTH_DRAW it left 22% of pay saved).
const MPC := {"labor": 0.95, "clerk": 0.84, "rich": 0.6}
## (v0.6 第二期 §3.4 J: replaced by MarketMonetary.WEALTH_DRAW; kept for reference.)
const DRAW := 0.01
const SEED_DAYS := 30.0
## Of what it spends, the share on packs (the rest on services), and its basket.
const PACK_SHARE := {"labor": 0.55, "clerk": 0.45, "rich": 0.3}
const BASKET := {
	"labor": {"crop": 0.35, "fuel": 0.2, "medical": 0.2, "cold": 0.15, "contraband": 0.1},
	"clerk": {"crop": 0.2, "medical": 0.15, "electronic": 0.25, "fuel": 0.15, "trinket": 0.15, "cold": 0.1},
	"rich": {"trinket": 0.35, "elite": 0.2, "electronic": 0.2, "medical": 0.1, "crop": 0.15},
}
## How much a dear category is bought less: weight × price^−ELASTIC.
const ELASTIC := 0.5
## Calibration (§12 Q4: 先按较小的比例): the packs bought become orders at this share.
const PACK_SCALE := 0.3
## Income tax by class against the region's rate (progressive).
const PROGRESSIVE := {"labor": 0.6, "clerk": 1.0, "rich": 1.5}
## The going unemployment, how wages follow it a quarter, the relief.
const U_NAT := 0.06
const WAGE_ADJ := 0.3
const WAGE_STEP := 0.03
const RELIEF := 0.4
## The infected: a share of the workers by region, half as employable, more on medicine.
const INFECTED := {"lungmen": 0.05, "columbia": 0.03, "kazimierz": 0.06, "siracusa": 0.04, "ursus": 0.12,
	"kjerag": 0.01, "sami": 0.02, "rim": 0.08, "victoria": 0.06}
const INFECTED_JOBLESS := 0.5
const INFECTED_MEDICAL := 0.5
## 资金闭环与帧数策划案 H6 §9A (用户 2026-11-27: 都默认): the infected's share
## moves. Events add points (天灾直击 +2 on its region, 新变种 +1, 疫情通报 +0.5
## everywhere, 矿场被洗劫 +0.3 in 乌萨斯); at most INFECTED_MAX_X × the region's
## usual and INFECTED_CAP. 矿石病 has no cure: the excess fades (deaths, leaving,
## new people) with a half-life of INFECTED_HALF_DAYS (45 days); 缓解药 (X14 confirmed)
## lets them work — INFECTED_JOBLESS_DRUG out of work — for DRUG_DAYS.
const INFECT_EVENTS := {"X7": {"@": 0.02}, "X21": {"@": 0.01}, "X5": {"*": 0.005}, "U2": {"ursus": 0.003}}
const INFECTED_MAX_X := 3.0
const INFECTED_CAP := 0.30
## 用户 2026-11-27: 改低 (180 → 45: at ×8 the outbreaks come every Rhodes day; 180 kept 乌萨斯 near the cap).
const INFECTED_HALF_DAYS := 45.0
const DRUG_EVENT := "X14"
const DRUG_DAYS := 60
const INFECTED_JOBLESS_DRUG := 0.3
## A rise of more than INFECT_STAB_OVER in 28 days costs INFECT_STAB stability a point.
const INFECT_STAB_OVER := 0.01
const INFECT_STAB := 3.0
## The news: past INFECT_NEWS_HIGH over the usual (odds INFECT_NEWS_ODDS), back under INFECT_NEWS_LOW (odds INFECT_NEWS_BACK_ODDS).
const INFECT_NEWS_HIGH := 0.02
const INFECT_NEWS_LOW := 0.01
const INFECT_NEWS_ODDS := 0.5
const INFECT_NEWS_BACK_ODDS := 0.3
## Until G3 books them: a firm's wages as a share of its revenue; the
## authorities' services spending, its wage share.
const FIRM_WAGE := 0.2
const GOV_WAGE := 0.7
## The share of the pool's rate paid on deposits.
const DEPOSIT_RATE := 0.5
## People: growth a year; past MIGRATE_STAB and MIGRATE_U, MIGRATE_SHARE a
## month leaves for the calmest region.
const GROWTH_YEAR := 0.02
const MIGRATE_DAYS := 28
const MIGRATE_STAB := 30.0
const MIGRATE_U := 0.12
const MIGRATE_SHARE := 0.01
## The price index: the packs' share of it (the rest follows wages, sticky).
const CPI_PACKS := 0.35
## The packs enter it smoothed (a fortnight's half-life): a price index is not a ticker.
const CPI_HALF_DAYS := 14.0
const CPI_WINDOW := 28
const KEEP := 60

var state := {}   # region -> {pop, wage, wage0, u, infected, cash: {class}, cpi: [], inc: [], cons, pack, services, relief, tax}
var _month := -1

static func blank(r: String) -> Dictionary:
	var cash := {}
	for s in STRATA: cash[s] = 0.0
	return {"pop": float(POP.get(r, 1.0)), "infected": float(INFECTED.get(r, 0.03)), "u": U_NAT, "cash": cash, "cpi": [], "inc": [], "bills": []}

func start() -> void:
	state.clear()
	for r in RegionCatalog.ORDER: state[r] = blank(str(r))

func labor_force(r: String) -> float:
	return float(state[r].pop) * PARTICIPATION

## The day's wage bill: the factions' industries (booked as they paid), the
## firms (FIRM_WAGE of revenue until G3), the authorities (yesterday's services).
func wage_bill(today: Dictionary, gov_wages: float) -> float:
	# 资金闭环: the firms book what they pay (G3); no estimate from their revenue (it came from nowhere).
	return float(today.get("wages", 0.0)) + float(today.get("firm_wages", 0.0)) + gov_wages

## The day (MarketRegions._day_close): returns the relief the region owes.
func day_close(m: MarketState, r: String, today: Dictionary, gov_wages: float) -> float:
	if not state.has(r): state[r] = blank(r)
	var h: Dictionary = state[r]
	var bill := wage_bill(today, gov_wages)
	var lf := labor_force(r)
	var inf := float(h.infected)
	# Jobs follow a week's wage bills (the employers' days do not all close on the region's step).
	_keep(h, "bills", bill)
	var bills: Array = h.bills
	var bill_week := 0.0
	var nb := mini(7, bills.size())
	for i in range(nb): bill_week += float(bills[bills.size() - 1 - i])
	bill_week /= maxf(1.0, nb)
	# The first week sets the going wage (the employers' bills are still filling in:
	# the authorities' pay comes a day late, the armies' at the close).
	# 资金闭环: over the first CPI_WINDOW days (the opening savings lift the
	# spending, the firms grow into it; a week's wage read them as full employment).
	if not h.has("wage") or float(h.wage) <= 0.0 or (h.cpi as Array).size() < CPI_WINDOW:
		h["wage"] = bill_week / maxf(lf * (1.0 - U_NAT - inf * jobless_share(m, r)), 1e-6)
		h["wage0"] = float(h.wage)
	# 资金闭环: the households start with savings, SEED_DAYS of their pay (from
	# nowhere they started with none, spent little for a month, and every small
	# service firm failed together); booked once, as the central bank's.
	if not bool(h.get("seeded", false)) and bill > 0.0:
		h["seeded"] = true
		for s in STRATA:
			h.cash[s] = float(h.cash[s]) + bill * float(WAGE_SPLIT[s]) * SEED_DAYS
			MoneyAudit.note(m, "central", bill * float(WAGE_SPLIT[s]) * SEED_DAYS, MarketMoney.cur_of_region(r))
	var jobs := bill_week / maxf(float(h.wage), 1e-9)
	var u := clampf(1.0 - jobs / maxf(lf, 1e-9) + inf * jobless_share(m, r), 0.0, 0.6)
	h.u = u
	var relief := u * lf * float(h.wage) * RELIEF
	var rate := float(RegionCatalog.info(r).get("income", 0.0))
	var spend := {}
	var mpc_x := m.monetary.mpc_mult(m, r)
	h["mpc_x"] = mpc_x
	var total_tax := 0.0
	var total_cons := 0.0
	var total_pack := 0.0
	var disposable := 0.0
	for s in STRATA:
		var income := bill * float(WAGE_SPLIT[s]) + (relief if s == "labor" else 0.0)
		var tax := (bill * float(WAGE_SPLIT[s])) * rate * float(PROGRESSIVE[s])
		var keep := income - tax
		# v0.6 第二期 §3.4 C / J: of what it keeps, by class, less when the real
		# deposit rate is high; of its savings, a little (a wealth effect).
		var cons := maxf(0.0, keep * float(MPC[s]) * mpc_x + float(h.cash[s]) * MarketMonetary.WEALTH_DRAW)
		h.cash[s] = maxf(0.0, float(h.cash[s]) + keep - cons)
		total_tax += tax
		total_cons += cons
		disposable += keep
		var packs := cons * float(PACK_SHARE[s])
		total_pack += packs
		var basket: Dictionary = BASKET[s]
		var weights := {}
		var wsum := 0.0
		for cat in basket:
			var w := float(basket[cat])
			if s == "labor" and cat == "medical": w *= 1.0 + inf * INFECTED_MEDICAL / 0.05
			if not m.lines.has(cat): continue
			w *= pow(maxf(m.index(str(cat)), 0.05), -ELASTIC)
			weights[cat] = w
			wsum += w
		for cat in weights: spend[cat] = float(spend.get(cat, 0.0)) + packs * float(weights[cat]) / maxf(wsum, 1e-9)
	# 资金闭环 §7.1: the rich's share of the households' income — their pay, and
	# the rent, dividends and interest paid to them since yesterday.
	var cap_rich := float(h.get("capital_in", 0.0))
	var cap_all := float(h.get("capital_all", 0.0))
	h["capital_in"] = 0.0
	h["capital_all"] = 0.0
	var all_in := bill + relief + cap_all
	h["rich_share"] = (bill * float(WAGE_SPLIT.rich) + cap_rich) / all_in if all_in > 0.0 else float(WAGE_SPLIT.rich)
	today.tax = float(today.tax) + total_tax
	today["income_tax"] = total_tax
	today["consumption"] = total_cons
	today["hh_services"] = total_cons - total_pack
	today["relief"] = relief
	today["unemployment"] = u
	h["cons"] = total_cons
	h["services"] = total_cons - total_pack
	# The first week's spending is what the service firms measure against (G3).
	if not h.has("cons0") and (h.cpi as Array).size() >= 7: h["cons0"] = total_cons
	# The packs: one order a category on the region's book.
	# 资金闭环 H2/H3: PACK_SCALE of it on the books (their keepers paid); the rest
	# in the shops, the region's makers paid; the services into the region's pool.
	for cat in spend:
		var placed := 0.0
		if m.actors != null and m.regions != null:
			var market := m.regions._book_for(m, r, str(cat))
			if not market.is_empty(): placed = m.actors.place(m, market, float(spend[cat]) * PACK_SCALE / maxf(m.index(market), 0.05), "hh:" + r) * m.index(market)
		m.clearing.retail(m, r, str(cat), float(spend[cat]) - placed)
	var in_packs := 0.0
	for cat in spend: in_packs += float(spend[cat])
	m.clearing.spend_services(r, total_cons - in_packs)
	# The price index: the basket on the region's books, and wages.
	var px := 0.0
	var pw := 0.0
	for s in STRATA:
		for cat in BASKET[s]:
			if not m.lines.has(cat): continue
			var market := m.regions._book_for(m, r, str(cat)) if m.regions != null else str(cat)
			var w := float(BASKET[s][cat]) * float(SHARE[s])
			px += w * (m.index(market) if not market.is_empty() else m.index(str(cat)))
			pw += w
	var k := 1.0 - pow(0.5, 1.0 / CPI_HALF_DAYS)
	# 地区本币计价 v0.2: the packs in the region's own money (a weaker currency, dearer imports).
	var raw := px / maxf(pw, 1e-9) / maxf(MarketMoney.q(m, MarketMoney.cur_of_region(r)), 1e-6)
	h["px"] = float(h.get("px", raw)) * (1.0 - k) + raw * k
	var cpi := CPI_PACKS * float(h.px) + (1.0 - CPI_PACKS) * float(h.wage) / maxf(float(h.get("wage0", h.wage)), 1e-9)
	_keep(h, "cpi", cpi)
	_keep(h, "inc", disposable / maxf(float(h.pop), 1e-9) / maxf(cpi, 1e-9))
	# People.
	h.pop = float(h.pop) * (1.0 + GROWTH_YEAR / 365.0)
	_infected_day(m, r, h)
	return relief

# --- H6: the infected -----------------------------------------------------------------------

## Out of work among the infected: half, less while 缓解药 lasts.
func jobless_share(m: MarketState, r: String) -> float:
	var until := int(state.get(r, {}).get("drug_until", 0))
	var now := m.t if m != null else _now
	return INFECTED_JOBLESS_DRUG if until > now else INFECTED_JOBLESS

var _now := 0

static func usual_infected(r: String) -> float:
	return float(INFECTED.get(r, 0.03))

## An event (MarketEventHooks.on_fire): the infected it adds, or the cure it confirms.
func on_event(m: MarketState, id: String, own: String, phase: String) -> void:
	if id == DRUG_EVENT and phase == "true":
		for r in state: state[r]["drug_until"] = m.t + DRUG_DAYS * 86400
		return
	if phase != "" or not INFECT_EVENTS.has(id): return
	var add: Dictionary = INFECT_EVENTS[id]
	for key in add:
		var targets: Array = state.keys() if str(key) == "*" else ([own] if str(key) == "@" else [str(key)])
		for r in targets:
			if not state.has(str(r)): continue
			infect(m, str(r), float(add[key]))

## `pp` (a share: 0.02 = 2 points) more of the region's people infected.
func infect(m: MarketState, r: String, pp: float) -> void:
	var h: Dictionary = state[r]
	var cap := minf(usual_infected(r) * INFECTED_MAX_X, INFECTED_CAP)
	var before := float(h.infected)
	h.infected = clampf(before + pp, 0.0, maxf(cap, before))
	var added := float(h.infected) - before
	if added <= 0.0: return
	# A fast rise shakes the region.
	var hist: Array = h.get("inf_hist", [])
	var month_ago := float(hist[maxi(0, hist.size() - 28)]) if not hist.is_empty() else before
	var rise := float(h.infected) - month_ago
	if rise > INFECT_STAB_OVER and m != null and m.regions != null: m.regions.shake(r, -INFECT_STAB * added * 100.0)
	_infected_news(m, r)

## The day: the excess fades; its history; the news.
func _infected_day(m: MarketState, r: String, h: Dictionary) -> void:
	_now = m.t
	var base := usual_infected(r)
	if float(h.infected) > base: h.infected = base + (float(h.infected) - base) * pow(0.5, 1.0 / INFECTED_HALF_DAYS)
	_keep(h, "inf_hist", float(h.infected))
	_infected_news(m, r)

func _infected_news(m: MarketState, r: String) -> void:
	if m == null: return
	var h: Dictionary = state[r]
	var over := float(h.infected) - usual_infected(r)
	var name := RegionCatalog.name_of(r)
	if over >= INFECT_NEWS_HIGH and not bool(h.get("inf_high", false)):
		h["inf_high"] = true
		m.post_computed("infected:" + r, INFECT_NEWS_ODDS, 1.0, "%s感染者人数激增" % name, name, ["medical"], {"medical": 1})
	elif over < INFECT_NEWS_LOW and bool(h.get("inf_high", false)):
		h["inf_high"] = false
		m.post_computed("infected_back:" + r, INFECT_NEWS_BACK_ODDS, 1.0, "%s感染者人数回落" % name, name)

static func _keep(h: Dictionary, key: String, v: float) -> void:
	if not h.has(key): h[key] = []
	var a: Array = h[key]
	a.append(v)
	if a.size() > KEEP: h[key] = a.slice(a.size() - KEEP)

## A window's mean against the one before (each `n` days), 0 without history.
static func _change(a: Array, n: int) -> float:
	if a.size() < 2: return 0.0
	var k := mini(n, a.size() / 2)
	var now := 0.0
	var before := 0.0
	for i in range(k):
		now += float(a[a.size() - 1 - i])
		before += float(a[a.size() - 1 - k - i])
	return now / maxf(before, 1e-12) - 1.0

## Inflation: the price index's 4-week mean against the 4 weeks before, as a
## week's worth (the central bank's rule and the PPP drift read a week).
func infl_week(r: String) -> float:
	if not state.has(r): return 0.0
	return _change(state[r].cpi, CPI_WINDOW) * 7.0 / CPI_WINDOW

## Real income per head: the 4 weeks against the 4 before.
func real_growth(r: String) -> float:
	if not state.has(r): return 0.0
	return _change(state[r].inc, CPI_WINDOW)

## The region's wage against its first (G3: what a firm's staff costs follow).
func wage_index(r: String) -> float:
	var h: Dictionary = state.get(r, {})
	if not h.has("wage") or not h.has("wage0"): return 1.0
	return clampf(float(h.wage) / maxf(float(h.wage0), 1e-12), 0.5, 2.0)

## The usual unemployment: U_NAT and the infected who cannot find work.
func natural(r: String) -> float:
	return U_NAT + float(state.get(r, {}).get("infected", 0.0)) * jobless_share(null, r)

## The relief owed at the usual unemployment (the budget's share of it).
func usual_relief(r: String) -> float:
	var h: Dictionary = state.get(r, {})
	return natural(r) * labor_force(r) * float(h.get("wage", 0.0)) * RELIEF if h.has("wage") else 0.0

func unemployment(r: String) -> float:
	return float(state.get(r, {}).get("u", U_NAT))

## A quarter (MarketRegions._quarter): wages follow unemployment.
func quarter() -> void:
	for r in state:
		var h: Dictionary = state[r]
		if not h.has("wage"): continue
		h.wage = float(h.wage) * (1.0 + clampf(WAGE_ADJ * (natural(str(r)) - float(h.u)), -WAGE_STEP, WAGE_STEP))

## A month: people leave a region in turmoil for the calmest.
func month(m: MarketState) -> void:
	if m.regions == null: return
	var calm := ""
	var best := -INF
	for r in state:
		var s := m.regions.stability(str(r))
		if s > best:
			best = s
			calm = str(r)
	for r in state:
		if str(r) == calm: continue
		var h: Dictionary = state[r]
		if m.regions.stability(str(r)) < MIGRATE_STAB and float(h.u) > MIGRATE_U:
			var gone := float(h.pop) * MIGRATE_SHARE
			h.pop = float(h.pop) - gone
			# H6: they take their share of the infected with them.
			var dest: Dictionary = state[calm]
			dest.infected = (float(dest.pop) * float(dest.infected) + gone * float(h.infected)) / maxf(float(dest.pop) + gone, 1e-9)
			dest.pop = float(dest.pop) + gone

## v0.6: capital income (interest, a fund's redemption) to `r`'s clerks (40%)
## and rich (60%), counted as theirs for the rich's share of income (§7.1).
func pay_savers(r: String, lmd: float) -> bool:
	if lmd == 0.0 or not state.has(r): return false
	var h: Dictionary = state[r]
	var cash: Dictionary = h.cash
	cash.clerk = float(cash.clerk) + lmd * 0.4
	cash.rich = float(cash.rich) + lmd * 0.6
	h["capital_in"] = float(h.get("capital_in", 0.0)) + lmd * 0.6
	h["capital_all"] = float(h.get("capital_all", 0.0)) + lmd
	return true

## Deposits a currency's pool lends on (CreditPool.rebuild): v0.6 第二期 §3.4 J,
## all of them less the reserve (雷姆必拓, on 赤金, keeps RIM_RESERVE back), and
## the treasuries' too.
func deposits(m: MarketState = null) -> Dictionary:
	var out := {}
	for r in state:
		var cur := CreditPool.home_of_firm(str(RegionCatalog.info(str(r)).get("cur", "lmd")))
		var total := 0.0
		for s in STRATA: total += maxf(0.0, float(state[r].cash[s]))
		if m != null and m.regions != null and m.regions.state.has(r): total += maxf(0.0, float(m.regions.state[r].treasury))
		var keep := MarketMonetary.RIM_RESERVE if str(RegionCatalog.info(str(r)).get("cur", "lmd")) == "gold" else MarketMonetary.POOL_RESERVE
		out[cur] = float(out.get(cur, 0.0)) + total * (1.0 - keep)
	return out

## Consumption against its first month: what the service firms read (G3).
func demand_index(r: String) -> float:
	var h: Dictionary = state.get(r, {})
	if not h.has("cons") or not h.has("cons0"): return 1.0
	return clampf(float(h.cons) / maxf(float(h.cons0), 1e-9), 0.5, 2.0)

func to_data() -> Dictionary:
	return {"state": state.duplicate(true), "month": _month}

func load_data(d: Dictionary) -> void:
	state = (d.get("state", {}) as Dictionary).duplicate(true) if d.get("state") is Dictionary else {}
	_month = int(d.get("month", -1))
	for r in RegionCatalog.ORDER:
		if not state.has(r): state[r] = blank(str(r))
