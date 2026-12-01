class_name MarketCorner
extends RefCounted

## 玩家资金闭环修订案 v0.6 第三期 §3.5（用户 2026-11-29：都按默认）: the
## markets back to what their names say.
##  · A: abroad sells in what is short at its usual rate and IMPORT_SHARE more;
##    past that it asks a premium, IMPORT_PREMIUM × (past ÷ room)², and the
##    want it does not meet pushes the line (§10 第三期: on the usual imports,
##    not the world's use — 燃料 is all imported, a cap of 30% of its use
##    would starve the world);
##  · B: a pack line's fair level is its cost × its scarcity (the stock the
##    world keeps against what it wants, against the opening's — every pack
##    has its own usual: 燃料 is always short of its target), not a walk
##    back to 1; Rhodes' own stock is not the world's;
##  · C: a faction's book is as deep as its stock, its cash and its nerve;
##  · D: the conversion spreads widen with a currency's swings;
##  · E: black swans come more often when the world is fragile;
##  · F: Rhodes holding too much of a pack (Exchange.hoard_day): every trading
##    faction minds; past HOARD_SEVERE they stop selling it to Rhodes, take
##    none back and charge double; holdings past DISCLOSE_SHARE make the news.

# --- A ---------------------------------------------------------------------------------------
const IMPORT_SHARE := 0.3
const IMPORT_PREMIUM := 0.5
## The usual imports: a slow mean of a day's (a month's half-life).
const IMPORT_HALF_DAYS := 30.0
## The premium's want unmet pushes the line by this share of it a day.
const UNMET_PUSH := 0.5

# --- B ---------------------------------------------------------------------------------------
const SCARCITY_ELASTIC := 0.3
const SCARCITY_MIN := 0.7
const SCARCITY_MAX := 2.0
## The opening's usual scarcity: the mean of days REF_FROM–REF_TO.
const REF_FROM := 7
const REF_TO := 30
## A maker's cost: its region's wages (its currency's rate) this share of it.
const LABOR_SHARE := 0.6
## Scarcity and cost move the fair level over this half-life (a stock is counted each round).
const FAIR_HALF := 2.0 * 86400.0
## The fair levels, depths and spreads are worked out this often.
const STEP := 3600

# --- C ---------------------------------------------------------------------------------------
const DEPTH_MIN := 0.2
const DEPTH_MAX := 1.5
## Risk appetite at its usual (MarketFxFlows.risk).
const RISK_REF := 0.65

# --- D ---------------------------------------------------------------------------------------
const SPREAD_MIN := 0.5
const SPREAD_MAX := 4.0

# --- E ---------------------------------------------------------------------------------------
const SWAN_MIN := 0.3
const SWAN_MAX := 3.0
## Debt a year of revenue over the usual +K_DEBT (log), 10 points less stability
## +K_STAB, tightness 0.1 over the usual +K_TIGHT, Rhodes' leverage past 0.5 +K_LEV.
const K_DEBT := 1.0
const K_STAB := 0.4
const K_TIGHT := 0.3
const K_LEV := 1.0

# --- F ---------------------------------------------------------------------------------------
const HOARD_WARN := 0.05
const HOARD_DAYS := 3
const HOARD_REL := 20
const HOARD_SEVERE := 0.15
const HOARD_FEE := 2.0
## Back under HOARD_WARN, the factions forget HOARD_BACK a day of what they took off.
const HOARD_BACK := 10
const DISCLOSE_SHARE := 0.05

var imports_day := {}     # cat -> abroad's sales today (base-price 龙门币)
var imports_usual := {}   # cat -> a day's, slow
var fair := {}            # cat -> the fair level (cost × scarcity)
var scarcity := {}        # cat -> now
var ratio_ref := {}       # cat -> the opening's target ÷ stock
var _ref_sum := {}        # cat -> [sum, n] while measuring
var depth_x := {}         # faction -> its books' depth factor
var depth_ref := {}       # faction -> [stock ratio, cash] at the reference
var spread_x := {}        # currency -> the spread's factor
var swan_x := 1.0
var swan_ref := {}        # debt, stab, tight at the reference
var _day := -1
var _start_day := -1
var _t := -1

