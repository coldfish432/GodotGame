class_name MarketMonetary
extends RefCounted

## 玩家资金闭环与金融回归现实修订案 v0.6 第二期（用户 2026-11-29：v0.6 都按默认）:
## the interest rate back as the tool that steers how much money goes round.
##  · J: the opening money — households' savings topped up once so that the
##    money (cash and deposits) is M2_GDP of a year's GDP (§3.4 J);
##  · A: each central bank's policy rate also reads its money's growth against
##    MONEY_TARGET; the neutral rate follows long-run inflation and real growth
##    a quarter at a time; a corridor keeps the pool's rate at the policy rate
##    plus its usual spread (the bank's standing facility lends to the pool or
##    takes back; nobody's cash changes); the bills keep the money near its
##    MONEY_TARGET path (sold past it, bought back under it, then assets bought);
##  · C: the households save more when the real deposit rate is high;
##    Rhodes' deposit rates follow the policy rate;
##  · D: a firm's fair P/E follows the policy rate;
##  · G: a currency's volatility follows its region's stability and debt, its
##    steady weakening its deficit (里拉's fixed drift is where it starts).
## Days are Rhodes days; a year is 365 of them (as the policy rates are paid).

# --- J: the opening money --------------------------------------------------------------------
const M2_GDP := 0.9
## The households' share of the money (Q46). The others keep what they hold
## (scaling the factions' and firms' cash up changes how they decide): the
## households make up the rest, so their share comes out at about 80% (§9).
const HH_DEPOSIT_SHARE := 0.6
const HH_SPLIT := {"labor": 0.1, "clerk": 0.45, "rich": 0.45}
## The top-up waits for a week of GDP (the regions' days fill in).
const SEED_DAY := 7
## Of what is deposited, the share the pool keeps back (Q47; 雷姆必拓 Q43).
const POOL_RESERVE := 0.1
const RIM_RESERVE := 0.3

# --- A: the central banks --------------------------------------------------------------------
const MONEY_TARGET := 0.06
## A point of money growth over the target: this much on the policy rate.
const RATE_MONEY := 0.25
## The money's growth is read over this many days (annualised).
const MONEY_WINDOW := 91
const NEUTRAL_STEP := 0.1
const NEUTRAL_DAYS := 91
const NEUTRAL_MIN := -0.005
const NEUTRAL_MAX := 0.25
## Long-run inflation (what a neutral rate reads): a slow mean of the price
## index's inflation, a year's half-life, starting at the opening neutral rate
## less REAL0 (the inflation the old fixed rates implied).
const LONG_HALF_DAYS := 365.0
const REAL0 := 0.01
## Real growth a year: a slow mean of real income per head.
const REAL_HALF_DAYS := 182.0
## The corridor: the facility moves OMO_SPEED of the gap a day, OMO_FAST past FAST_GAP.
const OMO_SPEED := 0.05
const OMO_FAST := 0.2
const FAST_GAP := 0.05
## The usual tightness is measured on this day (after the top-up).
const CORRIDOR_DAY := 30
const NORMAL_MIN := 0.005
const NORMAL_MAX := 0.5
## The facility lends at most this share of the deposits.
const FACILITY_MAX := 1.0
const FACILITY_MIN := -0.5
## The facility moves this share of the corridor's speed (it only moves the rate).
const FACILITY_SPEED := 1.0
## The money's path (§3.4 A, the bills): PATH_SPEED of the gap past PATH_DEAD a day.
## (A corridor on the pool's tightness tied the money to the loans, 3% of the
## deposits: letting out 5% of 龙门币 sold 40万亿 of bills in a week.)
const PATH_SPEED := 0.05
const PATH_DEAD := 0.01

# --- C: saving ----------------------------------------------------------------------------
const SAVE_ELASTIC := 5.0
## The spending of income moves within 75%–95% against a mean of 85% (Q48).
const MPC_LO := 0.75 / 0.85
const MPC_HI := 0.95 / 0.85
## Of their savings, the households spend this much a day (Q48).
const WEALTH_DRAW := 0.0002
## Rhodes' deposits: the banks pay the policy rate less this; the terms a little more.
const DEPOSIT_MARGIN := 0.005
const TERM_SLOPE := {1: 0.001, 3: 0.0025, 7: 0.005}
## 赤金 deposits: a lease rate a year.
const GOLD_LEASE := 0.005

# --- D: the fair P/E -------------------------------------------------------------------------
const PE_MIN := 5.0
const PE_MAX := 40.0

