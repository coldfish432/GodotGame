class_name RhodesFinance
extends RefCounted

## 罗德岛运营与资产管理策划案 v0.12: what Rhodes spends and keeps.
## §2 the daily bill (罗德岛日账): every facility eats a family of PRTS
## materials out of the 罗德岛库存 (§2.5, one way in), what is short is bought
## at the cheapest live ask; salaries in each operator's home currency; the
## canteen's crop rations and 热餐 (§2.2.1). §3.1 demand and term deposits.
## §3.7.1 the credit line: limit off net worth, a floating daily rate, auto
## repayment, everything earned goes to an overdue debt, past twice the limit
## the holdings are sold. The 龙门币 balance itself is the 资金池 (v0.6).

## Per facility level a day, 龙门币 of base price, before the tier's index.
## Calibrated 2026-11-14 with tools/upkeep_model.py (§2.2: about 20% of what two
## runs a day bring in once the base is grown, run 30 on; 2–9% before that).
const UPKEEP_LMD := 2500.0
## The bill grows a little faster than income's index: income per run rises
## within a tier while the bill does not, so the share would fall off otherwise.
const UPKEEP_EXP := 1.6
## facility -> what it eats from the 罗德岛库存, in order: the materials of the
## old bills (stock moved in before, used up first), then its 交易包, the only
## thing bought and moved in now (用户 2026-11-25: 消耗换成包; 农业部、食堂都吃作物包).
const UPKEEP := {
	"workshop": ["异铁碎片", "异铁", "异铁组", "养成材料包"],
	"lab": ["破损装置", "装置", "全新装置", "电子包"],
	"farm": ["酯原料", "聚酸酯", "作物包"],
	"canteen": ["代糖", "糖", "作物包"],
	"warehouse": ["螺栓", "螺母", "钉子", "金属板", "建材包"],
	"outfit": ["研磨石", "化合切削液", "养成材料包"],
	# 燃料储备修订案 v0.6: the hub burns fuel units, from the 燃料储备 (stock["燃料"]),
	# then the warehouse's cans, then bought by the cheapest unit (_pay_fuel).
	"hub": ["燃料"],
}
const UPKEEP_ORDER := ["hub", "warehouse", "outfit", "workshop", "lab", "farm", "canteen"]
const FACILITY_NAMES := {"workshop": "加工部", "lab": "科研部", "farm": "农业部", "canteen": "食堂", "warehouse": "仓储部", "outfit": "整备部", "hub": "基建总控台"}
const TIERS_PER_STEP := 3
## 科研 财务优化: the bill −10%.
const FINANCE_CUT := 0.9
## Salaries: 龙门币 a day per operator before the tier's index, paid in the home currency.
const SALARY_LMD := 1500.0
const HOME := {"amiya_guard": "lmd", "lappland": "sir", "hellagur": "urs", "rosa": "urs", "hoshiguma": "lmd", "lin": "lmd",
	"typhon": "sam", "santalla": "sam", "texas": "sir"}
## §2.4: what stops, in order, while the bill is unpaid.
const STOP_ORDER := ["strategies", "workshop", "farm", "lab"]
## §2.2.1: one base crop a day per operator aboard; the glowing ones are not rations.
const RATION_CROPS := ["舰载麦", "块茎薯", "温室豆"]
const HOT_MEAL_HP := 0.03
## §3.1 / §3.5 a day at the cycle's neutral point.
const DEMAND_RATE := {"lmd": 0.0002, "gold": 0.00015}
const TERM_DAYS := [1, 3, 7]
const TERM_RATE := {1: 0.0003, 3: 0.00045, 7: 0.0006}
const DEPOSIT_ISSUER := {"lmd": "龙门商会", "gold": "喀兰贸易"}
## §3.7 / §3.5: the credit line.
## 玩家资金闭环修订案 v0.6 §3.2: 可露希尔 places ACCOUNT_LEND of the balance in
## the 龙门币 pool and passes its interest on less CLOSURE_FEE.
const ACCOUNT_LEND := 0.8
const CLOSURE_FEE := 0.1
const LOAN_FACTOR := 0.5
const LOAN_FLOOR := 20000
const LOAN_BASE_RATE := 0.001
const LOAN_DEBT_PREMIUM := 0.002
## 阶梯利率 (用户 2026-11-25: 贷款三档的利率按当前设置阶梯上涨): each slice of the
## debt pays base + premium × its share; above the last bound the whole premium.
const LOAN_STEPS := [[10000, 0.0], [50000, 1.0 / 3.0], [200000, 2.0 / 3.0]]
const LOAN_RESEARCH := 0.8
const OVERDUE := 1.5
const SEVERE := 2.0
const RESERVE_DAYS := 3
const KEEP_BILLS := 30
const KEEP_WORTH := 60

var ex: Exchange
## 罗德岛库存: material -> count. Nothing ever comes back out.
var stock := {}
var harvest_to_stock := false
## 龙门币 only, whole (货币精简与取整修订案 v1.0); the 赤金 rate in DEMAND_RATE
## stays as the funds' bond yield. An old save's 赤金 or foreign deposits are
## paid out by Exchange.migrate_money.
var demand := {"lmd": 0}
var terms: Array = []          # {id, cur, amount, rate, days, due}
## v0.6 §3.2: 罗德岛金库 — 龙门币 out of 可露希尔's hands: no interest, not lent,
## not in the money the central bank counts.
var vault := 0
## What the balance has earned at 可露希尔 so far (for the tests and the bill).
var account_interest := 0
var auto_repay := true
var reserve_days := RESERVE_DAYS
var hot_day := -1
var stop_day := -1
var arrears := 0.0
var stopped: Array = []
var bills: Array = []          # {day, items: [{facility, material, from_stock, bought, cost}], salary, rations, hot, stopped, total, interest}
var worth: Array = []          # [day, net worth]
var today_in := 0.0
var today_out := 0.0
var _gold_mark := -1
## Everything the bills took off the balance this session (tests and the offline summary).
var paid_total := 0
var repaid_total := 0
var _next_id := 1
## 时间缩放策划案 v0.2 §6.3: a trading day pays ÷ scale of the design's day.
## What a facility's last bill took over its share (龙门币 of base price), and
## the rations eaten ahead, come off the next days' (whole units, no loss).
var carry := {}
var ration_carry := 0.0

