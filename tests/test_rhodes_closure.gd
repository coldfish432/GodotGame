extends SceneTree
## 玩家资金闭环与金融回归现实修订案 v0.6 第一期: Rhodes and 可露希尔 in the
## money audit; every closed flow nets to nothing (the faction gets what Rhodes
## paid, fee and spread in; 可露希尔 lends out of her cash and the pool; the
## deposits' interest comes out of the pool's); the 金库; the residual stays at
## a millionth of a day's GDP. Exits non-zero on a failure.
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

func stash_add(item: Item) -> Item:
	game.base.shelf.append(item)
	return item

func land() -> void:
	for s in game.exchange.shipments: s.due = 0
	game.exchange._tick_shipments()

func later(seconds: int) -> void:
	BaseState.clock_offset += seconds
	game.market.advance_to(BaseState.now())

## The audit's world total (Rhodes and 可露希尔 in) and the notes since `since`.
func world_total() -> float:
	return MoneyAudit.total(game.market)

func notes() -> Dictionary:
	return game.market.audit.today.duplicate()

## Runs `fn`; the change in the total less the change in the notes.
func residual(fn: Callable) -> float:
	var t0 := world_total()
	var n0 := notes()
	fn.call()
	var dt := world_total() - t0
	var n1 := notes()
	var dn := 0.0
	for k in n1: dn += float(n1[k]) - float(n0.get(k, 0.0))
	return dt - dn

