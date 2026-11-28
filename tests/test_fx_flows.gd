extends SceneTree
## 货币与资金流修订案 v0.2 F1: risk appetite, havens from safety, the carry,
## the valuation brake, central banks, gold's supply, the emergency
## intervention, the save. Exits non-zero on a failure.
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
	m.start(T0, 7)
	m.advance_to(T0 + 3600)
	var f := m.fxflows
	check("the fund holds the ten currencies and 赤金, weights summing to 1", f.w.size() == 11 and absf(f.w.values().reduce(func(a, b): return a + b, 0.0) - 1.0) < 1e-6)
	check("no asset over 35%", f.w.values().all(func(x): return float(x) <= MarketFxFlows.MAX_WEIGHT + 1e-6))
	check("no written-in haven or risky beta any more", MarketState._fx_beta("kje") == 0.0 and MarketState._fx_beta("urs") == 0.0)
	# Risk appetite: a panic drops it fast, it comes back when the panic is gone.
	f.risk = 0.7
	m.factors["panic"] = 1.0
	f._risk_step(m, 3600)
	var low := f.risk
	check("a panic drops appetite within the hour: %.2f" % low, low < 0.45)
	m.factors["panic"] = 0.0
	# A calm market behind it (the first hour's rate moves vary with the seed's news).
	f.wild_slow = 1e9
	for i in range(48): f._risk_step(m, 3600)
	check("and it recovers within two days: %.2f" % f.risk, f.risk > 0.55)
	# Havens come from safety, not a list: in a panic the safest currency gains.
	f.risk = 0.05
	var calm_target := f._target(m)
	f.risk = 0.95
	var hot_target := f._target(m)
	var safest := ""
	var best := -INF
	# (a pegged one is safe and may pay well too: both moods like it; the floating ones tell)
	for c in Currencies.ORDER:
		if c == "lmd" or Currencies.info(c).has("peg"): continue
		var s := f.safety(m, c)
		if s > best:
			best = s
			safest = c
	check("risk-off favours the safest (%s), 龙门币 and 赤金 more than risk-on" % safest, float(calm_target[safest]) > float(hot_target[safest]) and float(calm_target["lmd"]) + float(calm_target["gold"]) > float(hot_target["lmd"]) + float(hot_target["gold"]))
	var riskiest := ""
	var top := -INF
	for c in Currencies.ORDER:
		if c == "lmd": continue
		if f.carry(m, c) > top:
			top = f.carry(m, c)
			riskiest = c
	check("risk-on favours the best carry (%s)" % riskiest, float(hot_target[riskiest]) > float(calm_target[riskiest]))
	check("a region in turmoil loses its safety", (func():
		var r := "kjerag"
		var before := f.safety(m, "kje")
		m.regions.state[r].stability = 10.0
		var after := f.safety(m, "kje")
		m.regions.state[r].stability = 80.0
		return after < before).call())
	# The brake: the further off, the stronger, cubic past the band.
	check("the brake is mild near the anchor, strong far off", absf(MarketFxFlows.brake(0.05) - 0.0625) < 1e-6 and MarketFxFlows.brake(0.2) > 0.2 * 4.0)
	f.risk = 0.6
	var base_w := float(f._target(m)["col"])
	(m.books[Currencies.book("col")] as MarketState.Book).i *= 0.75    # 金券 a third over its anchor
	var dear_w := float(f._target(m)["col"])
	check("a currency far over its anchor is held less: %.3f → %.3f" % [base_w, dear_w], dear_w < base_w * 0.5)
	# A central bank leans against it, out of its reserves.
	var b: MarketState.Book = m.books[Currencies.book("col")]
	var res0 := float(f.reserves["col"])
	b.fl = 0.0
	f._banks(m, 1)
	check("the bank sells its dear currency (its book pushed up) and adds to reserves", b.fl > 0.0 and float(f.reserves["col"]) > res0)
	b.i /= 0.75 * 0.75     # now a third under
	b.fl = 0.0
	var res1 := float(f.reserves["col"])
	f._banks(m, 1)
	check("and buys it back when cheap, spending reserves", b.fl < 0.0 and float(f.reserves["col"]) < res1)
	f.reserves["col"] = 0.0
	b.fl = 0.0
	f._banks(m, 1)
	check("with no reserves left it cannot", b.fl == 0.0)
	b.i *= 0.75
	# 赤金's supply: dear, it is sold for every currency.
	var gold_book: MarketState.Book = m.books[Currencies.book("lmd")]
	gold_book.i = gold_book.lt * 1.3
	for c in Currencies.ORDER: (m.books[Currencies.book(c)] as MarketState.Book).fl = 0.0
	f._gold_supply(m, 1)
	check("dear 赤金 is sold: every book pushed down", Currencies.ORDER.all(func(c): return (m.books[Currencies.book(c)] as MarketState.Book).fl < 0.0))
	gold_book.i = gold_book.lt
	# Stuck far off for 3 days: an emergency intervention, half the way back.
	var urs: MarketState.Book = m.books[Currencies.book("urs")]
	urs.i = urs.lt * 1.6      # 卢布 well under its anchor
	f.off_since["urs"] = m.t - 4 * 86400
	f.cool.erase("urs")
	var pj0 := urs.pj
	var news0 := m.news.size()
	f._extremes(m)
	check("past 25% for 3 days: an intervention pulls it back, with news", urs.pj < pj0 and m.news.size() > news0 and str(m.news[-1].title).contains("紧急干预"))
	var pj1 := urs.pj
	f.off_since["urs"] = m.t - 4 * 86400
	f._extremes(m)
	check("not again within 14 days", urs.pj == pj1)
	urs.i = urs.lt
	urs.pj = 0.0
	urs.sh = 0.0
	# Save and load.
	var d := m.to_data()
	var m2 := MarketState.new()
	m2.load_data(d)
	check("the fund, appetite and reserves are saved", absf(m2.fxflows.risk - f.risk) < 1e-9 and m2.fxflows.w.size() == 11 and is_equal_approx(float(m2.fxflows.reserves.get("urs", -1.0)), float(f.reserves.get("urs", -2.0))))
	print("TEST_FX_FLOWS: %d failures" % failures)
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
