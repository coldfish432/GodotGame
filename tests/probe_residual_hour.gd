extends SceneTree
## Probe (not a test): which hour, and which holder, carries an audit residual.
## Runs SEED (19) for DAYS (12) with the audit on; each hour prints the hour's
## residual (the money's change less the notes) when it is over LIMIT (1亿), with
## the holders' and the buckets' changes that hour.
func _initialize() -> void: call_deferred("run")
const T0 := 1791972000

static func noted(a: MoneyAudit) -> float:
	var s := 0.0
	for b in a.today: s += float(a.today[b])
	return s

func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	MoneyAudit.enabled = true
	var seed_v := int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 19
	var days := int(OS.get_environment("DAYS")) if OS.get_environment("DAYS") != "" else 12
	var limit := float(OS.get_environment("LIMIT")) * 1e8 if OS.get_environment("LIMIT") != "" else 1e8
	var m := MarketState.new()
	m.start(T0, seed_v)
	var hours := 0
	for d in range(days):
		while m.t + 3600 <= T0 + (d + 1) * 86400:
			var h0 := MoneyAudit.holdings(m)
			var t0 := MoneyAudit.total(m)
			var b0: Dictionary = m.audit.today.duplicate()
			var hist0 := m.audit.history.size()
			m._step(3600)
			hours += 1
			var b1: Dictionary = m.audit.today.duplicate()
			# A close in the step: the notes before it are in the history's last entry.
			if m.audit.history.size() > hist0:
				var closed: Dictionary = m.audit.history[-1].buckets
				for k in closed: b1[k] = float(b1.get(k, 0.0)) + float(closed[k])
			var dn := 0.0
			var db := {}
			for k in b1:
				var v := float(b1[k]) - float(b0.get(k, 0.0))
				if absf(v) > 1e6: db[k] = v
				dn += v
			for k in b0:
				if not b1.has(k): dn -= float(b0[k])
			var t1 := MoneyAudit.total(m)
			var res := (t1 - t0) - dn
			if absf(res) > limit:
				var h1 := MoneyAudit.holdings(m)
				var dh := {}
				for k in h1:
					var v := float(h1[k]) - float(h0.get(k, 0.0))
					if absf(v) > 1e7: dh[k] = "%.2f亿" % (v / 1e8)
				var dbs := {}
				for k in db: dbs[k] = "%.2f亿" % (float(db[k]) / 1e8)
				print("day %d hour %d (t %d): residual %.2f亿 | holders %s | notes %s" % [d + 1, hours, m.t, res / 1e8, str(dh), str(dbs)])
	MoneyAudit.enabled = false
	BaseState.frozen_clock = 0
	quit()
