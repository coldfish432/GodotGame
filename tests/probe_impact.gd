extends SceneTree
## Probe (not a test): how far Rhodes' own buying of 10 packs and of a big lot
## moves the line and the venue (用户 2026-11-26: 市场太薄 / 量级).
func _initialize() -> void: call_deferred("run")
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
	game.gold = 2000000000
	var m := game.market
	m.advance_to(m.t + 3600)
	for n in [10, 1000, 10000]:
		var f := "lungmen"
		var p := "饰品包"
		var cat := Packs.category_of(p)
		var book := "%s:%s" % [f, cat]
		var l0 := m.index(cat)
		var b0 := m.index(book)
		var q0 := game.exchange.quote_buy(f, p)
		var cost: float = Exchange.lmd_eq(str(q0.currency), float(q0.unit)) * n
		game.exchange.buy_material(f, p, n)
		m.advance_to(m.t + 2)
		print("%s ×%d (%.0f LMD): line %+.3f%%  venue %+.3f%%" % [p, n, cost, 100 * (m.index(cat) / l0 - 1), 100 * (m.index(book) / b0 - 1)])
		m.advance_to(m.t + 6 * 3600)
	quit()
