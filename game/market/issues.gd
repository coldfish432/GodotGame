class_name MarketIssues
extends RefCounted

## 玩家资金闭环修订案 v0.6 第五期 §3.7 A / D（用户 2026-11-29：都按默认）: a
## region's bonds as dated issues, and who holds them.
##  · The register: each region's debt is held by its households, its
##    currency's pool and abroad, in shares (`reg`); Rhodes and the funds hold
##    bonds of their own (their principal paid into the treasury). It
##    starts at the old fixed split (HH_BONDS / BONDS_BANKED / the rest
##    abroad); the interest and a default's loss go by it (before, by the fixed split).
##  · An issue: a region in deficit (or with debt to roll) schedules one, 1–2 a
##    quarter (Q31): announced NOTICE_DAYS ahead (the size, the term, the rate's
##    range), open for subscriptions OPEN_DAYS, then priced by how many times it
##    is covered — at the low end past COVER_HIGH, the middle past 1, the top
##    under, the shortfall taken by abroad ("认购不足"). The bids: the region's
##    clerks and rich, its pool, the funds (their bond share), abroad, and
##    Rhodes; allotted pro rata; what each got moves the register by the issue's
##    weight in the debt. Rhodes and the funds pay for theirs (into the
##    treasury); the rest of the holders are the register (the deficit's money
##    is booked as before, "bonds").

const NOTICE_DAYS := 3
const OPEN_DAYS := 1
## Issues a quarter (MarketRegions.QUARTER_DAYS) in deficit; a third of it otherwise with debt.
const PER_QUARTER := 1.5
const QUIET_SHARE := 0.33
## An issue rolls this share of the debt.
const ROLL_SHARE := 0.15
## The rate's range around the region's yield (the policy rate + its premium).
const RANGE := 0.01
const COVER_HIGH := 1.5
## The bids against the size: each holder at its usual share × BID_OVER (so an
## issue is covered about that many times at its range's middle), × how well it
## pays over the policy rate (BID_ELASTIC a point, within BID_RANGE).
const BID_OVER := 1.4
const BID_ELASTIC := 0.3
const BID_RANGE := Vector2(0.3, 2.0)
const TERMS := [3, 7]
const KEEP_DONE := 20

var reg := {}            # region -> {holder: share} (households, pool, abroad, rhodes, fund:<id>)
var issues: Array = []   # {id, region, cur, size, term, lo, hi, notice, open, close, status, subs: {who: lmd}, rate, cover}
var _next := 1
var _day := -1

static func blank_reg() -> Dictionary:
	return {"households": MarketRegions.HH_BONDS, "pool": MarketRegions.BONDS_BANKED, "abroad": 1.0 - MarketRegions.HH_BONDS - MarketRegions.BONDS_BANKED}

func register(r: String) -> Dictionary:
	if not reg.has(r): reg[r] = blank_reg()
	return reg[r]

## The share `who` holds of `r`'s debt.
func share(r: String, who: String) -> float:
	return float(register(r).get(who, 0.0))

# --- The day ---------------------------------------------------------------------------------

func step(m: MarketState) -> void:
	if m.regions == null: return
	var day := MarketState.day_key(m.t)
	if day == _day: return
	var n := clampi(day - _day, 1, 30) if _day >= 0 else 1
	_day = day
	for i in range(n): _day_step(m, day)

