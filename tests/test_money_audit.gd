extends SceneTree
## 资金闭环与帧数策划案 v0.1 H0: the money audit. Thirty days of the whole
## world at ×8 with the audit on: no money moves without a counterparty (the
## day's change in all the money held equals what the registered sources —
## credit, bonds, abroad, Rhodes — brought in, within 0.1% of a day's GDP), and
## no bucket outside the registered ones is ever noted. Exits non-zero on a failure.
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
	m.start(T0, 7)
	for d in range(30):
		while m.t + 3600 <= T0 + (d + 1) * 86400: m._step(3600)
	var s := m.audit.summary()
	var gdp := MoneyAudit.gdp_day(m)
	check("thirty days audited (%d)" % int(s.days), int(s.days) >= 28)
	var per_day := float(s.abs_residual) / maxf(1.0, float(s.days))
	check("money moved with no counterparty: %.4f%% of a day's GDP a day" % (100.0 * per_day / maxf(gdp, 1.0)), per_day < gdp * 0.001, [per_day, gdp])
	var unregistered: Array = []
	for b in s.buckets:
		if not MoneyAudit.REGISTERED.has(str(b)): unregistered.append(b)
	check("only the registered sources noted (credit, bonds, abroad, Rhodes)", unregistered.is_empty(), unregistered)
	var h := MoneyAudit.holdings(m)
	check("nothing went NaN", h.values().all(func(v): return not is_nan(float(v))))
	check("the world accounts are kept", not m.clearing.world.is_empty())
	MoneyAudit.enabled = false
	print("TEST_MONEY_AUDIT: %d failures" % failures)
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
