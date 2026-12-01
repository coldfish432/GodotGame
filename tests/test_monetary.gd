extends SceneTree
## 玩家资金闭环修订案 v0.6 第二期 §3.4 A–H: the rate as the tool. A hike: the
## factions keener to save than borrow, the households spend less of their pay,
## the fair P/E lower, the deposits pay more (the terms more again), the carry
## against the currency changes; money growing past MONEY_TARGET lifts the
## rule's target; the neutral rate follows long-run inflation; the corridor
## lends a tight pool more; a loan creates its deposit and repaying removes
## it; the cycle no longer drives anything; unrest and debt widen a currency's
## swings, a deficit weakens it. Exits non-zero on a failure.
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
	MoneyAudit.enabled = true
	var m := MarketState.new()
	m.start(T0, 31)
	for d in range(35):
		while m.t + 3600 <= T0 + (d + 1) * 86400: m._step(3600)
	var mo := m.monetary
	check("the opening money is in and the corridor measured", mo.seeded and mo.normal.has("_measured"))
	# --- H: the cycle only measures -----------------------------------------------------------
	m.econ.e = 0.9
	check("the cycle no longer leans the rates, demand, deposits or funds", is_equal_approx(m.policy_rate("lmd"), float(m.policy.lmd)) and m.econ.demand_mult() == 1.0 and m.econ.deposit_mult() == 1.0 and m.econ.fund_payout_mult() == 1.0 and m.econ.drive() == 0.0)
	# --- A hike of 3 points on 龙门币 and 金券 ---------------------------------------------------
	var keen0 := MarketActors.borrow_keen(m, "lungmen")
	var mpc0 := mo.mpc_mult(m, "lungmen")
	var pe0 := MarketMonetary.fair_pe(m, 15.0, "lmd")
	var dep0 := MarketMonetary.deposit_year(m, "lmd")
	var carry0 := m.fxflows.carry(m, "col")
	m.policy["lmd"] = float(m.policy.lmd) + 0.03
	var keen1 := MarketActors.borrow_keen(m, "lungmen")
	var mpc1 := mo.mpc_mult(m, "lungmen")
	var pe1 := MarketMonetary.fair_pe(m, 15.0, "lmd")
	var dep1 := MarketMonetary.deposit_year(m, "lmd")
	check("a hike: 龙门商会 less keen to borrow (%.2f → %.2f)" % [keen0, keen1], keen1 < keen0 - 0.2)
	check("龙门's households spend less of their pay (%.3f → %.3f)" % [mpc0, mpc1], mpc1 < mpc0)
	check("the fair P/E lower (%.1f → %.1f)" % [pe0, pe1], pe1 < pe0 - 2.0)
	check("Rhodes' deposits pay more (%.2f%% → %.2f%% a year)" % [dep0 * 100.0, dep1 * 100.0], dep1 > dep0 + 0.025)
	check("the terms pay more than 活期, longer more", MarketMonetary.term_year(m, 7) > MarketMonetary.term_year(m, 3) and MarketMonetary.term_year(m, 3) > MarketMonetary.term_year(m, 1) and MarketMonetary.term_year(m, 1) > dep1)
	check("金券's carry against 龙门币 falls (%.3f → %.3f): the 龙门币 is the one to hold" % [carry0, m.fxflows.carry(m, "col")], m.fxflows.carry(m, "col") < carry0 - 0.02)
	m.policy["lmd"] = float(m.policy.lmd) - 0.03
	check("赤金 deposits: the lease rate", is_equal_approx(MarketMonetary.deposit_year(m, "gold"), MarketMonetary.GOLD_LEASE))
	# --- The money's growth in the rule -------------------------------------------------------
	var day := MarketState.day_key(m.t)
	var saved_hist: Variant = mo.money_hist.get("col", []).duplicate(true)
	mo.money_hist["col"] = [[day - 60, 100.0], [day - 30, 105.0], [day, 110.0]]
	var g := mo.money_growth("col")
	check("金券's money up 10%% in 60 days: %.0f%% a year, the rule's target up %.2f points" % [g * 100.0, mo.money_term("col") * 100.0], g > 0.5 and mo.money_term("col") > 0.1)
	mo.money_hist["col"] = [[day - 60, 100.0], [day - 30, 100.0], [day, 100.0]]
	check("flat money: the target down (%.2f points)" % (mo.money_term("col") * 100.0), mo.money_term("col") < 0.0)
	mo.money_hist["col"] = saved_hist
	# --- The neutral rate ----------------------------------------------------------------------
	var n0 := mo.neutral_of("col")
	mo.long_infl["col"] = 0.10
	mo.real_g["col"] = 0.02
	mo._neutral_day = day - MarketMonetary.NEUTRAL_DAYS
	mo.neutral_quarter(m)
	var n1 := mo.neutral_of("col")
	check("long-run inflation 10%%: 金券's neutral rate a tenth of the way to 12%% (%.2f%% → %.2f%%)" % [n0 * 100.0, n1 * 100.0], absf(n1 - (n0 + (0.12 - n0) * 0.1)) < 1e-9)
	# --- The corridor ---------------------------------------------------------------------------
	var lmd_t := m.credit.tightness("lmd")
	mo.normal["lmd"] = lmd_t * 0.5
	var f0 := float(mo.facility.get("lmd", 0.0))
	mo._day = -1
	mo.corridor_day(m)
	check("the 龙门币 pool tighter than usual: the bank lends it more (%.2f万亿 → %.2f万亿)" % [f0 / 1e12, float(mo.facility.lmd) / 1e12], float(mo.facility.lmd) > f0)
	mo.normal["lmd"] = lmd_t * 2.0
	var f1 := float(mo.facility.lmd)
	mo._day = -1
	mo.corridor_day(m)
	check("slacker than usual: it takes some back", float(mo.facility.lmd) < f1)
	mo.normal["lmd"] = lmd_t
	# The money's path: the bills.
	var bills0 := m.money.bills_of(m, "lmd")
	var money_b := m.money.money_of(m, "lmd")
	mo.path_t0 = day
	mo.path_ref = {"lmd": money_b * 0.8}
	mo._day = -1
	mo.corridor_day(m)
	check("龙门币 25%% over its path: bills sold, the cash taken in (%.2f万亿 of bills)" % ((m.money.bills_of(m, "lmd") - bills0) / 1e12), m.money.bills_of(m, "lmd") > bills0 and m.money.money_of(m, "lmd") < money_b)
	var bills1 := m.money.bills_of(m, "lmd")
	mo.path_ref = {"lmd": m.money.money_of(m, "lmd") * 1.25}
	mo._day = -1
	mo.corridor_day(m)
	check("under it: the bills bought back first", m.money.bills_of(m, "lmd") < bills1)
	for i in range(30):
		mo._day = -1
		mo.corridor_day(m)
	var central0 := float(m.audit.today.get("central", 0.0))
	var money_c := m.money.money_of(m, "lmd")
	mo._day = -1
	mo.corridor_day(m)
	check("none left: the bank buys assets, its money put out (+%.2f万亿)" % ((m.money.money_of(m, "lmd") - money_c) / 1e12), m.money.bills_of(m, "lmd") < 1e6 and m.money.money_of(m, "lmd") > money_c and float(m.audit.today.get("central", 0.0)) > central0)
	mo.path_ref = {}
	# --- A loan creates its deposit -------------------------------------------------------------
	var a: Dictionary = m.actors.factions.lungmen
	var money0 := m.money.money_of(m, "lmd")
	var credit0 := float(m.audit.today.get("credit", 0.0))
	var cash0 := float(a.cash)
	m.actors._act(m, "lungmen", {"kind": "borrow", "amt": 1.0e12})
	check("a loan of 1万亿: the faction's cash and the money up by it, booked as credit", absf(float(a.cash) - cash0 - 1.0e12) < 1.0 and absf(m.money.money_of(m, "lmd") - money0 - 1.0e12) < 1.0 and absf(float(m.audit.today.get("credit", 0.0)) - credit0 - 1.0e12) < 1.0)
	m.actors._act(m, "lungmen", {"kind": "repay", "amt": 1.0e12})
	check("repaid: the money back where it was", absf(m.money.money_of(m, "lmd") - money0) < 1.0)
	# --- The currencies' character --------------------------------------------------------------
	var b: MarketState.Book = m.books.fx_urs
	var noise0 := b.noise
	m.regions.state.ursus.stability = 10.0
	for i in range(8): mo.currency_week(m, "urs", "ursus")
	var base_noise := float(Currencies.info("urs").vol) / MarketState.FX_REF_VOL
	check("乌萨斯 in turmoil: 卢布 swings wider, near %.1f× its usual (%.2f → %.2f)" % [MarketMonetary.VOL_MAX, noise0 / base_noise, b.noise / base_noise], b.noise >= noise0 and b.noise / base_noise > MarketMonetary.VOL_MAX - 0.1)
	m.regions.state.kjerag.stability = 95.0
	for i in range(8): mo.currency_week(m, "kje", "kjerag")
	var kb: MarketState.Book = m.books.fx_kje
	check("谢拉格 calm: 法郎 swings less (%.2f× its usual)" % (kb.noise / (float(Currencies.info("kje").vol) / MarketState.FX_REF_VOL)), kb.noise / (float(Currencies.info("kje").vol) / MarketState.FX_REF_VOL) < 0.85)
	var d0 := mo.drift_of("sir")
	var days: Array = m.regions.state.siracusa.days
	for e in days.slice(maxi(0, days.size() - 7)):
		e["balance"] = -float(e.get("tax", 1.0)) * 1.0
	for i in range(20): mo.currency_week(m, "sir", "siracusa")
	var d1 := mo.drift_of("sir")
	for e in days.slice(maxi(0, days.size() - 7)): e["balance"] = float(e.get("tax", 1.0)) * 0.2
	for i in range(40): mo.currency_week(m, "sir", "siracusa")
	var d2 := mo.drift_of("sir")
	check("里拉: a deficit the whole revenue weakens it more (%.5f → %.5f a day); a surplus stops it (%.5f)" % [d0, d1, d2], d1 > d0 and d1 > 0.0004 and d2 < 0.00005)
	# --- Save -----------------------------------------------------------------------------------
	var m2 := MarketState.new()
	m2.load_data(m.to_data())
	check("the monetary state is saved, the swings put back on the books", m2.monetary.seeded and is_equal_approx(m2.monetary.neutral_of("col"), n1) and is_equal_approx((m2.books.fx_urs as MarketState.Book).noise, b.noise))
	print("TEST_MONETARY: %d failures" % failures)
	MoneyAudit.enabled = false
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