func _init(p_ex: Exchange = null) -> void:
	ex = p_ex

func _game() -> GameManager: return ex.game

func today() -> int: return MarketState.day_key(ex.market.t)

# --- The tier ---------------------------------------------------------------------

## The income tier of the deepest camp unlocked (§2.2).
func tier() -> int:
	var g := _game()
	if g == null or g.research == null: return 0
	return Economy.tier_of(maxi(1, g.research.deepest_camp()))

static func upkeep_index(t: int) -> float:
	return pow(Economy.income_index(t), UPKEEP_EXP)

## What a facility buys and eats now: its pack (the hub: fuel units). `t` is
## kept for the callers; the pack no longer changes with the tier.
static func material_for(facility: String, _t: int = 0) -> String:
	var fam: Array = UPKEEP.get(facility, [])
	return "" if fam.is_empty() else str(fam[-1])

## Facilities that eat `pack` (作物包 feeds both 农业部 and 食堂).
static func eaters(pack: String) -> Array[String]:
	var out: Array[String] = []
	for f in UPKEEP_ORDER:
		if material_for(f) == pack: out.append(f)
	return out

static func unit_lmd(material: String) -> float:
	if material == Fuel.RESERVE: return Fuel.unit_lmd()
	return float(MaterialCatalog.create(material, 1).unit_value * Economy.LMD_PER_VALUE)

## 龙门币 of base price `facility` uses a day now.
func need_lmd(facility: String) -> float:
	var g := _game()
	var level := g.base.facility_level(facility)
	if level <= 0: return 0.0
	var v := UPKEEP_LMD * level * upkeep_index(tier()) * BaseState.day_share()
	if g.base.researched("finance_opt"): v *= FINANCE_CUT
	if facility == "hub" and g.voyage != null and not g.voyage.sailing.is_empty(): v *= 2.0
	return v

func need_units(facility: String) -> int:
	var m := material_for(facility, tier())
	return 0 if m.is_empty() else maxi(0, ceili(_owed(facility) / unit_lmd(m) - 1e-9))

## Today's share less what the last bills took ahead (§6.3).
func _owed(facility: String) -> float:
	return need_lmd(facility) - float(carry.get(facility, 0.0))

# --- 罗德岛库存 (§2.5) --------------------------------------------------------------------

func stock_count(material: String) -> int: return int(stock.get(material, 0))

func _add_stock(material: String, count: int) -> void:
	if count > 0: stock[material] = stock_count(material) + count

func _take_stock(material: String, count: int) -> int:
	var n := mini(count, stock_count(material))
	if n <= 0: return 0
	stock[material] = stock_count(material) - n
	if int(stock[material]) <= 0: stock.erase(material)
	return n

## Why `material` cannot go into the 罗德岛库存 ("" when it can).
func transfer_refusal(material: String, count: int) -> String:
	if count <= 0: return "无效"
	if not can_stock(material): return "不消耗"
	if _game().material_count(material) < count: return "数量不足"
	return ""

## What the base eats: the upkeep families and the ration crops.
static func can_stock(material: String) -> bool:
	if material in RATION_CROPS: return true
	# Fuel is poured in (pour_in), not moved as goods.
	if material == Fuel.RESERVE: return false
	# Only the packs go in now; old materials already in are still eaten.
	for f in UPKEEP:
		if material == material_for(f): return true
	return false

## One way: off the warehouse (and pack in the base) into the 罗德岛库存.
func transfer_in(material: String, count: int) -> bool:
	if ex.blocked() or not transfer_refusal(material, count).is_empty(): return false
	if not _game().consume_materials({material: count}): return false
	_add_stock(material, count)
	return true

## A harvest goes straight in when the switch is on (§2.5).
func harvest_in(crop: String, count: int) -> bool:
	if not harvest_to_stock or not crop in RATION_CROPS: return false
	_add_stock(crop, count)
	return true

## Days the stock of `facility`'s family lasts at today's use.
func days_left(facility: String) -> float:
	var need := need_lmd(facility)
	if need <= 0.0: return INF
	return family_value(facility) / need

## Its old materials, and its share of the pack it shares by today's needs.
func family_value(facility: String) -> float:
	var v := 0.0
	var pack := material_for(facility)
	for m in UPKEEP.get(facility, []):
		if str(m) != pack: v += stock_count(str(m)) * unit_lmd(str(m))
	var all := 0.0
	for f in eaters(pack): all += need_lmd(f)
	var share := need_lmd(facility) / all if all > 0.0 else 1.0 / maxf(1.0, eaters(pack).size())
	return v + stock_count(pack) * unit_lmd(pack) * share

func rations() -> int:
	if _game().base.facility_level("canteen") <= 0: return 0
	return _game().base.roster.size()

## Rations a trading day eats: the roster ÷ scale (§6.3).
func daily_rations() -> float:
	return rations() * BaseState.day_share()

## Whole rations today's meal takes, after what was eaten ahead.
func ration_need() -> int:
	return maxi(0, ceili(daily_rations() - ration_carry - 1e-9))

func crops_in_stock() -> int:
	var n := 0
	for c in RATION_CROPS: n += stock_count(c)
	return n

