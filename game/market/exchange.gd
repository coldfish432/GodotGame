class_name Exchange
extends RefCounted

## The Doctor's account at the exchange (势力与交易所策划案_v0_7.md §1, §5–§11):
## the 赤金 account held by 喀兰贸易, relations with the factions, spot trades,
## orders, forwards (physical delivery), CFDs (cash-settled, profit uncapped),
## 可露希尔's loan, the money changer and 企鹅物流 shipments. 龙门币 stay in
## GameManager.gold; everything here works through `game`.
##
## Prices: an item's base is its 交付价 (Economy.price). A faction pays
## base × preference × bid, less slippage and the remote fee; a 赤金 or
## foreign-currency faction converts at the fixed base (§4; 莱茵生命 in 金券,
## 地区货币策划案 §1.5). Leverage follows Japan's caps by kind of underlying
## (地区货币策划案 §9), losses stop at the margin: the balance never goes
## negative (用户: 不做穿仓负余额).

## Relation ranks climb like Grim Dawn's reputation (沙盘航行策划案 §1, 用户
## 2026-10-19): each rank needs more than the last. RANK_AT[r] is where Rr starts.
const RANK_AT := [0, 150, 500, 1000, 2500, 5000]
## What each rank is called (用户 2026-11-02: 声望等级改为具体名称).
const RANK_NAMES := ["冷漠", "中立", "友好", "尊敬", "崇敬", "崇拜"]
## 势力声望解锁策划案 v0.1 (用户 2026-11-02 拍板). §2.1: what each rank pays
## and fetches (用户 2026-11-25: no floor, buying low and selling high is allowed).
const RANK_BUY := [1.05, 1.0, 0.97, 0.94, 0.91, 0.88]
const RANK_SELL := [0.95, 1.0, 1.01, 1.02, 1.03, 1.05]
## §2.2: a special one rank above its door −10%, two and more −20%.
const SPECIAL_OFF := [1.0, 0.9, 0.8]
const RELATION_MAX := 5000
## Where each faction starts, by its attitude to Rhodes in the story (用户
## 2026-11-02, 势力声望解锁策划案 §2.6; the same tiers as RELATION_EXPECTED):
## 喀兰贸易 and 萨米 are old friends (友好); 龙门商会, 莱茵生命 and 企鹅物流 trade
## with Rhodes under agreements, 鼠王 keeps an eye on it (中立); 卡西米尔's
## tolerance is for show, 乌萨斯's mines hate the infected and 整合运动's
## remnants have fought Rhodes (冷漠). Old saves are raised to these once.
const START_RELATIONS := {"karlan": 500, "sami": 500, "lungmen": 300, "rhine": 300, "penguin": 300, "rat": 150,
	"kazimierz": 100, "ursus": 0, "reunion": 0}
## Above its expected value a relation is corrected every trading day by
## E × (DRIFT_BASE + DRIFT_PER_1000 × E / 1000), E the excess (用户 2026-10-19),
## a tenth of the first rates (用户 2026-11-24: 势力关系修正太高了，/10差不多).
const DRIFT_BASE := 0.001
const DRIFT_PER_1000 := 0.001
## Saves before the ladder had 100 a rank up to 500.
const OLD_RANK_STEP := 100
const RELATION_SCALE := 2
const REMOTE_FEE := 0.04
const FEE_STEP := 0.005
const FEE_MIN := 0.01
const SLIP_MAX := 0.3
## A faction's buying price stays this much under its selling price for the same thing.
const ARB_GAP := 0.02
## Forwards (§8): terms in seconds and their premium; leverage needs this rank.
const TERMS := [3600, 14400, 86400, 259200]
const TERM_NAMES := ["1 小时", "4 小时", "1 日", "3 日"]
const TERM_PREMIUM := [0.005, 0.01, 0.02, 0.04]
## Leverage by kind (地区货币策划案 §9.2, 用户 2026-10-25: 杠杆用现实日本的限制):
## a rate book is FX (25×), a faction composite a stock index (10×), a goods
## book and every forward a commodity (20×; contraband the same, 拍板 #7).
## The n-th step needs relation rank n.
const LEVERAGE_STEPS := {"fx": [1, 5, 10, 15, 20, 25], "index": [1, 2, 3, 5, 8, 10], "goods": [1, 3, 5, 10, 15, 20]}
## 差价合约的杠杆 (用户 2026-11-24: 持仓不设上限，倍率做成滑动选取，最高888，
## 不再被势力态度限制): any whole number 1–888 on every underlying, at any rank.
## Forwards keep their steps and ranks.
const CFD_LEVERAGE_MAX := 888
## Opening a forward: of the notional, whatever the leverage (§9.4).
const FORWARD_FEE := 0.005
const FORWARD_SLOTS := 3
## The old warning, for positions opened before the caps (no "cap" on them).
const WARN_RATIO := 0.3
## Maintenance (§9.3): equity over the margin the cap asks for. Under 100% a
## call until the next 08:00, under 50% closed at once.
const CALL_RATIO := 1.0
const CUT_RATIO := 0.5
const DEFAULT_RELATION := -40
const DEFAULT_MIN_COOLDOWN := 6 * 3600
const DELIVERY_RELATION := 10
const DEAL_RELATION_MIN := 2
const DEAL_RELATION_MAX := 20
## CFDs (§9).
const CFD_FEE := 0.0005
## A currency CFD: no fee, the cost is in its spread (half of it, each way).
const FX_CFD_HALF := 0.00005
const FX_CFD_HALF_MIN := 0.00002
## A day on goods and composites (≈7% a year, §9.4); rate books pay or charge
## the swap of their currency's policy rate instead.
const CFD_OVERNIGHT := 0.0002
## Orders (§7).
const ORDER_FEE := 0.005
const ORDER_SLOTS := 3
const ORDER_TERMS := {"session": -1, "1d": 1, "3d": 3, "7d": 7, "settle": 0}
## Loans (§10, 先照用).
const LOAN_STEP := 56000
const LOAN_CAP := 560000
const LOAN_OVERDUE := 1.5
## 企鹅物流 (§11).
const SHIP_FEE := 0.10
const SHIP_FEE_MIN := 0.05
const SHIP_RISK := 0.08
const SHIP_HOURS := Vector2i(2 * 3600, 4 * 3600)
const HISTORY_KEEP := 20
## The field region a contract runs in, as the news names it (事件表 §10).
const CONTRACT_REGIONS := {"mine": "乌萨斯", "city": "龙门", "snow": "萨米", "siracusa": "叙拉古"}
const WATCH_MAX := 12

var game: GameManager
var market: MarketState
## 货币精简与取整修订案 v1.0: she holds 龙门币 and 赤金 bars only. The 赤金
## account and the foreign balances are gone; an old save's are paid out once
## (migrate_money). 0 before that, 1 after.
var money_version := 1
var _legacy := {}
var relations := {}
## The ranks whose gift each faction has sent (势力声望解锁策划案 §2.4): faction -> [rank].
var rank_gifts := {}
var orders: Array = []
var forwards: Array = []
var cfds: Array = []
var forward_cooldown := {}    # faction -> until
var loan := 0
var shipments: Array = []
var history: Array = []
var watch: Array[String] = []
var alerts: Array = []        # {id, market, op: ">=" / "<=", price}
var cfd_day := {"day": 0, "pending_lmd": 0.0, "pending_gold": 0.0}
var recent_sales := {}        # faction -> 龙门币 sold recently, for news weights
var counters := {}            # offline summary: fills, liquidations, defaults, arrivals
var _next_id := 1
var _day := 0
## Trading days toward the next whole design day of relation correction (§6.3).
var _relation_days := 0.0
## 1 once the account trades packs (交易包修订案 §7.3).
var packs_version := 1
## 1 once the account trades fuel by the barrel (燃料储备修订案 v0.6 §3).
var fuel_version := 1
## notify(text, kind): the game decides how to show it (PRTS log in the field).
var notify := Callable()
## 罗德岛运营与资产管理策划案 v0.12: the bill, deposits and the credit line
## (RhodesFinance), shares, bonds, funds and 赤金存单 (Securities), the
## strategies (Strategies), and §3.9's relation modifiers: faction ->
## key -> {cur, target, until}. relation() is the effective value, standing()
## what was earned (the old `relations`).
var fin := RhodesFinance.new()
var securities := Securities.new()
var strategies := Strategies.new()
## v0.6 第六期: the funds Rhodes runs (RhodesFunds).
var rfunds := RhodesFunds.new()
var relation_mods := {}

func setup(p_game: GameManager, p_market: MarketState) -> void:
	game = p_game
	market = p_market
	fin.ex = self
	securities.ex = self
	strategies.ex = self
	rfunds.ex = self
	market.rhodes = self
	market.on_step = on_step
	market.weight_hook = _news_weight
	if relations.is_empty(): relations = START_RELATIONS.duplicate()
	_start_attitude()
	_day = MarketState.day_key(market.t)
	if int(cfd_day.day) == 0: cfd_day.day = _day

var start_attitude := false

## Once per account: each faction at least where it starts, and the ranks it
## starts at are not gifts (§2.4 sends them for ranks won).
func _start_attitude() -> void:
	if start_attitude: return
	start_attitude = true
	for f in START_RELATIONS:
		relations[f] = maxi(int(relations.get(f, 0)), int(START_RELATIONS[f]))
		var sent: Array = rank_gifts.get(f, [])
		for r in FactionRewards.GIFT_RANKS:
			if r <= rank_of(int(START_RELATIONS[f])) and not sent.has(r): sent.append(r)
		rank_gifts[f] = sent
func _id() -> int:
	_next_id += 1
	return _next_id - 1

func _say(text: String, kind: String) -> void:
	counters[kind] = int(counters.get(kind, 0)) + 1
	if notify.is_valid(): notify.call(text, kind)

func _log(entry: Dictionary) -> void:
	entry["t"] = market.t
	# A foreign amount is kept as the 龙门币 it was at the time (货币精简与取整修订案 v1.0).
	var cur := str(entry.get("currency", ""))
	if not cur.is_empty() and not cur in ["lmd", "gold"]:
		entry["amount"] = live_lmd(cur, float(entry.get("amount", 0.0)))
		entry["currency"] = "lmd"
	history.append(entry)
	if history.size() > HISTORY_KEEP: history = history.slice(history.size() - HISTORY_KEEP)

## Set while the market's own step runs (fills, expiries, liquidations), which
## go on in a read-only terminal too.
var _auto := false

## A read-only terminal or ticker refuses what the player does
## (交易终端与盯盘小窗策划案_v1_0.md §0-3); the market's own step is never refused.
func blocked() -> bool:
	return not _auto and game != null and not game.trade_block().is_empty()

# --- Relations, fees, quota --------------------------------------------------------

## §3.9.2 有效关系: what was earned plus the modifiers, 0…5000.
func relation(faction: String) -> int:
	return clampi(standing(faction) + mods_total(faction), 0, RELATION_MAX)

## What was earned by trading, events and gifts (the old relation value).
func standing(faction: String) -> int:
	return int(relations.get(faction, 0))

func mods_total(faction: String) -> int:
	var t := 0.0
	for k in relation_mods.get(faction, {}): t += float(relation_mods[faction][k].cur)
	return roundi(t)

func rank(faction: String) -> int:
	return rank_of(relation(faction))

static func rank_name(r: int) -> String:
	return RANK_NAMES[clampi(r, 0, RANK_NAMES.size() - 1)]

## What `material` costs off its door rank: 1.0, 0.9 or 0.8 (§2.2).
func special_mult(faction: String, material: String) -> float:
	if not FactionSpecials.is_special(material): return 1.0
	return float(SPECIAL_OFF[clampi(rank(faction) - FactionSpecials.rank_needed(material), 0, SPECIAL_OFF.size() - 1)])

## 冷漠 (§2.5): no flash offers and no forwards.
func cold(faction: String) -> bool:
	return rank(faction) == 0

static func rank_of(value: int) -> int:
	var r := 0
	for i in range(RANK_AT.size()):
		if value >= int(RANK_AT[i]): r = i
	return r

## The day's correction for a relation of `value` against `expected` (0 at or below it).
static func drift(value: int, expected: int) -> int:
	var excess := value - expected
	if excess <= 0: return 0
	return mini(excess, ceili(excess * (DRIFT_BASE + DRIFT_PER_1000 * excess / 1000.0)))

func relation_drift(faction: String) -> int:
	var d := drift(standing(faction), int(FactionCatalog.RELATION_EXPECTED.get(faction, RELATION_MAX)))
	return roundi(d * 0.7) if game.base.researched("relation_drift") else d   # 商务部 3 阶

## Where the next rank starts (RELATION_MAX at R5).
static func next_rank_at(value: int) -> int:
	var r := rank_of(value)
	return int(RANK_AT[mini(r + 1, RANK_AT.size() - 1)])

## A pre-ladder value (100 a rank) at the same rank and progress on the ladder.
static func migrate_relation(old: int) -> int:
	var r := clampi(old / OLD_RANK_STEP, 0, RANK_AT.size() - 1)
	if r >= RANK_AT.size() - 1: return RELATION_MAX
	var f := float(old - r * OLD_RANK_STEP) / OLD_RANK_STEP
	return int(RANK_AT[r]) + roundi(f * (int(RANK_AT[r + 1]) - int(RANK_AT[r])))

func add_relation(faction: String, delta: int) -> void:
	if faction.is_empty() or not FactionCatalog.FACTIONS.has(faction): return
	var before := rank(faction)
	relations[faction] = clampi(standing(faction) + delta, 0, RELATION_MAX)
	if rank(faction) > before and game.has_method("broadcast"):
		game.broadcast("PRTS：%s关系达到%s。" % [FactionCatalog.name_of(faction), rank_name(rank(faction))])
	if delta > 0: send_gifts(faction)

## Each rank reached and not yet thanked for sends its gift to the receiving bay
## (§2.4; once ever, so a rank lost and won back sends nothing).
func send_gifts(faction: String) -> void:
	var sent: Array = rank_gifts.get(faction, [])
	for r in FactionRewards.GIFT_RANKS:
		if r > rank(faction) or sent.has(r): continue
		sent.append(r)
		var gift := FactionRewards.gift(faction, r)
		for id in gift:
			if id == "money":
				var cur := FactionCatalog.currency(faction)
				credit(cur, from_lmd(cur, float(gift.money)))
			else: _deliver_goods(str(id), int(gift[id]))
	rank_gifts[faction] = sent

## The remote fee (§5.4): 4%, −0.5% a rank, at least 1%, plus the market's own.
func remote_fee(faction: String, market_id: String = "") -> float:
	var base_fee := REMOTE_FEE - FEE_STEP * rank(faction) - (0.01 if game.base.researched("remote_fee") else 0.0)   # 商务部 1 阶
	var fee := maxf(FEE_MIN, base_fee) + float(FactionCatalog.info(faction).get("fee_extra", 0.0))
	fee += (market.fee_extra(market_id) if not market_id.is_empty() else 0.0)
	# v0.6 第三期 §3.5 F: a pack Rhodes hoards past HOARD_SEVERE costs double.
	if not market_id.is_empty() and hoard_severe(market_id.get_slice(":", 1)): fee *= MarketCorner.HOARD_FEE
	return fee

## Built at the base (基建设施修订案 v1.1 §三.7; its building waits for 喀兰贸易 R2).
func unlocked() -> bool:
	return game.base.facility_level("exchange") >= 1

# --- Money --------------------------------------------------------------------------------

## 货币精简与取整修订案 v1.0 §3: two monies, both whole. 赤金 is the bars at
## home (at the base the carried ones too; in the field the warehouse only).
## A foreign currency is a quote: what is priced in it is paid and received
## in 龙门币 at the live rate. What she is paid is rounded (四舍五入), what she
## pays is rounded up (拍板 Q2).
func balance(currency: String) -> float:
	if currency == "lmd": return float(game.gold)
	if currency == "gold": return float(home_bars())
	return float(game.gold) / maxf(Currencies.live_lmd_per_unit(currency), 1e-9)

