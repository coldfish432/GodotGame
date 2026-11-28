extends SceneTree
## 玩法选择策划案 v0.2: the new-save question, a finance save's start (the
## exchange at its top level, 郁金香 back, 喀兰贸易 友好, a million 龙门币),
## packs only bought, forwards delivered by 企鹅物流, relations by size.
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

func run() -> void:
	BaseState.time_scale = 1
	MarketState.tz_override = 0
	BaseState.frozen_clock = 1791972000
	game = GameManager.new()
	game.save_enabled = false
	game.fixed_map_seed = 1729
	game.fixed_market_seed = 41
	root.add_child(game)
	await step(8)
	game.seed_rng(41)
	var ex := game.exchange
	check("a save plays the whole game unless asked", game.base.play_mode == "full" and not game.base.finance())
	var old := BaseState.new()
	old.load_data({}, {})
	check("a save from before is the whole game", old.play_mode == "full")
	# --- The new save asks (GmSave.read finds no file) ---
	game.save_path = "user://play_mode_TEST_ONLY_%d.json" % OS.get_process_id()
	if FileAccess.file_exists(game.save_path): DirAccess.remove_absolute(game.save_path)
	SystemScreens.new_play_mode = "finance"
	game.saves.read()
	check("股市、fx！简单！ makes a finance save, the answer used once", game.base.finance() and SystemScreens.new_play_mode == "full")
	check("the exchange is open at its top level, connected", ex.unlocked() and game.base.facility_level("exchange") == BaseCatalog.facility_max("exchange") and game.base.is_connected_to_hub("exchange"))
	check("郁金香 is back to run it", game.base.dept_missing("exchange").is_empty() and game.facilities.dept_refusal("exchange").is_empty())
	check("喀兰贸易 at 友好 or better", ex.rank("karlan") >= 2)
	check("a million 龙门币", game.gold == GameManager.FINANCE_START_LMD)
	check("nothing more to upgrade", game.base.facility_refusal("exchange", 99999999) == "已满级")
	check("other departments wait as on any new save", not game.base.dept_missing("workshop").is_empty() or LostCatalog.owner_of("workshop").is_empty())
	var data := game.base.to_data()
	var back := BaseState.new()
	back.load_data(data, {})
	check("the save keeps it", back.finance())
	# --- The base: walk, but only the exchange opens (用户 2026-11-26) ---
	check("every station key but the exchange and the lift is locked", BaseHotkeys.ids().all(func(id): return BaseHotkeys.locked(game, id) != (id in ["exchange", "lift"])))
	var lift_spot: Dictionary = game.base_map.station("lift")
	game.player.global_position = lift_spot.position
	check("E at the lift (二层改为可以下)", not lift_spot.is_empty() and str(game.nearby_station().get("kind", "")) == "lift")
	await step(2)
	var shown: Array = []
	for st in game.base_map.interactables:
		var mk: Sprite3D = game.markers.marker(str(st.id))
		if mk != null and mk.visible: shown.append(str(st.kind))
	check("only usable stations keep their marker: %s" % str(shown), not shown.is_empty() and shown.all(func(k): return k in GameManager.FINANCE_OPEN))
	check("a locked key only says so", not game.use_base_hotkey("dispatch"))
	var spot: Dictionary = game.base_map.station("dispatch")
	game.player.global_position = spot.position
	check("no E at another station", not spot.is_empty() and game.base_map.station_near(spot.position).id == "dispatch" and game.nearby_station().is_empty())
	var desk: Dictionary = game.base_map.station("exchange")
	game.player.global_position = desk.position
	check("E at the exchange", not desk.is_empty() and str(game.nearby_station().get("kind", "")) == "exchange")
	# --- Packs only bought ---
	check("no packing on a finance save", game.pack_refusal("建材包", 1) == "只能购买" and not game.pack_quick("建材包", 1))
	# --- Forwards: 企鹅物流 only ---
	game.gold = 2000000
	check("a 交货合约 opens", ex.open_forward("karlan", "建材包", 4, 0, true, 3))
	var f: Dictionary = ex.forwards[-1]
	check("no goods, no shipping", ex.ship_forward_refusal(int(f.id)) == "货不够")
	game.base.shelf.append(MaterialCatalog.create("建材包", 4))
	var rel0 := int(ex.relations.karlan)
	var gold0 := game.gold
	var fee := ex.forward_ship_fee(f)
	check("shipped by 企鹅物流 for its fare (%d)" % fee, fee > 0 and ex.ship_forward(int(f.id)) and game.gold == gold0 - fee and f.has("shipping"))
	check("the packs left the warehouse", game.material_count("建材包") == 0)
	check("on the road it is locked: shipped once only", ex.ship_forward_refusal(int(f.id)) == "运输中")
	var due := int(f.shipping)
	# Past its expiry on the road: still not a default (Q10).
	BaseState.clock_offset += 3 * 86400
	ex._tick_forwards()
	check("past its term on the road, no default", ex.forwards.has(f))
	BaseState.frozen_clock = due + 1
	var held := func() -> float: return float(ex.home_bars()) if str(f.currency) == "gold" else float(game.gold)
	var before: float = held.call()
	ex._tick_shipments()
	var paid := float(f.k) * int(f.count) + float(f.margin)
	var got: float = held.call() - before
	check("on arrival it settles at the contract's price, margin back (%s): +%.0f of %.1f" % [f.currency, got, paid], not ex.forwards.has(f) and absf(got - paid) <= 1.0)
	var lift := int(ex.relations.karlan) - rel0
	check("喀兰贸易 rises by its size: +%d" % lift, lift >= Exchange.deal_relation(f) and lift > 0)
	check("+2 to +20 by size", Exchange.deal_relation({"currency": "lmd", "k": 100.0, "count": 1}) == 2 and Exchange.deal_relation({"currency": "lmd", "k": 1000000.0, "count": 1}) == 20
		and Exchange.deal_relation({"currency": "lmd", "k": 10000.0, "count": 5}) == 10)
	# --- The finance save's own tutorial (用户 2026-11-26: 补详细的教程) ---
	var guide := game.finance_guide
	guide.forced = true
	game.base.finance_guide = 0
	await step(2)
	check("the guide starts at its first step, shown", guide._index == 0 and guide.visible)
	game.open_exchange()
	ExchangeScreen.tab = 0
	ExchangeScreen.selected = "karlan:medical" if ExchangeScreen.selected != "karlan:medical" else "karlan:build"
	ExchangeScreen.build(game.menu)
	await create_timer(1.5).timeout
	check("picking a market ticks 行情", game.base.finance_guide == 1)
	await step(2)
	game.gold = 5000000
	ex.buy_material("karlan", "建材包", 1)
	await create_timer(1.5).timeout
	check("buying a pack ticks 现货买入", game.base.finance_guide == 2)
	game.base.finance_guide = FinanceGuide.STEPS.map(func(st): return st[0]).find("margin")
	await step(2)
	check("a reading step waits for 下一步", guide._next.visible and game.base.finance_guide == 5)
	guide._next_pressed = true
	await create_timer(1.5).timeout
	check("下一步 moves on", game.base.finance_guide == 6)
	check("every step has a title, a text and a known check", FinanceGuide.STEPS.all(func(st): return not str(st[1]).is_empty() and str(st[2]).length() > 20))
	guide.skip_all()
	check("跳过教程 ends it", game.base.finance_guide == FinanceGuide.STEPS.size() and not guide.visible)
	check("and says so: 博士已完成全部教程", is_instance_valid(guide.finished_card) and guide.finished_card.find_children("*", "Label", true, false).any(func(l): return l.text == FinanceGuide.FINISHED_TEXT))
	guide.finished_card.queue_free()
	game.base.finance_guide = FinanceGuide.STEPS.size() - 1
	await step(2)
	guide._next_pressed = true
	game.close_modal()
	game.open_exchange()
	ExchangeScreen.tab = 3
	ExchangeScreen.build(game.menu)
	await create_timer(1.5).timeout
	check("finishing the last step says so too", game.base.finance_guide == FinanceGuide.STEPS.size() and is_instance_valid(guide.finished_card))
	guide.finished_card.queue_free()
	game.close_modal()
	guide.forced = false
	game.base.play_mode = "full"
	print("TEST_PLAY_MODE: %d failures" % failures)
	BaseState.frozen_clock = 0
	BaseState.clock_offset = 0
	quit(1 if failures > 0 else 0)