func ration_days() -> float:
	var r := daily_rations()
	return INF if r <= 0.0 else float(crops_in_stock()) / r

## Market value of the stock now (asks of the cheapest seller, else base price).
func stock_value() -> float:
	var v := 0.0
	for m in stock: v += stock_count(str(m)) * unit_lmd(str(m))
	return v

# --- 热餐 (§2.2.1) ------------------------------------------------------------------------

func hot_meal() -> bool: return hot_day >= 0 and hot_day == today()
func supply_stopped() -> bool: return stop_day >= 0 and stop_day == today()

## Takes today's rations, cheapest crops first. False (and nothing taken) when short.
func _eat_rations() -> bool:
	if rations() <= 0: return false
	var need := ration_need()
	if crops_in_stock() < need: return false
	ration_carry += need - daily_rations()
	var order := RATION_CROPS.duplicate()
	order.sort_custom(func(a, b): return unit_lmd(a) < unit_lmd(b) or (unit_lmd(a) == unit_lmd(b) and RATION_CROPS.find(a) < RATION_CROPS.find(b)))
	var left := need
	for c in order: left -= _take_stock(c, left)
	return true

## 开饭: the rations made up today serve at once (§2.2.1).
func serve_refusal() -> String:
	if rations() <= 0: return "需要食堂"
	if hot_meal(): return "已开饭"
	if crops_in_stock() < ration_need(): return "作物不足"
	return ""

func serve_now() -> bool:
	if ex.blocked() or not serve_refusal().is_empty(): return false
	if not _eat_rations(): return false
	hot_day = today()
	stop_day = -1
	if not bills.is_empty() and int(bills[-1].day) == today():
		bills[-1].hot = true
		bills[-1].rations = daily_rations()
	return true

# --- The daily bill (§2) ------------------------------------------------------------------

## The cheapest seller of `material` now: {faction, unit_lmd, currency, unit, market} or {}.
func cheapest(material: String) -> Dictionary:
	var best := {}
	for f in FactionCatalog.ORDER:
		var q := ex.quote_buy(str(f), material)
		if not q.ok: continue
		var each := Exchange.live_lmd(str(q.currency), float(q.unit))
		if best.is_empty() or each < float(best.unit_lmd):
			best = {"faction": str(f), "unit_lmd": each, "currency": str(q.currency), "unit": float(q.unit), "market": str(q.get("market", ""))}
	return best

## What one family's day costs: from the stock, lowest tier first by value, the
## rest bought as today's tier (or the next one on sale).
func _pay_family(facility: String, out: Dictionary) -> float:
	if facility == "hub": return _pay_fuel(out)
	if need_lmd(facility) <= 0.0: return 0.0
	var owed := _owed(facility)
	if owed <= 0.0:
		carry[facility] = -owed
		return 0.0
	var need := owed
	var fam: Array = UPKEEP[facility]
	var used := {}
	for m in fam:
		if need <= 0.0: break
		var each := unit_lmd(str(m))
		var n := mini(stock_count(str(m)), ceili(need / each))
		if n > 0:
			_take_stock(str(m), n)
			used[str(m)] = n
			need -= n * each
	var bought := 0
	var cost := 0.0
	var material := material_for(facility, tier())
	if need > 0.0:
		# Only the pack is bought (交易包修订案: the exchange trades packs).
		var seller := cheapest(material)
		if not seller.is_empty():
			bought = ceili(need / unit_lmd(material))
			cost = float(seller.unit_lmd) * bought
			# v0.6 第四期: the seller is paid what the bill pays it (_charge), not now.
			if not str(seller.market).is_empty(): ex.market.add_flow(str(seller.market), unit_lmd(material) * bought, "rhodes_upkeep", 0.0)
			need -= bought * unit_lmd(material)
	# Whole units: what they came to over the share is the next days' (§6.3;
	# at scale 1 each day rounds up on its own, as before).
	carry[facility] = maxf(0.0, -need) if BaseState.time_scale > 1 else 0.0
	out.items.append({"facility": facility, "material": material, "from_stock": used, "bought": bought, "cost": roundi(cost), "seller": str(seller_of(material)) if bought > 0 else ""})
	return cost

# --- 燃料储备 (燃料储备修订案 v0.6) -----------------------------------------------------

func fuel_reserve() -> int: return stock_count(Fuel.RESERVE)

func add_fuel(units: int) -> void: _add_stock(Fuel.RESERVE, units)

## The 燃料罐 on the warehouse's shelves and in its cases (not the pack or safe bag).
func warehouse_tanks() -> Array[Item]:
	var out: Array[Item] = []
	for item in _game().stash:
		if Fuel.is_tank(item): out.append(item)
	return out

func tank_fuel() -> int:
	var n := 0
	for t in warehouse_tanks(): n += t.fuel
	return n

## What the base can burn without buying: the reserve and the warehouse's cans.
func fuel_on_hand() -> int: return fuel_reserve() + tank_fuel()

## Takes up to `units`: the reserve first, then the warehouse's cans, the
## emptiest first so the full ones stay for builds (§4). {reserve, tanks, short}.
func take_fuel(units: int) -> Dictionary:
	var from_reserve := _take_stock(Fuel.RESERVE, units)
	var left := units - from_reserve
	var from_tanks := 0
	var tanks := warehouse_tanks().filter(func(t): return t.fuel > 0)
	tanks.sort_custom(func(a, b): return a.fuel < b.fuel)
	for t: Item in tanks:
		if left <= 0: break
		var n := mini(left, t.fuel)
		Fuel.set_fill(t, t.fuel - n)
		left -= n
		from_tanks += n
	return {"reserve": from_reserve, "tanks": from_tanks, "short": left}