## Bars she can pay with from here.
func home_bars() -> int:
	if game.in_base: return game.material_count(Economy.GOLD_ID)
	var n := 0
	for item in game.base.stock():
		if item.material_id == Economy.GOLD_ID: n += item.quantity
	return n

## Funds free for margin: 龙门币 less what is owed (贷款不能当保证金).
## 赤金 margin: the bars held, then what the free 龙门币 buys at the exchange's
## rate (用户 2026-11-25: 用龙门币补).
func free_for_margin(currency: String) -> float:
	if currency == "gold": return balance("gold") + float(lmd_bars(game.gold - loan))
	return float(game.gold - loan) / (1.0 if currency == "lmd" else maxf(Currencies.live_lmd_per_unit(currency), 1e-9))

## What paying `amount` of `currency` takes: whole bars for 赤金, else 龙门币.
static func pay_whole(currency: String, amount: float) -> int:
	if currency == "gold": return ceili(amount - 0.0001)
	return ceili(live_lmd(currency, amount) - 0.0001) if currency != "lmd" else ceili(amount - 0.0001)

## What receiving `amount` of `currency` gives: whole bars for 赤金, else 龙门币.
static func credit_whole(currency: String, amount: float) -> int:
	if currency == "gold": return roundi(amount)
	return roundi(live_lmd(currency, amount)) if currency != "lmd" else roundi(amount)

func pay(currency: String, amount: float) -> bool:
	if amount <= 0.0: return true
	var whole := pay_whole(currency, amount)
	if whole <= 0: return true
	if currency == "gold":
		if home_bars() < whole: return false
		if game.in_base: return game.consume_materials({Economy.GOLD_ID: whole})
		return game.base.take_material(Economy.GOLD_ID, whole)
	if game.gold < whole: return false
	game.gold -= whole
	return true

## Whole bars `lmd` 龙门币 buys at the exchange (its 换汇价差 included).
func lmd_bars(lmd: int) -> int:
	if lmd <= 0: return 0
	return int(floor(float(lmd) / (Economy.fx * (1.0 + Economy.EXCHANGE_FX_SPREAD * Currencies.spread_mult("lmd"))) + 1e-9))

## Margin and its fees: 赤金 from the bars held first, the rest bought with
## 龙门币 at the exchange (convert_lmd); other currencies as pay().
func pay_margin(currency: String, amount: float) -> bool:
	if currency != "gold": return pay(currency, amount)
	var whole := pay_whole("gold", amount)
	if whole <= 0: return true
	var short := maxi(0, whole - home_bars())
	var lmd := convert_lmd(true, short) if short > 0 else 0
	if lmd > game.gold - loan: return false
	if not pay("gold", whole - short): return false
	game.gold -= lmd
	return true

## The 龙门币 opening this margin would take (0 when the bars cover it).
func margin_lmd(currency: String, amount: float) -> int:
	if currency != "gold": return 0
	var short := maxi(0, pay_whole("gold", amount) - home_bars())
	return convert_lmd(true, short) if short > 0 else 0

## v0.6: `lmd` from a holder in the books to her balance, whole (the rounding abroad's).
func credit_settled(lmd: float, reason := "rounding") -> void:
	if lmd <= 0.0: return
	RhodesLedger.begin()
	credit("lmd", lmd)
	RhodesLedger.end()
	market.clearing.world_pays(market, MarketClearing.TERRA, float(credit_whole("lmd", lmd)) - lmd, reason)

func credit(currency: String, amount: float) -> void:
	if amount <= 0.0: return
	var whole := credit_whole(currency, amount)
	if whole <= 0: return
	if currency == "gold": _deliver_goods(Economy.GOLD_ID, whole)
	else: game.gold += whole

# --- v0.6 §3.3: Rhodes' trades settled with their counterparty ----------------------------

## The 龙门币 a payment of `amount` in `currency` comes to: whole 龙门币, or
## whole bars at the exchange's rate (bars are goods: the faction's side of a
## bar is noted as "gold_bars", RhodesLedger).
func paid_lmd(currency: String, amount: float) -> float:
	if currency == "gold": return float(pay_whole("gold", amount)) * Economy.fx
	return float(pay_whole(currency, amount))

func got_lmd(currency: String, amount: float) -> float:
	if currency == "gold": return float(credit_whole("gold", amount)) * Economy.fx
	return float(credit_whole(currency, amount))

## A faction (the local exchange) takes `lmd` from Rhodes: a fee, a spread.
func to_faction(faction: String, lmd: float) -> void:
	if lmd == 0.0: return
	var a: Dictionary = market.actors.factions.get(faction, {}) if market.actors != null else {}
	if a.is_empty(): market.clearing.world_pays(market, MarketClearing.TERRA, -lmd, "rhodes_fee")
	else: a.cash = float(a.cash) + lmd

## A bar's side in a holder's cash (bars are outside the money).
func bars_note(currency: String, lmd: float) -> void:
	if currency == "gold" and market.audit != null: MoneyAudit.note(market, "gold_bars", lmd)

# --- v0.6 §3.3 B–D: margins with the counterparty ------------------------------------------

## The CFD issuer's hedge (HEDGE_SHARE of Rhodes' net exposure, goods and
## shares; a currency's only pushes its book), its risk limits, its IOUs.
const HEDGE_SHARE := 0.8
const RISK_SOFT := 0.2
const RISK_HARD := 0.5
const IOU_REPAY := 0.1
var hedges := {}     # issuer -> {underlying: units (goods: 龙门币 of base price; shares: count)}
var cfd_iou := {}    # issuer -> 龙门币 it still owes Rhodes
var _hedge_round := -1

## Rhodes puts up `amount` of `currency` with `party` (a margin, a fee): bars
## first for 赤金 then 龙门币 for the short (pay_margin); the party takes all of it.
func hold_with(party: String, currency: String, amount: float) -> bool:
	var bars0 := home_bars()
	var gold0 := game.gold
	RhodesLedger.begin()
	var ok := pay_margin(currency, amount)
	if ok:
		var bars := float(bars0 - home_bars()) * Economy.fx
		to_faction(party, float(gold0 - game.gold) + bars)
		bars_note("gold", bars)
	RhodesLedger.end()
	return ok

## `party` pays Rhodes `amount` of `currency`; with `iou`, what its cash cannot
## cover is owed (paid IOU_REPAY a day). Returns what was paid now.
func pay_from(party: String, currency: String, amount: float, iou := false) -> float:
	if amount <= 0.0: return 0.0
	var a: Dictionary = market.actors.factions.get(party, {}) if market.actors != null else {}
	var want := got_lmd(currency, amount)
	var now := want
	if iou and not a.is_empty(): now = minf(want, maxf(0.0, float(a.cash)))
	var part := amount * (now / maxf(want, 1e-9))
	RhodesLedger.begin()
	credit(currency, part)
	var got := got_lmd(currency, part)
	to_faction(party, -got)
	bars_note(currency, -got)
	RhodesLedger.end()
	if want - got > 0.5 and iou: cfd_iou[party] = float(cfd_iou.get(party, 0.0)) + (want - got)
	return part

## A day: the issuers pay IOU_REPAY of what they owe, as far as their cash goes.
func _repay_ious() -> void:
	for party in cfd_iou.keys():
		var owed := float(cfd_iou[party])
		var a: Dictionary = market.actors.factions.get(party, {}) if market.actors != null else {}
		var pay := minf(owed, maxf(owed * IOU_REPAY, 1.0))
		if not a.is_empty(): pay = minf(pay, maxf(0.0, float(a.cash)))
		var whole := floori(pay)
		if whole <= 0: continue
		RhodesLedger.begin()
		game.gold += whole
		to_faction(str(party), -float(whole))
		RhodesLedger.end()
		cfd_iou[party] = owed - whole
		if float(cfd_iou[party]) < 1.0: cfd_iou.erase(party)

## An issuer's open notional with Rhodes against its cash.
func issuer_exposure(issuer: String) -> float:
	var t := 0.0
	for c in cfds:
		if str(c.issuer) == issuer: t += live_lmd(str(c.currency), float(c.notional))
	return t

func issuer_ratio(issuer: String, extra := 0.0) -> float:
	var a: Dictionary = market.actors.factions.get(issuer, {}) if market.actors != null else {}
	var cash := maxf(float(a.get("cash", 0.0)), 1.0)
	return (issuer_exposure(issuer) + extra) / cash

## The highest leverage the issuer offers now: CFD_LEVERAGE_MAX, falling past
## RISK_SOFT of its cash to a twentieth at RISK_HARD.
func issuer_max_lev(underlying: String) -> int:
	var r := issuer_ratio(cfd_issuer(underlying))
	var k := clampf((RISK_HARD - r) / (RISK_HARD - RISK_SOFT), 0.05, 1.0)
	return maxi(1, floori(CFD_LEVERAGE_MAX * k))

## Rhodes' net exposure per underlying with `issuer` (龙门币, + long).
func _net_exposure(issuer: String) -> Dictionary:
	var out := {}
	for c in cfds:
		if str(c.issuer) != issuer: continue
		var u := str(c.underlying)
		out[u] = float(out.get(u, 0.0)) + int(c.dir) * live_lmd(str(c.currency), float(c.notional))
	return out

## Once a round: each issuer moves its hedge toward HEDGE_SHARE of the net.
func _hedge() -> void:
	var rd := int(market.t / MarketActors.ROUND)
	if rd == _hedge_round or market.actors == null: return
	_hedge_round = rd
	var issuers := {}
	for c in cfds: issuers[str(c.issuer)] = true
	for i in hedges: issuers[str(i)] = true
	for issuer in issuers:
		var net := _net_exposure(str(issuer))
		var h: Dictionary = hedges.get(issuer, {})
		for u in h: if not net.has(u): net[u] = 0.0
		for u in net:
			var und := str(u)
			if und.begins_with("comp:") or und.begins_with("reg:"): continue
			var a: Dictionary = market.actors.factions.get(issuer, {})
			if a.is_empty(): continue
			if und.begins_with("stock:"):
				var firm := und.substr(6)
				var px := maxf(market.firms.share_price_lmd(firm, market), 0.01)
				var want := HEDGE_SHARE * float(net[u]) / px
				var d := want - float(h.get(u, 0.0))
				if absf(d) * px < 1000.0: continue
				if d > 0.0:
					var n: float = market.firms.buy_shares(market, firm, d * px, "faction:" + str(issuer))
					a.cash = float(a.cash) - n * px
					h[u] = float(h.get(u, 0.0)) + n
				else:
					var got: float = market.firms.sell_shares(market, firm, -d, "faction:" + str(issuer))
					a.cash = float(a.cash) + got
					h[u] = float(h.get(u, 0.0)) + d
			elif Currencies.is_money(und) or Currencies.is_cross(und):
				# A currency's hedge only pushes its book (its cash is not converted here).
				var wantf := HEDGE_SHARE * float(net[u])
				var df := wantf - float(h.get(u, 0.0))
				if absf(df) < 1000.0: continue
				if market.books.has(und): market.add_flow(und, df, "faction:" + str(issuer))
				h[u] = wantf
			elif market.lines.has(und):
				var pxl := maxf(market.index(und), 0.05)
				var wantl := HEDGE_SHARE * float(net[u]) / pxl
				var dl := wantl - float(h.get(u, 0.0))
				if absf(dl) * pxl < 1000.0: continue
				var done: float = market.actors.place(market, und, dl, "faction:" + str(issuer))
				a.cash = float(a.cash) - done * pxl
				h[u] = float(h.get(u, 0.0)) + done
		for u in h.keys(): if absf(float(h[u])) < 1e-6: h.erase(u)
		if h.is_empty(): hedges.erase(issuer)
		else: hedges[issuer] = h

## 龙门币 equivalent of `amount` in `currency` at the fixed base rate (§4).
static func lmd_eq(currency: String, amount: float) -> float:
	return amount * Currencies.lmd_per_unit(currency)

static func from_lmd(currency: String, lmd: float) -> float:
	return lmd / Currencies.lmd_per_unit(currency)

## What changes hands, whole: 赤金 in bars, everything else in 龙门币 (a
## foreign price at the live rate). `paying`: rounded up, else rounded.
static func format_money(currency: String, amount: float, paying: bool = false) -> String:
	var whole := pay_whole(currency, amount) if paying else credit_whole(currency, amount)
	if currency == "gold": return "%d 赤金" % whole
	return "%s 龙门币" % Economy.format(whole)

## Whole bars: she pays rounded up, is paid rounded (四舍五入).
static func field_bars(amount: float, buying: bool = false) -> int:
	return pay_whole("gold", amount) if buying else credit_whole("gold", amount)

static func format_field(currency: String, amount: float, buying: bool = false) -> String:
	return format_money(currency, amount, buying)

## Everything at the live rate, in 龙门币 (the account overview).
func account_value() -> float:
	var total := float(game.gold) + home_bars() * Economy.fx - loan
	for f in forwards: total += live_lmd(str(f.currency), float(f.margin) + forward_pnl(f))
	for c in cfds: total += live_lmd(str(c.currency), float(c.margin) + cfd_net(c))
	return total

## 龙门币 at the live rate.
static func live_lmd(currency: String, amount: float) -> float:
	return amount * Currencies.live_lmd_per_unit(currency)

func margin_total() -> float:
	var total := 0.0
	for f in forwards: total += lmd_eq(f.currency, float(f.margin))
	for c in cfds: total += lmd_eq(c.currency, float(c.margin))
	return total

func floating() -> float:
	var total := 0.0
	for f in forwards: total += lmd_eq(f.currency, forward_pnl(f))
	for c in cfds: total += lmd_eq(c.currency, cfd_net(c))
	return total

# --- Spot ---------------------------------------------------------------------------------

func market_of(item: Item, faction: String) -> String:
	var category := FactionCatalog.category_of(item)
	if category.is_empty(): return ""
	var m := "%s:%s" % [faction, category]
	# 交易包报价与实物合约谈判修订案 v0.2 §8.1: a pack goes to any faction's book.
	if Packs.is_pack(item.material_id): return m if market.books.has(m) else ""
	if FactionCatalog.preference(faction, category) <= 0.0: return ""
	return m

## Who would take this item, best first: [[faction, net in its currency, 龙门币 eq]].
func offers_for(item: Item, remote: bool = true) -> Array:
	var out: Array = []
	for f in FactionCatalog.trading():
		var q := quote_sell(item, f, remote)
		if q.ok: out.append([f, q.net, lmd_eq(q.currency, q.net)])
	out.sort_custom(func(a, b): return a[2] > b[2])
	return out