func _day_step(m: MarketState, day: int) -> void:
	for e in issues:
		if str(e.status) == "notice" and day >= int(e.open):
			e.status = "open"
			m.post_news("%s国债开始认购" % RegionCatalog.name_of(str(e.region)), RegionCatalog.name_of(str(e.region)), [], {})
		elif str(e.status) == "open" and day >= int(e.close): _close(m, e)
	# Done issues kept a while for the screens.
	var done := issues.filter(func(x): return str(x.status) == "done")
	if done.size() > KEEP_DONE:
		var drop: Dictionary = done[0]
		issues.erase(drop)
	for r in RegionCatalog.ORDER:
		var cur := str(RegionCatalog.info(r).get("cur", "lmd"))
		if not Currencies.LIST.has(cur): continue
		if pending(str(r)) != null: continue
		var s: Dictionary = m.regions.state.get(r, {})
		var debt := float(s.get("debt", 0.0))
		if debt <= 0.0: continue
		var deficit := m.regions.last(str(r), "balance") < 0.0
		var odds := PER_QUARTER / float(MarketRegions.QUARTER_DAYS) * (1.0 if deficit else QUIET_SHARE)
		if m.rng.randf() < odds: _announce(m, str(r), cur, debt * ROLL_SHARE, day)

## The issue of `r` not done yet (announced or open), or null.
func pending(r: String) -> Variant:
	for e in issues:
		if str(e.region) == r and str(e.status) != "done": return e
	return null

## The open issue in currency `cur`, or null.
func open_in(cur: String) -> Variant:
	for e in issues:
		if str(e.cur) == cur and str(e.status) == "open": return e
	return null

## The last priced issue in `cur` (its rate is the secondary market's coupon), or null.
func last_in(cur: String) -> Variant:
	for k in range(issues.size() - 1, -1, -1):
		if str(issues[k].cur) == cur and str(issues[k].status) == "done": return issues[k]
	return null

func _announce(m: MarketState, r: String, cur: String, size: float, day: int) -> void:
	var y := m.regions.yield_of(m, r)
	var term := int(TERMS[m.rng.randi() % TERMS.size()])
	var e := {"id": _next, "region": r, "cur": cur, "size": size, "term": term, "lo": maxf(0.0, y - RANGE), "hi": y + RANGE,
		"notice": day, "open": day + NOTICE_DAYS, "close": day + NOTICE_DAYS + OPEN_DAYS, "status": "notice", "subs": {}, "rate": 0.0, "cover": 0.0}
	_next += 1
	issues.append(e)
	var name := RegionCatalog.name_of(r)
	m.post_news("%s将于 %d 天后发行 %s %s国债（%d 天期，预期利率 %.1f%%–%.1f%%）" % [name, NOTICE_DAYS, Economy.format(roundi(size / 1e8)) + "亿", Currencies.name_of(cur), term, float(e.lo) * 100.0, float(e.hi) * 100.0], name, [], {})

## Rhodes (or a fund) bids `lmd` on the open issue `id`.
func subscribe(id: int, who: String, lmd: float) -> bool:
	for e in issues:
		if int(e.id) == id and str(e.status) == "open":
			e.subs[who] = float((e.subs as Dictionary).get(who, 0.0)) + lmd
			return true
	return false

