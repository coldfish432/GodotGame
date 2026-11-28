extends SceneTree
## 货币与资金流修订案 v0.2 F3: one credit pool a currency, the fallback to
## 龙门币's at a cross cost, the carry on the pools' rates, the save.
var failures := 0
const T0 := 1791972000
func _initialize() -> void: call_deferred("run")
func check(label: String, passed: bool, detail: Variant = null) -> void:
	print(("PASS " if passed else "FAIL ") + label + ("" if passed or detail == null else "  " + str(detail)))
	if not passed: failures += 1

func run() -> void:
	BaseState.time_scale = 1
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var m := MarketState.new()
	m.start(T0, 3)
	m.advance_to(T0 + 3600)
	var cp := m.credit
	cp.rebuild(m.actors, m.firms, 0.0, 0.0)
	check("a pool for 龙门币 and for the others with money in them: %s" % str(cp.pools.keys()), cp.supply > 0.0 and cp.pools.size() >= 4)
	check("a 赤金 faction lends at home in its region's currency", CreditPool.home_of_faction("karlan") == "kje" and CreditPool.home_of_faction("lungmen") == "lmd" and CreditPool.home_of_faction("kazimierz") == "kaz")
	check("each pool's rate is its own policy rate plus its tightness", absf(cp.base_rate(m, "kaz") - maxf(0.0002, m.policy_rate("kaz") / 365.0 + 0.0006 + CreditPool.PREMIUM * (cp.tightness("kaz") - CreditPool.NEUTRAL))) < 1e-12)
	# A tighter pool, a dearer rate.
	var loose := cp.base_rate(m, "kaz")
	cp.pools.kaz.demand = float(cp.pools.kaz.supply) * 1.8
	check("a tight 兹罗提 pool lends dearer", cp.base_rate(m, "kaz") > loose)
	# A home pool that cannot lend sends the borrower to 龙门币's.
	check("full at home: 龙门币's lends instead", cp.lender(float(cp.pools.kaz.supply), "kaz") == "lmd")
	var a: Dictionary = m.actors.factions.kazimierz
	a.cash = 0.0
	a.debt = 0.0
	a.debt_lmd = 0.0
	var lmd_demand := cp.demand
	check("卡西米尔 borrows", m.actors._act(m, "kazimierz", {"kind": "borrow", "amt": 1000.0 * MarketState.WORLD_SCALE, "m": "", "score": 1.0}))
	check("the loan is from 龙门币's pool, kept apart", float(a.debt_lmd) > 0.0 and cp.demand > lmd_demand)
	check("and costs the cross charge on top", cp.debt_rate(m, "kaz", float(a.debt), float(a.debt_lmd)) >= cp.base_rate(m, "lmd") + CreditPool.CROSS_COST - 1e-12)
	check("repaying clears the dearer part first", m.actors._act(m, "kazimierz", {"kind": "repay", "amt": float(a.debt) * 0.5, "m": "", "score": 1.0}) and float(a.debt_lmd) <= float(a.debt) + 1e-6)
	cp.pools.kaz.demand = 0.0
	# The carry: measured on the pools' own rates.
	var f := m.fxflows
	var prem := func(cur: String) -> float: return CreditPool.PREMIUM * (cp.tightness(cur) - CreditPool.NEUTRAL) * 365.0
	check("the carry: the policy gap plus a tenth of the pools' premium gap", absf(f.carry(m, "kaz") - (m.policy_rate("kaz") - m.policy_rate("lmd") + MarketFxFlows.CARRY_CREDIT * (float(prem.call("kaz")) - float(prem.call("lmd"))))) < 1e-12)
	cp.pools.kaz.demand = float(cp.pools.kaz.supply) * 1.8
	var tight_carry := f.carry(m, "kaz")
	cp.pools.kaz.demand = 0.0
	check("a tight pool lifts the currency's carry", tight_carry > f.carry(m, "kaz"))
	# Rhodes and the page still read 龙门币's.
	check("Rhodes' pool is 龙门币's", is_equal_approx(cp.base_rate(m), cp.base_rate(m, "lmd")))
	# Save.
	cp.rebuild(m.actors, m.firms, 0.0, 0.0)
	var d := m.to_data()
	var m2 := MarketState.new()
	m2.load_data(d)
	check("the pools are saved", m2.credit.pools.size() == cp.pools.size() and is_equal_approx(float(m2.credit.pools.get("kaz", {}).get("supply", -1.0)), float(cp.pools.kaz.supply)))
	print("TEST_CREDIT_POOLS: %d failures" % failures)
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