## What `faction` pays for `item` now: {ok, why, gross, slip, fee, net, currency, market}.
func quote_sell(item: Item, faction: String, remote: bool = true, flash_mult: float = 1.0) -> Dictionary:
	var out := {"ok": false, "why": "", "currency": FactionCatalog.currency(faction), "net": 0.0}
	var m := market_of(item, faction)
	if m.is_empty():
		out.why = "不收这类货"
		return out
	if remote and FactionCatalog.info(faction).get("field_only", false):
		out.why = "只能在局内据点交易"
		return out
	# The terminal trades packs only (交易包修订案 §6); posts still take loose goods.
	if remote and not Packs.is_pack(item.material_id):
		out.why = "只收交易包"
		return out
	if market.halted(m):
		out.why = "暂停收货"
		return out
	if hoard_severe(m.get_slice(":", 1)):
		out.why = "囤积过多，拒收"
		return out
	var category := FactionCatalog.category_of(item)
	# 交易包报价与实物合约谈判修订案 v0.2 §3.1: at the terminal a pack is quoted
	# on the same basis both ways, no preference; a post still pays by it.
	var pack_remote := remote and Packs.is_pack(item.material_id)
	var value := float(Economy.price(item)) * (1.0 if pack_remote else FactionCatalog.preference(faction, category))
	if pack_remote: value *= contraband_mult(faction, category)
	var slip := minf(SLIP_MAX, 0.5 * value / market.depth(m))
	var gross := value * market.bid(m) * (1.0 - slip) * flash_mult * float(RANK_SELL[rank(faction)])
	# 商会荣誉理事章: 龙门's posts pay more (势力声望解锁策划案 §三).
	if not remote and game.region_id == "city" and not game.in_base and FactionRewards.badge_on(game, "lungmen"): gross *= FactionRewards.COUNCIL_PAY
	# 用户 2026-11-30 (堵简单套利漏洞): a faction never takes back for more than
	# it sells the same thing for now, less ARB_GAP (high in its favour, its
	# buying price 0.88× and selling 1.05× crossed: bought and sold back at a
	# post, 10 trips made 71,000 龙门币 and +190 relation).
	var back := quote_buy(faction, item.material_id)
	if back.ok:
		var each := lmd_eq(str(back.currency), float(back.unit))
		var qty := item.quantity if item.is_stackable() else 1
		gross = minf(gross, each * qty * (1.0 - ARB_GAP))
	var fee := remote_fee(faction, m) if remote else 0.0
	out.ok = true
	out.market = m
	out.slip = slip
	out.fee = fee
	out.gross = from_lmd(out.currency, gross)
	out.net = from_lmd(out.currency, gross * (1.0 - fee))
	# §8.2: what leaves the terminal goes by 企鹅物流, its fare paid on loading.
	out.fare = fare_of(gross * (1.0 - fee)) if remote else 0
	if remote and game.gold < int(out.fare):
		out.ok = false
		out.why = "龙门币不足"
	return out

## 交易包报价与实物合约谈判修订案 v0.2 Q9 (保留风险): a 违禁品包 sold to a
## faction that is not a black market fetches less, and may be seized on arrival.
const CONTRA_MULT := 0.8
const CONTRA_SEIZE := 0.05

func contraband_mult(faction: String, category: String) -> float:
	return CONTRA_MULT if category == "contraband" and not FactionCatalog.info(faction).get("black", false) else 1.0

## 企鹅物流's fare on goods worth `lmd` 龙门币 (§8.2, 8.4): its rank lowers it;
## 商务部 6 阶 carries for free.
## A trade's fare is a freight rate, not the old 托运 service's 10%
## (用户 2026-11-26: 运费改为0.5%吧): 0.5% of the goods' worth, flat.
const FARE := 0.005
const FARE_STEP := 0.0
const FARE_MIN := 0.005

func fare_of(lmd: float) -> int:
	if game.base.researched("forward_dock"): return 0
	var rate := maxf(FARE_MIN, FARE - FARE_STEP * rank("penguin")) * market.penguin_fee()
	return ceili(maxf(0.0, lmd) * rate)

## 用户 2026-11-26 (设为10分钟): a trade on the road 10 real minutes.
const TRADE_SHIP_SECONDS := 600

func _ship_due() -> int:
	return BaseState.real_now() + TRADE_SHIP_SECONDS

## Sells `item` to `faction`. remote = at the terminal; false at a post or camp.
func sell_item(item: Item, faction: String, remote: bool = true, flash: Dictionary = {}) -> bool:
	if blocked(): return false
	var q := quote_sell(item, faction, remote, float(flash.get("mult", 1.0)))
	if not q.ok or not game._hand_over(item): return false
	_settle_sale(item, faction, q, remote)
	return true

## `count` units out of `items` (the stacks she holds): whole stacks as they are,
## the last one split (用户 2026-11-25: 现货改为可自填数字). {ok, why, net, currency}.
func quote_sell_count(items: Array[Item], faction: String, count: int, remote: bool = true, flash_mult: float = 1.0) -> Dictionary:
	var out := {"ok": false, "why": "", "currency": FactionCatalog.currency(faction), "net": 0.0}
	var left := count
	for item in items:
		if left <= 0: break
		var n := mini(left, item.quantity)
		var q := quote_sell(item if n == item.quantity else MaterialCatalog.create(item.material_id, n), faction, remote, flash_mult)
		if not q.ok:
			out.why = q.why
			return out
		out.net = float(out.net) + float(q.net)
		left -= n
	if left > 0 or count <= 0:
		out.why = "数量不足"
		return out
	out.ok = true
	return out

## Sells `count` units out of `items` to `faction`; how many were sold.
func sell_count(items: Array[Item], faction: String, count: int, remote: bool = true, flash: Dictionary = {}) -> int:
	var mult := float(flash.get("mult", 1.0))
	if blocked() or not quote_sell_count(items, faction, count, remote, mult).ok: return 0
	var sold := 0
	for item in items:
		if sold >= count: break
		var n := mini(count - sold, item.quantity)
		if n == item.quantity:
			if not sell_item(item, faction, remote, flash): break
		else:
			var lot := MaterialCatalog.create(item.material_id, n)
			var q := quote_sell(lot, faction, remote, mult)
			if not q.ok: break
			item.set_quantity(item.quantity - n)
			_settle_sale(lot, faction, q, remote)
		sold += n
	return sold

## After a sale: the money, the book's pressure, relations and the log.
func _settle_sale(item: Item, faction: String, q: Dictionary, remote: bool) -> void:
	# 交易包报价与实物合约谈判修订案 v0.2 §8.2: from the terminal it goes by
	# 企鹅物流: the fare now, the money, the relation and the log on arrival.
	if remote:
		var fare := int(q.get("fare", fare_of(lmd_eq(str(q.currency), float(q.net)))))
		RhodesLedger.begin()
		if fare > 0: pay("lmd", fare)
		market.firms.freight_income(market, "penguin", fare)
		var worth := float(Economy.price(item))
		# v0.6 §3.3: the faction pays now; the money is Rhodes' on the road.
		var due := got_lmd(str(q.currency), float(q.net))
		market.add_pressure(q.market, worth, "rhodes", -due)
		recent_sales[faction] = float(recent_sales.get(faction, 0.0)) + worth
		shipments.append({"id": _id(), "faction": faction, "sale": true, "net": float(q.net), "currency": str(q.currency), "value": worth, "net_lmd": due,
			"category": FactionCatalog.category_of(item), "what": item.display_name() + item.stack_suffix(), "due": _ship_due()})
		RhodesLedger.end()
		add_relation("penguin", 1)
		return
	# Face to face in the field she is paid in bars, into the pack.
	var field: bool = not remote and q.currency == "gold" and not game.in_base
	var got := float(field_bars(q.net)) * Economy.fx if field else got_lmd(str(q.currency), float(q.net))
	RhodesLedger.begin()
	if field: game.give_gold_bars(field_bars(q.net))
	else: credit(q.currency, q.net)
	var value := float(Economy.price(item))
	if not str(q.market).is_empty(): market.add_pressure(q.market, value, "rhodes", -got)
	else: to_faction(faction, -got)
	bars_note(str(q.currency), -got)
	RhodesLedger.end()
	var category := FactionCatalog.category_of(item)
	add_relation(faction, clampi(roundi(value / 5000.0), 1, 10))
	# 老鼠王的信物: 龙门商会 does not hear of what goes to the rat king.
	if category == "contraband" and not (faction == "rat" and FactionRewards.badge_on(game, "rat")):
		for rival in FactionCatalog.RIVALS.get(faction, []): add_relation(rival, -5)
	recent_sales[faction] = float(recent_sales.get(faction, 0.0)) + value
	_log({"kind": "sell", "what": item.display_name() + item.stack_suffix(), "faction": faction, "amount": float(field_bars(q.net)) if field else q.net, "currency": q.currency})

# --- 燃料桶 (燃料储备修订案 v0.6 §2) --------------------------------------------------------

## Whole barrels the warehouse's cans hold (the reserve never comes back out).
func barrels_held() -> int:
	return fin.tank_fuel() / Fuel.BARREL_UNITS

## A quote for `count` barrels (a lot that is never an item).
func quote_fuel(faction: String, count: int, remote: bool = true) -> Dictionary:
	return quote_sell(MaterialCatalog.create(Fuel.BARREL, maxi(1, count)), faction, remote)

## Takes `count` barrels out of the warehouse's cans, the fullest first.
func _take_barrels(count: int) -> bool:
	var units := count * Fuel.BARREL_UNITS
	if count <= 0 or fin.tank_fuel() < units: return false
	var tanks := fin.warehouse_tanks()
	tanks.sort_custom(func(a, b): return a.fuel > b.fuel)
	for t: Item in tanks:
		if units <= 0: break
		var n := mini(units, t.fuel)
		Fuel.set_fill(t, t.fuel - n)
		units -= n
	return true

## Sells `count` barrels from the warehouse's cans to `faction`.
func sell_fuel(faction: String, count: int, remote: bool = true) -> bool:
	if blocked() or count <= 0: return false
	var lot := MaterialCatalog.create(Fuel.BARREL, count)
	var q := quote_sell(lot, faction, remote)
	if not q.ok or not _take_barrels(count): return false
	_settle_sale(lot, faction, q, remote)
	return true

## Unit price of `material` from `faction`'s shelf: {ok, why, unit, currency, market}.
func quote_buy(faction: String, material: String) -> Dictionary:
	var out := {"ok": false, "why": "", "currency": FactionCatalog.currency(faction), "unit": 0.0}
	var shelf: Array = FactionCatalog.packs_sold(faction) if Packs.is_pack(material) else FactionCatalog.info(faction).get("sells", []) + FactionRewards.post_extra(faction, rank(faction))
	if not material in shelf:
		out.why = "不出售"
		return out
	# 势力特供 (势力特供策划案_v0_2 §二): only from their relation rank.
	if rank(faction) < FactionSpecials.rank_needed(material):
		out.why = "需要关系 %s" % rank_name(FactionSpecials.rank_needed(material))
		return out
	var category := FactionCatalog.material_category(material)
	var m := "%s:%s" % [faction, category]
	if not market.books.has(m):
		# Shelves outside its buying categories still follow its composite.
		m = ""
	if not m.is_empty() and market.halted(m):
		out.why = "暂停出货"
		return out
	if Packs.is_pack(material) and hoard_severe(Packs.category_of(material)):
		out.why = "囤积过多，限购"
		return out
	var unit_lmd := float(MaterialCatalog.create(material, 1).unit_value * Economy.LMD_PER_VALUE)
	var mult := market.ask(m) if not m.is_empty() else market.composite(faction) * 1.04
	var base_price := unit_lmd * mult * special_mult(faction, material)
	# 用户 2026-11-25: 都可以低买高卖 — the rank's discount has no floor at
	# what the faction pays for the same pack any more.
	var price := base_price * float(RANK_BUY[rank(faction)])
	out.ok = true
	out.market = m
	out.unit = from_lmd(out.currency, price)
	return out

func buy_material(faction: String, material: String, count: int, remote: bool = true, flash: Dictionary = {}) -> bool:
	if blocked(): return false
	if count <= 0: return false
	if remote and FactionCatalog.info(faction).get("field_only", false): return false
	# At the terminal: packs, and the 势力特供 (交易包修订案 §6).
	if remote and not Packs.is_pack(material) and not FactionSpecials.is_special(material): return false
	var q := quote_buy(faction, material)
	if not q.ok: return false
	var unit := float(q.unit) * float(flash.get("mult", 1.0))
	var fee := remote_fee(faction, str(q.market)) if remote else 0.0
	var cost := unit * count * (1.0 + fee)
	# No buy quota (用户 2026-11-24: 取消额度): whatever she can pay for.
	var eq := lmd_eq(q.currency, cost)
	# §8.2: bought at the terminal, it comes by 企鹅物流 (the fare paid now).
	var fare := fare_of(eq) if remote and Packs.is_pack(material) else 0
	if fare > 0 and game.gold < fare + (ceili(cost) if q.currency == "lmd" else 0): return false
	var paid := paid_lmd(q.currency, cost)
	RhodesLedger.begin()
	if not pay(q.currency, cost):
		RhodesLedger.end()
		return false
	if fare > 0: pay("lmd", fare)
	market.firms.freight_income(market, "penguin", fare)
	if not str(q.market).is_empty():
		var value := float(MaterialCatalog.create(material, 1).unit_value * Economy.LMD_PER_VALUE) * count
		market.add_flow(str(q.market), value, "rhodes", paid)
		if rfunds != null: rfunds.note_personal(Packs.category_of(material) if Packs.is_pack(material) else str(q.market), value)
		market.actors.rhodes_trade(market, faction, str(q.market), value)
	else: to_faction(faction, paid)
	bars_note(q.currency, paid)
	RhodesLedger.end()
	# Only packs travel by 企鹅物流; 势力特供 come straight in (sold at 可露希尔).
	if remote and Packs.is_pack(material): _ship_in(faction, material, count)
	else: _deliver_goods(material, count)
	add_relation(faction, clampi(roundi(eq / 5000.0), 1, 10))
	special_bought(material)
	_log({"kind": "buy", "what": "%s ×%d" % [material, count], "faction": faction, "amount": cost, "currency": q.currency})
	return true

## Goods on their way to Rhodes by 企鹅物流 (§8.2): not in the warehouse, not
## to be opened, sold or delivered until they arrive.
func _ship_in(faction: String, material: String, count: int) -> void:
	shipments.append({"id": _id(), "faction": faction, "buy": material, "count": count, "what": "%s ×%d" % [material, count], "due": _ship_due()})
	add_relation("penguin", 1)

## 下城区耳目 is the rat king's: 龙门商会 hears of every one bought (§二).
func special_bought(material: String) -> void:
	if material == "下城区耳目": add_relation(FactionSpecials.RAT_RIVAL, -FactionSpecials.RAT_RIVAL_COST)

## Bought goods arrive at the receiving bay, one sealed crate per stack.
func _deliver_goods(material: String, count: int) -> void:
	# A barrel is poured straight into the 燃料储备 (燃料储备修订案 §2).
	if Packs.is_barrel(material):
		fin.add_fuel(count * Fuel.BARREL_UNITS)
		return
	var left := count
	while left > 0:
		var stack := FactionRewards.as_goods(material, mini(left, MaterialCatalog.stack_size(material)))
		left -= stack.quantity
		# 商务部 6 阶: straight onto the shelves when there is room.
		if not (game.base.researched("forward_dock") and not game.base.store(stack).is_empty()): game.base.receive(stack)

# --- Flash offers (§6.1) ---------------------------------------------------------------

func flash_offer(id: int) -> Dictionary:
	for f in market.flash:
		if int(f.id) == id and int(f.until) > market.t and int(f.left) > 0: return f
	return {}

func sell_to_flash(id: int, item: Item, at_post: bool = false) -> bool:
	if blocked(): return false
	var offer := flash_offer(id)
	if offer.is_empty() or offer.kind != "buy" or FactionCatalog.category_of(item) != str(offer.category): return false
	var faction := str(offer.faction)
	if cold(faction): return false
	if FactionCatalog.info(faction).get("field_only", false) and not at_post: return false
	var value := float(Economy.price(item))
	if value > float(offer.left): return false
	if not sell_item(item, faction, not at_post, offer): return false
	offer.left = int(offer.left) - roundi(value)
	return true

