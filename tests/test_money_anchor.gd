extends SceneTree
## 货币锚修订案 v0.1: a currency's central bank sells bills to its cash holders
## (the regions, the workers and the firms excluded); the bills earn the policy
## rate; none of it is exchange; a firm in trouble cashes its bills in; the save.
## v0.6 第二期 §3.4 A: the money path is now an input of the policy rule, and
## the day's operation buys the bills back (a save from before keeps them till then).
## Exits non-zero on a failure.
var failures := 0
const T0 := 1791972000
func _initialize() -> void: call_deferred("run")
func check(label: String, passed: bool, detail: Variant = null) -> void:
	print(("PASS " if passed else "FAIL ") + label + ("" if passed or detail == null else "  " + str(detail)))
	if not passed: failures += 1

func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var m := MarketState.new()
	m.start(T0, 19)
	for i in range(3): m.advance_to(m.t + 86400)
	var mo := m.money
	var rh: Dictionary = m.actors.factions.rhine
	# 2. Bills sold (as the old anchor did, past its path).
	var tr0 := float(m.regions.state.columbia.treasury)
	var lab0 := float(m.households.state.columbia.cash.labor)
	var money0 := mo.money_of(m, "col")
	mo.created.clear()
	mo._sell_bills(m, "col", money0 * 0.02)
	mo._sell_bills(m, "lmd", mo.money_of(m, "lmd") * 0.02)
	var money1 := mo.money_of(m, "col")
	var bills := 0.0
	for d in MarketMoney._holders(m, "col"): bills += float(d.get("bills", 0.0))
	for e in MarketMoney._savers(m, "col"): bills += float(e[1][e[2]])
	check("哥伦比亚 past its path: bills sold, its money down (%.0f → %.0f)" % [money0, money1], money1 < money0 and bills > 0.0)
	check("its treasury and its workers not asked", is_equal_approx(float(m.regions.state.columbia.treasury), tr0) and is_equal_approx(float(m.households.state.columbia.cash.labor), lab0))
	var firm_bills := 0.0
	for id in m.firms.firms:
		if str(m.firms.firms[id].cur) == "col": firm_bills += float(m.firms.firms[id].get("bills", 0.0))
	check("nor its firms (they run on their cash)", firm_bills == 0.0)
	check("not exchange: created in it, negative", float(mo.created.get("col", 0.0)) < 0.0)
	# 3. The bills' interest.
	var rhb := float(rh.get("bills", 0.0))
	var rc0 := float(rh.cash)
	mo._pay_interest(m, "col", 0.001)
	check("the bills earn the rate", rhb > 0.0 and is_equal_approx(float(rh.cash) - rc0, rhb * 0.001))
	# 4. v0.6: under the money's path the day's operation buys them back.
	mo._cb_day = -1
	m.monetary._day = -1
	m.monetary.seeded = true
	m.monetary.normal["_measured"] = 1.0
	m.monetary.path_t0 = MarketState.day_key(m.t)
	m.monetary.path_ref = {"col": mo.money_of(m, "col") * 4.0, "lmd": mo.money_of(m, "lmd") * 4.0}
	var b0 := float(rh.bills)
	mo.central_day(m)
	check("under its path: the day buys the bills back (%.0f → %.0f)" % [b0, float(rh.bills)], float(rh.bills) < b0)
	# 5. A firm in trouble cashes its bills in.
	var col_firm := ""
	for id in m.firms.firms:
		if str(m.firms.firms[id].cur) == "col":
			col_firm = str(id)
			break
	var fd: Dictionary = m.firms.firms[col_firm]
	fd["bills"] = 5000.0
	var fc0 := float(fd.cash)
	m.firms._shortfall(m, col_firm, 1000.0)
	check("a firm short of cash cashes its bills in first", float(fd.bills) == 0.0 and is_equal_approx(float(fd.cash) - fc0, 5000.0))
	# 6. Save.
	var m2 := MarketState.new()
	m2.load_data(m.to_data())
	check("the bills are saved", is_equal_approx(float(m2.actors.factions.rhine.get("bills", 0.0)), float(rh.bills)))
	print("TEST_MONEY_ANCHOR: %d failures" % failures)
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