# --- G: the currencies ----------------------------------------------------------------------
const VOL_MIN := 0.7
const VOL_MAX := 1.6
## Stability 40 points under 60: +VOL_STAB; debt a year of revenue past 0.6: +VOL_DEBT.
## The drift moves DRIFT_STEP of the way a week.
const VOL_STAB := 0.6
const VOL_DEBT := 0.3
## A deficit of the whole revenue: this much weakening a day.
const DRIFT_DEFICIT := 0.0006
const DRIFT_MAX := 0.001
const DRIFT_STEP := 0.1

var seeded := false
var neutral := {}      # currency -> neutral rate a year
var long_infl := {}    # currency -> long-run inflation a year
var real_g := {}       # currency -> real growth a year
var money_hist := {}   # currency -> [[day, money]] each rate day
var normal := {}       # pool -> usual tightness (the corridor's aim)
var facility := {}     # pool -> what the central bank lends it (+) or took back (−), 龙门币
var path_ref := {}     # currency -> the money on the path's first day
var path_t0 := -1
var vol_x := {}        # currency -> volatility factor
var drift := {}        # currency -> weakening a day
var _neutral_day := -1
var _day := -1

func neutral_of(cur: String) -> float:
	return float(neutral.get(cur, Currencies.info(cur).get("rate", 0.02)))

# --- J ---------------------------------------------------------------------------------------

## Once, on day SEED_DAY (and on an old save's first day): the households'
## savings topped up to the money target, by region GDP and class; booked as
## the central banks' (the opening savings were).
func seed_deposits(m: MarketState) -> void:
	if seeded or m.regions == null: return
	var gdp := MoneyAudit.gdp_day(m)
	if gdp <= 0.0: return
	seeded = true
	var others := 0.0
	var hh := 0.0
	var h0 := MoneyAudit.holdings(m)
	for k in h0:
		if k == "households": hh += float(h0[k])
		elif k != "rhodes" and k != "closure": others += float(h0[k])
	var target := M2_GDP * gdp * 365.0
	var want := maxf(target * HH_DEPOSIT_SHARE, target - others)
	var add := want - hh
	# The top-up is not growth: the money's history starts again.
	money_hist.clear()
	if add <= 0.0: return
	for r in m.households.state:
		var days: Array = m.regions.state.get(r, {}).get("days", [])
		if days.is_empty(): continue
		var share := float(days[-1].get("gdp", 0.0)) / gdp
		var cash: Dictionary = m.households.state[r].cash
		for s in HH_SPLIT:
			var x := add * share * float(HH_SPLIT[s])
			cash[s] = float(cash[s]) + x
			MoneyAudit.note(m, "central", x, MarketMoney.cur_of_region(str(r)))

# --- A ---------------------------------------------------------------------------------------

## The week's inputs (MarketRegions._set_rates), each currency's region.
func observe(m: MarketState, cur: String, r: String) -> void:
	var day := MarketState.day_key(m.t)
	var infl_year := clampf(m.households.infl_week(r) * 52.0, -0.5, 0.5)
	var growth_year := clampf(m.households.real_growth(r) * 365.0 / MarketHouseholds.CPI_WINDOW, -0.3, 0.3)
	var n0 := float(Currencies.info(cur).get("rate", 0.02))
	if not long_infl.has(cur): long_infl[cur] = n0 - REAL0
	if not real_g.has(cur): real_g[cur] = REAL0
	var days := float(MarketRegions.RATE_DAYS)
	long_infl[cur] = lerpf(float(long_infl[cur]), infl_year, 1.0 - pow(0.5, days / LONG_HALF_DAYS))
	real_g[cur] = lerpf(float(real_g[cur]), growth_year, 1.0 - pow(0.5, days / REAL_HALF_DAYS))
	var h: Array = money_hist.get(cur, [])
	h.append([day, m.money.money_of(m, cur)])
	while h.size() > 2 and int(h[1][0]) <= day - MONEY_WINDOW: h.pop_front()
	money_hist[cur] = h

## The money's growth a year over the window (0 till there are two weeks).
func money_growth(cur: String) -> float:
	var h: Array = money_hist.get(cur, [])
	if h.size() < 3: return 0.0
	var span := float(int(h[-1][0]) - int(h[0][0]))
	if span < 14.0: return 0.0
	var g := float(h[-1][1]) / maxf(float(h[0][1]), 1.0)
	return clampf(pow(maxf(g, 1e-6), 365.0 / span) - 1.0, -0.5, 1.0)

## The policy rule's money term.
func money_term(cur: String) -> float:
	return RATE_MONEY * (money_growth(cur) - MONEY_TARGET)

