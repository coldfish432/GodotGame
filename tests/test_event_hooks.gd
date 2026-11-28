extends SceneTree
## 事件与模拟对接修订案 v0.2: events write into the systems (trade, stability,
## prices, production, credit, the 第纳尔 bank), the table's patched entries,
## follow-ups not again within 48 h, computed news by odds, the save.
## Exits non-zero on a failure.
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
	var ev := MarketEvents.EVENTS
	# The table.
	check("F16 / F21 / F28 / F4 / F25 are not drawn", ["F16", "F21", "F28", "F4", "F25"].all(func(id): return int(ev[id].weight) == 0) and not MarketEvents.of_kind("swan").has("F16"))
	check("F1 / F14 move no rate", ["F1", "F14"].all(func(id): return (ev[id].effects as Array).all(func(s): return not s.has("rate") and not s.has("rate_range"))))
	check("F6 / F9 / F3 jump no currency", ["F6", "F9", "F3"].all(func(id): return (ev[id].effects as Array).all(func(s): return not (str(s.sel).begins_with("fx") and (s.has("jump") or s.has("jump_range"))))))
	check("F5's currency jump is a third", is_equal_approx(float((ev.F5.effects as Array).filter(func(s): return str(s.sel) == "fx_col")[0].jump), 0.04 / 3.0))
	var m := MarketState.new()
	m.start(T0, 11)
	m.advance_to(T0 + 600)
	var h := m.hooks
	# §3.3 trade.
	check("before: 乌萨斯 and 龙门 trade", not is_inf(m.trade.tariff(m, "ursus", "lungmen")))
	m.fire("I32")
	check("I32: 乌萨斯—龙门 embargoed", is_inf(m.trade.tariff(m, "ursus", "lungmen", "build")) and is_inf(m.trade.tariff(m, "lungmen", "ursus")))
	check("not 乌萨斯—卡西米尔", not is_inf(m.trade.tariff(m, "ursus", "kazimierz")))
	h.prune(m.t + 337 * 3600)
	check("it ends with the event", not is_inf(m.trade.tariff(m, "ursus", "lungmen")))
	m.fire("I3")
	check("I3: only 源石 embargoed", is_inf(m.trade.tariff(m, "ursus", "lungmen", "originium")) and not is_inf(m.trade.tariff(m, "ursus", "lungmen", "build")))
	h.trade_mods.clear()
	var base_t := m.trade.tariff(m, "columbia", "kazimierz", "build")
	m.fire("I10")
	check("I10: +10%% on 建材 哥伦比亚—卡西米尔, not on 电子", is_equal_approx(m.trade.tariff(m, "columbia", "kazimierz", "build"), base_t + 0.10) and is_equal_approx(m.trade.tariff(m, "columbia", "kazimierz", "electronic"), base_t))
	m.fire("C11")
	check("C11: the fare ×2 on that road", is_equal_approx(h.freight("kazimierz", "columbia"), 2.0) and is_equal_approx(h.freight("columbia", "lungmen"), 1.0))
	m.fire("U27")
	check("U27: 乌萨斯 with everyone", ["lungmen", "kjerag", "sami", "victoria"].all(func(r): return is_inf(m.trade.tariff(m, "ursus", r))))
	h.trade_mods.clear()
	# An embargo in the day's trade: nothing between them.
	m.fire("U27")
	m.trade._close(m)
	check("under U27 乌萨斯 neither exports nor imports", float(m.trade.accounts.ursus.exports) == 0.0 and float(m.trade.accounts.ursus.imports) == 0.0)
	h.trade_mods.clear()
	# §3.4 stability.
	var s0 := m.regions.stability("kjerag")
	m.fire("K21")
	check("K21: 谢拉格 −20", is_equal_approx(m.regions.stability("kjerag"), s0 - 20.0), [s0, m.regions.stability("kjerag")])
	var calm_id := ""
	for id in ev:
		if MarketLinks.push_sign(id) < 0.0 and not MarketEventHooks.HOOKS.has(id) and not RegionCatalog.EVENT_STABILITY.has(id) \
			and not ev[id].get("pick_region", false) and not MarketEventHooks.own_region(ev[id], {}).is_empty():
			calm_id = id
			break
	var calm_r := MarketEventHooks.own_region(ev[calm_id], {})
	m.regions.state[calm_r].stability = 50.0
	m.fire(calm_id)
	check("a calming event (%s) steadies %s by 3" % [calm_id, calm_r], is_equal_approx(m.regions.stability(calm_r), 53.0), m.regions.stability(calm_r))
	# A rumor: once on the news, again when confirmed.
	m.regions.state.columbia.stability = 60.0
	var e: Dictionary = m.fire("F6")
	check("F6: 哥伦比亚 −3", is_equal_approx(m.regions.stability("columbia"), 57.0))
	e.rumor.truth = true
	m._verify(e)
	check("and −3 again when confirmed", is_equal_approx(m.regions.stability("columbia"), 54.0))
	# §3.5 prices.
	m.fire("F5")
	check("F5: 哥伦比亚 +3% (at least) on its next price reading", float(h.infl.get("columbia", 0.0)) >= 0.03 - 1e-9)
	# (a follow-up fired with it may add its own rise: what is queued is taken)
	var expect := m.households.infl_week("columbia") + float(h.infl.get("columbia", 0.0))
	m.regions._set_rates(m)
	check("taken by the rate setting: the households' price index + 3%", not h.infl.has("columbia") and is_equal_approx(float(m.regions.state.columbia.infl), expect), [m.regions.state.columbia.get("infl"), expect])
	# §3.6 production.
	m.fire("U6")
	check("U6: 乌萨斯 makes half its 源石", is_equal_approx(MarketLedgers.pm(m, "f:ursus", "originium"), 0.5) and is_equal_approx(MarketLedgers.pm(m, "f:ursus", "fuel"), 1.0))
	var bal: Dictionary = m.trade.balances(m)
	h.supply_mods.clear()
	var bal0: Dictionary = m.trade.balances(m)
	check("and in the regions' supply", float(bal.ursus.originium[0]) < float(bal0.ursus.originium[0]))
	m.fire("U6")
	var u17: Dictionary = m.fire("U17")
	u17.rumor.truth = true
	m._verify(u17)
	check("U17 confirmed: the mines back", is_equal_approx(MarketLedgers.pm(m, "f:ursus", "originium"), 1.0))
	# §3.7 credit.
	var tight0 := m.credit.tightness("vic")
	m.fire("F10")
	check("F10: 镑's pool +0.5 tighter", is_equal_approx(m.credit.tightness("vic"), minf(2.0, tight0 + 0.5)), [tight0, m.credit.tightness("vic")])
	# §3.8 the 第纳尔 band.
	var sar := Currencies.book("sar")
	m.fxflows.reserves["sar"] = 1.0
	m.fire("F11")
	check("F11: the bank's reserves refilled", is_equal_approx(float(m.fxflows.reserves.sar), 1.0 + MarketFxFlows.CB_RESERVES))
	m.pegs[sar].pressure = 1.2
	m.fxflows.reserves["sar"] = 0.5
	m.fxflows._defend_peg(m, "sar")
	check("the bank buys the pressure off with its reserves", float(m.fxflows.reserves.sar) == 0.0 and absf(float(m.pegs[sar].pressure) - 0.7) < 1e-9)
	m.pegs[sar].pressure = 1.2
	m.fxflows.reserves["sar"] = 2.0
	m._peg_step(int(MarketState.PEG_BREAK_SECS) * 2)
	check("with reserves left, full pressure does not break it", m.pegged(sar))
	m.fxflows.reserves["sar"] = 0.0
	m._peg_step(int(MarketState.PEG_BREAK_SECS) * 2)
	check("spent, it breaks", not m.pegged(sar))
	# §3.10 follow-ups.
	var src := ""
	for id in MarketLinks.LINKS:
		if (MarketLinks.LINKS[id] as Array).any(func(l): return l.has("f") and str(l.get("if", "")) == "" and float(l.p) >= 0.3):
			src = id
			break
	var targets: Array = (MarketLinks.LINKS[src] as Array).filter(func(l): return l.has("f")).map(func(l): return str(l.f))
	for to in targets: h.last_fired[to] = m.t
	m.chain.clear()
	for i in range(40): m._follow(src, "x", {}, "")
	check("a follow-up fired within 48 h is not scheduled (%s)" % src, not m.chain.any(func(c): return str(c.id) in targets) and not m.calendar.any(func(c): return str(c.id) in targets and c.get("linked", false)))
	for to in targets: h.last_fired[to] = m.t - 49 * 3600
	for i in range(40): m._follow(src, "x", {}, "")
	check("after 48 h it is, once while pending", m.chain.filter(func(c): return str(c.id) in targets).size() + m.calendar.filter(func(c): return str(c.id) in targets and c.get("linked", false)).size() <= targets.size()
		and (m.chain.any(func(c): return str(c.id) in targets) or m.calendar.any(func(c): return str(c.id) in targets)))
	# §3.11 news odds.
	check("three times the threshold at base 0.35: shown", h.news_roll(m, "t:a", 0.35, 3.0))
	check("not twice a day", not h.news_roll(m, "t:a", 1.0, 3.0))
	var shown := 0
	for i in range(400): if h.news_roll(m, "t:b%d" % i, 0.35, 1.0): shown += 1
	check("at the threshold about a third: %d / 400" % shown, shown > 100 and shown < 180)
	var news0 := m.news.size()
	var kje := Currencies.book("kje")
	var i0 := m.index(kje)
	m.fire("F28", {}, "", 0, 1.0, false)
	check("F28 set off by the flows: in the news, no jump of its own", m.news.size() == news0 + 1 and is_equal_approx(m.index(kje), i0))
	h.news_cool.clear()
	news0 = m.news.size()
	for i in range(5): m.post_computed("t:c", 1.0, 1.0, "测试简讯")
	check("post_computed: once a day per subject", m.news.size() == news0 + 1)
	# Save.
	m.fire("C11")
	m.fire("U26")
	var d := m.to_data()
	var m2 := MarketState.new()
	m2.load_data(d)
	check("the hooks are saved", m2.hooks.trade_mods.size() == h.trade_mods.size() and m2.hooks.supply_mods.size() == h.supply_mods.size() and m2.hooks.last_fired.size() == h.last_fired.size() and is_equal_approx(m2.hooks.freight("columbia", "kazimierz"), 2.0))
	check("and the credit pool reads them after a load", m2.credit.hooks == m2.hooks)
	print("TEST_EVENT_HOOKS: %d failures" % failures)
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