## `count` units out of `items` into a 限时收购, within what it still takes (用户 2026-11-25).
func sell_count_to_flash(id: int, items: Array[Item], count: int) -> int:
	if blocked() or items.is_empty() or count <= 0: return 0
	var offer := flash_offer(id)
	if offer.is_empty() or offer.kind != "buy" or FactionCatalog.category_of(items[0]) != str(offer.category): return 0
	var faction := str(offer.faction)
	if cold(faction) or FactionCatalog.info(faction).get("field_only", false): return 0
	var value := float(Economy.price(MaterialCatalog.create(items[0].material_id, 1))) * count
	if value > float(offer.left): return 0
	var sold := sell_count(items, faction, count, true, offer)
	offer.left = int(offer.left) - roundi(float(Economy.price(MaterialCatalog.create(items[0].material_id, 1))) * sold)
	return sold

## How many units of `material` a 限时收购 still takes.
func flash_room(id: int, material: String) -> int:
	var offer := flash_offer(id)
	if offer.is_empty(): return 0
	return int(float(offer.left) / maxf(1.0, float(Economy.price(MaterialCatalog.create(material, 1)))))

func buy_from_flash(id: int, count: int, at_post: bool = false) -> bool:
	if blocked(): return false
	var offer := flash_offer(id)
	if offer.is_empty() or offer.kind != "sell" or count > int(offer.left): return false
	var faction := str(offer.faction)
	if cold(faction): return false
	if FactionCatalog.info(faction).get("field_only", false) and not at_post: return false
	if not buy_material(faction, str(offer.material), count, not at_post, offer): return false
	offer.left = int(offer.left) - count
	return true

# --- Orders (§7) --------------------------------------------------------------------------

func orders_with(faction: String) -> int:
	return orders.filter(func(o): return o.faction == faction).size()

func order_slots(faction: String) -> int:
	return ORDER_SLOTS + rank(faction)

func _order_expiry(term: String) -> int:
	var days := int(ORDER_TERMS.get(term, 1))
	if days == 0: return 0          # until the next settlement
	if days < 0: return MarketState.next_day_start(market.t)
	return MarketState.next_day_start(market.t) + (days - 1) * MarketState.DAY

func _escrow(item: Item) -> Dictionary:
	var data := item.to_data()
	game._hand_over(item)
	return data

func _return_item(data: Dictionary) -> void:
	var item := Item.from_data(data)
	if not game.base.receive_to_staging(item): game.base.receive(item)

## A limit sell (`kind` "limit") fills when the index reaches `price` (display
## units); a stop sell ("stop") sells at market once it falls to `price`.
func place_sell_order(item: Item, faction: String, kind: String, price: float, term: String = "1d") -> bool:
	if blocked(): return false
	var m := market_of(item, faction)
	if m.is_empty() or FactionCatalog.info(faction).get("field_only", false): return false
	if orders_with(faction) >= order_slots(faction): return false
	var fee := float(Economy.price(item)) * ORDER_FEE
	if not _order_fee(faction, fee): return false
	orders.append({"id": _id(), "type": kind, "side": "sell", "faction": faction, "market": m, "price": price,
		"item": _escrow(item), "expires": _order_expiry(term)})
	return true

func place_buy_order(faction: String, material: String, count: int, price: float, term: String = "1d") -> bool:
	if blocked(): return false
	if not Packs.is_pack(material): return false
	var q := quote_buy(faction, material)
	if not q.ok or str(q.market).is_empty() or FactionCatalog.info(faction).get("field_only", false): return false
	if orders_with(faction) >= order_slots(faction): return false
	var unit_lmd := float(MaterialCatalog.create(material, 1).unit_value * Economy.LMD_PER_VALUE)
	# `price` is in display units (MarketState.price): the index it means is
	# price ÷ the book's display scale (it was ÷ 100: a reserve ~100× the cost).
	var reserve := from_lmd(q.currency, unit_lmd * count * price / maxf(MarketState.display_scale(str(q.market)), 1e-6) * (1.0 + remote_fee(faction)))
	if game.gold < ceili(unit_lmd * count * ORDER_FEE) + (ceili(reserve) if q.currency == "lmd" else 0): return false
	if not _order_fee(faction, unit_lmd * count * ORDER_FEE): return false
	RhodesLedger.begin()
	var held := pay(q.currency, reserve)
	if held: bars_note(q.currency, 0.0)
	RhodesLedger.end()
	if not held: return false
	orders.append({"id": _id(), "type": "limit", "side": "buy", "faction": faction, "market": str(q.market), "price": price,
		"material": material, "count": count, "reserve": reserve, "currency": q.currency, "expires": _order_expiry(term)})
	return true

## "When `watch_market` goes `op` `price`, sell `item` to `faction` at market."
func place_conditional(watch_market: String, op: String, price: float, item: Item, faction: String, term: String = "1d") -> bool:
	if blocked(): return false
	var m := market_of(item, faction)
	if m.is_empty() or not market.books.has(watch_market) or orders_with(faction) >= order_slots(faction): return false
	if not _order_fee(faction, float(Economy.price(item)) * ORDER_FEE): return false
	orders.append({"id": _id(), "type": "cond", "side": "sell", "faction": faction, "market": m, "watch": watch_market, "op": op,
		"price": price, "item": _escrow(item), "expires": _order_expiry(term)})
	return true

## An order's fee: to the faction it is placed with (v0.6 §3.3 A).
func _order_fee(faction: String, lmd: float) -> bool:
	RhodesLedger.begin()
	var whole := pay_whole("lmd", lmd)
	var ok := pay("lmd", lmd)
	if ok: to_faction(faction, float(whole))
	RhodesLedger.end()
	return ok

func cancel_order(id: int) -> bool:
	if blocked(): return false
	for o in orders:
		if int(o.id) != id: continue
		RhodesLedger.begin()
		orders.erase(o)
		if o.has("item"): _return_item(o.item)
		if o.has("reserve"): credit(str(o.currency), float(o.reserve))
		RhodesLedger.end()
		return true
	return false

func _tick_orders() -> void:
	for o in orders.duplicate():
		var expires := int(o.expires)
		if expires > 0 and market.t >= expires:
			cancel_order(int(o.id))
			continue
		var m := str(o.market)
		if market.locked(m) or market.halted(m): continue
		var faction := str(o.faction)
		var level := market.price(m)
		match str(o.type):
			"limit":
				if o.side == "sell" and level >= float(o.price): _fill_sell(o, float(o.price) / maxf(level, 0.01))
				elif o.side == "buy" and level <= float(o.price): _fill_buy(o)
			"stop":
				if level <= float(o.price): _fill_sell(o, 1.0)
			"cond":
				var w := market.price(str(o.watch))
				if market.locked(str(o.watch)): continue
				if (o.op == ">=" and w >= float(o.price)) or (o.op == "<=" and w <= float(o.price)): _fill_sell(o, 1.0)

func _fill_sell(o: Dictionary, scale: float) -> void:
	var item := Item.from_data(o.item)
	var q := quote_sell(item, str(o.faction), true)
	if not q.ok: return
	orders.erase(o)
	var net := float(q.net) * scale
	var got := got_lmd(str(q.currency), net)
	RhodesLedger.begin()
	credit(str(q.currency), net)
	market.add_pressure(str(q.market), float(Economy.price(item)), "rhodes", -got)
	bars_note(str(q.currency), -got)
	RhodesLedger.end()
	add_relation(str(o.faction), clampi(roundi(float(Economy.price(item)) / 5000.0), 1, 10))
	_log({"kind": "fill", "what": item.display_name(), "faction": o.faction, "amount": net, "currency": q.currency})
	_say("挂单成交：%s → %s，%s" % [item.display_name(), FactionCatalog.name_of(str(o.faction)), format_money(str(q.currency), net)], "fill")

func _fill_buy(o: Dictionary) -> void:
	var q := quote_buy(str(o.faction), str(o.material))
	if not q.ok: return
	var cost := minf(float(q.unit) * int(o.count) * (1.0 + remote_fee(str(o.faction))), float(o.reserve))
	RhodesLedger.begin()
	orders.erase(o)
	var back := credit_whole(str(o.currency), maxf(0.0, float(o.reserve) - cost))
	credit(str(o.currency), maxf(0.0, float(o.reserve) - cost))
	# v0.6 §3.3: the reserve less what came back is the faction's.
	var paid := (float(o.reserve) - float(back)) * (Economy.fx if str(o.currency) == "gold" else 1.0)
	var value := float(MaterialCatalog.create(str(o.material), 1).unit_value * Economy.LMD_PER_VALUE) * int(o.count)
	market.add_flow(str(o.market), value, "rhodes", paid)
	bars_note(str(o.currency), paid)
	RhodesLedger.end()
	_deliver_goods(str(o.material), int(o.count))
	_log({"kind": "fill", "what": "%s ×%d" % [o.material, o.count], "faction": o.faction, "amount": cost, "currency": o.currency})
	_say("挂单成交：买入 %s ×%d" % [o.material, int(o.count)], "fill")

# --- Forwards (§8) ----------------------------------------------------------------------

## Packs `faction` writes forwards on (交易包修订案 §6): what it buys or sells.
func forward_materials(faction: String) -> Array[String]:
	return FactionCatalog.packs_traded(faction)

## Why a forward on `pack` in this direction cannot be written ("" = it can):
## she delivers what the faction buys, receives only what it sells (§3.3).
static func forward_side_refusal(faction: String, pack: String, deliver: bool) -> String:
	if not Packs.is_pack(pack): return "只做交易包"
	# 交易包报价与实物合约谈判修订案 v0.2 §8.1: every faction, both ways.
	return "" if FactionCatalog.packs_sold(faction).has(pack) else "不签合约"

## Unit spot of a material at a faction: what it pays (deliver) or asks (receive).
func material_spot(faction: String, material: String, deliver: bool) -> float:
	var currency := FactionCatalog.currency(faction)
	var unit_lmd := float(MaterialCatalog.create(material, 1).unit_value * Economy.LMD_PER_VALUE)
	var category := FactionCatalog.material_category(material)
	var m := "%s:%s" % [faction, category]
	if not market.books.has(m): return from_lmd(currency, unit_lmd * market.composite(faction))
	# §3.1: the same basis both ways, no preference (a 违禁品包 less at a lawful faction).
	if deliver: return from_lmd(currency, unit_lmd * contraband_mult(faction, category) * market.bid(m))
	return from_lmd(currency, unit_lmd * market.ask(m))

## The contract price for a term: below spot to deliver, above it to receive.
func forward_price(faction: String, material: String, term: int, deliver: bool) -> float:
	var spot := material_spot(faction, material, deliver)
	return spot * (1.0 - TERM_PREMIUM[term]) if deliver else spot * (1.0 + TERM_PREMIUM[term])

# --- Leverage (地区货币策划案 §9) -------------------------------------------------------

static func leverage_kind(underlying: String) -> String:
	if Currencies.is_money(underlying): return "fx"
	if underlying.begins_with("comp:") or underlying.begins_with("reg:"): return "index"
	return "goods"

static func leverage_steps(underlying: String) -> Array:
	return LEVERAGE_STEPS[leverage_kind(underlying)]

## The cap for this kind: the margin it asks for is notional / cap.
static func leverage_cap(underlying: String) -> int:
	return int(leverage_steps(underlying).back())

## The rank a leverage needs on this kind, -1 when it is not offered.
static func rank_for(underlying: String, lev: int) -> int:
	return leverage_steps(underlying).find(lev)

## The highest step `rank` reaches.
static func max_leverage(underlying: String, r: int) -> int:
	var steps := leverage_steps(underlying)
	return int(steps[clampi(r, 0, steps.size() - 1)])

func forward_refusal(faction: String, lev: int) -> String:
	if FactionCatalog.info(faction).get("transport", false): return "不签合约"
	if int(forward_cooldown.get(faction, 0)) > market.t: return "违约冷却中"
	if cold(faction): return "需要关系 %s" % rank_name(1)
	var need := rank_for("goods", lev)
	if need < 0: return "杠杆不可用"
	# Q5: no rank for leverage any more; the faction's 倾向 weighs it (§4.3).
	if forwards.filter(func(f): return f.faction == faction).size() >= FORWARD_SLOTS + rank(faction): return "合约已满"
	return ""

## Opens a forward: `deliver` (交货合约) or receive (收货合约).
func open_forward(faction: String, material: String, count: int, term: int, deliver: bool, lev: int, price := -1.0) -> bool:
	if blocked(): return false
	if count <= 0 or term < 0 or term >= TERMS.size() or rank_for("goods", lev) < 0: return false
	if not forward_refusal(faction, lev).is_empty() or not forward_side_refusal(faction, material, deliver).is_empty(): return false
	var currency := FactionCatalog.currency(faction)
	var fair := forward_price(faction, material, term, deliver)
	var k := fair if price <= 0.0 else clampf(price, fair * (1.0 - PRICE_RANGE), fair * (1.0 + PRICE_RANGE))
	# §4.2: only when the faction's 倾向 is above 0.
	if int(forward_terms(faction, material, count, term, deliver, lev, k).total) <= 0: return false
	var notional := k * count
	var margin := notional / lev
	var fee := notional * FORWARD_FEE
	if free_for_margin(currency) < margin + fee: return false
	# v0.6 §3.3 D: margin and fee to the faction on the other side.
	if not hold_with(faction, currency, margin + fee): return false
	forwards.append({"id": _id(), "dir": "deliver" if deliver else "receive", "faction": faction, "material": material, "count": count, "held": true,
		"k": k, "margin": margin, "opening": margin, "lev": lev, "cap": leverage_cap("goods"), "currency": currency, "expires": market.t + TERMS[term] * BaseState.time_scale, "opened": market.t, "warned": false, "auto": 0.0})
	_log({"kind": "forward", "what": "%s %s ×%d" % ["交货" if deliver else "收货", material, count], "faction": faction, "amount": margin, "currency": currency})
	return true

# --- 谈判 (交易包报价与实物合约谈判修订案 v0.2 §4, after 十字军之王3 / 战锤3) ---

## The faction's 倾向 is these added up; a contract is signed only above 0.
const NEGOTIATE_BASE := 10
const ATTITUDE_SCORE := [-30, -10, 0, 10, 20, 30]
const TERM_SCORE := [0, -2, -5, -10]
const LEV_SCORE := {1: 5, 3: 0, 5: -3, 10: -8, 15: -12, 20: -16}
const PRICE_SCORE := 400.0
const PRICE_RANGE := 0.2
const CREDIT_DONE := 2
const CREDIT_DONE_MAX := 20
const CREDIT_DEFAULT := 15
const CREDIT_DAYS := 7.0
## faction -> {"done": count, "defaults": [times]}: its record with Rhodes.
var contract_record := {}

func _record(faction: String, done: bool) -> void:
	var r: Dictionary = contract_record.get(faction, {"done": 0, "defaults": []})
	if done: r.done = int(r.get("done", 0)) + 1
	else: (r.defaults as Array).append(market.t)
	contract_record[faction] = r

## 信誉: +2 a contract done (at most +20), −15 a default fading over 7 days.
func credit_score(faction: String) -> int:
	var r: Dictionary = contract_record.get(faction, {})
	var score := float(mini(CREDIT_DONE_MAX, int(r.get("done", 0)) * CREDIT_DONE))
	for at in r.get("defaults", []):
		var days := float(market.t - int(at)) / (86400.0 * BaseState.time_scale)
		score -= CREDIT_DEFAULT * clampf(1.0 - days / CREDIT_DAYS, 0.0, 1.0)
	return roundi(score)