## The cheapest fuel on sale now, per unit: barrels, full cans less the can, or
## 固体燃料 (§4). {faction, unit_lmd, material, market} or {}.
func cheapest_fuel() -> Dictionary:
	var best := {}
	for lot in [[Fuel.BARREL, Fuel.BARREL_UNITS, 0.0], [Fuel.TANK, Fuel.TANK_FULL, Fuel.TANK_SHELL * Economy.LMD_PER_VALUE], [Fuel.SOLID, Fuel.SOLID_UNITS, 0.0]]:
		var seller := cheapest(str(lot[0]))
		if seller.is_empty(): continue
		var each := maxf(0.0, float(seller.unit_lmd) - float(lot[2])) / float(lot[1])
		if best.is_empty() or each < float(best.unit_lmd):
			best = {"faction": seller.faction, "unit_lmd": each, "material": str(lot[0]), "market": str(seller.market)}
	return best

## Burns `units` for the base: what is held first, the rest bought at the
## cheapest unit (at base price when nobody sells). {reserve, tanks, bought, cost}.
func burn_fuel(units: int) -> Dictionary:
	var got := take_fuel(maxi(0, units))
	var bought := int(got.short)
	var cost := 0.0
	var who := ""
	if bought > 0:
		var seller := cheapest_fuel()
		cost = (float(seller.unit_lmd) if not seller.is_empty() else Fuel.unit_lmd()) * bought
		if not seller.is_empty() and not str(seller.market).is_empty(): ex.market.add_flow(str(seller.market), Fuel.unit_lmd() * bought, "rhodes_upkeep", 0.0)
		who = str(seller.get("faction", ""))
	return {"reserve": int(got.reserve), "tanks": int(got.tanks), "bought": bought, "cost": cost, "seller": who}

## The hub's day (§4): its units, held fuel first.
func _pay_fuel(out: Dictionary) -> float:
	if need_lmd("hub") <= 0.0: return 0.0
	var units := need_units("hub")
	carry["hub"] = maxf(0.0, units * unit_lmd(Fuel.RESERVE) - _owed("hub")) if BaseState.time_scale > 1 else 0.0
	if units <= 0: return 0.0
	var r := burn_fuel(units)
	var used := {}
	if int(r.reserve) > 0: used["燃料储备"] = int(r.reserve)
	if int(r.tanks) > 0: used[Fuel.TANK] = int(r.tanks)
	out.items.append({"facility": "hub", "material": Fuel.RESERVE, "from_stock": used, "bought": int(r.bought), "cost": roundi(float(r.cost)), "seller": str(r.seller)})
	return float(r.cost)

## Why `item` cannot be poured into the reserve ("" when it can).
func pour_refusal(item: Item) -> String:
	if ex.blocked(): return "只读"
	if not Fuel.is_fuel(item): return "不是燃料"
	if Fuel.units_of(item) <= 0: return "空罐"
	var g := _game()
	if not (g.stash.has(item) or (g.in_base and (g.inventory.items.has(item) or g.safe_bag.items.has(item)))): return "不在仓库"
	return ""

## One way into the 燃料储备: a can's fuel (the can stays, empty) or a whole
## 固体燃料 stack (§2). Returns the units poured.
func pour_in(item: Item) -> int:
	if not pour_refusal(item).is_empty(): return 0
	var units := Fuel.units_of(item)
	if Fuel.is_tank(item): Fuel.set_fill(item, 0)
	elif not _game()._hand_over(item): return 0
	add_fuel(units)
	return units

## Every can and 固体燃料 in the warehouse into the reserve.
func pour_all() -> int:
	var n := 0
	for item in _game().stash.duplicate():
		if Fuel.is_fuel(item) and Fuel.units_of(item) > 0: n += pour_in(item)
	return n

## A save's 燃料包 (gone, §3): OLD_PACK_UNITS each into the reserve, with a mail.
func migrate_fuel_packs() -> int:
	var g := _game()
	var packs := 0
	for item in g.stash.duplicate():
		if item.material_id == Fuel.OLD_PACK and g._hand_over(item): packs += item.quantity
	for bag in [g.inventory, g.safe_bag]:
		for item in bag.items.duplicate():
			if item.material_id == Fuel.OLD_PACK:
				bag.remove(item)
				packs += item.quantity
	if packs <= 0: return 0
	add_fuel(packs * Fuel.OLD_PACK_UNITS)
	if g.has_method("broadcast"): g.broadcast("PRTS：燃料包 ×%d → 燃料储备 +%d" % [packs, packs * Fuel.OLD_PACK_UNITS])
	return packs

## Salaries at the live rate of each home currency (§2.2).
func salary_lmd() -> float:
	var total := 0.0
	var idx := Economy.income_index(tier())
	for id in _game().base.roster:
		var cur := str(HOME.get(str(id), "lmd"))
		var amount := Exchange.from_lmd(cur, SALARY_LMD * idx * BaseState.day_share())
		total += Exchange.live_lmd(cur, amount)
	return total

## v0.6 第四期: the salaries by each operator's home region (its currency's).
func salary_by_region() -> Dictionary:
	var out := {}
	var idx := Economy.income_index(tier())
	for id in _game().base.roster:
		var cur := str(HOME.get(str(id), "lmd"))
		var r := MarketMoney._home(cur)
		if r.is_empty(): r = "lungmen"
		var amount := Exchange.live_lmd(cur, Exchange.from_lmd(cur, SALARY_LMD * idx * BaseState.day_share()))
		out[r] = float(out.get(r, 0.0)) + amount
	return out

## The seller of `material` today (the cheapest), "" when none.
func seller_of(material: String) -> String:
	return str(cheapest(material).get("faction", ""))

