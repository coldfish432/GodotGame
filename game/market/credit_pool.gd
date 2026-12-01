class_name CreditPool
extends RefCounted

## §3.7 信贷池 (after Victoria 3's investment pool and credit): what everyone
## leaves idle is lent to whoever borrows. Supply: idle cash and deposits;
## demand: what is owed. Tightness = demand ÷ supply sets the base rate = the
## currency's policy rate a day plus a tightness premium.
##
## 货币与资金流修订案 v0.2 F3 (E4 §8): one pool a currency. A faction lends and
## borrows in its home currency (a 赤金 faction in its region's), a firm in
## its own, the crowds and Rhodes in 龙门币. A home pool that cannot lend
## sends the borrower to 龙门币's at a cross cost (CROSS_COST a day), that debt
## kept apart (debt_lmd) at 龙门币's rate. `supply` / `demand` are 龙门币's pool,
## as they always were (Rhodes, the assets page, the cycle read it).

const PREMIUM := 0.0012        # a day at full tightness
const NEUTRAL := 0.5
static var MIN_SUPPLY := 1000000.0 * MarketState.SCALE_DEFAULT
## A currency's own pool is smaller: its floor a share of 龙门币's.
const MIN_SUPPLY_LOCAL := 0.2
## Borrowing 龙门币 against a home in another currency: a day's 换汇成本.
const CROSS_COST := 0.0002
## G5: past this tightness a home pool's borrowers go to 龙门币's (paying the cross cost).
const TIGHT_AWAY := 1.0
## G5: the regions' bonds take at most this share of a pool.
const BONDS_CAP := 0.3
const LMD := "lmd"

var supply := 0.0
var demand := 0.0
var rhodes_loan := 0.0
var rhodes_deposits := 0.0
## Every other currency: cur -> {"supply", "demand"}.
var pools := {}
## v0.6 第二期 §3.4 J: what the deposits lend before the central bank's facility, by pool.
var dep_by := {}
## 事件与模拟对接修订案 v0.2 §3.7: events' tightness and supply (MarketState sets it).
var hooks: MarketEventHooks
## 经济系统总策划案 v0.1 G3: written-off loans by currency (龙门币), fading LOSS_FADE a round.
var losses := {}
const LOSS_FADE := 0.999

## The pool a faction or firm's money sits in.
static func home_of_faction(f: String) -> String:
	var cur := FactionCatalog.currency(f)
	if cur == "gold" or not Currencies.LIST.has(cur): cur = str(RegionCatalog.info(RegionCatalog.of_faction(f)).get("cur", LMD))
	return cur if Currencies.LIST.has(cur) else LMD

static func home_of_firm(cur: String) -> String:
	return cur if Currencies.LIST.has(cur) else LMD

func _pool(cur: String, key: String) -> float:
	if cur == LMD: return supply if key == "supply" else demand
	return float((pools.get(cur, {}) as Dictionary).get(key, 0.0))

func _floor(cur: String) -> float:
	return MIN_SUPPLY if cur == LMD else MIN_SUPPLY * MIN_SUPPLY_LOCAL

func tightness(cur: String = LMD) -> float:
	var sup := maxf(_pool(cur, "supply"), _floor(cur))
	var extra := 0.0
	if hooks != null:
		sup *= hooks.credit_supply(cur)
		extra = hooks.credit_tight(cur)
	# G3: lenders burnt by defaults lend less for a while.
	extra += minf(0.5, float(losses.get(cur, 0.0)) / sup)
	return clampf(_pool(cur, "demand") / sup + extra, 0.0, 2.0)

## The currency's policy rate a day plus the premium (0.1%/天 near neutral, 待校准).
func base_rate(m: MarketState = null, cur: String = LMD) -> float:
	var policy := (m.policy_rate(cur) if m != null else 0.02) / 365.0
	# v0.6 第二期: no floor of 7.3% a year (with the pool lending real deposits,
	# every currency sat on it); never under the policy rate itself.
	return maxf(maxf(policy, 0.0) + 0.000003, policy + 0.0006 + PREMIUM * (tightness(cur) - NEUTRAL))

## A year of the base rate: what the carry is measured on (MarketFxFlows).
func rate_year(m: MarketState, cur: String) -> float:
	return base_rate(m, cur) * 365.0

## A borrower gets this much at most (the pool lends what is idle).
func can_lend(amount: float, cur: String = LMD) -> bool:
	return _pool(cur, "demand") + amount <= maxf(_pool(cur, "supply"), _floor(cur)) * 1.2

## What it could still lend in `cur`.
func lendable(cur: String = LMD) -> float:
	return maxf(0.0, maxf(_pool(cur, "supply"), _floor(cur)) * 1.2 - _pool(cur, "demand"))

func borrowed(amount: float, cur: String = LMD) -> void:
	if cur == LMD: demand += amount
	else:
		var p: Dictionary = pools.get(cur, {"supply": 0.0, "demand": 0.0})
		p.demand = float(p.demand) + amount
		pools[cur] = p

func repaid(amount: float, cur: String = LMD) -> void:
	if cur == LMD: demand = maxf(0.0, demand - amount)
	elif pools.has(cur): pools[cur].demand = maxf(0.0, float(pools[cur].demand) - amount)

## Where a borrower of `cur` gets `amount`: its home pool, else 龙门币's at the
## cross cost, else nowhere ("").
func lender(amount: float, cur: String) -> String:
	# 经济系统总策划案 G5 (压测: 卢布's pool pinned by the factions' loans): a tight home pool sends borrowers to 龙门币's.
	if cur != LMD and tightness(cur) > TIGHT_AWAY and can_lend(amount, LMD): return LMD
	if can_lend(amount, cur): return cur
	if cur != LMD and can_lend(amount, LMD): return LMD
	return ""