## The close: the world's bids, the cover, the rate, the allotment, the register.
func _close(m: MarketState, e: Dictionary) -> void:
	var r := str(e.region)
	var size := float(e.size)
	var mid := (float(e.lo) + float(e.hi)) * 0.5
	var keen := clampf(1.0 + (mid - m.policy_rate(str(e.cur))) / 0.01 * BID_ELASTIC, BID_RANGE.x, BID_RANGE.y)
	# The world's bids: on the issue's size, each holder by its usual share of
	# the debt (the register's start) and how well it pays, a little luck on
	# each (bids on their savings made the households, flush after the opening
	# top-up, take every issue: the interest stayed at home, GDP +7%).
	var bids := {}
	var base := blank_reg()
	if m.households.state.has(r): bids["households"] = size * float(base.households) * BID_OVER * keen * m.rng.randf_range(0.7, 1.3)
	if m.credit != null: bids["pool"] = minf(size * float(base.pool) * BID_OVER * keen * m.rng.randf_range(0.7, 1.3), m.credit.lendable(CreditPool.home_of_firm(str(e.cur))))
	bids["abroad"] = size * float(base.abroad) * BID_OVER * keen * m.rng.randf_range(0.6, 1.4)
	if m.funds != null:
		for fid in m.funds.funds:
			var want: float = m.funds.bond_bid(m, str(fid), r)
			if want > 0.0: bids["fund:" + str(fid)] = want
	for who in e.subs: bids[who] = float(e.subs[who])
	var total := 0.0
	for k in bids: total += float(bids[k])
	var cover := total / maxf(size, 1.0)
	var rate := float(e.lo) if cover >= COVER_HIGH else (mid if cover >= 1.0 else float(e.hi))
	var fill := minf(1.0, size / maxf(total, 1.0))
	var got := {}
	for k in bids: got[k] = float(bids[k]) * fill
	# Short: abroad takes the rest at the top.
	if cover < 1.0: got["abroad"] = float(got.get("abroad", 0.0)) + size - total
	e.rate = rate
	e.cover = cover
	e.status = "done"
	e["got"] = got
	# The register: the issue's weight in the debt.
	var debt := maxf(float(m.regions.state.get(r, {}).get("debt", 0.0)), size)
	var w := clampf(size / debt, 0.0, 1.0)
	# (Rhodes and the funds hold bonds of their own, paid by the treasury coupon
	# by coupon; their principal went into it and off the debt: not the register.)
	var world := 0.0
	for k in ["households", "pool", "abroad"]: world += float(got.get(k, 0.0))
	var rg := register(r)
	if world > 0.0:
		for k in rg.keys(): rg[k] = float(rg[k]) * (1.0 - w)
		for k in ["households", "pool", "abroad"]: rg[k] = float(rg.get(k, 0.0)) + w * float(got.get(k, 0.0)) / world
	# Rhodes and the funds pay for what they got (the rest of the bids back).
	if m.rhodes != null and m.rhodes.securities != null: m.rhodes.securities.on_allotment(e, float(got.get("rhodes", 0.0)))
	if m.funds != null:
		for k in got:
			if str(k).begins_with("fund:"): m.funds.on_allotment(m, str(k).substr(5), r, float(got[k]), rate, int(e.term))
	var name := RegionCatalog.name_of(r)
	if cover < 1.0: m.post_news("%s国债认购不足（%.1f 倍），利率 %.2f%%" % [name, cover, rate * 100.0], name, [], {})
	else: m.post_news("%s国债发行完成，认购 %.1f 倍，利率 %.2f%%" % [name, cover, rate * 100.0], name, [], {})

# --- The register's interest and losses (MarketRegions) --------------------------------------

## `lmd` of `r`'s interest paid out by the register: its households, its
## currency's pool (paid on to the depositors), abroad the rest.
func pay(m: MarketState, r: String, lmd: float) -> void:
	if lmd <= 0.0: return
	var rg := register(r)
	var hh_x := lmd * float(rg.get("households", 0.0))
	var pool_x := lmd * float(rg.get("pool", 0.0))
	if hh_x <= 0.0 or not m.households.pay_savers(r, hh_x): hh_x = 0.0
	if pool_x > 0.0: m.clearing.pay_interest(CreditPool.home_of_firm(str(RegionCatalog.info(r).get("cur", "lmd"))), pool_x)
	m.clearing.world_pays(m, r, -(lmd - hh_x - pool_x), "bonds_abroad")

## A default: what each holder of `r`'s debt loses of `lost` (the register's).
func lose(r: String, lost: float) -> Dictionary:
	var rg := register(r)
	var out := {}
	for who in rg: out[who] = lost * float(rg[who])
	return out

func to_data() -> Dictionary:
	return {"reg": reg.duplicate(true), "issues": issues.duplicate(true), "next": _next, "day": _day}

func load_data(d: Dictionary) -> void:
	reg = (d.get("reg", {}) as Dictionary).duplicate(true) if d.get("reg") is Dictionary else {}
	issues = (d.get("issues", []) as Array).duplicate(true) if d.get("issues") is Array else []
	_next = maxi(1, int(d.get("next", 1)))
	_day = int(d.get("day", -1))