## The 08:00 boundary (Exchange._new_day): the bill, rations, deposits, the loan.
func new_day() -> void:
	var g := _game()
	if g == null or g.base == null: return
	var bill := {"day": today(), "items": [], "salary": 0, "rations": 0, "hot": false, "stopped": [], "total": 0, "interest": 0, "borrowed": 0}
	var total := 0.0
	for f in UPKEEP_ORDER: total += _pay_family(f, bill)
	var sal := salary_lmd()
	bill.salary = roundi(sal)
	total += sal
	bill.total = roundi(total)
	# v0.6 第四期 §3.6: who the bill pays — each pack's seller, each operator's
	# home (their pay to its households, its income tax to its treasury).
	var dues: Array = []
	for it in bill.items:
		if float(it.cost) > 0.0: dues.append(["faction:" + str(it.seller) if not str(it.get("seller", "")).is_empty() else "world", float(it.cost)])
	var by_home := salary_by_region()
	for r in by_home: dues.append(["wages:" + str(r), float(by_home[r])])
	_charge(total, bill, dues)
	# The canteen's rations and 热餐.
	if rations() > 0:
		if _eat_rations():
			hot_day = today()
			stop_day = -1
			bill.rations = daily_rations()
			bill.hot = true
		else:
			hot_day = -1
			stop_day = today()
	else:
		hot_day = -1
		stop_day = -1
	_mature_terms()
	_deposit_interest()
	_balance_interest()
	bill.interest = _loan_interest()
	if auto_repay: _auto_repay(bill)
	bill.stopped = stopped.duplicate()
	bills.append(bill)
	if bills.size() > KEEP_BILLS: bills = bills.slice(bills.size() - KEEP_BILLS)
	worth.append([today(), roundi(net_worth())])
	if worth.size() > KEEP_WORTH: worth = worth.slice(worth.size() - KEEP_WORTH)
	today_in = 0.0
	today_out = 0.0
	_mail_bill(bill)

## What the bills still owe, by party (v0.6 第四期: paid pro rata when there is money).
var owed := {}

func _charge(total: float, bill: Dictionary, dues: Array = []) -> void:
	var g := _game()
	var lmd := ceili(total)
	if g.gold < lmd:
		var short := lmd - g.gold
		var can := maxi(0, loan_limit() - ex.loan) if not loan_locked() else 0
		var take := mini(short, can)
		if take > 0:
			ex.loan += take
			_from_closure(take)
			bill.borrowed = take
	var paid := mini(lmd, g.gold)
	_pay_parties(paid, lmd, dues)
	paid_total += paid
	today_out += paid
	arrears += lmd - paid
	_update_stops()

## Rhodes pays `paid` of `due`: each party its share; what is short is owed it.
func _pay_parties(paid: int, due: int, dues: Array) -> void:
	var g := _game()
	var m := ex.market
	RhodesLedger.begin()
	g.gold -= paid
	RhodesLedger.end()
	var sum := 0.0
	for d in dues: sum += float(d[1])
	# The rounding up of the bill, and anything not itemised: the services.
	if float(due) > sum: dues = dues + [["services", float(due) - sum]]
	sum = maxf(sum, float(due))
	var share := float(paid) / sum if sum > 0.0 else 0.0
	for d in dues:
		var x := float(d[1])
		if m != null and RhodesLedger.inside(m): RhodesLedger.settle(m, str(d[0]), x * share)
		if share < 1.0: owed[str(d[0])] = float(owed.get(str(d[0]), 0.0)) + x * (1.0 - share)

func _update_stops() -> void:
	stopped.clear()
	if arrears <= 0.5: return
	stopped = STOP_ORDER.duplicate()

func facility_stopped(id: String) -> bool:
	return arrears > 0.5 and id in stopped

## Arrears are paid as soon as there is money.
func _pay_arrears() -> void:
	if arrears <= 0.5: return
	var g := _game()
	var pay := mini(ceili(arrears), g.gold)
	if pay <= 0: return
	# v0.6 第四期: to whom it was owed, pro rata.
	var dues: Array = []
	for k in owed: dues.append([str(k), float(owed[k])])
	var all := 0.0
	for d in dues: all += float(d[1])
	owed.clear()
	_pay_parties(pay, maxi(pay, ceili(all)), dues)
	arrears = maxf(0.0, arrears - pay)
	if arrears <= 0.5: owed.clear()
	_update_stops()

func _mail_bill(bill: Dictionary) -> void:
	var g := _game()
	if not g.has_method("broadcast") or not ex.unlocked(): return
	var line := "PRTS：运营账单 %s 龙门币%s%s" % [Economy.format(int(bill.total)), "  热餐" if bill.hot else ("  停发补给" if rations() > 0 else ""), ("  欠费 %s" % Economy.format(roundi(arrears))) if arrears > 0.5 else ""]
	g.broadcast(line)

# --- Deposits (§3.1) ----------------------------------------------------------------------

## The cycle's lift on deposit rates (±30%, §3.6); 1 before the cycle runs.
func cycle_mult() -> float:
	return ex.market.econ.deposit_mult() if ex.market.econ != null and ex.market.actors_on else 1.0

## Rates a trading day: the design's ÷ scale (§6.3).
## v0.6 第二期 §3.4 C: they follow the policy rate (MarketMonetary.deposit_year:
## the policy rate less the banks' margin; the terms a few points over); the
## fixed table only before the world runs.
func _live() -> bool:
	return ex.market != null and ex.market.actors_on and ex.market.credit != null

func demand_rate(cur: String) -> float:
	if _live(): return MarketMonetary.deposit_year(ex.market, cur) / 365.0 * BaseState.day_share()
	return float(DEMAND_RATE.get(cur, 0.0)) * cycle_mult() * BaseState.day_share()

func term_rate(days: int) -> float:
	if _live(): return MarketMonetary.term_year(ex.market, days) / 365.0 * BaseState.day_share()
	return float(TERM_RATE.get(days, 0.0)) * cycle_mult() * BaseState.day_share()