## A quarter (NEUTRAL_DAYS): each neutral rate a step toward long-run inflation and real growth.
func neutral_quarter(m: MarketState) -> void:
	var day := MarketState.day_key(m.t)
	if _neutral_day < 0: _neutral_day = day
	if day - _neutral_day < NEUTRAL_DAYS: return
	_neutral_day = day
	for cur in long_infl:
		var aim := float(long_infl[cur]) + float(real_g.get(cur, REAL0))
		neutral[cur] = clampf(neutral_of(str(cur)) + (aim - neutral_of(str(cur))) * NEUTRAL_STEP, NEUTRAL_MIN, NEUTRAL_MAX)

## The day (MarketMoney.central_day): the corridor, the old bills bought back.
func corridor_day(m: MarketState) -> void:
	var day := MarketState.day_key(m.t)
	if day == _day: return
	_day = day
	if not seeded and day - int(m.money.anchor_t0 if m.money.anchor_t0 >= 0 else day) >= SEED_DAY: seed_deposits(m)
	if m.credit == null: return
	var pools := m.credit.all_pools()
	var measured := false
	var measure := not normal.has("_measured") and seeded and m.money.anchor_t0 >= 0 and day - m.money.anchor_t0 >= CORRIDOR_DAY
	for p in pools:
		var cur := str(p)
		var t := m.credit.tightness(cur)
		if measure: measured = true
		# A pool that lends next to nothing has no corridor (its rate is the policy rate).
		if measure and t >= NORMAL_MIN: normal[cur] = minf(t, NORMAL_MAX)
		if not normal.has(cur) or cur == "_measured": continue
		var aim := float(normal[cur])
		# The pool's rate against the policy rate plus its usual spread.
		var gap := t / aim - 1.0
		var speed := OMO_FAST if absf(gap) > FAST_GAP else OMO_SPEED
		var dep := m.credit.deposits_of(cur)
		var f := float(facility.get(cur, 0.0))
		# Tight (gap > 0): the facility lends the pool more; slack: takes some back.
		f += dep * clampf(gap, -1.0, 1.0) * speed * FACILITY_SPEED
		facility[cur] = clampf(f, dep * FACILITY_MIN, dep * FACILITY_MAX)
	if measured:
		normal["_measured"] = 1.0
		# The money's path starts here (after the top-up).
		path_t0 = day
		path_ref.clear()
		for cur in MarketMonetary.money_currencies(): path_ref[cur] = m.money.money_of(m, str(cur))
	_path_day(m, day)

## The money's path: past MONEY_TARGET a year from day CORRIDOR_DAY, bills sold
## (the cash taken in: what came from abroad, say); under it, bills bought
## back, and with none left the bank buys assets from the households (its cash
## put out, as the central banks'). PATH_SPEED of the gap a day.
func _path_day(m: MarketState, day: int) -> void:
	if path_ref.is_empty(): return
	for cur in path_ref:
		var ref := float(path_ref[cur])
		if ref <= 0.0: continue
		var target := ref * pow(1.0 + MONEY_TARGET, float(day - path_t0) / 365.0)
		var now := m.money.money_of(m, str(cur))
		var gap := now / maxf(target, 1.0) - 1.0
		if absf(gap) < PATH_DEAD: continue
		var x := now * (absf(gap) - PATH_DEAD) * PATH_SPEED
		if gap > 0.0: m.money._sell_bills(m, str(cur), x)
		else:
			var back := minf(x, m.money.bills_of(m, str(cur)))
			if back > 0.0: m.money._redeem(m, str(cur), back)
			if x - back > 1.0: m.money.buy_assets(m, str(cur), x - back)

static func money_currencies() -> Array:
	var out: Array = ["lmd"]
	for c in Currencies.ORDER:
		if c != "lmd" and not Currencies.info(c).has("peg"): out.append(c)
	return out

# --- C ---------------------------------------------------------------------------------------

## The real deposit rate against its neutral: the policy rate less long-run
## inflation, against the neutral rate less it.
func real_gap(m: MarketState, cur: String) -> float:
	if not Currencies.LIST.has(cur): return 0.0
	return m.policy_rate(cur) - neutral_of(cur)

## The share of their income the households spend, against the usual.
func mpc_mult(m: MarketState, r: String) -> float:
	var cur := str(RegionCatalog.info(r).get("cur", "lmd"))
	return clampf(1.0 - SAVE_ELASTIC * real_gap(m, cur), MPC_LO, MPC_HI)