## The terms on the table: the faction's fair price, each 倾向 factor
## [name, value], their sum, and 企鹅物流's fare on them.
func forward_terms(faction: String, material: String, count: int, term: int, deliver: bool, lev: int, k: float) -> Dictionary:
	var fair := forward_price(faction, material, term, deliver)
	var currency := FactionCatalog.currency(faction)
	var category := Packs.category_of(material)
	var book := "%s:%s" % [faction, category]
	var factors: Array = [["合作意向", NEGOTIATE_BASE]]
	var gap := ((fair - k) if deliver else (k - fair)) / maxf(fair, 1e-6)
	factors.append(["价格", roundi(gap * PRICE_SCORE)])
	factors.append(["态度", int(ATTITUDE_SCORE[clampi(rank(faction), 0, ATTITUDE_SCORE.size() - 1)])])
	var pref := FactionCatalog.preference(faction, category)
	factors.append(["需求", clampi(roundi((pref - 1.0) * 50.0 * (1.0 if deliver else -1.0)), -20, 20)])
	var notional := lmd_eq(currency, k * count)
	factors.append(["规模", -clampi(roundi(notional / maxf(market.depth(book), 1.0) * 10.0), 0, 25)])
	factors.append(["期限", int(TERM_SCORE[clampi(term, 0, TERM_SCORE.size() - 1)])])
	factors.append(["信誉", credit_score(faction)])
	factors.append(["保证金", int(LEV_SCORE.get(lev, -20))])
	var rival_trade := 0.0
	for rival in FactionCatalog.RIVALS.get(faction, []): rival_trade += float(recent_sales.get(rival, 0.0))
	factors.append(["敌对", -clampi(roundi(rival_trade / 50000.0), 0, 15)])
	var mult := float(market.mods(book).get("mult", 1.0))
	factors.append(["时事", clampi(roundi((mult - 1.0) * 100.0 * (1.0 if deliver else -1.0)), -15, 15)])
	var total := 0
	for f in factors: total += int(f[1])
	return {"fair": fair, "factors": factors, "total": total, "fare": fare_of(notional), "price": k}

## 让对方开价: the price the faction just takes (倾向 +1), within ±20% of fair.
func asking_price(faction: String, material: String, count: int, term: int, deliver: bool, lev: int) -> float:
	var fair := forward_price(faction, material, term, deliver)
	var t := forward_terms(faction, material, count, term, deliver, lev, fair)
	var rest := int(t.total)
	var gap := (1.0 - rest) / PRICE_SCORE
	gap = clampf(gap, -PRICE_RANGE, PRICE_RANGE)
	var k := fair * (1.0 - gap) if deliver else fair * (1.0 + gap)
	# The rounding of the price score: step until it is just positive.
	for i in range(20):
		if int(forward_terms(faction, material, count, term, deliver, lev, k).total) > 0: break
		k *= 0.999 if deliver else 1.001
	return k

func forward_pnl(f: Dictionary) -> float:
	var spot := material_spot(str(f.faction), str(f.material), f.dir == "deliver")
	var diff := (float(f.k) - spot) if f.dir == "deliver" else (spot - float(f.k))
	return diff * int(f.count)

## The maintenance ratio (§9.3): equity over the margin the cap asks for. A
## position from before the caps measures against its own margin, as it did.
func margin_ratio(position: Dictionary, pnl: float) -> float:
	var need := float(position.margin)
	if position.has("cap"): need = position_notional(position) / float(position.cap)
	return (float(position.margin) + pnl) / maxf(need, 0.0001)

func position_notional(position: Dictionary) -> float:
	if position.has("notional"): return float(position.notional)
	return float(position.k) * int(position.count)

## Delivers the goods of a 交货合约 now: from the warehouse, then the bags
## (`warehouse_only` when it settles by itself while she is out in the field).
func deliver_forward(id: int, warehouse_only: bool = false) -> bool:
	if blocked(): return false
	# 交易包报价与实物合约谈判修订案 v0.2 §8.2: every delivery goes by 企鹅物流.
	return ship_forward(id)

## Pays the rest of a 收货合约 now and takes the goods.
func take_forward(id: int) -> bool:
	if blocked(): return false
	for f in forwards:
		if int(f.id) != id or f.dir != "receive": continue
		var rest := float(f.k) * int(f.count) - float(f.margin)
		var paid := paid_lmd(str(f.currency), rest)
		RhodesLedger.begin()
		if not pay(str(f.currency), rest):
			RhodesLedger.end()
			return false
		# v0.6 §3.3 D: the goods out of the faction's stock, the rest of the price to it.
		var book := "%s:%s" % [str(f.faction), FactionCatalog.material_category(str(f.material))]
		var value := float(MaterialCatalog.create(str(f.material), 1).unit_value * Economy.LMD_PER_VALUE) * int(f.count)
		if bool(f.get("held", false)) and market.books.has(book): market.clearing.settle_rhodes(market, book, value, paid)
		elif bool(f.get("held", false)): to_faction(str(f.faction), paid)
		bars_note(str(f.currency), paid)
		RhodesLedger.end()
		forwards.erase(f)
		var fare := fare_of(lmd_eq(str(f.currency), float(f.k) * int(f.count)))
		if fare > 0 and pay("lmd", fare): market.firms.freight_income(market, "penguin", fare)
		_ship_in(str(f.faction), str(f.material), int(f.count))
		add_relation(str(f.faction), deal_relation(f))
		_record(str(f.faction), true)
		_log({"kind": "delivered", "what": "%s ×%d" % [f.material, f.count], "faction": f.faction, "amount": rest, "currency": f.currency})
		_say("收货完成：%s ×%d 已入库" % [f.material, int(f.count)], "delivery")
		return true
	return false

## 玩法选择策划案 v0.2 Q7: a settled forward lifts the relation by its size,
## +1 a 5,000 龙门币 (as 企鹅物流 and spot sales do), +2 to +20.
static func deal_relation(f: Dictionary) -> int:
	return clampi(roundi(lmd_eq(str(f.currency), float(f.k) * int(f.count)) / 5000.0), DEAL_RELATION_MIN, DEAL_RELATION_MAX)

## 企鹅物流交货 (玩法选择策划案 v0.2 §3.4, Q8–Q10): the goods leave the
## warehouse now (the bags too, at the base), the fare is paid, and the
## delivery is locked in: nothing can call or default it on the road, and on
## arrival it settles at the contract's price. Nothing is lost on the way.
func ship_forward_refusal(id: int) -> String:
	if blocked(): return "交易暂停"
	for f in forwards:
		if int(f.id) != id or f.dir != "deliver": continue
		if f.has("shipping"): return "运输中"
		if not _have_goods(str(f.material), int(f.count)): return "货不够"
		if game.gold < forward_ship_fee(f): return "龙门币不足"
		return ""
	return "无效"

func forward_ship_fee(f: Dictionary) -> int:
	return fare_of(lmd_eq(str(f.currency), float(f.k) * int(f.count)))

func ship_forward(id: int) -> bool:
	if not ship_forward_refusal(id).is_empty(): return false
	for f in forwards:
		if int(f.id) != id: continue
		var taken := game.consume_materials({str(f.material): int(f.count)}) if game.in_base and not Packs.is_barrel(str(f.material)) else _consume_stash(str(f.material), int(f.count))
		if not taken: return false
		var fee := forward_ship_fee(f)
		RhodesLedger.begin()
		if not pay("lmd", fee):
			RhodesLedger.end()
			return false
		market.firms.freight_income(market, "penguin", fee)
		RhodesLedger.end()
		var due := _ship_due()
		f.shipping = due
		shipments.append({"id": _id(), "faction": f.faction, "forward": int(f.id), "due": due, "what": "%s ×%d" % [f.material, int(f.count)]})
		add_relation("penguin", 2)
		_say("企鹅物流已装车：%s ×%d → %s" % [f.material, int(f.count), FactionCatalog.name_of(str(f.faction))], "delivery")
		return true
	return false

func _have_goods(material: String, count: int) -> bool:
	if Packs.is_barrel(material): return barrels_held() >= count
	if game.in_base: return game.material_count(material) >= count
	var have := 0
	for item in game.stash:
		if item.material_id == material: have += item.quantity
	return have >= count

## A shipped forward arrives: settled at its price, the margin back.
func _arrive_forward(s: Dictionary) -> void:
	for f in forwards:
		if int(f.id) != int(s.forward): continue
		forwards.erase(f)
		var total := float(f.k) * int(f.count) + float(f.margin)
		if bool(f.get("held", false)):
			# v0.6 §3.3 D: into the faction's stock; it pays the price and the margin back.
			var got := got_lmd(str(f.currency), total)
			RhodesLedger.begin()
			credit(str(f.currency), total)
			var book := "%s:%s" % [str(f.faction), FactionCatalog.material_category(str(f.material))]
			var value := float(MaterialCatalog.create(str(f.material), 1).unit_value * Economy.LMD_PER_VALUE) * int(f.count)
			if market.books.has(book): market.clearing.settle_rhodes(market, book, -value, -got)
			else: to_faction(str(f.faction), -got)
			bars_note(str(f.currency), -got)
			RhodesLedger.end()
		else: credit(str(f.currency), total)
		add_relation(str(f.faction), deal_relation(f))
		_record(str(f.faction), true)
		_log({"kind": "delivered", "what": "%s ×%d" % [f.material, f.count], "faction": f.faction, "amount": float(f.k) * int(f.count), "currency": f.currency})
		_say("企鹅物流交货完成：%s ×%d → %s" % [f.material, int(f.count), FactionCatalog.name_of(str(f.faction))], "delivery")
		return

func _consume_stash(material: String, count: int) -> bool:
	if Packs.is_barrel(material): return _take_barrels(count)
	var have := 0
	for item in game.stash:
		if item.material_id == material: have += item.quantity
	if have < count: return false
	var need := count
	for item: Item in game.stash.duplicate():
		if need <= 0: break
		if item.material_id != material: continue
		var used := mini(need, item.quantity)
		need -= used
		if used < item.quantity: item.set_quantity(item.quantity - used)
		else: game.base.take_from_shelf(item)
	return true

## The least margin that brings `p` back to 100% maintenance (0 when it is there).
func min_top_up(p: Dictionary, pnl: float = NAN) -> float:
	if is_nan(pnl): pnl = cfd_pnl(p) if cfds.has(p) else forward_pnl(p)
	var need := position_notional(p) / float(p.cap) if p.has("cap") else float(p.margin)
	var short := need * CALL_RATIO - (float(p.margin) + pnl)
	# A hair over, so rounding does not leave it at 99.99%.
	return short * 1.0001 + 0.01 if short > 0.0 else 0.0

func add_margin(id: int, amount: float) -> bool:
	if blocked(): return false
	for list in [forwards, cfds]:
		for p in list:
			if int(p.id) != id: continue
			if free_for_margin(str(p.currency)) < amount: return false
			if bool(p.get("held", false)):
				if not hold_with(str(p.get("issuer", p.get("faction", ""))), str(p.currency), amount): return false
			elif not pay_margin(str(p.currency), amount): return false
			p.margin = float(p.margin) + amount
			p.warned = false
			return true
	return false

## Auto top-up (挂单 "自动追加保证金"): refill to the opening margin; a capped
## position tops up below 100% (any `ratio` > 0 turns it on), an old one below `ratio`.
func set_auto_margin(id: int, ratio: float) -> void:
	if blocked(): return
	for list in [forwards, cfds]:
		for p in list:
			if int(p.id) == id: p.auto = ratio

func _default(f: Dictionary) -> void:
	forwards.erase(f)
	var faction := str(f.faction)
	_record(faction, false)
	add_relation(faction, DEFAULT_RELATION)
	forward_cooldown[faction] = maxi(MarketState.next_day_start(market.t), market.t + DEFAULT_MIN_COOLDOWN)
	_log({"kind": "default", "what": "%s ×%d" % [f.material, f.count], "faction": faction, "amount": f.margin, "currency": f.currency})
	_say("合约违约：%s，保证金没收，关系下降" % FactionCatalog.name_of(faction), "default")

func _tick_forwards() -> void:
	for f in forwards.duplicate():
		# On the road with 企鹅物流: locked in, nothing to watch (Q10).
		if f.has("shipping"): continue
		var pnl := forward_pnl(f)
		_watch_margin(f, pnl, "合约")
		if not forwards.has(f): continue
		if market.t < int(f.expires): continue
		# At expiry, settle by itself when it can (§8.3 离线到期).
		if f.dir == "deliver":
			if not deliver_forward(int(f.id), not game.in_base): _default(f)
		else:
			if not take_forward(int(f.id)): _default(f)

## Maintenance (§9.3, 拍板 #6): auto top-up below 100%; under 100% a call
## until the next 08:00, under 50% (or gapped through) closed at once at what
## is left. A position from before the caps keeps the old rule: warning at
## 30%, closed when the margin is gone.
func _watch_margin(p: Dictionary, pnl: float, what: String) -> void:
	if not p.has("cap"):
		_watch_old_margin(p, pnl, what)
		return
	var ratio := margin_ratio(p, pnl)
	if float(p.get("auto", 0.0)) > 0.0 and ratio < CALL_RATIO:
		# 用户 2026-11-26 (自动追加是追加最小需追加数): just back to 100%.
		var need := min_top_up(p, pnl)
		var topped := false
		if need > 0.0 and free_for_margin(str(p.currency)) >= need:
			if bool(p.get("held", false)): topped = hold_with(str(p.get("issuer", p.get("faction", ""))), str(p.currency), need)
			else: topped = pay_margin(str(p.currency), need)
		if topped:
			p.margin = float(p.margin) + need
			ratio = margin_ratio(p, pnl)
	var call_due := int(p.get("call_until", 0)) > 0 and market.t >= int(p.call_until)
	if ratio < CUT_RATIO or (ratio < CALL_RATIO and call_due):
		_force_close(p, pnl, what)
		return
	if ratio >= CALL_RATIO:
		p.erase("call_until")
		p.warned = false
		return
	if not p.has("call_until"):
		p.call_until = MarketState.next_day_start(market.t)
		p.warned = true
		_say("追加保证金：%s维持率 %d%%" % [what, roundi(ratio * 100)], "warning")

## Closed by the exchange: what is left of the margin comes back, never less than nothing.
func _force_close(p: Dictionary, pnl: float, what: String) -> void:
	# v0.6 第六期 §3.9: a margin call she did not meet marks her rating.
	fin.mark(0.5)
	var back := maxf(0.0, float(p.margin) + pnl)
	if cfds.has(p):
		back = maxf(0.0, back - float(p.notional) * cfd_fee(str(p.underlying)))
		cfds.erase(p)
	if forwards.has(p): forwards.erase(p)
	var party := str(p.get("issuer", p.get("faction", "")))
	if bool(p.get("held", false)): pay_from(party, str(p.currency), back, p.has("issuer"))
	else: credit(str(p.currency), back)
	_log({"kind": "liquidated", "what": what, "faction": p.get("faction", p.get("issuer", "")), "amount": back - float(p.margin), "currency": p.currency})
	_say("%s强制平仓：退回 %s" % [what, format_money(str(p.currency), back)], "liquidation")

func _watch_old_margin(p: Dictionary, pnl: float, what: String) -> void:
	var ratio := margin_ratio(p, pnl)
	if float(p.get("auto", 0.0)) > 0.0 and ratio < float(p.auto):
		var need := float(p.get("opening", p.margin)) - (float(p.margin) + pnl)
		if need > 0.0 and free_for_margin(str(p.currency)) >= need and pay_margin(str(p.currency), need):
			p.margin = float(p.margin) + need
			ratio = margin_ratio(p, pnl)
	if ratio <= 0.0:
		if forwards.has(p): forwards.erase(p)
		if cfds.has(p): cfds.erase(p)
		_log({"kind": "liquidated", "what": what, "faction": p.get("faction", p.get("issuer", "")), "amount": p.margin, "currency": p.currency})
		_say("%s强制了结：保证金 %s 没收" % [what, format_money(str(p.currency), float(p.margin))], "liquidation")
		return
	if ratio < WARN_RATIO and not p.get("warned", false):
		p.warned = true
		_say("保证金预警：%s保证金率 %d%%" % [what, roundi(ratio * 100)], "warning")

# --- CFDs (§9) ---------------------------------------------------------------------------