# --- 可露希尔 and Rhodes' money (v0.6 §3.2) --------------------------------------------------

func _mk() -> MarketState: return ex.market

func _ensure_closure() -> void:
	if _mk() != null and _mk().clearing != null: RhodesLedger.seed_closure(_mk(), float(maxi(LOAN_FLOOR, loan_limit())))

## 可露希尔 lends `lmd` to Rhodes (her cash, then the pool, then the central bank).
func _from_closure(lmd: int) -> void:
	_ensure_closure()
	RhodesLedger.begin()
	RhodesLedger.closure_pay(_mk(), lmd)
	_game().gold += lmd
	RhodesLedger.end()

## Rhodes pays `lmd` back to 可露希尔.
func _to_closure(lmd: int) -> void:
	if lmd <= 0: return
	_ensure_closure()
	RhodesLedger.begin()
	_game().gold -= lmd
	RhodesLedger.closure_take(_mk(), lmd)
	RhodesLedger.end()

## Interest owed to Rhodes on what she keeps with 可露希尔: out of the 龙门币
## pool's interest, then her own cash. Returns the whole 龙门币 paid.
func _interest_due(lmd: float) -> int:
	var whole := roundi(lmd)
	if whole <= 0: return 0
	var m := _mk()
	if m != null and m.clearing != null:
		var pot := float(m.clearing.pools.get(CreditPool.LMD, 0.0))
		var from_pot := minf(pot, float(whole))
		m.clearing.pools[CreditPool.LMD] = pot - from_pot
		if float(whole) - from_pot > 0.0:
			_ensure_closure()
			RhodesLedger.closure_pay(m, float(whole) - from_pot)
	return whole

## Moves 龙门币 between the balance and the 金库 (both Rhodes': nothing to settle).
func vault_in(amount: int) -> bool:
	if ex.blocked() or amount <= 0 or _game().gold < amount: return false
	RhodesLedger.begin()
	_game().gold -= amount
	vault += amount
	RhodesLedger.end()
	return true

func vault_out(amount: int) -> bool:
	if ex.blocked() or amount <= 0 or vault < amount: return false
	RhodesLedger.begin()
	vault -= amount
	_game().gold += amount
	RhodesLedger.end()
	return true

## The balance's day at 可露希尔: ACCOUNT_LEND of it lent, the interest less her fee.
func _balance_interest() -> void:
	var g := _game()
	if g.gold <= 0: return
	var gain := g.gold * ACCOUNT_LEND * demand_rate("lmd") * (1.0 - CLOSURE_FEE)
	RhodesLedger.begin()
	var paid := _interest_due(gain)
	g.gold += paid
	RhodesLedger.end()
	account_interest += paid
	today_in += paid

func deposit(cur: String, amount: float) -> bool:
	var whole := roundi(amount)
	if ex.blocked() or cur != "lmd" or whole <= 0: return false
	RhodesLedger.begin()
	var ok := ex.pay(cur, whole)
	if ok: demand.lmd = int(demand.get("lmd", 0)) + whole
	RhodesLedger.end()
	return ok

func withdraw(cur: String, amount: float) -> bool:
	var whole := roundi(amount)
	if ex.blocked() or cur != "lmd" or whole <= 0 or int(demand.get("lmd", 0)) < whole: return false
	RhodesLedger.begin()
	demand.lmd = int(demand.lmd) - whole
	ex.credit(cur, whole)
	RhodesLedger.end()
	return true

func open_term(cur: String, amount: float, days: int) -> bool:
	var whole := roundi(amount)
	if ex.blocked() or cur != "lmd" or not days in TERM_DAYS or whole <= 0: return false
	RhodesLedger.begin()
	var ok := ex.pay(cur, whole)
	RhodesLedger.end()
	if not ok: return false
	terms.append({"id": _next_id, "cur": cur, "amount": whole, "rate": term_rate(days), "days": days, "due": today() + days})
	_next_id += 1
	return true

## Early: the principal back, the interest forfeit.
func break_term(id: int) -> bool:
	if ex.blocked(): return false
	for d in terms:
		if int(d.id) == id:
			RhodesLedger.begin()
			terms.erase(d)
			ex.credit(str(d.cur), float(d.amount))
			RhodesLedger.end()
			return true
	return false

func _mature_terms() -> void:
	for d in terms.duplicate():
		if int(d.due) <= today():
			RhodesLedger.begin()
			terms.erase(d)
			var gain := _interest_due(float(d.amount) * pow(1.0 + float(d.rate), int(d.days)) - float(d.amount))
			ex.credit(str(d.cur), float(d.amount) + gain)
			RhodesLedger.end()
			today_in += Exchange.live_lmd(str(d.cur), gain)

## A day's interest on the demand deposit, rounded on its own (no remainder kept).
func _deposit_interest() -> void:
	for cur in demand.keys():
		var held := int(demand[cur])
		if held <= 0: continue
		RhodesLedger.begin()
		var gain := _interest_due(held * demand_rate(str(cur)))
		demand[cur] = held + gain
		RhodesLedger.end()
		today_in += Exchange.live_lmd(str(cur), gain)

func deposits_lmd() -> float:
	var v := 0.0
	for cur in demand: v += Exchange.live_lmd(str(cur), float(demand[cur]))
	for d in terms: v += Exchange.live_lmd(str(d.cur), float(d.amount))
	return v

# --- Net worth (§3.7) ---------------------------------------------------------------------

## Everything at the live rate less the debt, the 罗德岛库存 included.
func net_worth() -> float:
	return ex.account_value() + deposits_lmd() + holdings_lmd() + stock_value() + vault

## Securities and strategies (P3–P5), at market.
func holdings_lmd() -> float:
	var v := 0.0
	if ex.securities != null: v += ex.securities.value_lmd()
	if ex.strategies != null: v += ex.strategies.value_lmd()
	return v

