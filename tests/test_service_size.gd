extends SceneTree
## 用户 2026-11-30 (按建议的修法): after the first week each region's service
## firms and factions' industries are sized to what it spends on services —
## k = spent ÷ claimed — capacity, capital, demand, the debt past it repaid,
## the share's base price by the profit expected at that size; afterwards
## what they claim is about what is spent; in the news; the books balance; saved.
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
	MoneyAudit.enabled = true
	var m := MarketState.new()
	m.start(T0, 19)
	var cap0 := float(m.firms.f_of("swire").cap)
	var base0 := m.firms.base_lmd("swire")
	var mieszko0 := float(m.firms.f_of("mieszko").cap)
	var lc0 := float(m.regions.caps.get("lungmen", 1.0))
	var news := 0
	var seen := {}
	for d in range(12):
		while m.t + 3600 <= T0 + (d + 1) * 86400: m._step(3600)
		for x in m.news:
			if "服务业按实际需求调整规模" in str(x.title) and not seen.has(str(x.title)):
				seen[str(x.title)] = true
				news += 1
	var c := m.clearing
	check("every region with services calibrated (%d)" % c.svc_done.size(), c.svc_done.size() >= 6)
	var k := float(c.svc_done.get("lungmen", 1.0))
	check("龙门 spends a fraction of what its services claimed (k %.2f)" % k, k < 0.5)
	var sw := m.firms.f_of("swire")
	check("施怀雅 (a service firm) sized by it: capacity, demand", absf(float(sw.get("svc_k", 1.0)) - k) < 1e-9 and float(sw.cap) < cap0 * 0.6)
	check("its share's base price by the profit at that size (%.1f → %.1f)" % [base0, m.firms.base_lmd("swire")], m.firms.base_lmd("swire") < base0)
	check("its debt past its size repaid (%.0f亿 left)" % (float(sw.debt) / 1e8), float(sw.debt) < float(FirmCatalog.info("swire").capital) * 0.2 * 0.6)
	check("a firm that makes goods untouched (梅什科)", not m.firms.f_of("mieszko").has("svc_k") and float(m.firms.f_of("mieszko").cap) >= mieszko0 * 0.5)
	check("龙门商会's industries sized by it (%.2f → %.2f)" % [lc0, float(m.regions.caps.get("lungmen", 1.0))], float(m.regions.caps.get("lungmen", 1.0)) < lc0 * 0.6)
	check("in the news (%d)" % news, news >= 3)
	# Afterwards: what they claim against what is spent.
	var days := 0
	var ratio := 0.0
	for d in range(12, 18):
		while m.t + 3600 <= T0 + (d + 1) * 86400: m._step(3600)
		var lp: Array = c.last_pay.get("lungmen", [0.0, 0.0])
		if float(lp[1]) > 0.0:
			ratio += float(lp[0]) / float(lp[1])
			days += 1
	ratio /= maxf(1.0, days)
	check("afterwards 龙门 pays its services %.0f%% of what they claim (it was %.0f%%)" % [ratio * 100.0, k * 100.0], ratio > 0.5)
	var worst := 0.0
	for h in m.audit.history: worst = maxf(worst, absf(float(h.residual)))
	# (2026-11-30, probe_residual_hour: its 34亿 day was a tender — the bidder paid
	# for a fund's shares and the fund was paid nothing, Firms._pay_fund; its ±0.5亿
	# days a trade settled at a price the books moved to inside it, _rebuild_mods.)
	check("the books balance (worst day's residual %.0f 龙门币 against a day's GDP %.0f亿)" % [worst, MoneyAudit.gdp_day(m) / 1e8], worst < 1e6)
	# The calibration on its own: a region sized with its repayments booked as credit.
	var m3 := MarketState.new()
	m3.start(T0, 23)
	for d in range(5):
		while m3.t + 3600 <= T0 + (d + 1) * 86400: m3._step(3600)
	var t0 := MoneyAudit.total(m3)
	var cr0 := float(m3.audit.today.get("credit", 0.0))
	m3.firms.size_services(m3, "lungmen", 0.2)
	var dt := MoneyAudit.total(m3) - t0
	var dc := float(m3.audit.today.get("credit", 0.0)) - cr0
	check("sizing 龙门's services: the money's change is the debt repaid (%.1f亿 / %.1f亿)" % [dt / 1e8, dc / 1e8], absf(dt - dc) < 1.0 and dc < 0.0)
	var m2 := MarketState.new()
	m2.load_data(m.to_data())
	check("saved", m2.clearing.svc_done.size() == c.svc_done.size() and is_equal_approx(float(m2.firms.f_of("swire").get("svc_k", 1.0)), k))
	print("TEST_SERVICE_SIZE: %d failures" % failures)
	MoneyAudit.enabled = false
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