## Rhodes' 活期 a year in `cur` (赤金: the lease rate): the policy rate less the
## banks' margin, a share of the pool's spread on top when credit is tight.
static func deposit_year(m: MarketState, cur: String) -> float:
	if cur == "gold": return GOLD_LEASE
	if m == null or not Currencies.LIST.has(cur): return 0.0
	var spread := 0.0
	if m.credit != null: spread = maxf(0.0, m.credit.base_rate(m, cur) * 365.0 - m.policy_rate(cur))
	return maxf(0.0, m.policy_rate(cur) - DEPOSIT_MARGIN + 0.5 * spread)

static func term_year(m: MarketState, days: int) -> float:
	return deposit_year(m, "lmd") + float(TERM_SLOPE.get(days, 0.0))

# --- D ---------------------------------------------------------------------------------------

## The fair P/E: 1 ÷ (policy rate + equity premium − expected growth), the
## premium less growth backed out of the class's old multiple at the opening
## rate, so nothing moves until the rate does.
static func fair_pe(m: MarketState, base_pe: float, cur: String) -> float:
	if m == null or not Currencies.LIST.has(cur): return base_pe
	return pe_at(base_pe, m.policy_rate(cur) - float(Currencies.info(cur).get("rate", 0.02)))

## The same, with the rate's change since the opening given.
static func pe_at(base_pe: float, shift: float) -> float:
	var denom := 1.0 / maxf(base_pe, 1.0) + shift
	return clampf(1.0 / maxf(denom, 1.0 / PE_MAX), PE_MIN, PE_MAX)

# --- G ---------------------------------------------------------------------------------------

## The week: each currency's volatility and drift from its region.
func currency_week(m: MarketState, cur: String, r: String) -> void:
	if m.regions == null: return
	var s: Dictionary = m.regions.state.get(r, {})
	var stab := float(s.get("stability", 60.0))
	var debt := m.regions.debt_ratio(r)
	var x := clampf(1.0 + VOL_STAB * (60.0 - stab) / 40.0 + VOL_DEBT * maxf(0.0, debt - 0.6), VOL_MIN, VOL_MAX)
	vol_x[cur] = lerpf(float(vol_x.get(cur, 1.0)), x, 0.25)
	_put_noise(m, cur)
	# The deficit, as a share of the revenue (the last days' mean).
	var d := m.regions.days_of(r)
	var bal := 0.0
	var tax := 0.0
	for i in range(mini(7, d.size())):
		bal += float(d[d.size() - 1 - i].get("balance", 0.0))
		tax += float(d[d.size() - 1 - i].get("tax", 0.0))
	var deficit := maxf(0.0, -bal / maxf(tax, 1.0))
	var aim := clampf(DRIFT_DEFICIT * deficit, -DRIFT_MAX, DRIFT_MAX)
	if not drift.has(cur): drift[cur] = float(Currencies.info(cur).get("drift", 0.0))
	drift[cur] = lerpf(float(drift[cur]), aim, DRIFT_STEP)

func drift_of(cur: String) -> float:
	return float(drift.get(cur, Currencies.info(cur).get("drift", 0.0)))

## After a load: the volatility factors back on the books.
func reapply(m: MarketState) -> void:
	for cur in vol_x: _put_noise(m, str(cur))

## A currency's book swings by its base volatility × its factor now.
func _put_noise(m: MarketState, cur: String) -> void:
	var b: MarketState.Book = m.books.get(Currencies.book(cur))
	if b != null: b.noise = float(Currencies.info(cur).get("vol", MarketState.FX_REF_VOL)) / MarketState.FX_REF_VOL * float(vol_x.get(cur, 1.0))

func to_data() -> Dictionary:
	return {"seeded": seeded, "neutral": neutral.duplicate(), "long_infl": long_infl.duplicate(), "real_g": real_g.duplicate(), "money_hist": money_hist.duplicate(true),
		"normal": normal.duplicate(), "facility": facility.duplicate(), "path_ref": path_ref.duplicate(), "path_t0": path_t0, "vol_x": vol_x.duplicate(), "drift": drift.duplicate(), "neutral_day": _neutral_day, "day": _day}

func load_data(d: Dictionary) -> void:
	seeded = bool(d.get("seeded", false))
	path_t0 = int(d.get("path_t0", -1))
	for k in ["neutral", "long_infl", "real_g", "normal", "facility", "vol_x", "drift", "path_ref"]:
		var v: Variant = d.get(k, {})
		set(k, (v as Dictionary).duplicate() if v is Dictionary else {})
	money_hist = (d.get("money_hist", {}) as Dictionary).duplicate(true) if d.get("money_hist") is Dictionary else {}
	_neutral_day = int(d.get("neutral_day", -1))
	_day = int(d.get("day", -1))
