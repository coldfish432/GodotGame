extends SceneTree
## 玩家资金闭环修订案 v0.6 第六期 §3.8 / §3.9: a fund Rhodes runs — set up
## with her seed, trading through its strategies at their weights (real orders),
## the management fee a day and the performance fee over the high-water mark to
## her, investors coming in by its showing (none past 25%), a run past its
## drawdown line, self-dealing caught (everyone out, frozen, the factions mind),
## weights, rebalance, winding up; the combined backtest; its holdings in her
## hoarding; the books balance throughout. Her credit rating: from her leverage
## and her marks, on the credit line and its rate, in the news. Exits non-zero on a failure.
var game: GameManager
var failures := 0
func _initialize() -> void: call_deferred("run")
func step(n: int = 1) -> void:
	for i in range(n):
		await physics_frame
		await process_frame
func check(label: String, passed: bool, detail: Variant = null) -> void:
	print(("PASS " if passed else "FAIL ") + label + ("" if passed or detail == null else "  " + str(detail)))
	if not passed: failures += 1

func residual(fn: Callable) -> float:
	var m := game.market
	var t0 := MoneyAudit.total(m)
	var n0: Dictionary = m.audit.today.duplicate()
	fn.call()
	var dn := 0.0
	for k in m.audit.today: dn += float(m.audit.today[k]) - float(n0.get(k, 0.0))
	return MoneyAudit.total(m) - t0 - dn

func recent(m: MarketState, text: String) -> bool:
	return m.news.slice(maxi(0, m.news.size() - 8)).any(func(x): return text in str(x.title))

