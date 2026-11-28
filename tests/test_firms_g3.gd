extends SceneTree
## 经济系统总策划案 v0.1 G3: the firms' staff (wages on capacity, to the
## region's households), service firms on the households' spending, price
## cuts, a shortfall (borrow, issue, default) and a default's marks, the
## factions' armies. Exits non-zero on a failure.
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
	m.start(T0, 41)
	for i in range(9): m.advance_to(m.t + 86400)
	var fs := m.firms
	# Wages on capacity, not sales.
	var id := "blacksteel"
	var f: Dictionary = fs.f_of(id)
	var info := FirmCatalog.info(id)
	f.util = 1.0
	var t0: Dictionary = (f.today as Dictionary).duplicate()
	var rt: Dictionary = m.regions.state.columbia.today
	var fw0 := float(rt.get("firm_wages", 0.0))
	fs._produce(m, id)
	var w_full := float(f.today.wages) - float(t0.get("wages", 0.0))
	check("a firm pays wages", w_full > 0.0)
	check("booked to its region's households", is_equal_approx(float(rt.firm_wages) - fw0, w_full))
	f.util = 0.3
	t0 = (f.today as Dictionary).duplicate()
	fs._produce(m, id)
	var w_low := float(f.today.wages) - float(t0.get("wages", 0.0))
	check("at a third of capacity the wage bill is the same (rigid)", is_equal_approx(w_low, w_full), [w_low, w_full])
	var expect := float(f.cap) * (900.0 / 86400.0) * Firms.wage_share(info) * m.households.wage_index("columbia") * MarketMoney.q(m, str(f.cur))
	check("capacity × the wage share × the region's wage level (in its currency)", is_equal_approx(w_full, expect), [w_full, expect])
	f.util = 0.8
	# Service firms follow the households.
	var hotel := ""
	for x in FirmCatalog.ORDER:
		if str(FirmCatalog.info(x).get("service", "")) in Firms.HOUSEHOLD_SERVICES:
			hotel = x
			break
	var r := RegionCatalog.of_firm(hotel)
	var d0 := fs.demand(m, hotel)
	m.households.state[r].cons0 = float(m.households.state[r].cons) * 2.0
	var d1 := fs.demand(m, hotel)
	check("%s: the households spend half their first week, demand falls" % hotel, d1 < d0 * 0.6, [d0, d1])
	m.households.state[r].cons0 = float(m.households.state[r].cons)
	# A price cut.
	var fd: Dictionary = fs.f_of(hotel)
	fd.cut = 0.0
	var dn := fs.demand(m, hotel)
	fd.cut = 0.1
	check("a 10%% cut: 20%% more custom", is_equal_approx(fs.demand(m, hotel), dn * 1.2))
	fd.cut = 0.0
	# The quarter decides the cut.
	fd.util = 0.4
	fd.cash = 1.0e18
	fs._close_quarter(m, hotel)
	check("idle and flush: a cut", float(fd.cut) > 0.0)
	fd.util = 0.95
	fd.cut = 0.0
	fs._close_quarter(m, hotel)
	check("full: a rise", float(fd.cut) < 0.0)
	fd.cut = 0.0
	fd.util = 0.8
	# A shortfall: borrow first.
	var p: Dictionary = fs.f_of("mieszko")
	p.debt = 0.0
	p.cash = -1000.0
	var debt0 := float(p.debt)
	p["stakes"] = {}
	var stake_firm := fs.listed_ids()[0] if fs.listed_ids()[0] != "mieszko" else fs.listed_ids()[1]
	p.stakes[stake_firm] = fs.buy_shares(m, stake_firm, 1.0e9, "firm:mieszko")
	fs._shortfall(m, "mieszko", 5000.0)
	check("short of cash: its stakes in other firms go first (G4)", not p.stakes.has(stake_firm) and float(p.debt) == debt0)
	p.cash = -1000.0
	fs._shortfall(m, "mieszko", 5000.0)
	check("with none left, it borrows", float(p.debt) > debt0 and float(p.cash) > 0.0)
	# Over its debt cap and private: a default.
	var small := ""
	for x in FirmCatalog.ORDER:
		if not fs.is_listed(x):
			small = x
			break
	var s: Dictionary = fs.f_of(small)
	s.debt = float(s.capital) * 2.0
	s.cash = -float(s.capital)
	var cap0 := float(s.cap)
	var debt1 := float(s.debt)
	var cur := CreditPool.home_of_firm(str(s.cur))
	var loss0 := float(m.credit.losses.get(cur, 0.0))
	fs._shortfall(m, small, float(s.capital))
	check("%s: over its debt cap and unlisted, it defaults" % small, s.has("defaulted"))
	check("staff cut, debt written down, the pool's loss booked", float(s.cap) < cap0 and float(s.debt) < debt1 and float(m.credit.losses.get(cur, 0.0)) > loss0)
	var tight := m.credit.tightness(cur)
	m.credit.losses[cur] = 0.0
	check("and its lenders lend tighter for a while", m.credit.tightness(cur) < tight)
	# A listed firm that cannot borrow or issue defaults too, its shares crash.
	var lid := ""
	for x in fs.listed_ids():
		if not FirmCatalog.is_resident(x):
			lid = x
			break
	if lid != "":
		var lf: Dictionary = fs.f_of(lid)
		lf.debt = float(lf.capital) * 3.0
		lf.cash = -float(lf.capital) * 2.0
		var b: MarketState.Book = m.stocks[lid]
		var sh0 := b.sh
		fs._shortfall(m, lid, float(lf.capital))
		check("%s: insolvent and over its cap, a listed default crashes the shares" % lid, lf.has("defaulted") and b.sh < sh0)
	# Armies.
	var a: Dictionary = m.actors.factions.ursus
	var cash0 := float(a.cash)
	var wages0 := float(m.regions.state.ursus.today.get("wages", 0.0))
	m.actors._army(m, "ursus", 100000.0)
	var cost := float(a.army)
	check("乌萨斯's army costs %.0f (%.0f%% × (1 + %.1f × %d enemies))" % [cost, MarketActors.MIL_SHARE * 100.0, MarketActors.MIL_PER_FOE, m.actors.enemies_of("ursus").size()], is_equal_approx(cost, 100000.0 * MarketActors.MIL_SHARE * (1.0 + MarketActors.MIL_PER_FOE * m.actors.enemies_of("ursus").size())) and is_equal_approx(float(a.cash), cash0 - cost))
	check("half of it is pay to 乌萨斯's households", is_equal_approx(float(m.regions.state.ursus.today.wages) - wages0, cost * 0.5))
	print("TEST_FIRMS_G3: %d failures" % failures)
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