## What a CFD can be written on: the rate books and crosses, category markets,
## faction composites (field-only factions left out).
func cfd_underlyings() -> Array[String]:
	var out: Array[String] = Currencies.books()
	out.append_array(Currencies.crosses())
	for id in FactionCatalog.trading():
		if FactionCatalog.info(id).get("field_only", false): continue
		out.append("comp:" + id)
	# v0.2 §5.5: the regional indices.
	for r in RegionCatalog.ORDER: out.append(MarketRegions.index_id(r))
	# 统一行情: one underlying a pack, its line.
	for cat in market.lines: out.append(str(cat))
	# 运营策划案 §4.1: shares too.
	for id in market.firms.listed_ids(): out.append("stock:" + id)
	return out

static func cfd_issuer(underlying: String) -> String:
	if underlying.begins_with("stock:"): return "kazimierz" if FirmCatalog.currency(underlying.substr(6)) in ["kaz", "sir"] else "karlan"
	return "kazimierz" if underlying.begins_with("comp:") else "karlan"

## The rate books against 赤金 and the composites settle in 赤金, 龙门币's book
## and the crosses in 龙门币, goods books in their faction's currency.
## Shares and anything once in a foreign currency settle in 龙门币 now
## (货币精简与取整修订案 v1.0 拍板 Q5).
static func cfd_currency(underlying: String) -> String:
	if underlying.begins_with("stock:"): return "lmd"
	if underlying == FactionCatalog.FX or Currencies.is_cross(underlying): return "lmd"
	if Currencies.is_fx(underlying) or underlying.begins_with("comp:"): return "gold"
	var cur := FactionCatalog.currency(FactionCatalog.split(underlying)[0])
	return cur if cur == "gold" else "lmd"

static func cfd_name(underlying: String) -> String:
	if underlying.begins_with("stock:"): return "%s股份" % FirmCatalog.name_of(underlying.substr(6))
	if underlying.begins_with("comp:"): return "%s综合指数" % FactionCatalog.name_of(underlying.substr(5))
	if underlying.begins_with("reg:"): return "%s指数" % RegionCatalog.index_name(underlying.substr(4))
	return FactionCatalog.market_name(underlying)

func cfd_price(underlying: String) -> float:
	if underlying.begins_with("stock:"): return market.stock_price(underlying.substr(6))
	if underlying.begins_with("comp:"): return market.index(underlying) * 100.0
	return market.price(underlying)

func _cfd_half_spread(underlying: String) -> float:
	# CFDs trade on the book's level, not its goods: a thin slice of its spread.
	# 用户 2026-11-26 (两处都改): a currency at a real FX broker's spread, about
	# half a pip on a major, wider for the volatile ones (FX_CFD_HALF × vol / 8%).
	if Currencies.is_money(underlying):
		var cur := Currencies.cross_cur(underlying) if Currencies.is_cross(underlying) else Currencies.of_book(underlying)
		var vol := float(Currencies.info(cur).get("vol", MarketState.FX_REF_VOL))
		return maxf(FX_CFD_HALF_MIN, FX_CFD_HALF * vol / MarketState.FX_REF_VOL)
	if underlying.begins_with("comp:") or underlying.begins_with("reg:"): return 0.001
	if underlying.begins_with("stock:"): return 0.002
	return 0.001 + market.spread(underlying) * 0.05

## 用户 2026-11-25 (×888 几乎立刻强平): a position opened since is marked at the
## mid ("mid": its entry has no spread in it); the spread both ways is paid only
## when it is closed (`closing`). Before, the round trip was counted from the
## first second, more than a 888× margin holds.
func cfd_pnl(c: Dictionary, closing := false) -> float:
	var u := str(c.underlying)
	var dir := float(c.dir)
	if not c.get("mid", false):
		var old_exit := cfd_price(u) * (1.0 - dir * _cfd_half_spread(u))
		return dir * (old_exit / float(c.entry) - 1.0) * float(c.notional)
	var exit := cfd_price(u)
	var entry := float(c.entry)
	if closing:
		exit *= 1.0 - dir * _cfd_half_spread(u)
		entry *= 1.0 + dir * float(c.get("hs", 0.0))
	return dir * (exit / entry - 1.0) * float(c.notional)

## 用户 2026-11-26 (浮动盈亏按平仓可得): what closing now would add to or take from
## the margin: both spreads and the fee, never more than the margin lost.
func cfd_net(c: Dictionary) -> float:
	return maxf(-float(c.margin), cfd_pnl(c, true) - float(c.notional) * cfd_fee(str(c.underlying)))

## What closing now costs over the mid: both spreads and the fee (用户 2026-11-26: 持仓界面显示手续费).
func cfd_close_cost(c: Dictionary) -> float:
	return maxf(0.0, cfd_pnl(c) - (cfd_pnl(c, true) - float(c.notional) * cfd_fee(str(c.underlying))))

func cfd_notional_used(issuer: String) -> float:
	var total := 0.0
	for c in cfds:
		if c.issuer == issuer: total += lmd_eq(str(c.currency), float(c.notional))
	return total

## The margin a CFD's maintenance measures against is notional / cap: the
## kind's old top step, or its own leverage above that (so a 888× position is
## called on any loss and closed at half its margin gone).
static func cfd_cap(underlying: String, lev: int) -> int:
	return maxi(leverage_cap(underlying), lev)

func cfd_refusal(underlying: String, lev: int, margin: float) -> String:
	var issuer := cfd_issuer(underlying)
	if market.cfd_halted(issuer): return "暂停开新仓"
	if lev < 1 or lev > CFD_LEVERAGE_MAX: return "杠杆不可用"
	# v0.6 §3.3 B: the issuer's limits.
	if lev > issuer_max_lev(underlying): return "杠杆不可用"
	var currency := cfd_currency(underlying)
	if issuer_ratio(issuer, live_lmd(currency, margin * lev)) > RISK_HARD: return "暂停开新仓"
	if free_for_margin(currency) < margin * (1.0 + cfd_fee(underlying) * lev): return "保证金不足"
	return ""

func open_cfd(underlying: String, dir: int, lev: int, margin: float) -> bool:
	if blocked(): return false
	if not underlying in cfd_underlyings() or lev < 1 or lev > CFD_LEVERAGE_MAX or margin <= 0.0 or absi(dir) != 1: return false
	if not cfd_refusal(underlying, lev, margin).is_empty(): return false
	var currency := cfd_currency(underlying)
	var notional := margin * lev
	if not hold_with(cfd_issuer(underlying), currency, margin + notional * cfd_fee(underlying)): return false
	var entry := cfd_price(underlying)
	cfds.append({"id": _id(), "underlying": underlying, "issuer": cfd_issuer(underlying), "dir": dir, "lev": lev, "margin": margin, "held": true,
		"opening": margin, "notional": notional, "cap": cfd_cap(underlying, lev), "entry": entry, "mid": true, "hs": _cfd_half_spread(underlying), "currency": currency, "opened": market.t, "tp": 0.0, "sl": 0.0, "warned": false, "auto": 0.0})
	_log({"kind": "cfd", "what": "%s %s %d×" % [cfd_name(underlying), "做多" if dir > 0 else "做空", lev], "faction": cfd_issuer(underlying), "amount": margin, "currency": currency})
	return true

func set_cfd_limits(id: int, tp: float, sl: float) -> void:
	if blocked(): return
	for c in cfds:
		if int(c.id) == id:
			c.tp = tp
			c.sl = sl

## Closes a CFD: the margin back plus the whole result; profit has no daily cap
## (用户 2026-10-23: 不设上限，玩的就是心跳).
func close_cfd(id: int, reason: String = "") -> bool:
	if blocked(): return false
	for c in cfds:
		if int(c.id) != id: continue
		cfds.erase(c)
		var pnl := cfd_pnl(c, true)
		var fee := float(c.notional) * cfd_fee(str(c.underlying))
		var currency := str(c.currency)
		var profit := pnl - fee
		var paid := float(c.margin) + minf(profit, 0.0)
		if profit > 0.0: paid += profit
		# v0.6 §3.3 B: the issuer pays it (an old position, its margin never held, as before).
		if bool(c.get("held", false)): pay_from(str(c.issuer), currency, maxf(0.0, paid), true)
		else: credit(currency, maxf(0.0, paid))
		_log({"kind": "closed", "what": cfd_name(str(c.underlying)), "faction": c.issuer, "amount": profit, "currency": currency})
		if not reason.is_empty(): _say("%s：%s %s" % [reason, cfd_name(str(c.underlying)), format_money(currency, profit)], "fill")
		return true
	return false

## Profit held back by the old daily cap, from saves before it went.
func cfd_pending() -> float:
	return float(cfd_day.pending_lmd) + float(cfd_day.pending_gold) * Economy.GOLD_BAR_LMD

func _tick_cfds() -> void:
	for c in cfds.duplicate():
		var pnl := cfd_pnl(c)
		_watch_margin(c, pnl, "差价合约")
		if not cfds.has(c): continue
		if not str(c.underlying).begins_with("comp:") and market.locked(str(c.underlying)): continue
		var price := cfd_price(str(c.underlying))
		var dir := int(c.dir)
		if float(c.tp) > 0.0 and ((dir > 0 and price >= float(c.tp)) or (dir < 0 and price <= float(c.tp))): close_cfd(int(c.id), "止盈")
		elif float(c.sl) > 0.0 and ((dir > 0 and price <= float(c.sl)) or (dir < 0 and price >= float(c.sl))): close_cfd(int(c.id), "止损")

## The 08:00 boundary: overnight fees and swaps, interest on the foreign
## accounts, 喀兰贸易's account fee while it lasts; profit an old save held
## back comes in.
# --- v0.6 第三期 §3.5 F: hoarding and disclosure ------------------------------------------------

var hoard := {}        # category -> {"days", "on", "severe", "share"}
var hoard_lost := {}   # faction -> relation it took off for hoarding, still to forgive
var disclosed := {}    # "pack:<cat>" / "firm:<id>" -> true while past DISCLOSE_SHARE

## What Rhodes holds of a pack category: the warehouse, the 罗德岛库存 and
## what is on its way in, base-price 龙门币 (the world's ledgers' unit).
func rhodes_pack_value(category: String) -> float:
	var v := 0.0
	for id in Packs.ORDER:
		if Packs.category_of(id) != category: continue
		var n := game.material_count(id) + fin.stock_count(id)
		for s in shipments:
			if str(s.get("buy", "")) == id: n += int(s.get("count", 0))
		if n > 0: v += float(MaterialCatalog.create(id, 1).unit_value * Economy.LMD_PER_VALUE) * n
	# v0.6 第六期: her strategies' and her funds' longs on its line.
	if strategies != null: v += strategies.pack_value(category)
	if rfunds != null: v += rfunds.pack_value(category)
	return v

## Rhodes' share of the world's stock of `category` (its own counted in).
func hoard_share(category: String) -> float:
	var mine := rhodes_pack_value(category)
	if mine <= 0.0: return 0.0
	return mine / (MarketCorner.world_stock_of(market, category) + mine)

static func _pack_of(category: String) -> String:
	for id in Packs.ORDER:
		if Packs.category_of(id) == category: return id
	return category

func hoard_severe(category: String) -> bool:
	return bool((hoard.get(category, {}) as Dictionary).get("severe", false))

## The day: each pack's share; past HOARD_WARN for HOARD_DAYS every trading
## faction takes HOARD_REL off its relation; past HOARD_SEVERE they stop
## dealing it; back under, they forgive HOARD_BACK a day. Shares past
## DISCLOSE_SHARE (a pack, a firm) make the news once each way.
func hoard_day() -> void:
	if market == null or market.actors == null: return
	var any_on := false
	for cat in market.lines:
		var c := str(cat)
		var share := hoard_share(c)
		var h: Dictionary = hoard.get(c, {"days": 0, "on": false, "severe": false})
		h["share"] = share
		h.days = int(h.days) + 1 if share > MarketCorner.HOARD_WARN else 0
		var was_on := bool(h.on)
		h.on = int(h.days) >= MarketCorner.HOARD_DAYS
		h.severe = bool(h.on) and share > MarketCorner.HOARD_SEVERE
		var name := _pack_of(c)
		if bool(h.on) and not was_on: market.post_news("罗德岛大量囤积%s，各方不满" % name, "罗德岛", [c], {c: 1})
		elif was_on and not bool(h.on): market.post_news("罗德岛减持%s，各方态度缓和" % name, "罗德岛", [c], {})
		if bool(h.on): any_on = true
		hoard[c] = h
		_disclose("pack:" + c, share, "罗德岛持有%s超过全世界库存的 %d%%" % [name, roundi(MarketCorner.DISCLOSE_SHARE * 100.0)], [c])
	for f in FactionCatalog.trading():
		if any_on:
			var before := standing(f)
			add_relation(f, -MarketCorner.HOARD_REL)
			if before - standing(f) > 0: hoard_lost[f] = int(hoard_lost.get(f, 0)) + before - standing(f)
		elif int(hoard_lost.get(f, 0)) > 0:
			var back := mini(MarketCorner.HOARD_BACK, int(hoard_lost[f]))
			relations[f] = clampi(standing(f) + back, 0, RELATION_MAX)
			hoard_lost[f] = int(hoard_lost[f]) - back
			if int(hoard_lost[f]) <= 0: hoard_lost.erase(f)
	if market.firms != null and securities != null:
		for id in market.firms.firms:
			var total := float(market.firms.firms[id].get("shares", 0.0))
			var mine := securities.held(str(id)) + (strategies.shares_of(str(id)) if strategies != null else 0.0) + (rfunds.shares_of(str(id)) if rfunds != null else 0.0)
			_disclose("firm:" + str(id), mine / total if total > 0.0 else 0.0, "罗德岛持有%s超过 %d%% 的股份" % [FirmCatalog.name_of(str(id)), roundi(MarketCorner.DISCLOSE_SHARE * 100.0)], [])

func _disclose(key: String, share: float, title: String, markets: Array) -> void:
	if share > MarketCorner.DISCLOSE_SHARE and not disclosed.has(key):
		disclosed[key] = true
		market.post_news(title, "罗德岛", markets, {})
	elif share < MarketCorner.DISCLOSE_SHARE * 0.8 and disclosed.has(key): disclosed.erase(key)

func _new_day() -> void:
	if not cfd_iou.is_empty(): _repay_ious()
	for c in cfds.duplicate():
		c.margin = float(c.margin) + overnight(c)
		if c.margin <= 0.0:
			cfds.erase(c)
			_say("差价合约保证金被隔夜费耗尽，已了结", "liquidation")
	cfd_day.day = _day
	var pend_l := float(cfd_day.pending_lmd)
	var pend_g := float(cfd_day.pending_gold)
	cfd_day.pending_lmd = 0.0
	cfd_day.pending_gold = 0.0
	credit("lmd", pend_l)
	credit("gold", pend_g)
	if pend_l + pend_g > 0.0: _say("差价合约待入账 %s 龙门币已到账" % Economy.format(roundi(pend_l + pend_g * Economy.GOLD_BAR_LMD)), "cap")
	for f in recent_sales.keys(): recent_sales[f] = float(recent_sales[f]) * pow(0.5, BaseState.day_share())
	_interest()
	if game != null and game.base != null:
		hoard_day()
		fin.new_day()
		securities.new_day()
		strategies.new_day()
		if rfunds != null: rfunds.new_day()
		fin.rating_day()
		update_relation_mods()

## A day on a CFD: a rate book pays or charges the swap (long the book is long
## 赤金 against the currency: it pays the currency's rate), the rest a fee.
func overnight(c: Dictionary) -> float:
	# A trading day is ÷ scale of the design's day (时间缩放策划案 v0.2 §6.3).
	return _overnight_day(c) * BaseState.day_share()