# --- A: imports ------------------------------------------------------------------------------

## Abroad sells `units` (base-price 龙门币) of `cat` into the world (MarketClearing.world_goods).
func imported(cat: String, units: float) -> void:
	if units > 0.0: imports_day[cat] = float(imports_day.get(cat, 0.0)) + units

## The room abroad has today for `cat`: its usual and IMPORT_SHARE more.
func room(cat: String) -> float:
	return float(imports_usual.get(cat, 0.0)) * (1.0 + IMPORT_SHARE)

## Today's import premium on `cat`.
func premium(cat: String) -> float:
	var r := room(cat)
	if r <= 0.0: return 0.0
	var past := maxf(0.0, float(imports_day.get(cat, 0.0)) - r)
	return IMPORT_PREMIUM * pow(past / r, 2.0)

# --- The round ------------------------------------------------------------------------------

func step(m: MarketState) -> void:
	if m.actors == null: return
	var day := MarketState.day_key(m.t)
	if _start_day < 0: _start_day = day
	if day != _day:
		if _day >= 0: _day_close(m)
		_day = day
	# Once an hour (the world's ledgers are read whole).
	if _t >= 0 and m.t - _t < STEP: return
	var dt := maxi(0, m.t - _t) if _t >= 0 else 0
	_t = m.t
	_survey(m)
	_fair_step(m, dt)
	_depth_step(m)
	_spread_step(m)

func _day_close(m: MarketState) -> void:
	var k := 1.0 - pow(0.5, 1.0 / IMPORT_HALF_DAYS)
	for cat in m.lines:
		var c := str(cat)
		var today := float(imports_day.get(c, 0.0))
		# The want past the room, unmet at the usual price: it pushes the line.
		var p := premium(c)
		if p > 0.0: m.add_flow(c, (today - room(c)) * UNMET_PUSH, "abroad_short")
		if not imports_usual.has(c): imports_usual[c] = today
		else: imports_usual[c] = float(imports_usual[c]) * (1.0 - k) + today * k
	imports_day.clear()
	# The opening's usual scarcity.
	var age := MarketState.day_key(m.t) - _start_day
	if ratio_ref.is_empty() and age >= REF_FROM:
		for cat in m.lines:
			var r := _ratio(m, str(cat))
			var s: Array = _ref_sum.get(cat, [0.0, 0])
			_ref_sum[cat] = [float(s[0]) + log(maxf(r, 1e-6)), int(s[1]) + 1]
		if age >= REF_TO:
			for cat in _ref_sum: ratio_ref[cat] = exp(float(_ref_sum[cat][0]) / maxf(1.0, float(_ref_sum[cat][1])))
			_ref_sum.clear()
			_swan_reference(m)
	_swan_day(m)

# --- B: the fair level ----------------------------------------------------------------------

## The hour's survey of the ledgers, once for all three uses (each read them
## whole before: a third of a second on a week's catch-up): per pack, the
## world's target and its makers' output and wages; per participant, its targets.
var _tgt := {}         # cat -> the world's target
var _made := {}        # cat -> [output, output × wages]
var _pid_tgt := {}     # pid -> {cat: target}
var _survey_t := -1
var _wq_world := 1.0

## The survey (and the ledgers' totals) read again now (the tests change the ledgers mid-step).
func fresh() -> MarketCorner:
	_survey_t = -1
	MarketLedgers._tot_t = -1
	return self

