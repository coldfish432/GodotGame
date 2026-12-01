extends SceneTree
## Probe (not a test): v0.6 §5 — Rhodes hides or lets out 5% of the 龙门币
## money at once (day 40, from or to 龙门's and the 龙门币 holders' cash, as
## if it were the player's). Three copies of one world: as it is, hidden,
## let out; each week to day 96: the 龙门币 policy rate, the pool's
## tightness, the lines' mean, 龙门's unemployment, the money, defaults.
func _initialize() -> void: call_deferred("run")
const T0 := 1791972000
const AT := 40

static func lines(m: MarketState) -> float:
	var t := 0.0
	for c in m.lines: t += m.index(str(c))
	return t / m.lines.size()

static func defaults(m: MarketState) -> int:
	var n := 0
	for id in m.firms.firms:
		if (m.firms.firms[id] as Dictionary).has("defaulted"): n += 1
	return n

## `share` of the 龙门币 money taken (−) or given (+), pro rata over its holders' cash.
static func shock(m: MarketState, share: float) -> void:
	var pots: Array = []
	var total := 0.0
	for d in MarketMoney._holders(m, "lmd"):
		if float(d.get("cash", 0.0)) > 0.0:
			pots.append([d, "cash"])
			total += float(d.cash)
	for r in m.households.state:
		if MarketMoney.cur_of_region(str(r)) != "lmd": continue
		for s in m.households.state[r].cash:
			pots.append([m.households.state[r].cash, s])
			total += float(m.households.state[r].cash[s])
	var x := m.money.money_of(m, "lmd") * share
	for p in pots:
		var d: Dictionary = p[0]
		d[p[1]] = float(d[p[1]]) + x * maxf(0.0, float(d[p[1]])) / total

func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var seed_v := int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 5
	var ms: Array = []
	for i in range(3):
		var m := MarketState.new()
		m.start(T0, seed_v)
		ms.append(m)
	var names := ["as is", "hid 5%", "let out 5%"]
	for d in range(96):
		if d == AT:
			shock(ms[1], -0.05)
			shock(ms[2], 0.05)
		for m in ms:
			while m.t + 3600 <= T0 + (d + 1) * 86400: m._step(3600)
		if d >= AT - 1 and (d - AT + 1) % 7 == 0:
			var row := "day %3d" % (d + 1)
			for i in range(3):
				var m: MarketState = ms[i]
				row += "  | %-10s rate %.2f%% tight %.3f lines %.3f u %.1f%% money %.1f万亿 bills %.1f万亿 defaults %d" % [names[i], m.policy_rate("lmd") * 100.0, m.credit.tightness("lmd"), lines(m), m.households.unemployment("lungmen") * 100.0, m.money.money_of(m, "lmd") / 1e12, m.money.bills_of(m, "lmd") / 1e12, defaults(m)]
			print(row)
	BaseState.frozen_clock = 0
	quit()
