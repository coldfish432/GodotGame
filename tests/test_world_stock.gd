extends SceneTree
## 外部世界注资修订案 v0.1: abroad keeps what it takes. A seller a keeper cannot
## take from puts the goods in abroad's stock (paid for); a buyer a keeper has
## nothing for takes them out of it (short when it runs out); every round a
## share goes back to the books — sold to a keeper with room, bought from one
## with stock to spare — the money coming back with it; the float abroad bought
## is sold back to the crowds; the save. Exits non-zero on a failure.
var failures := 0
const T0 := 1791972000
func _initialize() -> void: call_deferred("run")
func check(label: String, passed: bool, detail: Variant = null) -> void:
	print(("PASS " if passed else "FAIL ") + label + ("" if passed or detail == null else "  " + str(detail)))
	if not passed: failures += 1

func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var m := MarketState.new()
	m.start(T0, 17)
	for i in range(3): m.advance_to(m.t + 86400)
	var c := m.clearing
	var lm: Dictionary = m.actors.factions.lungmen
	var price := m.index("lungmen:build")
	# 1. A seller the keeper cannot take from: into abroad's stock.
	c.world_stock.erase("build")
	lm.inv["build"] = MarketLedgers.target(m, "f:lungmen", "build")
	var w0 := float(c.world.get("lungmen", 0.0))
	c.settle(m, "lungmen:build", -500.0, "faction:rhine", false)
	check("the keeper full: abroad takes 500 of 建材 into its stock, and pays", is_equal_approx(float(c.world_stock.build), 500.0) and is_equal_approx(w0 - float(c.world.lungmen), 500.0 * price))
	# 2. A buyer the keeper has nothing for: out of abroad's stock, short past it.
	lm.inv["build"] = MarketClearing.reserve(m, "lungmen", "build")
	c.settle(m, "lungmen:build", 800.0, "faction:rhine", false)
	check("the keeper out: abroad supplies 800, 300 short", is_equal_approx(float(c.world_stock.build), -300.0))
	# 3. A round gives back a share: short, it buys from a keeper with stock to spare.
	# (only 建材 in its stock and no shares held: the round touches nothing else)
	c.world_stock.clear()
	c.world_shares.clear()
	c.world_stock["build"] = -100000.0
	var keeper_market := MarketActors.best_seller(m, "", "build")
	var kb: MarketState.Book = m.books[keeper_market]
	var kf: Dictionary = m.actors.factions[kb.faction]
	kf.inv["build"] = MarketClearing.reserve(m, kb.faction, "build") + 1.0e9
	var kc0 := float(kf.cash)
	c.unwind(m, 96)
	var want := 100000.0 * MarketClearing.WORLD_UNWIND
	check("a day's unwind: 3%% of what it owes bought back from %s, who is paid" % kb.faction, is_equal_approx(float(c.world_stock.build), -100000.0 + want) and float(kf.cash) > kc0, [c.world_stock.build, want])
	# 4. Holding, it sells to a keeper with room.
	c.world_stock["build"] = 100000.0
	var buyer_market := MarketActors.best_buyer(m, "", "build")
	var bb: MarketState.Book = m.books[buyer_market]
	var bf: Dictionary = m.actors.factions[bb.faction]
	bf.inv["build"] = 0.0
	var bc0 := float(bf.cash)
	var wb0 := float(c.world.get(MarketClearing.region_of_faction(bb.faction), 0.0))
	c.unwind(m, 96)
	check("holding: it sells 3%% to %s, the money back abroad" % bb.faction, float(c.world_stock.build) < 100000.0 and float(bf.cash) < bc0 and float(c.world.get(MarketClearing.region_of_faction(bb.faction), 0.0)) > wb0)
	# 5. The float abroad bought, sold back to the crowds.
	var firm: String = m.stocks.keys()[0]
	c.world_shares[firm] = 1.0e9
	var ct0 := 0.0
	for g in m.actors.groups: ct0 += float(m.actors.groups[g].cash)
	c.unwind(m, 96)
	var ct1 := 0.0
	for g in m.actors.groups: ct1 += float(m.actors.groups[g].cash)
	check("the float abroad bought goes back to the crowds", float(c.world_shares[firm]) < 1.0e9 and ct1 < ct0)
	# 6. Save.
	c.world_stock["crop"] = 42.0
	c.world_shares[firm] = 7.0
	var m2 := MarketState.new()
	m2.load_data(m.to_data())
	check("abroad's stock and its shares are saved", is_equal_approx(float(m2.clearing.world_stock.get("crop", 0.0)), 42.0) and is_equal_approx(float(m2.clearing.world_shares.get(firm, 0.0)), 7.0))
	print("TEST_WORLD_STOCK: %d failures" % failures)
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