func _survey(m: MarketState) -> void:
	if _survey_t == m.t: return
	_survey_t = m.t
	_wq_world = _world_wq(m)
	_tgt.clear()
	_made.clear()
	_pid_tgt.clear()
	var wq_of := {}
	for pid in MarketLedgers.participants(m):
		var mine := {}
		var r := ""
		for cat in MarketLedgers.cats(m, pid):
			var c := str(cat)
			var t := MarketLedgers.target(m, pid, c)
			mine[c] = t
			_tgt[c] = float(_tgt.get(c, 0.0)) + t
			var made := MarketLedgers.prod_day(m, pid, c)
			if made <= 0.0: continue
			if r.is_empty(): r = RegionCatalog.of_firm(MarketLedgers.id_of(pid)) if MarketLedgers.is_firm(pid) else RegionCatalog.of_faction(MarketLedgers.id_of(pid))
			if not wq_of.has(r):
				wq_of[r] = m.households.wage_index(r) * MarketMoney.q(m, MarketMoney.cur_of_region(r)) if not r.is_empty() and m.households.state.has(r) else 1.0
			var row: Array = _made.get(c, [0.0, 0.0])
			_made[c] = [float(row[0]) + made, float(row[1]) + made * float(wq_of[r])]
		_pid_tgt[pid] = mine

## The world's target against its stock for `cat` (the factions' and firms' ledgers).
func _ratio(m: MarketState, cat: String) -> float:
	_survey(m)
	return float(_tgt.get(cat, 0.0)) / maxf(float(MarketLedgers.totals(m, cat).inv), 1.0)

## What making `cat` costs against the opening: its makers' wages in their
## currency's money, by what each makes, against the world's (§11.2); abroad's
## (the world's) when none here.
func _cost(m: MarketState, cat: String) -> float:
	_survey(m)
	var row: Array = _made.get(cat, [0.0, 0.0])
	var labor := float(row[1]) / float(row[0]) if float(row[0]) > 0.0 else 1.0
	# Against the world's: a general rise in pay is the central banks' to
	# answer; fed whole into the packs it came back as the households' prices,
	# then as pay (压测: 哥伦比亚 and 维多利亚's wages +45% in 300 days, the lines +40%).
	return 1.0 + LABOR_SHARE * (labor / maxf(_wq_world, 0.1) - 1.0)

## The world's pay in 龙门币 against the opening: the regions' by their people.
static func _world_wq(m: MarketState) -> float:
	var t := 0.0
	var n := 0.0
	for r in m.households.state:
		var p := float(m.households.state[r].get("pop", 1.0))
		t += p * m.households.wage_index(str(r)) * MarketMoney.q(m, MarketMoney.cur_of_region(str(r)))
		n += p
	return t / n if n > 0.0 else 1.0

func _fair_step(m: MarketState, dt: int) -> void:
	if ratio_ref.is_empty() or dt <= 0: return
	var k := 1.0 - pow(0.5, float(dt) / FAIR_HALF)
	for cat in m.lines:
		var c := str(cat)
		var ref := float(ratio_ref.get(c, 1.0))
		var sc := clampf(pow(_ratio(m, c) / maxf(ref, 1e-6), SCARCITY_ELASTIC), SCARCITY_MIN, SCARCITY_MAX)
		var co := clampf(_cost(m, c), 0.5, 2.0)
		scarcity[c] = sc
		fair[c] = float(fair.get(c, 1.0)) * (1.0 - k) + sc * co * k

## The level a line's mean wanders back to (1 before the reference is in).
func fair_of(cat: String) -> float:
	return float(fair.get(cat, 1.0))

# --- C: depth -------------------------------------------------------------------------------

func _depth_step(m: MarketState) -> void:
	var ready := not ratio_ref.is_empty()
	for f in m.actors.factions:
		var a: Dictionary = m.actors.factions[f]
		var inv := 0.0
		var tgt := 0.0
		var mine: Dictionary = _pid_tgt.get("f:" + str(f), {})
		for cat in a.inv:
			inv += float(a.inv[cat])
			tgt += float(mine.get(cat, 1.0))
		var sr := inv / maxf(tgt, 1.0)
		var cash := maxf(0.0, float(a.cash))
		if not ready: continue
		if not depth_ref.has(f): depth_ref[f] = [maxf(sr, 0.05), maxf(cash, 1.0)]
		var ref: Array = depth_ref[f]
		var nerve := clampf(0.5 + 0.5 * m.fxflows.risk / RISK_REF, 0.3, 1.2)
		depth_x[f] = clampf(sqrt(sr / float(ref[0])) * sqrt(cash / float(ref[1])) * nerve, DEPTH_MIN, DEPTH_MAX)

