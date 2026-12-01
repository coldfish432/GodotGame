extends SceneTree
## Probe (not a test): the hour HOUR (262) of SEED (19), its step taken a part at
## a time (MarketState._step and _world_step's own order): each part's residual
## (the money's change less its notes), with the holders' changes.
func _initialize() -> void: call_deferred("run")
const T0 := 1791972000

static func noted(a: MoneyAudit) -> float:
	var s := 0.0
	for b in a.today: s += float(a.today[b])
	return s

var m: MarketState
var _t := 0.0
var _n := 0.0
var _h := {}
var _b := {}

func snap() -> void:
	_t = MoneyAudit.total(m)
	_n = noted(m.audit)
	_h = MoneyAudit.holdings(m)
	_b = m.audit.today.duplicate()

func part(label: String) -> void:
	var res := (MoneyAudit.total(m) - _t) - (noted(m.audit) - _n)
	var h1 := MoneyAudit.holdings(m)
	var dh := {}
	for k in h1:
		var v := float(h1[k]) - float(_h.get(k, 0.0))
		if absf(v) > 1e7: dh[k] = "%.2f亿" % (v / 1e8)
	var db := {}
	for k in m.audit.today:
		var v := float(m.audit.today[k]) - float(_b.get(k, 0.0))
		if absf(v) > 1e7: db[k] = "%.2f亿" % (v / 1e8)
	print("%-14s residual %10.4f亿 | holders %s | notes %s" % [label, res / 1e8, str(dh), str(db)])
	snap()

func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	MoneyAudit.enabled = true
	var seed_v := int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 19
	var hour_n := int(OS.get_environment("HOUR")) if OS.get_environment("HOUR") != "" else 262
	m = MarketState.new()
	m.start(T0, seed_v)
	for i in range(hour_n - 1): m._step(3600)
	var dt := 3600
	snap()
	# MarketState._step, a part at a time.
	m.t += dt
	if m._mods_dirty: m._rebuild_mods()
	var lt := m.local(m.t)
	var minute_of_day := int(posmod(lt, MarketState.DAY) / 60)
	var hour := minute_of_day / 60
	var panic := maxf(0.0, m.factor("panic"))
	m._common = m.rng.randfn(0.0, MarketState.COMMON_NOISE * (1.0 + MarketState.PANIC_VOL * panic)) * sqrt(float(dt) / MarketState.TICK)
	m._crash = MarketState.PANIC_DRIFT * panic * float(dt) / MarketState.TICK
	for b in m.books.values():
		if b.fx: m._move(b, dt, hour, minute_of_day, lt)
	for b in m.lines.values(): m._move(b, dt, hour, minute_of_day, lt)
	for b in m.books.values():
		if not b.fx: m._move_quote(b, dt)
	for b in m.stocks.values(): m._move_stock(b, dt, lt)
	part("moves")
	m._events(dt)
	part("events")
	m.money.begin(m)
	part("money.begin")
	var day := MarketState.day_key(m.t)
	if day != m._world_day:
		if m._world_day >= 0:
			m.econ.day_close(m, m._world_day)
			part("econ.day_close")
			m.clearing.day_close(m)
			part("clr.day_close")
		m._world_day = day
	m.actors.step(m, dt); part("actors")
	if MarketState.day_key(m.t) != m.firms._day:
		m.firms._day = MarketState.day_key(m.t)
		m.firms._e = m.econ.drive() if m.econ != null else 0.0
		m.firms._day_close(m); part("firms.day")
	m.firms.step(m, dt); part("firms")
	m.regions.step(m, dt); part("regions")
	m.fxflows.step(m, dt); part("fxflows")
	m.corner.step(m); part("corner")
	m.issues.step(m); part("issues")
	m.funds.step(m); part("funds")
	m.trade.step(m); part("trade")
	m.econ.step(m); part("econ")
	m.influence.step(m, dt); part("influence")
	m.plans.step(m, dt); part("plans")
	if m.t % MarketActors.ROUND < dt:
		m.clearing.unwind(m, maxi(1, dt / MarketActors.ROUND)); part("unwind")
	MoneyAudit.enabled = false
	BaseState.frozen_clock = 0
	quit()