func run() -> void:
	BaseState.time_scale = 1
	MarketState.tz_override = 0
	BaseState.frozen_clock = 1791972000
	MoneyAudit.enabled = true
	game = GameManager.new()
	game.save_enabled = false
	game.fixed_map_seed = 1729
	game.fixed_market_seed = 77
	root.add_child(game)
	await step(8)
	var ex := game.exchange
	var m := game.market
	var rf := ex.rfunds
	for f in FactionCatalog.ORDER: ex.rank_gifts[f] = FactionRewards.GIFT_RANKS.duplicate()
	game.gold = 50000000
	for i in range(3):
		BaseState.clock_offset += 86400
		m.advance_to(BaseState.now())
	game.base.set_facility("exchange", 3)
	check("not before the exchange is at its top level", rf.create_refusal(2000000.0, [["S1", 1.0]]) == "交易所未满级")
	game.base.set_facility("exchange", BaseCatalog.facility_max("exchange"))
	check("a seed under 1,000,000 is refused", rf.create_refusal(500000.0, [["S1", 1.0]]) != "")
	var g0 := game.gold
	var r_new := residual(func(): rf.create(2000000.0, [["S1", 0.6], ["S3", 0.4]], 0.02, 0.2))
	var f: Dictionary = rf.list[0]
	check("set up with a 2,000,000 seed (residual %.2f)" % r_new, g0 - game.gold == 2000000 and is_equal_approx(float(f.units), 2000000.0) and f.holders.has("rhodes") and absf(r_new) < 2.0)
	check("its two strategies at 60/40 of its money", absf(ex.strategies.equity(f.subs[0].st) - 1200000.0) < 1.0 and absf(ex.strategies.equity(f.subs[1].st) - 800000.0) < 1.0)
	check("not in her own slots", ex.strategies.list.is_empty())
	# Trading.
	var r_trade := residual(func():
		for i in range(12):
			BaseState.clock_offset += 900
			m.advance_to(BaseState.now())
			ex.strategies._round = -1
			rf.step())
	var traded: bool = f.subs.any(func(s): return int(s.st.trades) > 0)
	check("its strategies trade on the books (residual %.2f)" % r_trade, traded and absf(r_trade) < 5.0)
	# The day's management fee.
	var gold1 := game.gold
	var fee0 := float(f.fees_in)
	var r_fee := residual(func(): rf._day = -1; rf.new_day())
	check("a day's management fee to Rhodes (%.0f, residual %.2f)" % [float(f.fees_in) - fee0, r_fee], float(f.fees_in) > fee0 and game.gold > gold1 and absf(r_fee) < 2.0)
	# A week: investors come (the fund doing no worse than the indices).
	f.week = MarketState.day_key(m.t) - RhodesFunds.REDEEM_DAYS
	var r_week := residual(func(): rf._week(f))
	var others: Array = (f.holders as Dictionary).keys().filter(func(k): return str(k) != "rhodes")
	check("investors come in (%d of them, residual %.2f)" % [others.size(), r_week], others.size() > 3 and absf(r_week) < 5.0)
	var top := 0.0
	for k in f.holders: if str(k) != "rhodes": top = maxf(top, float(f.holders[k]) / float(f.units))
	check("no investor past 25%% (%.1f%%)" % (top * 100.0), top <= RhodesFunds.INVESTOR_CAP + 1e-6)
	check("by country", rf.by_country(f).size() >= 3)
	# The performance fee over the high-water mark.
	f.hwm = rf.nav(f) * 0.9
	var pf0 := float(f.fees_in)
	rf._week(f)
	check("over its high-water mark: the performance fee (%.0f), the mark moved up" % (float(f.fees_in) - pf0), float(f.fees_in) > pf0 and is_equal_approx(float(f.hwm), rf.nav(f)))
	# A run.
	f.peak = rf.nav(f) / (1.0 - RhodesFunds.RUN_DD - 0.05)
	f.week = MarketState.day_key(m.t)
	rf._day = -1
	rf.new_day()
	var before := 0.0
	for k in f.holders: if str(k) != "rhodes": before += float(f.holders[k])
	var r_run := residual(func(): rf._week(f))
	var after := 0.0
	for k in f.holders: if str(k) != "rhodes": after += float(f.holders[k])
	check("past its drawdown line: a run, 80%% of the investors' units out (%.0f → %.0f), in the news (residual %.2f)" % [before, after, r_run], bool(f.run_due) == false and after < before * 0.25 and recent(m, "挤兑") and absf(r_run) < 5.0)
	f.peak = rf.nav(f)
	# Weights, rebalance.
	check("weights 30/70", rf.set_weights(int(f.id), [0.3, 0.7]) and absf(float(f.subs[0].weight) - 0.3) < 1e-9)
	var v := rf.value(f)
	check("rebalanced to them", absf(ex.strategies.equity(f.subs[1].st) / v - 0.7) < 0.01)
	# Holdings count in her hoarding.
	var cat := "build"
	var have := ex.rhodes_pack_value(cat)
	f.subs[0].st.pos[cat] = {"qty": 5.0e8, "entry": 1.0, "adds": 0}
	check("its long on a pack counts in her hoarding", absf(ex.rhodes_pack_value(cat) - have - 5.0e8) < 1.0)
	f.subs[0].st.pos.erase(cat)
	# Self-dealing.
	f.week = MarketState.day_key(m.t) - RhodesFunds.REDEEM_DAYS
	rf._week(f)
	var mk := "build"
	f.subs[0].st.pos[mk] = {"qty": 1000.0, "entry": 1.0, "adds": 0}
	var rel0 := ex.standing("lungmen")
	var caught := false
	for i in range(60):
		rf.note_personal(mk, 1000.0)
		rf.on_trade(mk, -1000.0)
		if int(f.frozen_until) > m.t:
			caught = true
			break
	f.subs[0].st.pos.erase(mk)
	check("trading against it from her own account is caught: everyone out, frozen, the factions mind, the news", caught and (f.holders as Dictionary).keys() == ["rhodes"] and ex.standing("lungmen") < rel0 and recent(m, "对倒"))
	# Winding up.
	var r_end := residual(func(): rf.liquidate(int(f.id)))
	check("wound up: everything sold, everyone paid (residual %.2f)" % r_end, rf.list.is_empty() and absf(r_end) < 5.0)
	# The combined backtest.
	ex.strategies.backtests_used = 0
	var bt := rf.backtest([["S1", 0.5], ["S3", 0.5]], 1000000.0)
	check("a combined backtest: the curve, the worst drawdown, the correlations (%s)" % str(bt.get("corr", [])), not bt.is_empty() and (bt.equity as Array).size() >= 2 and absf(float(bt.corr[0][0]) - 1.0) < 1e-6 and (bt.corr as Array).size() == 2)
	# --- The rating -------------------------------------------------------------------------------
	var fin := ex.fin
	fin.rating = ""
	fin.marks = 0.0
	var g1 := fin.grade()
	var lim1 := fin.loan_limit()
	var rate1 := fin.loan_rate(100000)
	fin.mark(3.0)
	var g2 := fin.grade()
	check("marked three times: down from %s to %s, in the news" % [g1, g2], MarketRatings.GRADES.find(g2) > MarketRatings.GRADES.find(g1) and recent(m, "信用评级下调"))
	check("a lower grade: a smaller line (%d → %d), a dearer rate" % [lim1, fin.loan_limit()], fin.loan_limit() <= lim1 and fin.loan_rate(100000) > rate1)
	for i in range(120): fin.rating_day()
	check("paying on time it comes back (%s)" % fin.grade(), MarketRatings.GRADES.find(fin.grade()) < MarketRatings.GRADES.find(g2))
	var d := ex.to_data()
	check("the funds and the rating are saved", d.has("rfunds") and fin.to_data().has("rating"))
	print("TEST_RHODES_FUND: %d failures" % failures)
	MoneyAudit.enabled = false
	BaseState.frozen_clock = 0
	BaseState.clock_offset = 0
	quit(1 if failures > 0 else 0)
