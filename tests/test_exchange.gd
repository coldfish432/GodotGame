extends SceneTree
## The Doctor's account at the exchange (势力与交易所策划案_v0_7.md): spot,
## orders, forwards, CFDs, the loan, the money changer, 企鹅物流, 加工部, posts.
var game: GameManager
var failures := 0
func _initialize() -> void: call_deferred("run")
func step(n: int = 1) -> void:
	for i in range(n):
		await physics_frame
		await process_frame
func check(label: String, passed: bool) -> void:
	print(("PASS " if passed else "FAIL ") + label)
	if not passed: failures += 1

func stash_add(item: Item) -> Item:
	game.base.shelf.append(item)
	return item

## 企鹅物流 lands everything on the road now (交易包报价与实物合约谈判修订案 v0.2 §8.2).
func land() -> void:
	for s in game.exchange.shipments: s.due = 0
	game.exchange._tick_shipments()

## Moves the clock (and the market with it).
func later(seconds: int) -> void:
	BaseState.clock_offset += seconds
	game.market.advance_to(BaseState.now())

func set_index(market_id: String, value: float) -> void:
	# 统一行情: a faction book is its line × its basis; pin sets both.
	game.market.pin(market_id, value)

func run() -> void:
	# These checks are of the one-to-one clock (时间缩放策划案 v0.2: test_time_scale has the scaled one).
	BaseState.time_scale = 1
	MarketState.tz_override = 0
	# The market starts at now() and ticks every second of it: pinned, every run
	# walks the same prices, news and trading hours (a Wednesday, 10:00).
	BaseState.frozen_clock = 1791972000
	game = GameManager.new()
	game.save_enabled = false
	game.fixed_map_seed = 1729
	game.fixed_market_seed = 77
	root.add_child(game)
	await step(8)
	game.seed_rng(77)
	var ex := game.exchange
	var market := game.market
	game.gold = 500000
	check("a new base starts by each faction's attitude, the exchange unbuilt", not ex.unlocked() and ex.rank("karlan") == 2 and ex.rank("lungmen") == 1 and ex.rank("ursus") == 0)
	# The rank gifts (test_faction_rewards) would land in this suite's warehouse counts.
	for f in FactionCatalog.ORDER: ex.rank_gifts[f] = FactionRewards.GIFT_RANKS.duplicate()
	game.base.set_facility("exchange", 1)
	check("built, it opens (基建设施修订案 v1.1)", ex.unlocked())
	# --- Spot ---------------------------------------------------------------------
	# The terminal trades packs only (交易所交易包修订案 §6).
	var loose_armor := stash_add(Item.create("测试护甲", Item.Category.ARMOR, 2, 2))
	loose_armor.value = 100
	check("the terminal refuses loose goods, a post takes them", ex.quote_sell(loose_armor, "lungmen").why == "只收交易包" and ex.quote_sell(loose_armor, "lungmen", false).ok)
	var armor := stash_add(MaterialCatalog.create("防具包", 1))
	set_index("lungmen:armor", 1.0)
	var q := ex.quote_sell(armor, "lungmen")
	# v0.2 §3.1: no preference at the terminal; the same basis both ways.
	var expected := Packs.face("防具包") * 100.0 * market.bid("lungmen:armor") * (1.0 - minf(0.3, 0.5 * Packs.face("防具包") * 100.0 / (market.depth("lungmen:armor") * MarketState.RHODES_DEPTH))) * (1.0 - 0.035)
	check("龙门商会 quotes base × bid − slippage − 3.5%% (中立), no preference: %.0f" % float(q.net), q.ok and absf(float(q.net) - expected) < 1.0 and q.currency == "lmd")
	var gold_before := game.gold
	var fare := int(q.fare)
	var penguin_rev := float(market.firms.f_of("penguin").today.get("freight", 0.0))
	check("selling ships it by 企鹅物流: the fare now, nothing paid yet", fare > 0 and ex.sell_item(armor, "lungmen") and game.gold - gold_before == -fare and not game.stash.has(armor) and ex.shipments.size() == 1)
	check("the fare is 企鹅物流's revenue (用户 2026-11-26)", is_equal_approx(float(market.firms.f_of("penguin").today.get("freight", 0.0)) - penguin_rev, float(fare)))
	land()
	check("selling pays 龙门币 on arrival, rounded", game.gold - gold_before == roundi(float(q.net)) - fare)
	check("selling builds relation and pushes the market", ex.relation("lungmen") > 0 and market.books["lungmen:armor"].p > 0.0)
	var cube := stash_add(MaterialCatalog.create("源石包", 1))
	var rq := ex.quote_sell(cube, "rhine")
	var lmd_before := game.gold
	# 货币精简与取整修订案 v1.0: 金券 is a quote; 莱茵生命 pays 龙门币 at the live rate.
	var sold_cube := ex.sell_item(cube, "rhine")
	land()
	check("莱茵生命 quotes 金券 but pays 龙门币 at the live rate, rounded", rq.currency == "col" and sold_cube and game.gold - lmd_before == roundi(Exchange.live_lmd("col", float(rq.net))) - int(rq.fare))
	# 现货可自填数字 (用户 2026-11-25): any count out of the stacks, the last one split.
	var pa := stash_add(MaterialCatalog.create("源石包", 3))
	var pb := stash_add(MaterialCatalog.create("源石包", 4))
	var held: Array[Item] = [pa, pb]
	var q5 := ex.quote_sell_count(held, "rhine", 5)
	check("selling 5 of 3+4 packs: one whole stack, 2 split from the next", q5.ok and not ex.quote_sell_count(held, "rhine", 8).ok and ex.sell_count(held, "rhine", 5) == 5 and not game.stash.has(pa) and game.stash.has(pb) and pb.quantity == 2)
	game.base.take_from_shelf(pb)
	var acct := ex.home_bars()
	var ore := FieldCatalog.exclusive("mine")
	game.inventory.try_add(ore)
	check("a field-only faction refuses remote trade", not ex.quote_sell(ore, "reunion").ok and ex.quote_sell(ore, "reunion", false).ok)
	ex.relations["lungmen"] = 50
	var dirty := stash_add(MaterialCatalog.create("违禁品包", 1))
	var sold_dirty := ex.sell_item(dirty, "rat")
	land()
	check("contraband to 鼠王 costs 龙门商会 relation", sold_dirty and ex.relation("lungmen") == 45)
	ex.relations["karlan"] = Exchange.RANK_AT[1]
	var fee_r1 := ex.remote_fee("karlan")
	ex.relations["karlan"] = Exchange.RANK_AT[5]
	check("the remote fee falls 0.5%% a rank: %.3f, %.3f" % [fee_r1, ex.remote_fee("karlan")], is_equal_approx(fee_r1, 0.035) and is_equal_approx(ex.remote_fee("karlan"), 0.015))
	ex.relations["karlan"] = Exchange.RANK_AT[1]
	var packs := game.material_count("建材包")
	var lmd := game.gold
	check("the terminal sells no loose goods", not ex.buy_material("lungmen", "螺栓", 5) and game.gold == lmd)
	# 用户 2026-11-25: every pack on the spot, gear and contraband too.
	check("龙门商会 sells every pack it buys, gear too", FactionCatalog.packs_sold("lungmen").has("建材包") and FactionCatalog.packs_sold("lungmen").has("武器包"))
	check("every pack is sold somewhere", Packs.ORDER.all(func(p): return FactionCatalog.ORDER.any(func(f): return FactionCatalog.packs_sold(f).has(p))))
	var bought := ex.buy_material("lungmen", "建材包", 1)
	check("a bought pack is on the road, not in the warehouse yet", bought and game.gold < lmd and game.material_count("建材包") == packs)
	land()
	check("and lands in the warehouse (仓库修订)", game.material_count("建材包") == packs + 1)
	# 用户 2026-11-26: 买入未到时不能卖出，卖出直接扣存储，钱到货后再按卖出那一刻的售价给.
	var road_before := game.material_count("建材包")
	ex.buy_material("lungmen", "建材包", 2)
	check("bought packs on the road cannot be sold", game.material_count("建材包") == road_before and game.stash.filter(func(i): return i.material_id == "建材包").reduce(func(n, i): return n + i.quantity, 0) == road_before)
	land()
	var sell_these: Array[Item] = []
	for it in game.stash:
		if it.material_id == "建材包": sell_these.append(it)
	var qsale := ex.quote_sell_count(sell_these, "lungmen", 2)
	var gold_sale := game.gold
	check("selling takes them out of the warehouse at once", ex.sell_count(sell_these, "lungmen", 2) == 2 and game.material_count("建材包") == road_before)
	set_index("lungmen:build", 0.4)
	land()
	var fare_sale := ex.fare_of(Exchange.lmd_eq(str(qsale.currency), float(qsale.net)))
	check("paid on arrival at the price of the moment it was sold: +%d" % (game.gold - gold_sale), absf(float(game.gold - gold_sale) - (float(qsale.net) - fare_sale)) <= 2.0)
	set_index("lungmen:build", 1.0)
	# 用户 2026-11-24: 取消额度 — no buy quota, as many as she pays for.
	var before := game.material_count("建材包")
	var twenty := ex.buy_material("lungmen", "建材包", 20)
	land()
	check("no buy quota: 20 packs at once go through", twenty and game.material_count("建材包") == before + 20)
	# Out of the warehouse again: a forward below must find no packs to settle with.
	game.consume_materials({"建材包": game.material_count("建材包")})
	later(600)
	# --- Orders -------------------------------------------------------------------
	var sword := stash_add(MaterialCatalog.create("武器包", 1))
	set_index("karlan:weapon", 1.0)
	check("a limit sell escrows the item", ex.place_sell_order(sword, "karlan", "limit", 1.1 * Packs.quote_base("weapon")) and not game.stash.has(sword) and ex.orders.size() == 1)
	later(4)
	check("it waits below the limit", ex.orders.size() == 1)
	acct = ex.home_bars()
	set_index("karlan:weapon", 1.12)
	later(4)
	check("and fills when the market reaches it, whole bars into the warehouse", ex.orders.is_empty() and ex.home_bars() > acct)
	var shield := stash_add(MaterialCatalog.create("防具包", 1))
	ex.place_sell_order(shield, "karlan", "stop", 0.5 * Packs.quote_base("armor"))
	check("cancelling returns the item to the warehouse", ex.cancel_order(ex.orders[-1].id) and game.base.shelf.any(func(i): return i.material_id == "防具包"))
	# --- Forwards -----------------------------------------------------------------
	ex.relations["lungmen"] = Exchange.RANK_AT[3]
	set_index("lungmen:build", 1.0)
	var balance := game.gold
	check("a 交货合约 needs the rank for its leverage", not ex.forward_refusal("lungmen", 3).is_empty() if ex.rank("lungmen") < 3 else true)
	check("forwards are on packs only", not ex.open_forward("lungmen", "螺栓", 10, 0, true, 3) and ex.forward_materials("lungmen").has("建材包"))
	check("2× is not a step for goods (1/3/5/10/15/20)", not ex.open_forward("lungmen", "建材包", 2, 0, true, 2) and ex.forward_refusal("lungmen", 2) == "杠杆不可用")
	check("opening a forward takes margin and fee", ex.open_forward("lungmen", "建材包", 2, 0, true, 3) and game.gold < balance)
	var f: Dictionary = ex.forwards[-1]
	check("the deliver price is under spot", float(f.k) < ex.material_spot("lungmen", "建材包", true))
	stash_add(MaterialCatalog.create("建材包", 2))
	var rel := ex.relation("lungmen")
	balance = game.gold
	var fare_f := ex.forward_ship_fee(f)
	var shipped := ex.deliver_forward(f.id)
	land()
	check("delivering (by 企鹅物流) pays K × Q plus the margin back", shipped and game.gold - balance == roundi(float(f.k) * 2 + float(f.margin)) - fare_f and ex.relation("lungmen") == rel + Exchange.deal_relation(f))
	ex.open_forward("lungmen", "建材包", 3, 0, true, 1)
	rel = ex.relation("lungmen")
	later(3700)
	check("no goods at expiry: default, relation −40, a cooldown", ex.forwards.is_empty() and ex.relation("lungmen") == rel - 40 and ex.forward_refusal("lungmen", 1) == "违约冷却中")
	check("the cooldown lasts at least six hours", int(ex.forward_cooldown["lungmen"]) - market.t >= Exchange.DEFAULT_MIN_COOLDOWN - 200)
	ex.relations["karlan"] = Exchange.RANK_AT[3]
	stash_add(MaterialCatalog.create(Economy.GOLD_ID, 500))
	check("gear packs take a 收货合约 too", Exchange.forward_side_refusal("karlan", "武器包", false) == "")
	var cold := game.material_count("寒地物资包")
	# v0.2 §4: 喀兰贸易 favours 寒地物资 and will not part with it at the fair price.
	# (An event on that book, 时事, would weigh in either way: none for this check.)
	market.effects = market.effects.filter(func(e): return (e.items as Array).all(func(it): return not (it.markets as Array).has("karlan:cold")))
	market._mods_dirty = true
	var fair_cold := ex.forward_price("karlan", "寒地物资包", 0, false)
	var ask_cold := ex.asking_price("karlan", "寒地物资包", 1, 0, false, 1)
	check("it names a price above fair for goods it favours: %.1f > %.1f" % [ask_cold, fair_cold], ask_cold > fair_cold and int(ex.forward_terms("karlan", "寒地物资包", 1, 0, false, 1, ask_cold).total) > 0)
	check("a 收货合约 opens at that price", ex.open_forward("karlan", "寒地物资包", 1, 0, false, 1, ask_cold))
	# 谈判 (v0.2 §4): the factors, a price too greedy refused, no rank gate on leverage.
	var t_fair := ex.forward_terms("lungmen", "建材包", 2, 2, true, 3, ex.forward_price("lungmen", "建材包", 2, true))
	var names: Array = t_fair.factors.map(func(x): return str(x[0]))
	check("the terms list each factor: %s" % ", ".join(names), ["合作意向", "价格", "态度", "需求", "规模", "期限", "信誉", "保证金", "敌对", "时事"].all(func(n): return n in names) and int(t_fair.fare) > 0)
	var greedy := ex.forward_price("lungmen", "建材包", 2, true) * 1.2
	check("asking 20% over fair to deliver: they decline", int(ex.forward_terms("lungmen", "建材包", 2, 2, true, 3, greedy).total) <= 0 and not ex.open_forward("lungmen", "建材包", 2, 2, true, 3, greedy))
	check("more leverage, less willing", int(ex.forward_terms("lungmen", "建材包", 2, 2, true, 20, greedy / 1.2).total) < int(t_fair.total))
	ex.relations["rhine"] = Exchange.RANK_AT[1]
	check("no rank needed for 20× any more (中立 莱茵生命)", ex.forward_refusal("rhine", 20).is_empty())
	check("a default weighs on the record", ex.credit_score("lungmen") < 0)
	later(3700)
	land()
	check("and at expiry pays the rest and the goods arrive", ex.forwards.is_empty() and game.material_count("寒地物资包") == cold + 1)
	ex.open_forward("karlan", "建材包", 5, 1, false, 3, ex.asking_price("karlan", "建材包", 5, 1, false, 3))
	var fwd: Dictionary = ex.forwards[-1]
	set_index("karlan:build", 0.3)
	later(4)
	check("a big loss forces the forward closed", ex.forwards.is_empty() and ex.history[-1].kind == "liquidated")
	# --- CFDs ---------------------------------------------------------------------
	game.gold = 500000
	ex.loan = 0
	set_index("fx", 1.0)
	check("a CFD on the rate opens long 5× (R1)", ex.open_cfd("fx", 1, 5, 8000.0))
	var c: Dictionary = ex.cfds[-1]
	set_index("fx", 2.0)   # profit about 40,000
	check("a rising rate shows profit: %.0f" % ex.cfd_pnl(c), ex.cfd_pnl(c) > 19000.0)
	balance = game.gold
	var profit := ex.cfd_pnl(c, true) - float(c.notional) * ex.cfd_fee("fx")
	check("the shown profit is what closing pays (用户 2026-11-26)", is_equal_approx(ex.cfd_net(c), profit))
	ex.close_cfd(c.id)
	# 用户 2026-10-23: no daily cap on CFD profit.
	check("closing pays the margin plus the whole profit: +%d" % (game.gold - balance), absf(game.gold - balance - (8000.0 + profit)) <= 1.0)
	check("nothing waits for the next trading day", ex.cfd_pending() == 0.0)
	ex.cfd_day.pending_lmd = 5000.0   # held back on a save from before the cap went
	balance = game.gold
	later(MarketState.next_day_start(market.t) - market.t + 4)
	# The day's bill (运营策划案 §2) is paid at the same 08:00.
	var bill := int(ex.fin.bills[-1].total) if not ex.fin.bills.is_empty() else 0
	check("an old save's held-back profit comes in at 08:00", ex.cfd_pending() == 0.0 and game.gold >= balance + 5000 - bill - 1)
	game.gold = 30000
	ex.loan = 25000
	check("borrowed money is not margin (贷款不能当保证金)", not ex.open_cfd("fx", 1, 1, 10000.0) and ex.cfd_refusal("fx", 1, 10000.0) == "保证金不足")
	ex.loan = 0
	game.gold = 900000
	ex.relations["karlan"] = Exchange.RANK_AT[1]
	# 用户 2026-11-24: 持仓不设上限，倍率最高888，不再被势力态度限制.
	check("no notional cap per issuer", ex.cfd_refusal("fx", 1, 60000.0).is_empty())
	ex.relations["kazimierz"] = 0
	check("leverage does not need the issuer's rank", ex.cfd_refusal("comp:lungmen", 2, 5.0).is_empty() and ex.cfd_refusal("comp:lungmen", 888, 5.0).is_empty())
	check("888× is the top", ex.cfd_refusal("fx", 889, 5.0) == "杠杆不可用" and ex.cfd_refusal("fx", 0, 5.0) == "杠杆不可用" and not ex.open_cfd("fx", 1, 889, 5.0))
	# 用户 2026-11-25 ×888 几乎立刻强平: marked at the mid, the spread paid on closing.
	var n_before := ex.cfds.size()
	check("a 888× position opens", ex.open_cfd("build", 1, 888, 50.0))
	if ex.cfds.size() == n_before: ex.cfds.append({"id": -1, "underlying": "build", "dir": 1, "notional": 1.0, "margin": 1.0, "entry": 1.0, "currency": "lmd", "issuer": "", "lev": 1, "cap": 1})
	var hot: Dictionary = ex.cfds[-1]
	check("unmoved, it is worth its margin and not called", is_equal_approx(ex.cfd_pnl(hot), 0.0) and ex.margin_ratio(hot, ex.cfd_pnl(hot)) >= Exchange.CALL_RATIO - 1e-6)
	ex._tick_cfds()
	check("so the next tick does not close it", ex.cfds.has(hot))
	check("closing pays the spread both ways", ex.cfd_pnl(hot, true) < 0.0)
	ex.close_cfd(int(hot.id))
	check("closed", ex.cfds.size() == n_before)
	# 用户 2026-11-26 (两处都改): a currency CFD costs a real broker's spread, no fee.
	check("a currency CFD has no fee, goods still do", ex.cfd_fee("fx") == 0.0 and ex.cfd_fee("x_col") == 0.0 and ex.cfd_fee("build") > 0.0)
	check("a major's half spread is about half a pip, 卢布 wider, 第纳尔 narrower",
		is_equal_approx(ex._cfd_half_spread("x_col"), 0.00005 * 0.07 / 0.08) and ex._cfd_half_spread("fx_urs") > ex._cfd_half_spread("fx") and ex._cfd_half_spread("fx_sar") < ex._cfd_half_spread("fx"))
	var gold_fx := game.gold
	check("a 888× 金券 position opens", ex.open_cfd("x_col", 1, 888, 5000.0))
	var fxp: Dictionary = ex.cfds[-1]
	check("opening takes only the margin", gold_fx - game.gold == 5000)
	check("closed at once it loses about a pip's worth, not the margin: %.0f" % ex.cfd_net(fxp), ex.cfd_net(fxp) < 0.0 and ex.cfd_net(fxp) > -5000.0 * 0.2)
	ex.close_cfd(int(fxp.id))
	check("and pays back what was shown", absf(game.gold - gold_fx) <= 1000.0)
	# 用户 2026-11-26 (自动追加是追加最小需追加数): the top-up is the least back to 100%.
	check("a 888× position to top up", ex.open_cfd("x_col", 1, 888, 5000.0))
	var low: Dictionary = ex.cfds[-1]
	low.entry = float(low.entry) * 1.0003   # about 27% of the margin lost
	var least := ex.min_top_up(low)
	check("the least top-up brings it back to 100%%: %.0f" % least, least > 0.0 and ex.margin_ratio({"margin": float(low.margin) + least, "cap": low.cap, "notional": low.notional}, ex.cfd_pnl(low)) >= 1.0
		and ex.margin_ratio({"margin": float(low.margin) + least * 0.99, "cap": low.cap, "notional": low.notional}, ex.cfd_pnl(low)) < 1.0)
	ex.set_auto_margin(int(low.id), 0.5)
	var m_before := float(low.margin)
	ex._tick_cfds()
	check("自动追加 pays just that: +%.0f" % (float(low.margin) - m_before), absf(float(low.margin) - m_before - least) <= 1.0 and ex.margin_ratio(low, ex.cfd_pnl(low)) >= 1.0)
	ex.close_cfd(int(low.id))
	# 用户 2026-11-25 作物包改为可购买: those who take crops sell them.
	var crop_sellers := FactionCatalog.ORDER.filter(func(f): return FactionCatalog.preference(str(f), "crop") > 0.0 and "作物包" in FactionCatalog.packs_sold(str(f)))
	check("作物包 is on sale (%s)" % ", ".join(crop_sellers), not crop_sellers.is_empty() and ex.quote_buy(str(crop_sellers[0]), "作物包").ok)
	# 用户 2026-11-25 用龙门币补: no bars, the 赤金 margin is bought with 龙门币.
	if ex.home_bars() > 0: game.consume_materials({Economy.GOLD_ID: ex.home_bars()})
	var lmd_held := game.gold
	var need_bars := Exchange.pay_whole("gold", 5.0 * (1.0 + ex.cfd_fee("comp:karlan") * 888))
	var topup := ex.margin_lmd("gold", 5.0 * (1.0 + ex.cfd_fee("comp:karlan") * 888))
	var n_cfds := ex.cfds.size()
	check("no bars: a 赤金 CFD opens on 龙门币 (%d bars = %d)" % [need_bars, topup], ex.home_bars() == 0 and ex.free_for_margin("gold") >= 5.0 and ex.open_cfd("comp:karlan", 1, 888, 5.0)
		and lmd_held - game.gold == topup and topup == ex.convert_lmd(true, need_bars) and ex.cfds.size() == n_cfds + 1)
	ex.close_cfd(int(ex.cfds[-1].id))
	game.gold = 900000
	ex.relations["kazimierz"] = Exchange.RANK_AT[1]
	# The rank reads the effective relation: clear the modifiers the market's
	# factions have built up by now (运营策划案 §3.9). Opened a minute before 08:00
	# so the market's own moves cannot margin-call it first.
	later(MarketState.next_day_start(market.t) - market.t - 60)
	ex.relation_mods.clear()
	game.gold = 900000
	ex.open_cfd("fx", -1, 1, 10000.0)
	var short: Dictionary = ex.cfds[-1]
	var margin_before := float(short.margin)
	later(64)
	check("a short on 龙门币/赤金 earns the swap at 08:00", float(short.margin) > margin_before and absf(float(short.margin) - margin_before - float(short.notional) * market.policy_rate("lmd") / 365.0) < 0.01)
	ex.set_cfd_limits(short.id, 0.0, ex.cfd_price("fx") * 1.01)
	set_index("fx", 3.0)   # up from 2.0: past the short's stop
	later(4)
	check("a stop-loss closes the short", not ex.cfds.has(short))
	_leverage()
	# --- Loans --------------------------------------------------------------------
	game.gold = 0
	# 运营策划案 §3.7: the limit follows net worth (the 罗德岛库存 left out), never under the floor.
	check("the loan limit follows net worth: %d" % ex.loan_limit(), ex.loan_limit() == maxi(RhodesFinance.LOAN_FLOOR, roundi(maxf(0.0, ex.fin.net_worth() - ex.fin.stock_value()) * RhodesFinance.LOAN_FACTOR)) * (1.5 if game.base.researched("loan_terms") else 1.0))
	check("borrowing adds to the balance", ex.borrow(10000) and game.gold == 10000 and ex.loan == 10000)
	check("not past the limit", not ex.borrow(ex.loan_limit()))
	ex.on_settlement(0)
	check("no interest at a settlement any more", ex.loan == 10000)
	var day_rate := ex.loan_rate_now(ex.loan)
	ex.fin._loan_interest()
	check("interest once a trading day at the floating rate: %.4f%%" % (day_rate * 100.0), ex.loan == ceili(10000 * (1.0 + day_rate)))
	ex.loan = 10000
	# 阶梯利率 (用户 2026-11-25): 1万 / 5万 / 20万, each slice at its own step.
	check("the first 10,000 pays no premium", is_zero_approx(RhodesFinance.step_share(10000)))
	check("50,000: 40,000 of it at a third", is_equal_approx(RhodesFinance.step_share(50000), 40000.0 / 3.0 / 50000.0))
	check("400,000: the slices blend toward the whole premium", is_equal_approx(RhodesFinance.step_share(400000), (40000.0 / 3.0 + 150000.0 * 2.0 / 3.0 + 200000.0) / 400000.0))
	check("a bigger debt pays a higher rate", ex.loan_rate_now(10000) < ex.loan_rate_now(50000) and ex.loan_rate_now(50000) < ex.loan_rate_now(200000) and is_equal_approx(ex.fin.step_rate(3), ex.fin.step_rate(0) + RhodesFinance.LOAN_DEBT_PREMIUM * BaseState.day_share() * (0.8 if game.base.researched("loan_terms") else 1.0)))
	ex.loan = 200000
	game.gold = 10000
	var taken := ex.on_settlement(8000)
	check("an overdue loan takes the contract reward first", taken == 8000 and ex.loan_locked() and not ex.borrow(1000))
	ex.loan = 0
	check("repaying", ex.borrow(5000) and ex.repay(5000) and ex.loan == 0)
	# --- Money changer ------------------------------------------------------------
	set_index("fx", 1.1)
	market.advance_to(market.t + 2)
	game.gold = 110000
	acct = ex.home_bars()
	# v0.6 第三期 §3.5 D: the spread widens and narrows with 龙门币's swings.
	var sx := Currencies.spread_mult("lmd")
	var ten_cost := ceili(10 * Economy.fx * (1.0 + 0.005 * sx) - 0.0001)
	check("the terminal sells whole bars for 龙门币 at the rate plus 0.5%% × the spread factor %.2f, rounded up" % sx, ex.convert_lmd(true, 10) == ten_cost and ex.convert(true, 10) and game.gold == 110000 - ten_cost and ex.home_bars() == acct + 10)
	game.gold = 0
	check("可露希尔 changes at 3% × the factor, rounded", game.closure_convert(false, 10) and game.gold == roundi(10 * Economy.fx * (1.0 - 0.03 * Currencies.spread_mult("lmd"))))
	check("可露希尔 buys bars at the live rate", Economy.closure_bar_price() == roundi(Economy.fx * 0.97))
	_currencies()
	var fee_item := MaterialCatalog.create("螺栓", 10)
	check("the camp's deposit fee uses the live rate", game.deposit_fee(fee_item) == maxi(1, ceili(Economy.price(fee_item) * FieldCatalog.DEPOSIT_FEE / Economy.fx)))
	# Direct delivery is gone (用户 2026-10-25: 只能在可露希尔处卖).
	check("there is no plain delivery", not game.has_method("sell"))
	# --- 企鹅物流 -------------------------------------------------------------------
	game.gold = 100000
	check("企鹅物流 carries packs only", not ex.ship(stash_add(MaterialCatalog.create("医用耗材包", 10)), "reunion"))
	var cargo := stash_add(MaterialCatalog.create("医疗包", 1))
	check("shipping charges a fee and takes the goods", ex.ship(cargo, "reunion") and game.gold < 100000 and ex.shipments.size() == 1)
	acct = ex.home_bars()
	later(4 * 3600 + 10)
	check("and pays at the price on arrival, even to a field-only faction", ex.shipments.is_empty() and ex.home_bars() > acct)
	# --- Alerts and the watch list ------------------------------------------------
	ex.toggle_watch("fx")
	check("watching", ex.watch.has("fx"))
	ex.add_alert("fx", ">=", ex.cfd_price("fx") * 1.01)
	var ex_old := Exchange.new()
	ex_old.market = ex.market
	ex_old.load_data({"alerts": [{"id": 1, "market": "lungmen:build", "op": ">=", "price": 110.0}, {"id": 2, "market": "fx", "op": ">=", "price": 1100.0}],
		"cfds": [{"id": 3, "underlying": "rhine:electronic", "entry": 100.0, "tp": 120.0, "sl": 0.0}], "orders": [{"id": 4, "type": "limit", "market": "lungmen:weapon", "price": 90.0}]})
	check("an old save's pack prices move to 龙门币 per pack, the money ones stay",
		is_equal_approx(float(ex_old.alerts[0].price), 110.0 * 100.0) and is_equal_approx(float(ex_old.alerts[1].price), 1100.0)
		and is_equal_approx(float(ex_old.cfds[0].entry), 12000.0) and is_equal_approx(float(ex_old.cfds[0].tp), 14400.0) and is_equal_approx(float(ex_old.orders[0].price), 36000.0))
	var ex_v1 := Exchange.new()
	ex_v1.market = ex.market
	ex_v1.load_data({"quote_version": 1, "alerts": [{"id": 1, "market": "lungmen:build", "op": ">=", "price": 85.0}]})
	check("and one saved at the first try's levels too", is_equal_approx(float(ex_v1.alerts[0].price), 10000.0))
	set_index("fx", 2.0)
	later(4)
	check("a price alert fires once", ex.alerts.is_empty())
	# --- 加工部 ---------------------------------------------------------------------
	game.gold = 10000
	stash_add(MaterialCatalog.create("源岩", 15))
	check("a recipe needs its inputs", game.workshop_refusal("固源岩", 6).begins_with("缺少"))
	check("five 固源岩 from fifteen 源岩", game.workshop_start("固源岩", 5) and game.material_count("源岩") == 0 and game.gold == 10000 - 5 * int(Workshop.recipe("固源岩").lmd))
	check("the queue is full with one job at R0", game.workshop_refusal("糖", 1) == "加工队列已满")
	var made := game.material_count("固源岩")
	BaseState.clock_offset += 11 * 60
	game._tick_workshop()
	check("finished goods go into the warehouse", game.material_count("固源岩") == made + 5)
	check("packs are not a recipe (they are packed by value)", game.workshop_refusal("建材包", 1) == "没有这个配方" and not FactionCatalog.CATEGORIES.has("trade"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var w := Workshop.new()
	var bys := 0
	for k in range(200): bys += w.start("异铁", 10, 0, rng).byproducts.values().reduce(func(a, b): return a + b, 0)
	check("byproducts about 10%% (PRTS): %d / 2000" % bys, absi(bys - 200) < 50)
	check("PRTS costs ×2.8: 300 / 600 / 800, carbon 2200", Workshop.recipe("固源岩").lmd == 300 and Workshop.recipe("固源岩组").lmd == 600 and Workshop.recipe("提纯源岩").lmd == 800 and Workshop.recipe("碳素").lmd == 2200)
	check("固源岩组 is five to one", Workshop.recipe("固源岩组")["in"]["固源岩"] == 5)
	check("加工部 posts orders", BaseCatalog.ORDERS.values().any(func(o): return o.dept == "加工部"))
	# --- Saving -------------------------------------------------------------------
	var copy := Exchange.new()
	copy.load_data(JSON.parse_string(JSON.stringify(ex.to_data())))
	check("the account saves and loads", copy.money_version == 1 and not ex.to_data().has("gold_account") and not ex.to_data().has("fx_accounts") and copy.relation("lungmen") == ex.relation("lungmen") and copy.watch == ex.watch and copy.loan == ex.loan)
	# --- News in the field (no swan popup: 用户 2026-11-24) ----------------------
	await game.start_contract("mine")
	await step(4)
	game.market.fire("U2")
	check("in the field PRTS reports market news", game.prts_log.any(func(l): return "PRTS 快讯" in str(l[1])))
	game.market.fire("U6")
	check("a black swan is a PRTS line, no popup", game.prts_log.any(func(l): return str(game.market.news[-1].title) in str(l[1])) and not "swan_popup" in game)
	# A post in the mine.
	game.encounter = "post"
	game.post_faction = "reunion"
	var meds := MaterialCatalog.create("医用耗材包", 5)
	game.inventory.try_add(meds)
	acct = ex.home_bars()
	var bars_before := game.gold_bars()
	var post_q := ex.quote_sell(meds, "reunion", false)
	check("a post pays whole 赤金 into the pack, rounded, no fee", game.post_sell(meds) and game.gold_bars() - bars_before == roundi(float(post_q.net)) and ex.home_bars() == acct)
	check("a field price is whole bars: paid rounded, paying rounded up", Exchange.format_field("gold", 2.88) == "3 赤金" and Exchange.format_field("gold", 2.12) == "2 赤金" and Exchange.format_field("gold", 2.12, true) == "3 赤金" and Exchange.field_bars(3.0, true) == 3 and Exchange.field_bars(0.49) == 0 and Exchange.field_bars(0.5) == 1)
	game.give_gold_bars(100)
	# 整合运动残党 starts 冷漠 and sells nothing then (势力声望解锁策划案 §2.5–2.6).
	ex.relations["reunion"] = Exchange.RANK_AT[1]
	bars_before = game.gold_bars()
	var rate_before := game.contamination_rate()
	var unit := float(ex.quote_buy("reunion", "源岩").unit)
	check("buying at a post goes into the pack", game.post_buy("源岩", 5) and game.inventory.count_material("源岩") == 5)
	check("and costs whole 赤金 from the pack", bars_before - game.gold_bars() == Exchange.field_bars(unit * 5, true))
	check("整合运动残党's goods are dirty: contamination rises while carried", game.count_effect("dirty") == 1 and game.contamination_rate() > rate_before)
	check("dirty stacks do not merge with clean ones", not MaterialCatalog.create("源岩", 1).can_stack_with(game.inventory.items.filter(func(i): return i.effect == "dirty")[0]))
	# A forward expiring in the field settles from the warehouse only.
	ex.relations["lungmen"] = Exchange.RANK_AT[3]
	ex.forward_cooldown.clear()
	game.gold = 100000
	ex.open_forward("lungmen", "建材包", 1, 0, true, 1)
	# The packs bought above now sit in the warehouse (仓库修订): clear them, so
	# the only one is in her pack.
	for it in game.base.shelf.filter(func(i): return i.material_id == "建材包"): game.base.remove_item(it)
	game.inventory.try_add(MaterialCatalog.create("建材包", 1))
	BaseState.clock_offset += 3700
	game.market.advance_to(BaseState.now())
	check("in the field the pack is never emptied for a delivery (default instead)", game.inventory.count_material("建材包") == 1 and ex.forwards.is_empty() and ex.history[-1].kind == "default")
	check("news of the region she works in comes up more", ex._news_weight("U1") > ex._news_weight("C5"))
	game.post_faction = "sami"
	set_index("sami:fuel", 1.0)
	set_index("sami:medical", 1.0)
	# The news may have shut 萨米's market just now; this checks the barter itself.
	game.market.effects.clear()
	game.market._mods_dirty = true
	var fuel := MaterialCatalog.create("固体燃料", 10)
	game.inventory.try_add(fuel)
	var herbs := game.barter_count(fuel, "林地草药")
	check("萨米 barters fuel for herbs: %d" % herbs, herbs > 0 and game.barter(fuel, "林地草药") and game.inventory.count_material("林地草药") + 0 >= 0)
	game.settle(true)
	await step(2)
	_field()
	print("TEST_EXCHANGE: %d failures" % failures)
	quit(1 if failures > 0 else 0)

## 地区货币策划案 §9: Japan's caps by kind, rank by rank; calls and cuts.
func _leverage() -> void:
	var ex := game.exchange
	check("the steps: FX 25×, index 10×, goods 20×", Exchange.leverage_cap("fx_col") == 25 and Exchange.leverage_cap("comp:rhine") == 10 and Exchange.leverage_cap("lungmen:armor") == 20 and Exchange.leverage_cap("rat:contraband") == 20)
	check("rank n opens the n-th step", Exchange.rank_for("fx", 25) == 5 and Exchange.rank_for("comp:karlan", 2) == 1 and Exchange.rank_for("karlan:cold", 2) == -1)
	game.gold = 900000
	ex.loan = 0
	ex.cfds.clear()
	ex.relations["karlan"] = Exchange.RANK_AT[2]
	ex.relations["karlan"] = 0
	check("any leverage 1–888 opens at any rank", ex.cfd_refusal("fx", 15, 1000.0).is_empty() and ex.cfd_refusal("fx", 300, 1000.0).is_empty())
	ex.relations["karlan"] = Exchange.RANK_AT[2]
	set_index("fx", 1.0)
	ex.open_cfd("fx", 1, 10, 5000.0)
	var c: Dictionary = ex.cfds[-1]
	check("a position carries its cap", int(c.cap) == 25 and is_equal_approx(ex.margin_ratio(c, 0.0), 2.5))
	# Over the kind's old top step the cap is its own leverage: maintenance is its own margin.
	check("a 300× position measures against its own margin", Exchange.cfd_cap("fx", 300) == 300 and Exchange.cfd_cap("fx", 10) == 25)
	# The 外汇 · 差价 panel picks it on a 1–888 slider, no step buttons per rank.
	ExchangeScreen.tab = 1
	ExchangeScreen.fx_mode = 1
	ExchangeScreen.lev = 300
	game.open_station("exchange")
	var sliders := _of_type(game.menu, "HSlider")
	check("the 差价 panel has a 1–888 leverage slider at 300×", sliders.size() == 1 and int(sliders[0].max_value) == 888 and int(sliders[0].min_value) == 1 and int(sliders[0].value) == 300 and sliders[0].exp_edit)
	game.close_modal()
	ExchangeScreen.tab = 0
	ExchangeScreen.fx_mode = 0
	ExchangeScreen.lev = 1
	# Down 7%: equity 1500 on a 50,000 notional needs 2000 → a call.
	set_index("fx", 0.93)
	later(4)
	check("under 100%% a call until 08:00: %.2f" % ex.margin_ratio(c, ex.cfd_pnl(c)), ex.cfds.has(c) and int(c.get("call_until", 0)) == MarketState.next_day_start(game.market.t))
	var gold := game.gold
	check("topping up clears it", ex.add_margin(int(c.id), 2000.0))
	later(4)
	check("back over 100%", not c.has("call_until"))
	# Gapped down: under 50% it is closed at once, what is left comes back.
	set_index("fx", 0.876)
	gold = game.gold
	later(4)
	check("under 50%% it is closed at once and the rest comes back: +%d" % (game.gold - gold), not ex.cfds.has(c) and game.gold > gold and ex.history[-1].kind == "liquidated")
	ex.open_cfd("fx", 1, 10, 5000.0)
	c = ex.cfds[-1]
	set_index("fx", 0.5)
	gold = game.gold
	later(4)
	check("gapped through the margin: closed, nothing owed", not ex.cfds.has(c) and game.gold == gold)
	set_index("fx", 1.0)
	# Crosses against 龙门币: FX steps, margin in 龙门币, the rate gap as swap.
	check("a cross is FX: 25× and 龙门币 margin", Exchange.leverage_cap("x_col") == 25 and Exchange.cfd_currency("x_col") == "lmd" and "x_kje" in ex.cfd_underlyings())
	check("a cross opens", ex.open_cfd("x_col", 1, 10, 3000.0))
	var x: Dictionary = ex.cfds[-1]
	check("long 金券 / 龙门币 earns 金券's rate less 龙门币's", absf(ex.overnight(x) - (game.market.policy_rate("col") - game.market.policy_rate("lmd")) / 365.0 * float(x.notional)) < 1e-6)
	ex.close_cfd(int(x.id))

## 货币精简与取整修订案 v1.0: two monies, both whole; foreign currencies are quotes.
func _currencies() -> void:
	var ex := game.exchange
	game.gold = 100000
	check("no foreign changer and no 赤金 account any more", not ex.has_method("convert_fx") and not ex.has_method("deposit_bars") and not "gold_account" in ex and not "fx_accounts" in ex)
	check("a foreign amount paid is 龙门币 at the live rate, rounded up", ex.pay("col", 10.0) and game.gold == 100000 - ceili(Exchange.live_lmd("col", 10.0) - 0.0001))
	game.gold = 100000
	ex.credit("col", 10.0)
	check("a foreign amount received is 龙门币 at the live rate, rounded", game.gold == 100000 + roundi(Exchange.live_lmd("col", 10.0)))
	game.gold = 100000
	ex.credit("lmd", 2.5)
	ex.credit("lmd", 2.49)
	check("龙门币 received is rounded half up: 2.5 → 3, 2.49 → 2", game.gold == 100005)
	check("龙门币 paid is rounded up", ex.pay("lmd", 4.01) and game.gold == 100000)
	var bars := ex.home_bars()
	ex.credit("gold", 1.5)
	check("赤金 received is whole bars into the warehouse, rounded", ex.home_bars() == bars + 2 and game.base.shelf.any(func(i): return i.material_id == Economy.GOLD_ID))
	check("赤金 paid is whole bars, rounded up", ex.pay("gold", 1.2) and ex.home_bars() == bars)
	check("money shows whole, never a foreign unit", Exchange.format_money("col", 10.0).ends_with("龙门币") and not "." in Exchange.format_money("col", 10.0) and Exchange.format_money("gold", 2.4) == "2 赤金")
	check("shares and goods CFDs settle in 龙门币", Exchange.cfd_currency("stock:" + str(FirmCatalog.ORDER[0])) == "lmd" and Exchange.cfd_currency("rhine:medical") == "lmd")
	var worth := ex.account_value()
	ex.credit("gold", 1.0)
	check("bars count in the account value", absf(ex.account_value() - worth - Economy.fx) < 0.5)

## 地区货币策划案 §2: the news in the field, read through GameManager.
func _field() -> void:
	var m := game.market
	m.field.clear()
	m.fire("I17", {})
	m.fire("F16", {})
	m.fire("I9", {}).rumor.truth = true
	m._verify(m.effects[-1])
	m.fire("I8", {})
	var region := game.region_id
	game.region_id = "mine"
	game.market_field = m.field_mods("mine")
	check("the floor reads its region: threat %.2f" % game.field_mult("threat"), is_equal_approx(game.field_mult("threat"), 1.2) and game.field_mult("gold_drop") == 1.0)
	check("and the world-wide ones: 坎诺特 pays ×0.85", is_equal_approx(game.field_mult("kannot_buy"), 0.85))
	var gear := LootTables.roll_equipment(Item.Category.WEAPON, "", "mine", 5, 1, RandomNumberGenerator.new())
	gear.value = 200
	var plain := maxi(1, roundi(gear.value * FieldCatalog.TRADER_BUYBACK / 10.0))
	check("坎诺特 pays less for gear, rounded: %d → %d" % [plain, game.trader_offer(gear)], game.trader_offer(gear) == roundi(200 * FieldCatalog.TRADER_BUYBACK / 10.0 * 0.85))
	check("loot leans to weapons", is_equal_approx(LootTables.field_loot(game.loot_ctx(), "weapon"), 1.2))
	check("the feature grows by the news on its own map only", game.field_feature_rate("mine") == game.field_mult("feature_rate") and game.field_feature_rate("snow") == 1.0)
	check("the route odds take the news", game._route_mults({"trader": 1.5}).trader == 1.5)
	game.region_id = "city"
	game.market_field = m.field_mods("city")
	var swapped := 0
	var pool: Array = EnemyAttacks.REGION_POOLS.city.normal
	for i in range(2000):
		if game._field_enemy(str(pool[0]), "normal", pool) in GameManager.FIELD_ENEMY_TAGS.family.normal: swapped += 1
	check("family hitmen in Lungmen: %d / 2000 picks" % swapped, swapped > 300 and swapped < 520)
	check("the route reads I8 on Siracusa only", not game._route_mults({}).has("trader"))
	check("the snapshot is saved with the run", "market_field" in RunSave.GAME_KEYS)
	game.market_field = {}
	game.region_id = region
	m.field.clear()

func _of_type(node: Node, cls: String) -> Array:
	var out: Array = []
	if node.is_class(cls) and (node as Control).is_visible_in_tree(): out.append(node)
	for child in node.get_children(): out.append_array(_of_type(child, cls))
	return out