func game_bucket() -> float:
	return float(game.market.audit.today.get("rhodes_game", 0.0))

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
	game.seed_rng(77)
	var ex := game.exchange
	var m := game.market
	for f in FactionCatalog.ORDER: ex.rank_gifts[f] = FactionRewards.GIFT_RANKS.duplicate()
	game.base.set_facility("exchange", 1)
	game.gold = 2000000
	check("the audit is on and Rhodes is in its books", m.audit != null and RhodesLedger.inside(m))
	check("Rhodes' 龙门币 are a holder", absf(MoneyAudit.holdings(m).rhodes - 2000000.0) < 1.0, MoneyAudit.holdings(m).rhodes)
	var g0 := game_bucket()
	# --- 可露希尔 lends out of her own cash ----------------------------------------------------
	var r_borrow := residual(func(): ex.borrow(30000))
	var cl := RhodesLedger.closure(m)
	check("borrowing: 可露希尔 is seeded and pays it (residual %.2f)" % r_borrow, ex.loan == 30000 and bool(cl.seeded) and absf(r_borrow) < 1.0)
	check("the borrowing is not a game flow", absf(game_bucket() - g0) < 1.0)
	var cash0 := float(cl.cash)
	var r_repay := residual(func(): ex.repay(10000))
	check("repaying: into her cash (%.0f → %.0f), residual %.2f" % [cash0, float(cl.cash), r_repay], float(cl.cash) - cash0 > 9999.0 and absf(r_repay) < 1.0)
	# --- Deposits, the 金库 ----------------------------------------------------------------
	var r_dep := residual(func(): ex.fin.deposit("lmd", 50000); ex.fin.withdraw("lmd", 20000); ex.fin.open_term("lmd", 10000, 1))
	check("deposits and terms move within Rhodes (residual %.2f)" % r_dep, absf(r_dep) < 1.0)
	var g1 := game_bucket()
	var r_vault := residual(func(): ex.fin.vault_in(40000); ex.fin.vault_out(15000))
	check("the 金库: in and out within Rhodes (residual %.2f), 25,000 in it" % r_vault, absf(r_vault) < 1.0 and ex.fin.vault == 25000 and absf(game_bucket() - g1) < 1.0)
	check("the 金库 counts in her net worth", ex.fin.net_worth() > float(game.gold) + 25000.0 - float(ex.loan))
	# --- Spot: the faction gets what Rhodes paid, fee in --------------------------------------
	var lungmen: Dictionary = m.actors.factions.lungmen
	var lc0 := float(lungmen.cash)
	var gold0 := game.gold
	var r_buy := residual(func(): ex.buy_material("lungmen", "建材包", 2))
	check("buying 2 建材包 (residual %.2f)" % r_buy, absf(r_buy) < 1.0)
	print("  Rhodes paid %d, 龙门商会 got %.0f (abroad the rest)" % [gold0 - game.gold, float(lungmen.cash) - lc0])
	var pack := stash_add(MaterialCatalog.create("建材包", 3))
	var r_sell := residual(func(): ex.sell_item(pack, "lungmen", false))
	check("selling 3 建材包 at the post (residual %.2f)" % r_sell, absf(r_sell) < 1.0)
	var pack2 := stash_add(MaterialCatalog.create("建材包", 2))
	var r_ship := residual(func(): ex.sell_item(pack2, "lungmen"))
	check("selling from the terminal: paid when shipped, Rhodes' on the road (residual %.2f)" % r_ship, absf(r_ship) < 1.0 and ex.shipments.size() > 0)
	var r_land := residual(func(): land())
	check("landing it (residual %.2f)" % r_land, absf(r_land) < 1.0)
	# --- Orders ------------------------------------------------------------------------------
	var before_orders := ex.orders.size()
	var at := m.price("lungmen:build") * 1.2
	var r_ord := residual(func(): ex.place_buy_order("lungmen", "建材包", 2, at, "1d"))
	check("a buy order: the fee to the faction, the reserve still Rhodes' (residual %.2f)" % r_ord, absf(r_ord) < 1.0 and ex.orders.size() == before_orders + 1)
	var r_fill := residual(func(): ex._tick_orders())
	check("its fill: the reserve less the change to the faction (residual %.2f)" % r_fill, absf(r_fill) < 1.0)
	# --- A CFD: the issuer holds the margin, pays the result, hedges ---------------------------
	var karlan: Dictionary = m.actors.factions.karlan
	var kc0 := float(karlan.cash)
	var r_open := residual(func(): ex.open_cfd("build", 1, 20, 50000.0))
	check("opening a CFD: margin and fee to 喀兰贸易 (residual %.2f, +%.0f)" % [r_open, float(karlan.cash) - kc0], absf(r_open) < 1.0 and float(karlan.cash) - kc0 > 50000.0 and ex.cfds.size() == 1)
	var r_hedge := residual(func(): ex._hedge_round = -1; ex._hedge())
	check("the issuer hedges 80%% of it on the line (residual %.2f, %s)" % [r_hedge, str(ex.hedges)], absf(r_hedge) < 1.0 and ex.hedges.has("karlan"))
	var r_close := residual(func(): ex.close_cfd(int(ex.cfds[0].id)))
	check("closing: the issuer pays the margin and the result (residual %.2f)" % r_close, absf(r_close) < 1.0 and ex.cfds.is_empty())
	var r_unhedge := residual(func(): ex._hedge_round = -1; ex._hedge())
	check("and unwinds its hedge (residual %.2f)" % r_unhedge, absf(r_unhedge) < 1.0 and not ex.hedges.has("karlan"))
	check("the issuer refuses past half its cash in exposure", ex.cfd_refusal("build", 1, float(karlan.cash)) != "")
	# --- A forward: the faction holds the margin; delivery into its stock --------------------
	var built := stash_add(MaterialCatalog.create("建材包", 4))
	var r_fwd := residual(func(): ex.open_forward("lungmen", "建材包", 2, 0, true, 1))
	check("a delivery forward: margin and fee to 龙门商会 (residual %.2f)" % r_fwd, absf(r_fwd) < 1.0 and not ex.forwards.is_empty())
	if not ex.forwards.is_empty():
		var fid := int(ex.forwards[-1].id)
		var r_ship2 := residual(func(): ex.ship_forward(fid))
		var r_arr := residual(func(): land())
		check("shipped and landed: the faction pays the price and the margin back (residual %.2f / %.2f)" % [r_ship2, r_arr], absf(r_ship2) < 1.0 and absf(r_arr) < 1.0)
	# --- Securities ------------------------------------------------------------------------
	var firm := str(m.firms.listed_ids()[0])
	var r_stock := residual(func(): ex.securities.buy_stock(firm, 100000.0))
	check("buying shares of %s: the float is paid, the 换汇 to the desk (residual %.2f)" % [firm, r_stock], absf(r_stock) < 1.0 and ex.securities.held(firm) > 0.0)
	var r_stock2 := residual(func(): ex.securities.sell_stock(firm, ex.securities.held(firm) * 0.5))
	check("selling half (residual %.2f)" % r_stock2, absf(r_stock2) < 1.0)
	var r_bond := residual(func(): ex.securities.buy_bond("col", 100000.0, 7))
	check("a 金券 sovereign bond: the principal to 哥伦比亚's treasury (residual %.2f)" % r_bond, absf(r_bond) < 1.0 and not ex.securities.bonds.is_empty())
	var r_coupon := residual(func(): ex.securities.new_day())
	check("a day of coupons and fund payouts, paid by their issuers (residual %.2f)" % r_coupon, absf(r_coupon) < 1.0)
	var r_bsell := residual(func(): ex.securities.sell_bond(int(ex.securities.bonds[0].id)))
	check("selling the bond to the crowds (residual %.2f)" % r_bsell, absf(r_bsell) < 1.0)
	game.base.receive(MaterialCatalog.create(Economy.GOLD_ID, 20))
	var fund := str(Securities.FUNDS.keys()[0])
	var r_fund := residual(func(): ex.securities.buy_fund(fund, 10.0))
	check("buying 10 bars of %s: the issuer takes them (residual %.2f)" % [fund, r_fund], absf(r_fund) < 1.0 and ex.securities.funds.has(fund))
	var r_fsell := residual(func(): ex.securities.sell_fund(fund, float(ex.securities.funds[fund].units)))
	check("and redeeming it (residual %.2f)" % r_fsell, absf(r_fsell) < 1.0)
	# --- A strategy: its account is not in the books yet (phase 6): a game flow ---------------
	ex.game.base.set_facility("exchange", 3)
	var r_st := residual(func(): ex.strategies.create("S8", 50000.0, ["build"]); for i in range(4): ex.strategies._round = -1; ex.strategies.step(); ex.strategies.stop(int(ex.strategies.list[0].id)) if not ex.strategies.list.is_empty() else null)
	check("a strategy started, traded and stopped balances as game flows (residual %.2f)" % r_st, absf(r_st) < 1.0)
	# --- 换汇: 龙门币 against bars, with the desk ----------------------------------------------
	var fx0 := m.index(FactionCatalog.FX)
	var r_fx := residual(func(): ex.convert(true, 5))
	check("buying 5 bars at the terminal: the 龙门币 to 喀兰贸易 (residual %.2f)" % r_fx, absf(r_fx) < 1.0)
	var r_fx2 := residual(func(): ex.convert(false, 3, true))
	check("selling 3 bars to 可露希尔: out of her books (residual %.2f)" % r_fx2, absf(r_fx2) < 1.0)
	# --- A day: interest, her day, the audit's close -----------------------------------------
	# An hour at a time, as the audit's probes run (a day in one step books some
	# flows across the day's line).
	for i in range(72): later(3600)
	var sm := m.audit.summary()
	var gdp := MoneyAudit.gdp_day(m)
	var worst := 0.0
	for h in m.audit.history: worst = maxf(worst, absf(float(h.residual)))
	check("three days on: the worst day's residual %.0f is under a millionth of a day's GDP %.0f" % [worst, gdp], worst < gdp * 1e-6 + 1.0, sm)
	print("  buckets: ", sm.buckets)
	print("TEST_RHODES_CLOSURE: %d failures" % failures)
	MoneyAudit.enabled = false
	BaseState.frozen_clock = 0
	BaseState.clock_offset = 0
	quit(1 if failures > 0 else 0)
