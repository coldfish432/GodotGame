extends SceneTree
## 地区本币计价修订案 v0.2（方案 A）: everyone holds their own currency. A
## currency's fall lowers its holders' 龙门币 worth and its factions' books at
## once (quoted in it), not the 龙门币 holders'; money that crosses currencies
## reaches the currency's book (over FX_SPREAD_SECS) and pays its spread to the
## region's treasury; money moved within a currency, or created in it, does
## not; a region's wages are a local price; the save. (The money is revalued
## and its exchange read once a round: `turn` starts one.) Exits non-zero on a failure.
var failures := 0
const T0 := 1791972000
func _initialize() -> void: call_deferred("run")
func check(label: String, passed: bool, detail: Variant = null) -> void:
	print(("PASS " if passed else "FAIL ") + label + ("" if passed or detail == null else "  " + str(detail)))
	if not passed: failures += 1

## A new round of the money's books: the exchange since the last, then the revaluation.
func turn(m: MarketState) -> void:
	m.money._round = -99
	m.money.begin(m)

func run() -> void:
	BaseState.time_scale = BaseState.TIME_SCALE
	MarketState.tz_override = 0
	BaseState.frozen_clock = T0
	var m := MarketState.new()
	m.start(T0, 13)
	for i in range(3): m.advance_to(m.t + 86400)
	var mo := m.money
	# A step's start with no move: the rates noted (what had not yet moved 0.1% is let go).
	mo.last_rate.clear()
	turn(m)
	mo.end(m, 0)
	# 1. 维多利亚镑 down 10% (10% more of it to a bar).
	var hv: Dictionary = m.households.state.victoria.cash
	var v0 := float(hv.rich)
	var w0 := float(m.households.state.victoria.wage)
	var lm0 := float(m.actors.factions.lungmen.cash)
	var urs_book: MarketState.Book = m.books.get("ursus:originium")
	var lq0 := urs_book.lq if urs_book != null else 1.0
	# (the market's own currency books: 10% more of each to a bar)
	var vbk: MarketState.Book = m.books[Currencies.book("vic")]
	var ubk: MarketState.Book = m.books[Currencies.book("urs")]
	var vi := vbk.i
	var ui := ubk.i
	vbk.i = vi * 1.1
	ubk.i = ui * 1.1
	turn(m)
	check("维多利亚镑 −10%%: 维多利亚's households worth 1/1.1 in 龙门币", is_equal_approx(float(hv.rich), v0 / 1.1), [hv.rich, v0])
	check("and their wages (a local price)", is_equal_approx(float(m.households.state.victoria.wage), w0 / 1.1))
	check("a 龙门币 holder (龙门商会) unchanged", is_equal_approx(float(m.actors.factions.lungmen.cash), lm0))
	check("乌萨斯's book, quoted in 卢布, cheaper in 龙门币 at once", urs_book != null and is_equal_approx(urs_book.lq, lq0 / 1.1))
	mo.end(m, 0)
	vbk.i = vi
	ubk.i = ui
	turn(m)
	mo.end(m, 0)
	# 2. Money leaving 维多利亚 for abroad: 维多利亚镑 sold.
	mo.pending.clear()
	turn(m)
	hv.rich = float(hv.rich) - 1000.0
	m.clearing.world_pays(m, "victoria", -1000.0)
	var tr0 := float(m.regions.state.victoria.treasury)
	turn(m)
	var size := mo._size(m, "vic")
	check("money out of 维多利亚 to abroad: 1000 of 维多利亚镑 sold (× its size %.2f on the book)" % size, is_equal_approx(float(mo.pending.get("vic", 0.0)), -1000.0 * size) and size >= MarketMoney.SMALL_MIN and size <= 1.0, mo.pending)
	check("its spread to 维多利亚's treasury", is_equal_approx(float(m.regions.state.victoria.treasury) - tr0, 1000.0 * float(Currencies.info("vic").get("spread", 0.005)) * Currencies.spread_mult("vic")))
	# 3. Within the currency: nothing changed.
	mo.pending.clear()
	turn(m)
	hv.rich = float(hv.rich) - 500.0
	m.regions.state.victoria.treasury = float(m.regions.state.victoria.treasury) + 500.0
	turn(m)
	check("money within 维多利亚镑 (households → treasury): no exchange", absf(float(mo.pending.get("vic", 0.0))) < 1.0, mo.pending)
	# 4. Created in it (a loan): no exchange.
	mo.pending.clear()
	turn(m)
	var col_firm := ""
	for id in m.firms.firms:
		if str(m.firms.firms[id].cur) == "col":
			col_firm = str(id)
			break
	m.firms.firms[col_firm].cash = float(m.firms.firms[col_firm].cash) + 2000.0
	MoneyAudit.note(m, "credit", 2000.0, "col")
	turn(m)
	check("a loan in 金券: no exchange", absf(float(mo.pending.get("col", 0.0))) < 1.0, mo.pending)
	# 5. The exchange reaches the book over the hours.
	mo.pending = {"vic": -36000.0}
	var vb: MarketState.Book = m.books.get(Currencies.book("vic"))
	var fl0 := vb.fl
	mo.end(m, int(MarketMoney.FX_SPREAD_SECS / 6.0))
	check("a sixth of it on the book a sixth of the hours in (维多利亚镑 sold: its book up)", is_equal_approx(float(mo.pending.vic), -30000.0) and vb.fl > fl0)
	# 6. A firm's goods priced in its currency (用户 2026-11-27：做，所有企业).
	var mills: Dictionary = m.firms.firms.mills
	var x0 := float(mills.get("lq", 1.0))
	turn(m)
	vbk.i = vi * 1.25
	turn(m)
	check("维多利亚镑 down: 米尔斯工业's goods cheaper abroad (its quote × 1/1.25)", is_equal_approx(float(mills.lq), x0 / 1.25))
	vbk.i = vi
	turn(m)
	mills.lq = 0.8
	for cat in (FirmCatalog.info("mills").out as Dictionary):
		MarketLedgers.set_hold(m, "c:mills", str(cat), false)
		MarketLedgers.add_inv(m, "c:mills", str(cat), 1.0e12, 1.0)
	var wm0 := float(m.clearing.world.get("victoria", 0.0))
	m.firms._produce(m, "mills")
	check("cheaper: abroad buys more of it, and pays for it", float(m.clearing.world.get("victoria", 0.0)) < wm0)
	# 7. Save.
	urs_book.lq = 0.8
	mo.pending = {"kaz": 77.0}
	var m2 := MarketState.new()
	m2.load_data(m.to_data())
	check("the books' local quotes and the exchange waiting are saved", is_equal_approx((m2.books.get("ursus:originium") as MarketState.Book).lq, 0.8) and is_equal_approx(float(m2.money.pending.get("kaz", 0.0)), 77.0))
	print("TEST_LOCAL_CURRENCY: %d failures" % failures)
	BaseState.frozen_clock = 0
	quit(1 if failures > 0 else 0)
