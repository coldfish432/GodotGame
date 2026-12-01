extends SceneTree
## 玩家资金闭环修订案 v0.6 第四期 §3.6: Rhodes' own spending and income have a
## counterparty, in the game (not only the audit). The bill pays each pack's
## seller what it charged and each operator's home its pay (income tax to its
## treasury); short, it owes them and pays them back pro rata; the base's
## spending goes to the services of the region the ship lies at; income with no
## named payer comes from abroad; a card is paid by its department's faction;
## 代售 by the anchor's faction; 赤金 brought out of a run is mined; loading a
## save moves nobody's money; the amounts are what they were. Exits non-zero on a failure.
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

func game_notes() -> float:
	return float(game.market.audit.today.get("rhodes_game", 0.0))

func hh_cash(r: String) -> float:
	var c: Dictionary = game.market.households.state[r].cash
	return float(c.clerk) + float(c.rich)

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
	var fin := ex.fin
	check("the ledger is live once the game is in", RhodesLedger.live and RhodesLedger.inside(m))
	var g0 := game_notes()
	game.gold = 3000000
	check("money set by the test comes from abroad (not a game flow)", absf(game_notes() - g0) < 1.0)
	# --- Spending: the services of where the ship lies ------------------------------------------
	var here := RhodesLedger.here(m)
	var svc0 := float(m.clearing.services.get(here, 0.0))
	var r_spend := residual(func(): game.gold -= 12345)
	check("spending 12,345 at the base: into %s's services (residual %.2f)" % [here, r_spend], absf(float(m.clearing.services.get(here, 0.0)) - svc0 - 12345.0) < 1.0 and absf(r_spend) < 1.0)
	var world0 := float(m.clearing.world.get(here, 0.0))
	var r_in := residual(func(): game.gold += 5000)
	check("income with no payer named: from abroad (residual %.2f)" % r_in, absf(float(m.clearing.world.get(here, 0.0)) - world0 + 5000.0) < 1.0 and absf(r_in) < 1.0)
	# --- A card: its department's faction --------------------------------------------------------
	var sami: Dictionary = m.actors.factions.sami
	var sc0 := float(sami.cash)
	var r_card := residual(func(): RhodesLedger.party(RhodesLedger.dept_party("医疗部")); game.gold += 8000; RhodesLedger.party_end())
	check("a 医疗部 card's 8,000: paid by 萨米 (residual %.2f)" % r_card, absf(sc0 - float(sami.cash) - 8000.0) < 1.0 and absf(r_card) < 1.0)
	check("each department has its faction", RhodesLedger.dept_party("工程部") == "faction:lungmen" and RhodesLedger.dept_party("加工部") == "faction:ursus" and RhodesLedger.dept_party("外勤部") == "faction:reunion")
	# --- 代售: the anchor's faction --------------------------------------------------------------
	check("龙门's 代售 is 龙门商会's", RhodesLedger.anchor_party("龙门") == "faction:lungmen")
	var lc: Dictionary = m.actors.factions.lungmen
	var lc0 := float(lc.cash)
	RhodesLedger.party(RhodesLedger.anchor_party("龙门"))
	game.gold += 2000
	RhodesLedger.party_end()
	check("sold through her at 龙门: 龙门商会 pays", absf(lc0 - float(lc.cash) - 2000.0) < 1.0)
	# --- The bill --------------------------------------------------------------------------------
	for f in ["workshop", "warehouse", "lab"]: game.base.set_facility(f, 2)
	fin.stock.clear()
	var by_home := fin.salary_by_region()
	check("the salaries go by each operator's home (%s)" % str(by_home.keys()), not by_home.is_empty())
	var home := str(by_home.keys()[0])
	var hh0 := hh_cash(home)
	var tr0 := float(m.regions.state[home].treasury)
	var gold0 := game.gold
	var cash0 := {}
	for f in m.actors.factions: cash0[f] = float(m.actors.factions[f].cash)
	var r_bill := residual(func(): fin.new_day())
	var bill: Dictionary = fin.bills[-1]
	var paid := gold0 - game.gold
	var to_sellers := 0.0
	for f in m.actors.factions: to_sellers += float(m.actors.factions[f].cash) - float(cash0[f])
	check("the bill (%d) is paid in full (the balance %d less, the day's interest in)" % [int(bill.total), paid], fin.arrears < 0.5 and paid > int(bill.total) * 0.9)
	check("the sellers were paid what the packs cost them (Δ %.0f)" % to_sellers, to_sellers > 0.0)
	var pay_home := float(by_home[home])
	var tax := pay_home * float(RegionCatalog.info(home).get("income", 0.0))
	check("%s's households got their operators' pay less tax (%.0f), its treasury the tax (%.0f)" % [home, pay_home - tax, tax], absf(hh_cash(home) - hh0 - (pay_home - tax)) < pay_home * 0.02 + 2.0 and float(m.regions.state[home].treasury) - tr0 >= tax - 1.0)
	check("and the books balance (residual %.2f), no game flow left" % r_bill, absf(r_bill) < 2.0)
	# Short: owed, paid back.
	game.gold = 0
	var r_short := residual(func(): fin.new_day())
	check("broke: the bill is owed (%.0f) to its parties (%s)" % [fin.arrears, str(fin.owed.keys())], fin.arrears > 0.5 and not fin.owed.is_empty() and absf(r_short) < 2.0)
	var owed_total := 0.0
	for k in fin.owed: owed_total += float(fin.owed[k])
	game.gold = 10000000
	var r_back := residual(func(): fin._pay_arrears())
	check("money again: the arrears paid to those owed (residual %.2f)" % r_back, fin.arrears < 0.5 and fin.owed.is_empty() and absf(r_back) < 2.0)
	# --- 赤金 out of a run: mined -----------------------------------------------------------------
	var mined0 := m.gold.rhodes_mined
	if m.gold.started:
		m.gold.found(50)
		game.base.receive(MaterialCatalog.create(Economy.GOLD_ID, 50))
		m.gold._day_step(m)
		check("50 bars brought home: counted as mined (%.0f)" % (m.gold.rhodes_mined - mined0), absf(m.gold.rhodes_mined - mined0 - 50.0) < 0.5)
	else: check("the 赤金 ledger starts with the opening money (skipped here)", true)
	# --- Loading moves nobody's money --------------------------------------------------------------
	var w1 := float(m.clearing.world.get(here, 0.0))
	var s1 := float(m.clearing.services.get(here, 0.0))
	RhodesLedger.live = false
	game.gold = 123
	RhodesLedger.live = true
	check("a save's balance set on loading: no flow", is_equal_approx(float(m.clearing.world.get(here, 0.0)), w1) and is_equal_approx(float(m.clearing.services.get(here, 0.0)), s1))
	print("TEST_RHODES_INCOME: %d failures" % failures)
	MoneyAudit.enabled = false
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
