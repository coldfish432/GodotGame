extends SceneTree
## Probe (not a test): what a round trip on each pack costs now (buy where it
## is cheapest, sell where it pays most, same moment), and what waiting buys:
## the best sell over the next hours against the buy now.
func _initialize() -> void: call_deferred("run")

func lmd(cur: String, amount: float) -> float:
	return Exchange.lmd_eq(cur, amount)

func best(game: GameManager, pack: String) -> Array:
	var ex := game.exchange
	var buy := INF
	var buy_f := ""
	var sell := 0.0
	var sell_f := ""
	var item := MaterialCatalog.create(pack, 1)
	for f in FactionCatalog.ORDER:
		if FactionCatalog.info(f).get("field_only", false): continue
		var qb := ex.quote_buy(f, pack)
		if qb.ok:
			var p := lmd(str(qb.currency), float(qb.unit)) * (1.0 + ex.remote_fee(f, str(qb.market)))
			p += ex.fare_of(p)
			if p < buy:
				buy = p
				buy_f = f
		var qs := ex.quote_sell(item, f)
		if qs.ok:
			var s := lmd(str(qs.currency), float(qs.net)) - float(qs.get("fare", 0))
			if s > sell:
				sell = s
				sell_f = f
	return [buy, buy_f, sell, sell_f]

func run() -> void:
	BaseState.time_scale = 1
	MarketState.tz_override = 0
	BaseState.frozen_clock = 1791972000
	var game := GameManager.new()
	game.save_enabled = false
	game.fixed_market_seed = 21
	root.add_child(game)
	for i in range(10): await process_frame
	game.base.set_facility("exchange", 1)
	game.gold = 100000000
	var m := game.market
	m.advance_to(m.t + 3600)
	var packs: Array = []
	if packs.is_empty():
		for id in ["建材包", "医疗包", "作物包", "寒地物资包", "电子包", "源石包", "燃料桶", "养成材料包", "违禁品包", "武器包", "防具包", "饰品包"]: packs.append(id)
	var start := {}
	for p in packs: start[p] = best(game, str(p))
	print("== now (relation as a new save)")
	for p in packs:
		var b: Array = start[p]
		print("%-6s buy %8.0f @%-10s sell %8.0f @%-10s  round trip %+.1f%%" % [p, b[0], b[1], b[2], b[3], 100.0 * (b[2] / b[0] - 1.0)])
	# Waiting: hourly for 3 days, the best sell against the buy at the start.
	var top := {}
	var hit := {}
	for p in packs:
		top[p] = 0.0
		hit[p] = 0
	for h in range(72):
		m.advance_to(m.t + 3600)
		for p in packs:
			var now: Array = best(game, str(p))
			var r: float = now[2] / float(start[p][0]) - 1.0
			top[p] = maxf(float(top[p]), r)
			if r > 0.0: hit[p] = int(hit[p]) + 1
	print("== bought at the start, best sell within 3 days (and hours in profit / 72)")
	for p in packs: print("%-6s best %+.1f%%  in profit %d h" % [p, 100.0 * float(top[p]), int(hit[p])])
	quit()