# --- The credit line (§3.7, §3.7.1) -------------------------------------------------------

# --- v0.6 第六期 §3.9: Rhodes' credit rating ------------------------------------------------

## The grade's share of the credit line, and a notch's spread a year (Q37 / Q4).
const RATING_FACTOR := {"AAA": 1.0, "AA": 0.95, "A": 0.9, "BBB": 0.8, "BB": 0.65, "B": 0.5, "CCC": 0.35, "C": 0.2}
const RATING_NOTCH := 0.005
## A mark (an overdue day's fifth, a forced sale, a margin call unmet) costs MARK_POINTS;
## marks fade MARK_FADE a day.
const MARK_POINTS := 12.0
const MARK_FADE := 0.97
var rating := ""
var marks := 0.0

func rating_score() -> float:
	var nw := net_worth()
	var lev := float(ex.loan) / maxf(nw + float(ex.loan), 1.0)
	var size := clampf((log(maxf(nw, 1.0)) / log(10.0) - 5.0) / 3.0, 0.0, 1.0)
	return 84.0 - 80.0 * lev - MARK_POINTS * marks + 10.0 * size

static func grade_of(score: float) -> String:
	var bands := [[90.0, "AAA"], [80.0, "AA"], [70.0, "A"], [60.0, "BBB"], [50.0, "BB"], [40.0, "B"], [25.0, "CCC"]]
	for b in bands:
		if score >= float(b[0]): return str(b[1])
	return "C"

func grade() -> String:
	if rating.is_empty(): rating = grade_of(rating_score())
	return rating

## Notches under AAA.
func notches() -> int:
	return maxi(0, MarketRatings.GRADES.find(grade()))

## A mark against her (an overdue day, a forced sale, a margin call unmet).
func mark(amount := 1.0) -> void:
	marks += amount
	_regrade()

func rating_day() -> void:
	if ex.loan > 0 and loan_locked(): marks += 0.2
	else: marks *= MARK_FADE
	_regrade()

func _regrade() -> void:
	var was := grade()
	rating = grade_of(rating_score())
	if rating != was and ex.market != null:
		var down := MarketRatings.GRADES.find(rating) > MarketRatings.GRADES.find(was)
		ex.market.post_news("罗德岛信用评级%s至 %s" % ["下调" if down else "上调", rating], "罗德岛", [], {})

func loan_limit() -> int:
	var base := maxf(0.0, net_worth() - stock_value()) * LOAN_FACTOR * float(RATING_FACTOR.get(grade(), 1.0))
	var limit := maxi(LOAN_FLOOR, roundi(base))
	return roundi(limit * 1.5) if _game().base.researched("loan_terms") else limit

## The day's rate on `debt`: the credit pool's base plus the premium of each
## slice it reaches (LOAN_STEPS), blended over the whole debt.
func loan_rate(debt: int = -1) -> float:
	if debt < 0: debt = ex.loan
	var base: float = ex.market.credit.base_rate(ex.market) if ex.market.credit != null and ex.market.actors_on else LOAN_BASE_RATE
	var r := base + LOAN_DEBT_PREMIUM * step_share(debt) + notches() * RATING_NOTCH / 365.0
	if _game().base.researched("loan_terms"): r *= LOAN_RESEARCH
	return r * BaseState.day_share()

## The premium's share on `debt`: each slice at its step's share, averaged (0 when nothing owed).
static func step_share(debt: int) -> float:
	if debt <= 0: return 0.0
	var paid := 0.0
	var below := 0
	for st in LOAN_STEPS:
		var top := int(st[0])
		paid += float(clampi(debt, below, top) - below) * float(st[1])
		below = top
	paid += float(maxi(0, debt - below))
	return paid / float(debt)

## The day's rate one slice pays: step `i` of LOAN_STEPS, or past them all.
func step_rate(i: int) -> float:
	var base: float = ex.market.credit.base_rate(ex.market) if ex.market.credit != null and ex.market.actors_on else LOAN_BASE_RATE
	var share := float(LOAN_STEPS[i][1]) if i < LOAN_STEPS.size() else 1.0
	var r := base + LOAN_DEBT_PREMIUM * share
	if _game().base.researched("loan_terms"): r *= LOAN_RESEARCH
	return r * BaseState.day_share()

func loan_locked() -> bool:
	return ex.loan > roundi(loan_limit() * OVERDUE)

func severe() -> bool:
	return ex.loan > roundi(loan_limit() * SEVERE)

func borrow(amount: int) -> bool:
	if ex.blocked(): return false
	if amount <= 0 or loan_locked() or ex.loan + amount > loan_limit(): return false
	# v0.6 §3.2: and what 可露希尔 can raise (her cash and the pool's room; the
	# central bank stands behind her, so this only bites when both are dry).
	if _mk() != null and _mk().clearing != null:
		_ensure_closure()
		if float(amount) > RhodesLedger.closure_room(_mk()) and _mk().credit != null and not _mk().credit.can_lend(float(amount)): return false
	ex.loan += amount
	_from_closure(amount)
	_gold_mark = _game().gold
	return true

func repay(amount: int) -> bool:
	if ex.blocked(): return false
	amount = mini(amount, ex.loan)
	if amount <= 0 or _game().gold < amount: return false
	_to_closure(amount)
	ex.loan -= amount
	_gold_mark = _game().gold
	return true

## Compounded once a trading day; a 商业联合会担保函 waives the day (§3.7.1).
func _loan_interest() -> int:
	if ex.loan <= 0: return 0
	var g := _game()
	if g.base.stock().any(func(i): return i.material_id == "商业联合会担保函") and g.base.take_material("商业联合会担保函", 1): return 0
	var before := ex.loan
	ex.loan = ceili(ex.loan * (1.0 + loan_rate()))
	return ex.loan - before

