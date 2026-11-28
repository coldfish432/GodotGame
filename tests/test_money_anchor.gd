extends SceneTree
## 货币锚修订案 v0.1: past its path, a currency's central bank sells bills to
## its cash holders (the regions, the workers and the firms excluded), under it
## buys them back; the bills earn the policy rate;
## none of it is exchange; a firm in trouble cashes its bills in; the save.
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
	# 2. Past the path: bills sold.
	mo.anchor_t0 = MarketState.day_key(m.t) - 400
	mo.anchor_ref = {}
	for cur in ["col", "lmd"]: mo.anchor_ref[cur] = mo.money_of(m, cur) * 0.5
	mo._cb_day = -1
	var tr0 := float(m.regions.state.columbia.treasury)
	var lab0 := float(m.households.state.columbia.cash.labor)
	var money0 := mo.money_of(m, "col")
	mo.created.clear()
	mo.central_day(m)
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
	# 4. Under the path: bills bought back.
	for cur in ["col", "lmd"]: mo.anchor_ref[cur] = mo.money_of(m, cur) * 4.0
	mo._cb_day = -1
	var b0 := float(rh.bills)
	mo.central_day(m)
	check("under its path: bills bought back", float(rh.bills) < b0)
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
	check("the path and the bills are saved", m2.money.anchor_ref.has("col") and is_equal_approx(float(m2.actors.factions.rhine.get("bills", 0.0)), float(rh.bills)))
	print("TEST_MONEY_ANCHOR: %d failures" % failures)
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