func _overnight_day(c: Dictionary) -> float:
	var cur := Currencies.of_book(str(c.underlying))
	if not cur.is_empty(): return -float(c.dir) * market.policy_rate(cur) / 365.0 * float(c.notional)
	# Long X / 龙门币 holds X and owes 龙门币: it earns the difference.
	var cross := Currencies.cross_cur(str(c.underlying))
	if not cross.is_empty(): return float(c.dir) * (market.policy_rate(cross) - market.policy_rate("lmd")) / 365.0 * float(c.notional)
	return -float(c.notional) * CFD_OVERNIGHT

## The foreign accounts' interest and 喀兰贸易's custody fee went with the
## accounts (货币精简与取整修订案 v1.0 §3.1); kept as the day's hook.
func _interest() -> void:
	pass

func _roll_day() -> void:
	var day := MarketState.day_key(market.t)
	if day != _day:
		# The market only replays the last seven days of a long absence; the
		# relation correction counts every trading day that passed.
		# A design day's correction comes once every scale trading days (§6.3).
		_relation_days += clampi(day - _day, 1, 3650) * BaseState.day_share()
		var whole := floori(_relation_days + 1e-9)
		_relation_days -= whole
		if whole > 0: _correct_relations(whole)
		_day = day
		_new_day()

## The daily correction above each faction's expected value, `days` times.
func _correct_relations(days: int) -> void:
	for f in relations.keys():
		for i in range(days):
			var d := relation_drift(f)
			if d <= 0: break
			relations[f] = standing(f) - d

# --- Loans (§10) --------------------------------------------------------------------------

## 运营策划案 §3.7: the credit line's limit off net worth (the 罗德岛库存
## left out); 商务部 5 阶 ×1.5 and the rate ×0.8.
func loan_limit() -> int:
	return fin.loan_limit()

## The day's floating rate on a debt of `debt`.
func loan_rate_now(debt: int) -> float:
	return fin.loan_rate(debt)

## 骑士竞技场赞助证 halves what opening a 差价合约 costs (势力声望解锁策划案 §三).
## The fee each way on a CFD's notional: none on a currency (its spread is the cost).
func cfd_fee(underlying: String = "") -> float:
	if Currencies.is_money(underlying): return 0.0
	return CFD_FEE * (FactionRewards.ARENA_CFD if FactionRewards.badge_on(game, "kazimierz") else 1.0)

func loan_locked() -> bool:
	return fin.loan_locked()

func borrow(amount: int) -> bool:
	return fin.borrow(amount)

func repay(amount: int) -> bool:
	return fin.repay(amount)

## Settlement: interest once, quotas back, an overdue loan takes the reward first,
## "settle"-term orders cancelled.
## Returns how much of `reward` went to the loan.
func on_settlement(reward: int) -> int:
	_auto = true
	var taken := _settle(reward)
	_auto = false
	return taken

func _settle(reward: int) -> int:
	var taken := 0
	if loan > 0:
		# Interest runs by the trading day now (§3.7.1, RhodesFinance); an
		# overdue loan still takes the reward first.
		if loan_locked() and reward > 0:
			taken = mini(reward, loan)
			loan -= taken
			game.gold -= taken
	for o in orders.duplicate():
		if int(o.expires) == 0: cancel_order(int(o.id))
	return taken

# --- The money changer (§1.3) --------------------------------------------------------------

## 龙门币 for `bars` 赤金 changed at the live rate less the spread: what
## buying them costs (rounded up) or selling them brings (rounded).
func convert_lmd(to_gold: bool, bars: int, closure: bool = false) -> int:
	# v0.6 第三期 §3.5 D: wider when 龙门币 swings.
	var spread := (Economy.closure_spread if closure else Economy.EXCHANGE_FX_SPREAD) * Currencies.spread_mult("lmd")
	if to_gold: return pay_whole("lmd", bars * Economy.fx * (1.0 + spread))
	return credit_whole("lmd", bars * Economy.fx * (1.0 - spread))

## Whole bars bought with 龙门币 (`to_gold`) or sold for it. At the base the
## bars go to and come from the warehouse; in a camp (可露希尔), the pack.
func convert(to_gold: bool, bars: int, closure: bool = false) -> bool:
	if blocked(): return false
	if bars <= 0: return false
	if not closure and not unlocked(): return false
	var lmd := convert_lmd(to_gold, bars, closure)
	var field := closure and not game.in_base
	# v0.6 §3.3 C: the desk on the other side — 喀兰贸易 at the terminal, 可露希尔
	# at her counter — sells or buys the bars (goods) for the 龙门币; the trade is
	# 龙门币 against 赤金 on the rate book.
	if to_gold:
		if game.gold < lmd: return false
		RhodesLedger.begin()
		game.gold -= lmd
		_fx_desk(closure, float(lmd))
		RhodesLedger.end()
		if field: game.give_gold_bars(bars)
		else: _deliver_goods(Economy.GOLD_ID, bars)
	else:
		if field:
			if not game.spend_gold_bars(bars): return false
		elif not pay("gold", bars): return false
		RhodesLedger.begin()
		game.gold += lmd
		_fx_desk(closure, -float(lmd))
		RhodesLedger.end()
	market.add_flow(FactionCatalog.FX, float(lmd) * (1.0 if to_gold else -1.0), "rhodes")
	return true

## The 换汇 desk takes `lmd` 龙门币 (+) or pays it (−).
func _fx_desk(closure: bool, lmd: float) -> void:
	if closure:
		if lmd >= 0.0: RhodesLedger.closure_take(market, lmd)
		else: RhodesLedger.closure_pay(market, -lmd)
	else: to_faction("karlan", lmd)

# --- 企鹅物流 (§11) -------------------------------------------------------------------------

func ship_fee(item: Item) -> int:
	if game.base.researched("forward_dock"): return 0   # 商务部 6 阶
	var rate := maxf(SHIP_FEE_MIN, SHIP_FEE - 0.01 * rank("penguin")) * market.penguin_fee()
	return ceili(Economy.price(item) * rate)

func ship(item: Item, faction: String) -> bool:
	if blocked(): return false
	if not Packs.is_pack(item.material_id) or market_of(item, faction).is_empty() or FactionCatalog.info(faction).get("transport", false): return false
	var fee := ship_fee(item)
	RhodesLedger.begin()
	if not pay("lmd", fee):
		RhodesLedger.end()
		return false
	# Booked once paid (it used to count before the checks).
	market.firms.freight_income(market, "penguin", fee)
	RhodesLedger.end()
	# Real time (时间缩放策划案 v0.2 §4.1, 拍板 5).
	var due := BaseState.real_now() + game.rng_base.randi_range(SHIP_HOURS.x, SHIP_HOURS.y)
	shipments.append({"id": _id(), "faction": faction, "item": _escrow(item), "due": due})
	add_relation("penguin", 2)
	return true

func _tick_shipments() -> void:
	for s in shipments.duplicate():
		if BaseState.real_now() < int(s.due): continue
		shipments.erase(s)
		if s.has("forward"):
			_arrive_forward(s)
			continue
		if s.has("sale"):
			_arrive_sale(s)
			continue
		if s.has("buy"):
			_deliver_goods(str(s.buy), int(s.count))
			_say("企鹅物流送达：%s 已入库" % str(s.what), "arrival")
			continue
		var item := Item.from_data(s.item)
		var faction := str(s.faction)
		var q := quote_sell(item, faction, false)
		if not q.ok:
			_return_item(s.item)
			_say("企鹅物流：%s暂停收货，货物退回" % FactionCatalog.name_of(faction), "arrival")
			continue
		# 交易包报价与实物合约谈判修订案 v0.2 Q10 (不要货物损失): nothing is lost on the road.
		var net := float(q.net)
		var lost := false
		var got := got_lmd(str(q.currency), net)
		RhodesLedger.begin()
		credit(str(q.currency), net)
		market.add_pressure(str(q.market), float(Economy.price(item)), "rhodes", -got)
		bars_note(str(q.currency), -got)
		RhodesLedger.end()
		add_relation(faction, clampi(roundi(float(Economy.price(item)) / 5000.0), 1, 10))
		_log({"kind": "arrived", "what": item.display_name(), "faction": faction, "amount": net, "currency": q.currency})
		_say("企鹅物流送达：%s → %s，%s%s" % [item.display_name(), FactionCatalog.name_of(faction), format_money(str(q.currency), net), "（途中遇险，部分损失）" if lost else ""], "arrival")

## A sale shipped from the terminal arrives: paid, the relation, the log; a
## 违禁品包 at a faction that is not a black market may be seized (Q9).
func _arrive_sale(s: Dictionary) -> void:
	var faction := str(s.faction)
	var category := str(s.get("category", ""))
	if category == "contraband" and not FactionCatalog.info(faction).get("black", false) and game.rng_base.randf() < CONTRA_SEIZE:
		_log({"kind": "seized", "what": str(s.what), "faction": faction, "amount": 0.0, "currency": str(s.currency)})
		_say("企鹅物流：%s 被查扣（%s）" % [str(s.what), FactionCatalog.name_of(faction)], "arrival")
		# v0.6: seized on the road — the faction's payment goes back to it.
		RhodesLedger.begin()
		to_faction(faction, float(s.get("net_lmd", 0.0)))
		RhodesLedger.end()
		return
	RhodesLedger.begin()
	credit(str(s.currency), float(s.net))
	bars_note(str(s.currency), -float(s.get("net_lmd", 0.0)))
	RhodesLedger.end()
	var value := float(s.get("value", 0.0))
	add_relation(faction, clampi(roundi(value / 5000.0), 1, 10))
	if category == "contraband" and not (faction == "rat" and FactionRewards.badge_on(game, "rat")):
		for rival in FactionCatalog.RIVALS.get(faction, []): add_relation(rival, -5)
	_log({"kind": "sell", "what": str(s.what), "faction": faction, "amount": float(s.net), "currency": str(s.currency)})
	_say("企鹅物流送达：%s → %s，%s" % [str(s.what), FactionCatalog.name_of(faction), format_money(str(s.currency), float(s.net))], "arrival")

# --- Watching -------------------------------------------------------------------------------

func toggle_watch(market_id: String) -> void:
	if watch.has(market_id): watch.erase(market_id)
	elif watch.size() < WATCH_MAX: watch.append(market_id)

func add_alert(market_id: String, op: String, price: float) -> void:
	alerts.append({"id": _id(), "market": market_id, "op": op, "price": price})

func remove_alert(id: int) -> void:
	alerts = alerts.filter(func(a): return int(a.id) != id)

func _tick_alerts() -> void:
	for a in alerts.duplicate():
		var p := cfd_price(str(a.market)) if str(a.market).begins_with("comp:") else market.price(str(a.market))
		if (a.op == ">=" and p >= float(a.price)) or (a.op == "<=" and p <= float(a.price)):
			alerts.erase(a)
			_say("到价提醒：%s %s %s" % [cfd_name(str(a.market)), a.op, str(snappedf(float(a.price), 0.01))], "alert")

# --- The step -----------------------------------------------------------------------------

## Called by MarketState after each step (live and while catching up).
func on_step(_t: int, dt: int) -> void:
	_auto = true
	_step_account(dt)
	_auto = false

func _step_account(dt: int) -> void:
	_roll_day()
	if game != null and game.base != null:
		fin.step()
		strategies.step()
		if rfunds != null: rfunds.step()
	if not orders.is_empty(): _tick_orders()
	if not forwards.is_empty(): _tick_forwards()
	if not cfds.is_empty(): _tick_cfds()
	if not cfds.is_empty() or not hedges.is_empty(): _hedge()
	if not shipments.is_empty(): _tick_shipments()
	if not alerts.is_empty(): _tick_alerts()

## News weights from the player's own trading (事件表 §10).
func _news_weight(event_id: String) -> float:
	var ev: Dictionary = MarketEvents.EVENTS.get(event_id, {})
	var w := 1.0
	if event_id == "L3": w *= 1.0 + float(recent_sales.get("rat", 0.0)) / 50000.0
	if str(ev.get("region", "")) == str(CONTRACT_REGIONS.get(game.region_id, "")): w *= 1.2
	for f in forwards:
		if str(ev.get("region", "")) == str(FactionCatalog.info(str(f.faction)).get("region", "")): w *= 1.1
	return w

## Event-level relation shifts (S4).
func on_event(ev: Dictionary, picks: Dictionary = {}) -> void:
	for f in ev.get("relation", {}):
		if recent_sales.has(f): add_relation(f, int(ev.relation[f]))
	# I27: the faction Rhodes signed with.
	if ev.has("relation_pick") and not str(picks.get("faction", "")).is_empty(): add_relation(str(picks.faction), int(ev.relation_pick))

# --- Trade packs (交易包修订案 §7.3) -----------------------------------------------------------

## Once, on a save from before the packs: positions on loose materials and on
## the old 贸易品 books close at today's price (no relation lost, not a default),
## their orders are cancelled with the fee back, the watch list moves to packs.
## 燃料包 is gone (燃料储备修订案 §3): its forwards close at their P/L, its orders
## are cancelled, and the packs held pour into the 燃料储备.
func migrate_fuel() -> void:
	if fuel_version >= 1: return
	fuel_version = 1
	_auto = true
	for f in forwards.duplicate():
		if str(f.material) != Fuel.OLD_PACK: continue
		forwards.erase(f)
		credit(str(f.currency), maxf(0.0, float(f.margin) + forward_pnl(f)))
	for o in orders.duplicate():
		var what := str(o.get("material", (o.get("item", {}) as Dictionary).get("material", "")))
		if what == Fuel.OLD_PACK: cancel_order(int(o.id))
	_auto = false
	fin.migrate_fuel_packs()

func migrate_packs() -> void:
	if packs_version >= 1: return
	packs_version = 1
	_auto = true
	for f in forwards.duplicate():
		if Packs.is_pack(str(f.material)): continue
		forwards.erase(f)
		credit(str(f.currency), maxf(0.0, float(f.margin) + forward_pnl(f)))
	for o in orders.duplicate():
		var loose: bool = o.has("material") and not Packs.is_pack(str(o.material))
		if o.has("item"): loose = not Packs.is_pack(str(o.item.get("material", "")))
		if not loose and market.books.has(str(o.market)): continue
		var fee := float(Economy.price(Item.from_data(o.item))) * ORDER_FEE if o.has("item") else 			float(MaterialCatalog.create(str(o.material), 1).unit_value * Economy.LMD_PER_VALUE) * int(o.count) * ORDER_FEE if MaterialCatalog.MATERIALS.has(str(o.material)) else 0.0
		cancel_order(int(o.id))
		credit("lmd", fee)
	for c in cfds.duplicate():
		var u := str(c.underlying)
		if Currencies.is_money(u) or u.begins_with("comp:") or u.begins_with("reg:") or market.books.has(u): continue
		cfds.erase(c)
		credit(str(c.currency), float(c.margin))
	var moved: Array[String] = []
	for w in watch:
		if (Currencies.is_money(w) or w.begins_with("comp:") or w.begins_with("reg:") or market.books.has(w)) and not moved.has(w): moved.append(w)
	watch = moved
	alerts = alerts.filter(func(a): return Currencies.is_fx(str(a.market)) or str(a.market).begins_with("comp:") or str(a.market).begins_with("reg:") or market.books.has(str(a.market)))
	_auto = false

