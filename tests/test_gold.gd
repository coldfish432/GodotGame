extends SceneTree
## 玩家资金闭环修订案 v0.6 第二期 §3.4 I: 赤金's ledger. The stock is its
## holders' sum; the mines add GOLD_MINE a year, less under the cost; a higher
## real rate puts the price lower, a panic higher; the central banks' gold
## follows their reserves (sold when they defend); Rhodes' bars are in the
## stock; 雷姆必拓 sets no rate and its money grows with what it mines; a find
## lowers the outlook. Exits non-zero on a failure.
var failures := 0
const T0 := 1791972000
func _initialize() -> void: call_deferred("run")
func check(label: String, passed: bool, detail: Variant = null) -> void:
	print(("PASS " if passed else "FAIL ") + label + ("" if passed or detail == null else "  " + str(detail)))
	if not passed: failures += 1

class FakeGame extends RefCounted:
	var in_base := true
	var bars := 0
	var gold := 0
	func material_count(_id: String) -> int: return bars
	func gold_bars() -> int: return 0

class FakeRhodes extends RefCounted:
	var game: Object
	var fin = null

static func holders_sum(g: MarketGold) -> float:
	var t := 0.0
	var h := g.holders()
	for k in h: t += float(h[k])
	return t

func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	MoneyAudit.enabled = true
	var m := MarketState.new()
	m.start(T0, 23)
	for d in range(10):
		while m.t + 3600 <= T0 + (d + 1) * 86400: m._step(3600)
	var g := m.gold
	check("the ledger starts once the opening money is in", g.started and g.stock > 0.0)
	var price := m.fx_rate()
	var money := 0.0
	for cur in Currencies.ORDER: money += m.money.money_of(m, str(cur))
	money += m.money.money_of(m, "gold")
	print("  stock %.1f亿 bars (%.1f万亿 龙门币, the money %.1f万亿)" % [g.stock / 1e8, g.stock * price / 1e12, money / 1e12])
	check("the stock is about a fifth of the money", g.stock * price > money * 0.12 and g.stock * price < money * 0.3)
	check("the stock is its holders' sum", absf(holders_sum(g) - g.stock) < g.stock * 1e-9)
	check("the central banks hold some, 谢拉格 a larger share than 哥伦比亚", float(g.cb.kje) / maxf(m.money.money_of(m, "kje"), 1.0) > float(g.cb.col) / maxf(m.money.money_of(m, "col"), 1.0))
	# The mines.
	var s0 := g.stock
	var rim0 := 0.0
	for s in m.households.state.rim.cash: rim0 += float(m.households.state.rim.cash[s])
	var mine0 := float(m.audit.buckets.get("gold_mine", 0.0))
	g._day_step(m)
	var mined := g.mined_day
	check("a day mines about %.1f%%/365 of the stock (%.0f万 bars)" % [MarketGold.GOLD_MINE * 100.0, mined / 1e4], absf(mined / (s0 * MarketGold.GOLD_MINE / 365.0) - g.prod) < 0.01 and mined > 0.0)
	var rim1 := 0.0
	for s in m.households.state.rim.cash: rim1 += float(m.households.state.rim.cash[s])
	check("雷姆必拓's miners are paid in new money (booked as mining)", rim1 > rim0 and float(m.audit.buckets.get("gold_mine", 0.0)) > mine0)
	check("and the stock is still its holders' sum", absf(holders_sum(g) - g.stock) < g.stock * 1e-9)
	check("雷姆必拓 sets no policy rate (its money is 赤金)", not m.policy.has("gold") and not Currencies.LIST.has(str(RegionCatalog.info("rim").cur)))
	# Under the cost the mines slow.
	var prod0 := g.prod
	g.p_lag = g.p0 * MarketGold.GOLD_COST * 0.8
	for i in range(30): g._day_step(m)
	check("under the cost the mines slow (%.2f → %.2f)" % [prod0, g.prod], g.prod < prod0 * 0.85)
	g.p_lag = g.p0
	g.prod = 1.0
	# The price: the real rate, a panic.
	var a0 := g._aim(m)
	m.policy["lmd"] = float(m.policy.get("lmd", 0.02)) + 0.02
	m.policy["col"] = float(m.policy.get("col", 0.05)) + 0.02
	var a1 := g._aim(m)
	check("2 points more real rate: 赤金's premium %.3f → %.3f" % [a0, a1], a1 < a0 - 0.04)
	m.policy["lmd"] = float(m.policy.lmd) - 0.02
	m.policy["col"] = float(m.policy.col) - 0.02
	m.factors["panic"] = 1.0
	var a2 := g._aim(m)
	check("a panic: higher (%.3f)" % a2, a2 > a0 + 0.05)
	m.factors["panic"] = 0.0
	# The premium moves the pull: the same price is "cheap" against a higher premium.
	var off0 := MarketFxFlows.off(m, MarketFxFlows.GOLD)
	g.premium += 0.1
	check("off(赤金) reads the premium (%.3f → %.3f)" % [off0, MarketFxFlows.off(m, MarketFxFlows.GOLD)], MarketFxFlows.off(m, MarketFxFlows.GOLD) < off0 - 0.05)
	g.premium -= 0.1
	# The central banks: reserves spent defending, gold sold.
	var cb0 := float(g.cb.col)
	var ab0 := g.abroad
	m.fxflows.reserves["col"] = MarketFxFlows.CB_RESERVES * 0.5
	g._day_step(m)
	check("哥伦比亚 spends half its reserves: half its gold sold abroad", float(g.cb.col) < cb0 * 0.6 and g.abroad > ab0)
	check("the central banks were net sellers this month (%.4f)" % g.cb_flow(), g.cb_flow() < 0.0)
	# Rhodes' bars are in the stock.
	var fake := FakeRhodes.new()
	var fg := FakeGame.new()
	fg.bars = 5000
	fake.game = fg
	m.rhodes = fake
	var st0 := g.stock
	g._day_step(m)
	check("Rhodes' 5,000 bars are in the stock", is_equal_approx(g.rhodes, 5000.0) and g.stock > st0 - 1.0)
	m.rhodes = null
	# An event: a find lowers the outlook.
	var e0 := g._aim(m)
	var pe0 := g.prod_event
	g.on_event("F35")
	check("雷姆必拓发现大型金矿: the outlook lower (%.3f → %.3f), the mines to grow (%.2f → %.2f)" % [e0, g._aim(m), pe0, g.prod_event], g._aim(m) < e0 - 0.03 and g.prod_event > pe0 + 0.2)
	check("both events are in the table", MarketEvents.EVENTS.has("F35") and MarketEvents.EVENTS.has("F36"))
	# Save.
	var m2 := MarketState.new()
	m2.load_data(m.to_data())
	check("the ledger is saved", is_equal_approx(m2.gold.stock, g.stock) and is_equal_approx(m2.gold.premium, g.premium) and m2.gold.started)
	print("TEST_GOLD: %d failures" % failures)
	MoneyAudit.enabled = false
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