func reserve() -> int:
	var last := float(bills[-1].total) if not bills.is_empty() else 0.0
	return roundi(last * reserve_days)

func _auto_repay(bill: Dictionary) -> void:
	if ex.loan <= 0: return
	var spare := _game().gold - reserve()
	if spare <= 0: return
	var pay := mini(spare, ex.loan)
	_to_closure(pay)
	ex.loan -= pay
	repaid_total += pay
	bill["repaid"] = pay

## Every step: arrears first; an overdue debt takes all 龙门币 income; past
## twice the limit the holdings are sold back to 1.5× (§3.7.1).
func step() -> void:
	var g := _game()
	if g == null: return
	if _gold_mark < 0: _gold_mark = g.gold
	var gained := g.gold - _gold_mark
	if gained > 0: today_in += gained
	_pay_arrears()
	if ex.loan > 0 and loan_locked() and g.gold > _gold_mark:
		var take := mini(g.gold - maxi(_gold_mark, 0), ex.loan)
		if take > 0:
			_to_closure(take)
			ex.loan -= take
			repaid_total += take
	if ex.loan > 0 and severe(): liquidate()
	_gold_mark = g.gold

## Sells in the plan's order until the debt is back to 1.5× the limit:
## strategies → shares, bonds, funds → term deposits → demand deposits.
func liquidate() -> void:
	mark()
	var target := func(): return ex.loan <= roundi(loan_limit() * OVERDUE)
	if ex.strategies != null and not target.call(): ex.strategies.liquidate_all("强制变卖")
	if ex.securities != null and not target.call(): ex.securities.liquidate_until(target)
	for d in terms.duplicate():
		if target.call(): break
		RhodesLedger.begin()
		terms.erase(d)
		ex.credit(str(d.cur), float(d.amount))
		RhodesLedger.end()
	for cur in demand.keys():
		if target.call(): break
		var held := float(demand[cur])
		if held > 0.0:
			RhodesLedger.begin()
			demand[cur] = 0
			ex.credit(str(cur), held)
			RhodesLedger.end()
	# What came in pays the debt.
	var g := _game()
	var pay := mini(g.gold, ex.loan)
	_to_closure(pay)
	ex.loan -= pay
	g.broadcast("PRTS：欠款超过额度两倍，已变卖持仓还款。")

# --- Saving -------------------------------------------------------------------------------

func to_data() -> Dictionary:
	return {"stock": stock.duplicate(), "harvest_to_stock": harvest_to_stock, "demand": demand.duplicate(), "terms": terms.duplicate(true),
		"auto_repay": auto_repay, "reserve_days": reserve_days, "hot_day": hot_day, "stop_day": stop_day, "arrears": arrears, "owed": owed.duplicate(), "rating": rating, "marks": marks,
		"stopped": stopped.duplicate(), "bills": bills.duplicate(true), "worth": worth.duplicate(true), "today_in": today_in, "today_out": today_out, "next_id": _next_id,
		"carry": carry.duplicate(), "ration_carry": ration_carry, "vault": vault}

func load_data(d: Dictionary) -> void:
	stock = {}
	var s: Variant = d.get("stock", {})
	if s is Dictionary:
		for m in s:
			if int(s[m]) <= 0: continue
			# Cans and 固体燃料 moved in before the 燃料储备 are its units now (§7).
			if str(m) == Fuel.TANK: _add_stock(Fuel.RESERVE, int(s[m]) * Fuel.TANK_FULL)
			elif str(m) == Fuel.SOLID: _add_stock(Fuel.RESERVE, int(s[m]) * Fuel.SOLID_UNITS)
			elif str(m) == Fuel.RESERVE or MaterialCatalog.MATERIALS.has(str(m)): _add_stock(str(m), int(s[m]))
	harvest_to_stock = bool(d.get("harvest_to_stock", false))
	demand = {"lmd": 0}
	var dm: Variant = d.get("demand", {})
	if dm is Dictionary:
		for cur in dm:
			# Whole 龙门币; anything else is an old save's, for Exchange.migrate_money.
			if str(cur) == "lmd": demand.lmd = maxi(0, roundi(float(dm[cur])))
			elif cur in DEMAND_RATE and float(dm[cur]) > 0.0: demand[cur] = float(dm[cur])
	terms = (d.get("terms", []) as Array).duplicate(true) if d.get("terms") is Array else []
	auto_repay = bool(d.get("auto_repay", true))
	reserve_days = clampi(int(d.get("reserve_days", RESERVE_DAYS)), 0, 30)
	hot_day = int(d.get("hot_day", -1))
	carry = (d.get("carry", {}) as Dictionary).duplicate() if d.get("carry") is Dictionary else {}
	ration_carry = float(d.get("ration_carry", 0.0))
	stop_day = int(d.get("stop_day", -1))
	arrears = maxf(0.0, float(d.get("arrears", 0.0)))
	owed = (d.get("owed", {}) as Dictionary).duplicate() if d.get("owed") is Dictionary else {}
	rating = str(d.get("rating", ""))
	marks = maxf(0.0, float(d.get("marks", 0.0)))
	stopped = (d.get("stopped", []) as Array).duplicate() if d.get("stopped") is Array else []
	bills = (d.get("bills", []) as Array).duplicate(true) if d.get("bills") is Array else []
	worth = (d.get("worth", []) as Array).duplicate(true) if d.get("worth") is Array else []
	today_in = float(d.get("today_in", 0.0))
	today_out = float(d.get("today_out", 0.0))
	_next_id = maxi(1, int(d.get("next_id", 1)))
	vault = maxi(0, int(d.get("vault", 0)))
	_gold_mark = -1