## Once, on a save from before 货币精简与取整修订案 v1.0 (§3.5): the foreign
## balances become 龙门币 at the live rate, the 赤金 account, the 赤金
## deposits and the 赤金存单 become bars in the warehouse (the mail when it
## is full), the 龙门币 deposits are made whole. Each rounded. Open positions
## stay: they settle in whole money when they close. PRTS says what was paid.
func migrate_money() -> void:
	if money_version >= 1: return
	money_version = 1
	_auto = true
	var lmd := 0
	for cur in (_legacy.get("fx", {}) as Dictionary):
		var held := float(_legacy.fx[cur])
		if held > 0.0 and Currencies.is_currency(str(cur)): lmd += credit_whole(str(cur), held)
	var bars := float(_legacy.get("gold", 0.0))
	bars += float(fin.demand.get("gold", 0.0))
	fin.demand.erase("gold")
	for d in fin.terms.duplicate():
		if str(d.cur) == "gold":
			bars += float(d.amount)
			fin.terms.erase(d)
		elif str(d.cur) != "lmd":
			lmd += credit_whole(str(d.cur), float(d.amount))
			fin.terms.erase(d)
		else: d.amount = roundi(float(d.amount))
	for cur in fin.demand.keys():
		if str(cur) != "lmd":
			lmd += credit_whole(str(cur), float(fin.demand[cur]))
			fin.demand.erase(cur)
	fin.demand["lmd"] = roundi(float(fin.demand.get("lmd", 0.0)))
	bars += securities.cert
	securities.cert = 0.0
	var whole := credit_whole("gold", bars)
	if lmd > 0: game.gold += lmd
	if whole > 0: _deliver_goods(Economy.GOLD_ID, whole)
	_legacy = {}
	_auto = false
	if lmd > 0 or whole > 0:
		game.broadcast("PRTS：货币精简——外币账户折合龙门币 %s，赤金账户与存款折合赤金 ×%d 已入仓库。" % [Economy.format(lmd), whole])

# --- Listings (势力与企业经济模型策划案 v0.2 §3.5–§3.6) ------------------------------------

## A firm delisted: its CFDs closed at the last price, alerts on it gone, Rhodes' shares paid.
func on_delist(firm: String, per: float) -> void:
	var u := "stock:" + firm
	for c in cfds.duplicate():
		if str(c.underlying) == u: close_cfd(int(c.id), "退市平仓")
	alerts = alerts.filter(func(a): return str(a.market) != u)
	watch.erase(u)
	securities.on_delist(firm, per)

## Consolidated or split (shares × r): every price a share Rhodes left on it × 1 / r.
func on_stock_ratio(firm: String, r: float) -> void:
	var u := "stock:" + firm
	for c in cfds:
		if str(c.underlying) != u: continue
		for key in ["entry", "tp", "sl"]: c[key] = float(c.get(key, 0.0)) / r
	for a in alerts:
		if str(a.market) == u: a.price = float(a.price) / r
	securities.on_ratio(firm, r)

# --- Saving ---------------------------------------------------------------------------------

func to_data() -> Dictionary:
	return {"money_version": money_version, "relations": relations, "orders": orders, "forwards": forwards,
		"cfds": cfds, "forward_cooldown": forward_cooldown, "loan": loan, "shipments": shipments, "history": history,
		"watch": watch, "alerts": alerts, "cfd_day": cfd_day, "recent_sales": recent_sales, "contract_record": contract_record, "next_id": _next_id, "relation_scale": RELATION_SCALE, "rank_gifts": rank_gifts, "start_attitude": start_attitude,
		"packs_version": packs_version, "fuel_version": fuel_version, "quote_version": QUOTE_VERSION, "finance": fin.to_data(), "securities": securities.to_data(), "strategies": strategies.to_data(), "relation_mods": relation_mods.duplicate(true), "relation_days": _relation_days,
		"hedges": hedges.duplicate(true), "cfd_iou": cfd_iou.duplicate(), "rfunds": rfunds.to_data() if rfunds != null else {}, "hoard": hoard.duplicate(true), "hoard_lost": hoard_lost.duplicate(), "disclosed": disclosed.duplicate()}

## 1: pack lines drew at Packs.OLD_QUOTES; 2: at one pack's 龙门币 price.
## 3: shares quote in 龙门币, not their firm's currency (用户 2026-11-26).
const QUOTE_VERSION := 3
var _quote_from := 0

## How much a pack market's displayed price moved since the save's version.
func quote_factor(m: String) -> float:
	if m.begins_with("stock:"): return Currencies.lmd_per_unit(FirmCatalog.currency(m.substr(6))) if _quote_from < 3 else 1.0
	if _quote_from >= 2: return 1.0
	if m.is_empty() or m.begins_with("comp:") or m.begins_with("reg:") or Currencies.is_fx(m) or Currencies.is_cross(m): return 1.0
	var cat := m.get_slice(":", 1) if ":" in m else m
	var was := 100.0 if _quote_from < 1 else float(Packs.OLD_QUOTES.get(Packs.pack_for(cat), 100))
	return MarketState.display_scale(m) / was

## Orders, alerts and CFDs saved at the old ×100 levels move to the new quotes.
func _migrate_quotes() -> void:
	for o in orders:
		var k := quote_factor(str(o.watch)) if str(o.get("type", "")) == "cond" else quote_factor(str(o.get("market", "")))
		o.price = float(o.get("price", 0.0)) * k
	for a in alerts: a.price = float(a.get("price", 0.0)) * quote_factor(str(a.get("market", "")))
	for c in cfds:
		var k := quote_factor(str(c.get("underlying", "")))
		for key in ["entry", "tp", "sl"]: c[key] = float(c.get(key, 0.0)) * k

func load_data(d: Dictionary) -> void:
	# A save from before the two monies: what its accounts held waits for migrate_money.
	money_version = int(d.get("money_version", 0 if not d.is_empty() else 1))
	_legacy = {}
	if money_version < 1:
		_legacy = {"gold": float(d.get("gold_account", 0.0)), "fx": (d.get("fx_accounts", {}) as Dictionary).duplicate() if d.get("fx_accounts") is Dictionary else {}}
	relations = (d.get("relations", START_RELATIONS) as Dictionary).duplicate()
	if not d.is_empty() and int(d.get("relation_scale", 1)) < RELATION_SCALE:
		for f in relations: relations[f] = migrate_relation(int(relations[f]))
	rank_gifts = (d.get("rank_gifts", {}) as Dictionary).duplicate(true)
	start_attitude = bool(d.get("start_attitude", false))
	_start_attitude()
	orders = d.get("orders", [])
	forwards = d.get("forwards", [])
	cfds = d.get("cfds", [])
	forward_cooldown = d.get("forward_cooldown", {})
	loan = int(d.get("loan", 0))
	shipments = d.get("shipments", [])
	# A trade loaded from before the 10-minute road (用户 2026-11-26) arrives within it.
	for sh in shipments:
		if sh.has("sale") or sh.has("buy") or sh.has("forward"): sh.due = mini(int(sh.due), BaseState.real_now() + TRADE_SHIP_SECONDS)
	for f in forwards:
		if f.has("shipping"): f.shipping = mini(int(f.shipping), BaseState.real_now() + TRADE_SHIP_SECONDS)
	# 时间缩放策划案 v0.2 §6.5: a one-to-one save's parcels go on the real
	# clock; a forward keeps its real time left (its Rhodes time left × scale).
	if BaseState.legacy_stall >= 0:
		for s in shipments: s.due = BaseState.legacy_to_real(int(s.due))
		var at := BaseState.now()
		for f in forwards: f.expires = at + maxi(0, int(f.expires) - at) * BaseState.time_scale
	history = d.get("history", [])
	watch.assign(d.get("watch", []))
	alerts = d.get("alerts", [])
	_quote_from = int(d.get("quote_version", 0))
	if not d.is_empty() and _quote_from < QUOTE_VERSION: _migrate_quotes()
	cfd_day = d.get("cfd_day", cfd_day)
	recent_sales = d.get("recent_sales", {})
	contract_record = (d.get("contract_record", {}) as Dictionary).duplicate(true) if d.get("contract_record") is Dictionary else {}
	hedges = (d.get("hedges", {}) as Dictionary).duplicate(true) if d.get("hedges") is Dictionary else {}
	cfd_iou = (d.get("cfd_iou", {}) as Dictionary).duplicate() if d.get("cfd_iou") is Dictionary else {}
	hoard = (d.get("hoard", {}) as Dictionary).duplicate(true) if d.get("hoard") is Dictionary else {}
	if rfunds != null: rfunds.load_data(d.get("rfunds", {}) if d.get("rfunds") is Dictionary else {})
	hoard_lost = (d.get("hoard_lost", {}) as Dictionary).duplicate() if d.get("hoard_lost") is Dictionary else {}
	disclosed = (d.get("disclosed", {}) as Dictionary).duplicate() if d.get("disclosed") is Dictionary else {}
	_next_id = int(d.get("next_id", 1))
	# A fresh account starts on packs; an old one migrates once (migrate_packs).
	packs_version = int(d.get("packs_version", 0 if not d.is_empty() else 1))
	fuel_version = int(d.get("fuel_version", 0 if not d.is_empty() else 1))
	fin.load_data(d.get("finance", {}) if d.get("finance") is Dictionary else {})
	securities.load_data(d.get("securities", {}) if d.get("securities") is Dictionary else {})
	strategies.load_data(d.get("strategies", {}) if d.get("strategies") is Dictionary else {})
	relation_mods = (d.get("relation_mods", {}) as Dictionary).duplicate(true) if d.get("relation_mods") is Dictionary else {}
	_relation_days = float(d.get("relation_days", 0.0))

# --- Relation modifiers (运营策划案 §3.9) ---------------------------------------------------

const MOD_STEP := 0.1
const MOD_SNAP := 10.0
const ENEMY_FRIEND_RATE := 0.5
const ENEMY_FRIEND_CAP := -1500.0
const ENEMY_FRIEND_TOTAL := -2500.0
const ENEMY_ENEMY_CAP := 150.0
const ENEMY_ENEMY_TOTAL := 500.0
const CONFLICT_PER_10K := -50.0
const CONFLICT_CAP := -500.0
const EVENT_MOD_CAP := 300.0
const MOD_NAMES := {"enemy_friend": "敌之友", "enemy_enemy": "敌之敌", "conflict": "近期冲突"}

## The modifiers' targets for `a` today (§3.9.2–3.9.3): from what was earned
## with its enemies (never the effective values: no loops), its grudge, events.
func mod_targets(a: String) -> Dictionary:
	var out := {}
	if market == null or market.actors == null or market.actors.factions.is_empty(): return out
	var ef := 0.0
	var ee := 0.0
	for b in market.actors.enemies_of(a):
		var tension := FactionAICatalog.tension(market.actors.relation(a, str(b)))
		var over := standing(str(b)) - int(FactionCatalog.RELATION_EXPECTED.get(str(b), RELATION_MAX))
		ef += maxf(ENEMY_FRIEND_CAP, -ENEMY_FRIEND_RATE * tension * maxf(over, 0.0))
		var start := mini(int(START_RELATIONS.get(str(b), 0)), RANK_AT[1])
		ee += minf(ENEMY_ENEMY_CAP, tension * maxf(start - standing(str(b)), 0.0))
	out["enemy_friend"] = maxf(ef, ENEMY_FRIEND_TOTAL)
	out["enemy_enemy"] = minf(ee, ENEMY_ENEMY_TOTAL)
	var grudge := float((market.actors.factions.get(a, {}) as Dictionary).get("grudge", 0.0))
	out["conflict"] = maxf(CONFLICT_CAP, CONFLICT_PER_10K * grudge / 10000.0)
	for k in relation_mods.get(a, {}):
		if str(k).begins_with("event:"):
			var e: Dictionary = relation_mods[a][k]
			out[k] = float(e.target) if int(e.get("until", 0)) > market.t else 0.0
	return out

## Every trading day: each modifier 10% of the way to its target; a rank won
## this way is announced and its gift sent like any other (§3.9.6).
func update_relation_mods() -> void:
	for f in FactionCatalog.ORDER:
		var before := rank(f)
		var targets := mod_targets(f)
		var mods: Dictionary = relation_mods.get(f, {})
		for k in targets:
			var e: Dictionary = mods.get(k, {"cur": 0.0, "target": 0.0, "until": 0})
			e.target = float(targets[k])
			var gap := float(e.target) - float(e.cur)
			e.cur = float(e.target) if absf(gap) < MOD_SNAP else float(e.cur) + gap * (1.0 - pow(1.0 - MOD_STEP, BaseState.day_share()))
			mods[k] = e
		for k in mods.keys():
			if str(k).begins_with("event:") and int(mods[k].get("until", 0)) <= market.t and absf(float(mods[k].cur)) < 1.0: mods.erase(k)
		relation_mods[f] = mods
		if rank(f) > before:
			if game != null and game.has_method("broadcast"): game.broadcast("PRTS：%s关系达到%s。" % [FactionCatalog.name_of(f), rank_name(rank(f))])
			send_gifts(f)

## An event's temporary modifier (§3.9.2 事件, ±300 each).
func add_relation_event(faction: String, id: String, amount: float, days: float) -> void:
	if not FactionCatalog.FACTIONS.has(faction): return
	var mods: Dictionary = relation_mods.get(faction, {})
	mods["event:" + id] = {"cur": float((mods.get("event:" + id, {}) as Dictionary).get("cur", 0.0)), "target": clampf(amount, -EVENT_MOD_CAP, EVENT_MOD_CAP), "until": market.t + int(days * 86400)}
	relation_mods[faction] = mods

## [[name, current, target]] for the relation hover (§3.9.5).
func mod_lines(faction: String) -> Array:
	var out: Array = []
	for k in relation_mods.get(faction, {}):
		var e: Dictionary = relation_mods[faction][k]
		if absf(float(e.cur)) < 1.0 and absf(float(e.target)) < 1.0: continue
		var name := str(MOD_NAMES.get(str(k), "事件"))
		out.append([name, roundi(float(e.cur)), roundi(float(e.target))])
	return out

# --- What the factions can know of Rhodes (运营策划案 §3.8.8) --------------------------------

## Signed 龙门币 of what Rhodes holds, by book (firm id for shares): forwards,
## CFDs, shares, the strategies' positions.
func rhodes_positions() -> Dictionary:
	var out := {}
	for f in forwards:
		var cat := FactionCatalog.material_category(str(f.material))
		var m := "%s:%s" % [str(f.faction), cat]
		var sign := -1.0 if str(f.dir) == "deliver" else 1.0
		if market.books.has(m): out[m] = float(out.get(m, 0.0)) + sign * lmd_eq(str(f.currency), float(f.k) * int(f.count))
	for c in cfds:
		var u := str(c.underlying)
		var key := u.substr(6) if u.begins_with("stock:") else u
		if market.books.has(key) or market.stocks.has(key): out[key] = float(out.get(key, 0.0)) + float(c.dir) * lmd_eq(str(c.currency), float(c.notional))
	for firm in securities.shares: out[firm] = float(out.get(firm, 0.0)) + securities.held(str(firm)) * securities.share_price_lmd(str(firm))
	for st in strategies.list:
		for mk in st.pos:
			var key := str(mk).substr(6) if str(mk).begins_with("stock:") else str(mk)
			out[key] = float(out.get(key, 0.0)) + float(st.pos[mk].qty) * strategies.price(str(mk)) * strategies.unit_lmd(str(mk))
	return out

## Rhodes' big orders resting at `faction`'s venue (layer 1): [{market, size}].
func orders_at(faction: String) -> Array:
	var out: Array = []
	for o in orders:
		if str(o.get("faction", "")) != faction or not o.has("market"): continue
		var m := str(o.market)
		if not market.books.has(m): continue
		var value := 0.0
		if o.has("item"): value = -float(Economy.price(Item.from_data(o.item)))
		elif o.has("material") and MaterialCatalog.MATERIALS.has(str(o.material)): value = float(MaterialCatalog.create(str(o.material), 1).unit_value * Economy.LMD_PER_VALUE) * int(o.get("count", 1))
		if absf(value) >= market.depth(m) * 0.05: out.append({"market": m, "size": value})
	return out
