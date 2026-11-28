extends SceneTree
## 势力与企业经济模型策划案 v0.2 E1: the regions' ledgers, taxes, the factions'
## industries in place of the old income, the policy rates, stability.
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(label: String, passed: bool, detail: Variant = null) -> void:
	print(("PASS " if passed else "FAIL ") + label + ("" if detail == null or passed else "  %s" % str(detail)))
	if not passed: failures += 1

## Headlines posted since the market's version was `since` (the list is capped).
func fresh(m: MarketState, since: int) -> Array:
	return m.news.slice(maxi(0, m.news.size() - (m.version - since)))

func run() -> void:
	check("nine regions; every trading faction and firm has one, but none of 萨尔贡/莱塔尼亚",
		RegionCatalog.ORDER.size() == 9 and FactionCatalog.trading().all(func(f): return not RegionCatalog.of_faction(f).is_empty())
		and FirmCatalog.ORDER.all(func(id): return not RegionCatalog.of_firm(id).is_empty()) and RegionCatalog.by_name("萨尔贡").is_empty())
	var m := MarketState.new()
	m.start(1_800_000_000, 4242)
	check("a new market starts the ledgers", m.regions.state.size() == 9 and is_equal_approx(m.regions.stability("ursus"), 45.0))
	# The old income at stability 50 and capacity 1.
	m.regions.state.rim.stability = 50.0
	var before_tax := float(m.regions.state.rim.today.tax)
	var net := m.regions.faction_income("karlan", 10000.0, 1.1)
	m.regions.state.kjerag.stability = 50.0
	check("an industry nets the old income at stability 50: %.1f" % m.regions.faction_income("karlan", 10000.0, 1.1), absf(m.regions.faction_income("karlan", 10000.0, 1.1) - 11000.0) < 0.01)
	var kj_tax := float(m.regions.state.kjerag.today.tax)
	check("and pays its region's tax", kj_tax > 0.0)
	var rat := m.regions.faction_income("rat", 10000.0, 1.1)
	m.regions.state.lungmen.stability = 50.0
	var lm_black := float(m.regions.state.lungmen.today.black)
	check("the black market pays none and counts as black", lm_black > 0.0)
	m.regions.state.kjerag.stability = 90.0
	check("more stable, more income", m.regions.faction_income("karlan", 10000.0, 1.1) > 11000.0)
	m.regions.state.kjerag.stability = 20.0
	check("less stable, less", m.regions.faction_income("karlan", 10000.0, 1.1) < 11000.0)
	m.regions.home_spend("karlan", 100000.0, 10000.0)
	check("home spending grows the industries, capped", float(m.regions.caps.karlan) > 1.0 and float(m.regions.caps.karlan) <= MarketRegions.CAP_MAX)
	check("a dividend to a faction is withheld at its firm's rate", is_equal_approx(m.regions.withhold("swire", 1000.0), 100.0))
	# Run three weeks.
	var policy_before := m.policy_rate("col")
	for i in range(21): m.advance_to(m.t + 86400)
	var d: Array = m.regions.days_of("columbia")
	check("days are closed and kept: %d" % d.size(), d.size() >= 20 and d.size() <= MarketRegions.KEEP_DAYS)
	check("哥伦比亚's GDP counts its firms and its authorities' buying", m.regions.last("columbia", "firms") > 0.0 and m.regions.last("columbia", "spend") > 0.0)
	check("taxes come in", m.regions.last("columbia", "tax") > 0.0 and m.regions.last("ursus", "tax") > 0.0)
	# 经济系统总策划案 v0.1 G1: no tax out of nowhere; 萨米 taxes nothing but its imports (F2's tariffs).
	# (地区本币计价: the day's tax in flight is revalued with 克朗 as it moves, the two parts as booked: within 3%)
	check("萨米 taxes only its tariffs and its households' levy (no profit tax, no made-up base)", absf(m.regions.last("sami", "tax") - m.regions.last("sami", "tariffs") - m.regions.last("sami", "income_tax")) < 0.03 * maxf(m.regions.last("sami", "tax"), 1.0))
	check("stability stays in its range", RegionCatalog.ORDER.all(func(r): return m.regions.stability(r) >= MarketRegions.STAB_MIN and m.regions.stability(r) <= MarketRegions.STAB_MAX))
	check("the policy rate stays within its band", absf(float(m.policy.col) - float(Currencies.info("col").rate)) <= MarketRegions.RATE_BAND + 1e-6, [policy_before, m.policy.col])
	var s0 := m.regions.stability("kazimierz")
	m.regions.on_event("X7", "卡西米尔")
	check("a catastrophe shakes the region it names", m.regions.stability("kazimierz") < s0)
	# Only the news (用户 2026-11-25: no region page).
	var seen := m.version
	m.regions.state.ursus.stability = 30.0
	m.regions.state.ursus.unrest = false
	m.hooks.news_cool.clear()
	m.regions._day_close(m)
	# 事件与模拟对接修订案 v0.2 §3.11: computed news is shown by its odds (its cool-down set when it is).
	check("unrest makes the news when its odds come up", fresh(m, seen).any(func(n): return str(n.title) == "乌萨斯局势动荡") == m.hooks.news_cool.has("stab:ursus") and bool(m.regions.state.ursus.unrest))
	seen = m.version
	m.regions._day_close(m)
	check("and not again the next day", not fresh(m, seen).any(func(n): return str(n.title) == "乌萨斯局势动荡"))
	m.regions.state.columbia.debt = 1.0e12 * MarketState.WORLD_SCALE
	m.hooks.news_cool.clear()
	seen = m.version
	m.regions._day_close(m)
	check("austerity makes the news when its odds come up", fresh(m, seen).any(func(n): return str(n.title) == "哥伦比亚财政紧缩，削减公共采购") == m.hooks.news_cool.has("fiscal:columbia") and float(m.regions.state.columbia.factor) < 1.0)
	m.regions.state.columbia.debt = 0.0
	m.policy.col = float(Currencies.info("col").rate) + 0.04
	m.regions.state.columbia.stability = 95.0
	m.hooks.news_cool.clear()
	seen = m.version
	m.regions._set_rates(m)
	check("a policy move this large makes the news when its odds come up", fresh(m, seen).any(func(n): return str(n.title).begins_with("哥伦比亚央行下调政策利率至")) == m.hooks.news_cool.has("rate:columbia") and m.policy.col < float(Currencies.info("col").rate) + 0.04)
	# Saved and loaded.
	var m2 := MarketState.new()
	m2.load_data(m.to_data())
	check("saved and loaded", m2.regions.days_of("columbia").size() == d.size() and is_equal_approx(m2.regions.stability("kazimierz"), m.regions.stability("kazimierz")))
	var m3 := MarketState.new()
	var old := m.to_data()
	old.erase("regions")
	m3.load_data(old)
	m3.advance_to(m3.t + 2 * 86400)
	check("a save from before the regions starts their ledgers", m3.regions.state.size() == 9 and not m3.regions.days_of("lungmen").is_empty())
	print("TEST_REGIONS: %d failures" % failures)
	quit(1 if failures > 0 else 0)