func depth_of(faction: String) -> float:
	return float(depth_x.get(faction, 1.0))

# --- D: spreads -----------------------------------------------------------------------------

func _spread_step(m: MarketState) -> void:
	for c in Currencies.ORDER:
		var b: MarketState.Book = m.books.get(Currencies.book(c))
		if b == null: continue
		var wild := b.ew / maxf(MarketState.FX_CALM * b.noise, 1e-9)
		var depth_now := m.depth(b.id)
		var depth_usual := MarketState.DEPTH_LMD * float(FactionCatalog.info(b.faction).get("depth", 1.0)) if not b.faction.is_empty() else MarketState.DEPTH_LMD
		spread_x[c] = clampf((1.0 + wild) / 2.0 * depth_usual / maxf(depth_now, 1.0), SPREAD_MIN, SPREAD_MAX)
	Currencies.spread_x = spread_x

# --- E: black swans --------------------------------------------------------------------------

func _measures(m: MarketState) -> Dictionary:
	var debt := 0.0
	var stab := 0.0
	for r in RegionCatalog.ORDER:
		debt += m.regions.debt_ratio(r) if m.regions != null else 0.0
		stab += m.regions.stability(r) if m.regions != null else 60.0
	var n := float(RegionCatalog.ORDER.size())
	var tight := 0.0
	var pools := m.credit.all_pools()
	for p in pools: tight += m.credit.tightness(str(p))
	var lev := 0.0
	if m.rhodes != null and m.rhodes.get("fin") != null:
		var nw := float(m.rhodes.fin.net_worth())
		lev = float(m.rhodes.loan) / maxf(nw, 1.0) if nw > 0.0 else 0.0
	return {"debt": debt / n, "stab": stab / n, "tight": tight / pools.size(), "lev": lev}

func _swan_reference(m: MarketState) -> void:
	swan_ref = _measures(m)

func _swan_day(m: MarketState) -> void:
	if swan_ref.is_empty(): return
	var x := _measures(m)
	var s := K_DEBT * (float(x.debt) - float(swan_ref.debt)) + K_STAB * (float(swan_ref.stab) - float(x.stab)) / 10.0 \
		+ K_TIGHT * (float(x.tight) - float(swan_ref.tight)) / 0.1 + K_LEV * maxf(0.0, float(x.lev) - 0.5)
	swan_x = clampf(exp(s), SWAN_MIN, SWAN_MAX)

# --- F: Rhodes' share ------------------------------------------------------------------------

## The world's stock of `cat` (the factions' and firms'), base-price 龙门币.
static func world_stock_of(m: MarketState, cat: String) -> float:
	return float(MarketLedgers.totals(m, cat).inv)

func to_data() -> Dictionary:
	return {"imports_day": imports_day.duplicate(), "imports_usual": imports_usual.duplicate(), "fair": fair.duplicate(), "ratio_ref": ratio_ref.duplicate(),
		"ref_sum": _ref_sum.duplicate(true), "depth_ref": depth_ref.duplicate(true), "swan_ref": swan_ref.duplicate(), "swan_x": swan_x, "day": _day, "start_day": _start_day, "t": _t}

func load_data(d: Dictionary) -> void:
	for k in ["imports_day", "imports_usual", "fair", "ratio_ref", "swan_ref"]:
		var v: Variant = d.get(k, {})
		set(k, (v as Dictionary).duplicate() if v is Dictionary else {})
	_ref_sum = (d.get("ref_sum", {}) as Dictionary).duplicate(true) if d.get("ref_sum") is Dictionary else {}
	depth_ref = (d.get("depth_ref", {}) as Dictionary).duplicate(true) if d.get("depth_ref") is Dictionary else {}
	swan_x = float(d.get("swan_x", 1.0))
	_day = int(d.get("day", -1))
	_start_day = int(d.get("start_day", -1))
	# The depths and spreads are worked out again at the next step (not kept).
	_t = -1
	depth_x.clear()
	spread_x.clear()
	Currencies.spread_x = spread_x
	scarcity.clear()