## Rebuilt from the actors each decision round.
## G3: a default's write-off.
func loss(cur: String, lmd: float) -> void:
	losses[cur] = float(losses.get(cur, 0.0)) + maxf(0.0, lmd)

func rebuild(actors: MarketActors, firms: Firms, rhodes_debt: float, deposits: float) -> void:
	for cur in losses.keys():
		losses[cur] = float(losses[cur]) * LOSS_FADE
		if float(losses[cur]) < 1.0: losses.erase(cur)
	rhodes_loan = rhodes_debt
	rhodes_deposits = deposits
	var acc := {LMD: [deposits, rhodes_debt]}
	# v0.6 第二期 §3.4 J: the pool lends the deposits — every holder's cash
	# less the reserve kept back (before, made-up shares of it: half a
	# faction's spare cash, a fifth of a firm's, a tenth of the households';
	# and a firm's amounts, already 龙门币, were converted again at its
	# currency's rate: 莱塔尼亚's ×83, the 龙门币 pool 1,500万亿 and its rate 30–50% a year).
	var add := func(cur: String, s: float, d: float):
		var row: Array = acc.get(cur, [0.0, 0.0])
		row[0] = float(row[0]) + s
		row[1] = float(row[1]) + d
		acc[cur] = row
	if actors != null:
		for f in actors.factions:
			var a: Dictionary = actors.factions[f]
			var home := home_of_faction(str(f))
			add.call(home, maxf(0.0, float(a.cash)) * (1.0 - MarketMonetary.POOL_RESERVE), maxf(0.0, float(a.debt) - float(a.get("debt_lmd", 0.0))))
			add.call(LMD, 0.0, float(a.get("debt_lmd", 0.0)))
		for g in actors.groups: add.call(LMD, maxf(0.0, float(actors.groups[g].cash)) * (1.0 - MarketMonetary.POOL_RESERVE), 0.0)
	if firms != null:
		for id in firms.firms:
			var f: Dictionary = firms.firms[id]
			var home := home_of_firm(str(f.cur))
			add.call(home, maxf(0.0, float(f.cash)) * (1.0 - MarketMonetary.POOL_RESERVE), maxf(0.0, float(f.debt) - float(f.get("debt_lmd", 0.0))))
			add.call(LMD, 0.0, float(f.get("debt_lmd", 0.0)))
	supply = float(acc[LMD][0])
	demand = float(acc[LMD][1])
	pools.clear()
	for cur in acc:
		if cur == LMD: continue
		pools[cur] = {"supply": float(acc[cur][0]), "demand": float(acc[cur][1])}

## 经济系统总策划案 v0.1 G2 / G4: what the households lend and the regions
## borrow, by currency, on top of the actors (after rebuild).
func add_pools(lend: Dictionary, borrow: Dictionary, facility: Dictionary = {}) -> void:
	for cur in lend:
		if cur == LMD: supply += float(lend[cur])
		else:
			var p: Dictionary = pools.get(cur, {"supply": 0.0, "demand": 0.0})
			p.supply = float(p.supply) + float(lend[cur])
			pools[cur] = p
	# v0.6 第二期 §3.4 A: the deposits, then the central bank's facility on top.
	dep_by.clear()
	dep_by[LMD] = supply
	for cur in pools: dep_by[cur] = float(pools[cur].supply)
	for cur in facility:
		var x := float(facility[cur])
		if cur == LMD: supply = maxf(0.0, supply + x)
		elif pools.has(cur): pools[cur].supply = maxf(0.0, float(pools[cur].supply) + x)
	# The regions' bonds the lenders hold: at most BONDS_CAP of what the pool has
	# (压测 G5: 卢布's small pool pinned at its limit by 乌萨斯's bonds; past that
	# the bonds are held abroad and by the fund).
	for cur in borrow:
		var room := maxf(_pool(cur, "supply"), _floor(cur)) * BONDS_CAP
		var take := minf(float(borrow[cur]), room)
		if cur == LMD: demand += take
		else:
			var p: Dictionary = pools.get(cur, {"supply": 0.0, "demand": 0.0})
			p.demand = float(p.demand) + take
			pools[cur] = p

## What the deposits lend in `cur`, before the facility.
func deposits_of(cur: String) -> float:
	return float(dep_by.get(cur, _pool(cur, "supply")))

## A day's rate on a debt, part of it borrowed in 龙门币 away from home (`cross`, same units).
func debt_rate(m: MarketState, cur: String, debt: float, cross: float) -> float:
	if debt <= 0.0: return base_rate(m, cur)
	var share := clampf(cross / debt, 0.0, 1.0)
	return base_rate(m, cur) * (1.0 - share) + (base_rate(m, LMD) + CROSS_COST) * share

## Every pool: 龙门币's and the others.
func all_pools() -> Array:
	var out: Array = [LMD]
	out.append_array(pools.keys())
	return out

func to_data() -> Dictionary:
	return {"supply": supply, "demand": demand, "pools": pools.duplicate(true), "losses": losses.duplicate()}

func load_data(d: Dictionary) -> void:
	supply = float(d.get("supply", 0.0))
	demand = float(d.get("demand", 0.0))
	pools = (d.get("pools", {}) as Dictionary).duplicate(true) if d.get("pools") is Dictionary else {}
	losses = (d.get("losses", {}) as Dictionary).duplicate() if d.get("losses") is Dictionary else {}
