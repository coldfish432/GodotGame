class_name MarketState
extends RefCounted

## The live market (势力与交易所策划案_v0_7.md §5): real time, never closed,
## simulated on load for the time the game was shut (用户 2026-10-15: 不暂停，
## 读取存档时模拟 k 线). Each market is an index around 1 that drifts in three
## hidden regimes, mean-reverts in two layers (about 20 minutes to the day's
## mean, about 5 days to the long-term level), and is pushed by news
## (MarketEvents) and by the player's own selling (pressure). Big moves are
## rate-limited to 10% per 5 minutes instead of halting (§5.5, 不停市).
##
## 交易所统一行情修订案 v0.3 (用户 2026-11-22): goods have one line a pack
## (`lines`, id = the category, "build"); a faction's book ("lungmen:build")
## is no longer a walk of its own but the line × (1 + its basis), the basis
## within ±8% and fading back over 6 hours. A faction's news and orders reach
## the line by its hidden share (MarketInfluence), the rest its basis.

const TICK := 2
## Catching up after the game was shut: exact 2 s ticks for the last hour,
## 20 s steps back to six hours (1-minute candles stay fine), 5-minute steps
## back to seven days (15-minute candles), nothing older.
const EXACT_WINDOW := 3600
const MID_WINDOW := 6 * 3600
const MID_STEP := 20
const COARSE := 300
## 时间缩放策划案 v0.2 §5: never more than one real day (MAX_SIM × scale
## Rhodes seconds; the clock stood still the rest). The windows and steps
## above are real-time lengths, × scale on the Rhodes clock (§5.1).
const MAX_SIM := 86400
## The coarsest catch-up step: actors decide every 15 Rhodes minutes.
const COARSE_CAP := 900
const DAY := 86400
const DAY_START := 8 * 3600
const KEEP_M1 := 360
const KEEP_M15 := 672
const KEEP_D1 := 400
const FIELDS := 5   # o h l c v
## Reversion speeds per second: the day's mean pulls the index back with a
## half-life of 20 minutes, the mean goes back to 1 over about 5 days.
const K_INTRADAY := 0.693 / 1200.0
const K_MEAN := 0.693 / (5.0 * 86400.0)
const MEAN_NOISE := 0.03 / 208.0      # per sqrt(tick): about 3% a day
## Regimes: per-tick noise, trend (per tick), duration range (seconds), odds.
const REGIMES := [
	{"name": "calm", "noise": 0.0009, "trend": 0.0, "secs": [180, 600], "odds": 0.55},
	{"name": "trend", "noise": 0.0012, "trend": 0.00004, "secs": [180, 480], "odds": 0.30},
	{"name": "wild", "noise": 0.0040, "trend": 0.0, "secs": [60, 180], "odds": 0.15},
]
## 用户 2026-11-26 (汇率应该波动很小 / 按真实世界货币浮动值设定): a
## currency moves at its real-world model's volatility (Currencies.vol, a
## year's). For a currency at FX_REF_VOL: the minute-scale randomness (noise,
## trend, the common shock, order flow, herding) is FX_CALM of a goods line's,
## the drifting day mean FX_DAY, news jumps and event targets FX_JUMP; others
## scale by vol / FX_REF_VOL. Tuned with tests/probe_fx_cal.gd (30 days, two
## seeds): 8% a year ≈ 0.5% a day, about 0.01–0.03% a minute.
const FX_CALM := 0.022
const FX_DAY := 0.15
const FX_JUMP := 0.1
const FX_REF_VOL := 0.08
const PEG_FLOAT_VOL := 0.18
## 用户 2026-11-26 (但要保留强平的可能，一些显性或隐形的超事件会大幅拉动K线):
## a black swan reaches a currency at FX_SWAN of its size (not FX_JUMP), and
## now and then, with no headline, a currency flashes a few percent (英镑 2016、
## 日元 2019) and fades back over SHOCK_HALF: once every FX_FLASH_DAYS on
## average per currency, FX_FLASH × vol / FX_REF_VOL in size, either way.
const FX_SWAN := 0.4
const FX_FLASH_DAYS := 10.0
const FX_FLASH := Vector2(0.015, 0.04)
const OFF_HOURS := {"spread": 2.0, "depth": 0.5, "vol": 0.7}
const SWITCH_VOL := 1.3
## Rate limit (§5.5): a market moves at most this much per window.
const LIMIT := 0.10
const LIMIT_WINDOW := 300
## Base depth (龙门币 of base price) against which selling pushes the index.
## 用户 2026-11-26 (把整个市场的量级都提高 … K=1000或更高，博士资金起来后可以做到
## 有效的影响市场): every quantity of the world (depths, the factions' use, make
## and cash, the crowds, the firms' books, public buying) is this many times
## what it was tuned at, so the market moves as before among its own and
## Rhodes' trades weigh 1/WORLD_SCALE as much. Rhodes' money, pack faces and
## prices are not scaled.
## 用户 2026-11-30 (给 WORLD_SCALE 留出一个接口……新存档开启时有一个设置页，档位
## 50w 和 20w): chosen per save on the new-save page (SCALES), kept in the
## market's file; set_scale() before a market starts or loads.
const SCALE_DEFAULT := 1000000.0
# (Other classes' statics read SCALE_DEFAULT: a static var of this class may not
# be set yet when theirs are.)
static var WORLD_SCALE := SCALE_DEFAULT
static var DEPTH_LMD := 200000.0 * SCALE_DEFAULT
const SCALES := [1000000.0, 500000.0, 200000.0]

## The world's scale for every market from now on (the catalogs re-scaled).
static func set_scale(s: float) -> void:
	if s <= 0.0: s = SCALE_DEFAULT
	WORLD_SCALE = s
	DEPTH_LMD = 200000.0 * s
	FirmCatalog._scaled.clear()
	FactionAICatalog._scaled.clear()
	RegionCatalog._scaled.clear()
	MarketActors.CROWD_CASH = 30000000.0 * s
	CreditPool.MIN_SUPPLY = 1000000.0 * s
	MarketFxFlows.FUND_CASH = 1000000.0 * s
	MarketLedgers.TRADE_ONLY = 3000.0 * s

## A saved market's scale: its own (from when it was chosen), or none (before
## the scale existed: the world is rebuilt at the default).
static func saved_scale(d: Dictionary) -> float:
	var s := float(d.get("world_scale", 0.0))
	return s if s >= 1000.0 else 0.0
const PRESSURE_HALF := 300.0
## A news jump fades back over this half-life (seconds).
const SHOCK_HALF := 7200.0
const PRESSURE_CAP := 0.5
## News per real day; flash offers per day; black swans: one every ~3 weeks
## on average, memoryless (用户: 完全随机).
## Tuned with tests/sim_exchange.gd (§15). 用户 2026-10-16: 增加事件数量 —
## about two headlines an hour.
const BREAKING_PER_DAY := 36.0
const RUMOR_PER_DAY := 18.0
const FLASH_PER_DAY := 2.5
const SWAN_MEAN := 21.0 * 86400.0
const RANDOM_ANNOUNCES := 2
const NEWS_KEEP := 120
const LOCK_TICKS := 3
const CREDIBILITY := {"低": 0.3, "中": 0.55, "高": 0.8}
## 统一行情 §4.3: a faction's basis on a pack line, its fade and its noise
## (per sqrt second; about 2.5% spread at rest, black markets × their noise).
const BASIS_CAP := 0.08
const BASIS_HALF := 6.0 * 3600.0
const BASIS_NOISE := 0.0002
## Rhodes' selling: this share reaches the line, the rest the venue's basis (§4.4).
const RHODES_LINE_SHARE := 0.5
const RUMOR_FIRST := 0.3

## Local time offset in seconds; -1 = the system's.
static var tz_override := -1

## One market's book.
class Book:
	var id := ""
	var faction := ""
	var category := ""
	var i := 1.0       # the index
	var mu := 1.0      # the day's mean
	var lt := 1.0      # long-term level (black swans move it)
	var rg := 0
	var rl := 0.0      # seconds left in the regime
	var tr := 0.0      # trend per tick
	var p := 0.0       # selling pressure
	var pj := 0.0      # pending jump (log), released under the rate limit
	var sh := 0.0      # shock (log): a news jump the index is pulled toward, fading over hours
	var ew := 0.0      # recent size of moves per tick (vol clustering)
	var mo := 0.0      # recent drift per second (herding: moves feed the next ones)
	var w0 := 0        # rate-limit window start
	var wp := 1.0      # index at the window start
	var lock := 0      # orders do not fill before this time
	var fl := 0.0      # net order flow this step (龙门币 of base price, + buying), 运营策划案 §3.4
	var va := 0.0      # gross traded this step: the candle's volume
	var fe := 0.0      # lasting flow (decaying sum of fl / depth, half-life a day): where fair leans
	var bs := 0.0      # 统一行情: a faction book's basis on its pack line (fraction)
	var lq := 1.0      # 地区本币计价 v0.2: quoted in its faction's currency, its move since (fades over MarketMoney.LQ_HALF)
	var is_line := false
	var c1 := PackedFloat32Array()
	var c15 := PackedFloat32Array()
	var cd := PackedFloat32Array()
	var b1 := -1
	var b15 := -1
	var bd := -1
	# Cached from the faction table.
	var noise := 1.0
	var fx := false
	var cur := ""      # the currency of a rate book (Currencies), "" for goods
	var switches: Array = []
	var active_kind := "all"
	## 交易包报价与实物合约谈判修订案 v0.2 §8.1: a book the faction keeps only so
	## Rhodes can trade every pack there (no preference): the AI and the
	## composites leave it out, so the world goes on as calibrated.
	var thin := false

	func setup(market: String) -> void:
		id = market
		var parts := FactionCatalog.split(market)
		faction = parts[0]
		category = parts[1]
		cur = Currencies.of_book(market)
		fx = not cur.is_empty()
		thin = not fx and not category.is_empty() and FactionCatalog.preference(faction, category) <= 0.0
		var info := FactionCatalog.info(faction)
		noise = float(Currencies.info(cur).get("vol", FX_REF_VOL)) / FX_REF_VOL if fx else float(info.get("noise", 1.0))
		active_kind = str(info.get("active", "all"))
		switches = FactionCatalog.switch_hours(faction)

	## Candles are updated in place (member arrays do not copy).
	func candle(local_t: int, open_price: float, volume: float) -> void:
		var k1 := floori(local_t / 60.0) * 60
		var k15 := floori(local_t / 900.0) * 900
		var kd := floori((local_t - DAY_START) / float(DAY))
		if k1 != b1:
			b1 = k1
			c1.append_array(PackedFloat32Array([open_price, maxf(open_price, i), minf(open_price, i), i, volume]))
			if c1.size() > KEEP_M1 * FIELDS * 2: c1 = c1.slice(c1.size() - KEEP_M1 * FIELDS)
		else:
			var n := c1.size()
			c1[n - 4] = maxf(c1[n - 4], i)
			c1[n - 3] = minf(c1[n - 3], i)
			c1[n - 2] = i
			c1[n - 1] += volume
		if k15 != b15:
			b15 = k15
			c15.append_array(PackedFloat32Array([open_price, maxf(open_price, i), minf(open_price, i), i, volume]))
			if c15.size() > KEEP_M15 * FIELDS * 2: c15 = c15.slice(c15.size() - KEEP_M15 * FIELDS)
		else:
			var n := c15.size()
			c15[n - 4] = maxf(c15[n - 4], i)
			c15[n - 3] = minf(c15[n - 3], i)
			c15[n - 2] = i
			c15[n - 1] += volume
		if kd != bd:
			bd = kd
			cd.append_array(PackedFloat32Array([open_price, maxf(open_price, i), minf(open_price, i), i, volume]))
			if cd.size() > KEEP_D1 * FIELDS * 2: cd = cd.slice(cd.size() - KEEP_D1 * FIELDS)
		else:
			var n := cd.size()
			cd[n - 4] = maxf(cd[n - 4], i)
			cd[n - 3] = minf(cd[n - 3], i)
			cd[n - 2] = i
			cd[n - 1] += volume

	func trim() -> void:
		if c1.size() > KEEP_M1 * FIELDS: c1 = c1.slice(c1.size() - KEEP_M1 * FIELDS)
		if c15.size() > KEEP_M15 * FIELDS: c15 = c15.slice(c15.size() - KEEP_M15 * FIELDS)
		if cd.size() > KEEP_D1 * FIELDS: cd = cd.slice(cd.size() - KEEP_D1 * FIELDS)

	## 统一行情: a pack's line, the one walk its faction books follow.
	func setup_line(cat: String) -> void:
		id = cat
		faction = ""
		category = cat
		cur = ""
		fx = false
		noise = 1.0
		active_kind = "all"
		switches = []
		is_line = true

	## A listed firm's shares (§3.2): its own book, outside the factions' list.
	func setup_stock(firm: String) -> void:
		id = firm
		faction = ""
		category = ""
		cur = ""
		fx = false
		noise = 1.0
		active_kind = "all"
		switches = []

	func to_data() -> Dictionary:
		trim()
		return {"id": id, "i": i, "mu": mu, "lt": lt, "rg": rg, "rl": rl, "tr": tr, "p": p, "pj": pj, "sh": sh, "ew": ew, "mo": mo, "w0": w0, "wp": wp, "fl": fl, "va": va, "fe": fe, "bs": bs, "lq": lq,
			"c1": c1, "c15": c15, "cd": cd, "b1": b1, "b15": b15, "bd": bd}

	func load(d: Dictionary) -> void:
		i = float(d.get("i", 1.0)); mu = float(d.get("mu", 1.0)); lt = float(d.get("lt", 1.0))
		rg = int(d.get("rg", 0)); rl = float(d.get("rl", 0.0)); tr = float(d.get("tr", 0.0))
		p = float(d.get("p", 0.0)); pj = float(d.get("pj", 0.0)); sh = float(d.get("sh", 0.0)); ew = float(d.get("ew", 0.0)); mo = float(d.get("mo", 0.0)); w0 = int(d.get("w0", 0)); wp = float(d.get("wp", i))
		c1 = d.get("c1", PackedFloat32Array()); c15 = d.get("c15", PackedFloat32Array()); cd = d.get("cd", PackedFloat32Array())
		b1 = int(d.get("b1", -1)); b15 = int(d.get("b15", -1)); bd = int(d.get("bd", -1))
		fl = float(d.get("fl", 0.0)); va = float(d.get("va", 0.0)); fe = float(d.get("fe", 0.0)); bs = float(d.get("bs", 0.0)); lq = float(d.get("lq", 1.0))

var t := 0
var rng := RandomNumberGenerator.new()
var books := {}            # market id -> Book (faction books and rate books)
var lines := {}            # 统一行情: category -> Book, one line a pack
var _quotes := {}          # category -> [faction book ids]
var _line_mods := {}       # category -> {mult, vol}
var _basis_mods := {}      # faction book -> basis from news (fraction)
var influence: MarketInfluence
var plans: MarketPlans
var pending_news: Array = []   # {at, title, region, markets, moves}: exposed plans (§4.3)
var effects: Array = []    # {id, title, kind, until, scale, picks, items: [{markets, factions, mult, jump, spread, depth, vol, quota, fee, halt_until, active_all}], rumor: {...}}
var news: Array = []       # {t, id, kind, title, region, cred, status, unread, markets, moves, cause, picks}
var calendar: Array = []   # {at, id, seasonal} or a linked follow-up {at, id, cause, picks, depth, linked}
var flash: Array = []      # {id, faction, kind, category, material, mult, cap, left, until}
var swan := {}             # {at, id, precursor_at, precursor_done}
var rumors_low_until := 0
var post_boost := {}       # faction -> until
## 地区货币策划案 §1: policy rates a year (currency -> rate), the 第纳尔's band
## (book -> {center, pressure, broken_until, next}), 法郎's ceiling (book ->
## {floor, until}: the index cannot go below it), contagion waiting to land
## ({at, markets, x}), and the events' effects in the field (§2: {until, id,
## title, region, key, mult | add, pending}).
var policy := {}
var pegs := {}
var caps := {}
var ripples: Array = []
var field: Array = []
## 可露希尔代售's spread at an anchor (I8, I26: anchor -> {mult, until}) and
## 喀兰贸易's account fee a day (F17: {rate, until}).
var consign := {}
var custody := {}
var penguin := {"fee": 1.0, "risk": 0.0, "until": 0}
var cfd_halt := {}         # issuer -> until
var seasonal_scanned := 0
## Linked events (MarketLinks): follow-ups waiting {at, id, cause, picks}, and
## odds changes id -> [{x, until}].
var chain: Array = []
var boosts := {}
## The world state (态势, MarketLinks.FACTORS): every event pushes it, every draw reads it.
var factors := {}
var barter_seed := 1
var _mods := {}
var _all_day := {}
var _mods_dirty := true
var _next_flash_id := 1
## 罗德岛运营与资产管理策划案 v0.12: the actors who trade (§3.8), the cycle
## (§3.6), the credit pool (§3.7), the listed firms and their share books
## (§3.2), and Rhodes as the factions see it (an Exchange, null in a bare market).
var actors: MarketActors
var econ: EconomyCycle
var credit: CreditPool
var firms: Firms
## 势力与企业经济模型策划案 v0.2 E1: the regions' ledgers.
var regions: MarketRegions
## 货币与资金流修订案 v0.2 F1: money between the currencies and 赤金.
var fxflows := MarketFxFlows.new()
## 货币与资金流修订案 v0.2 F2: the regions' trade.
var trade := MarketTrade.new()
## 事件与模拟对接修订案 v0.2: what events write into the systems, and the news odds.
var hooks := MarketEventHooks.new()
## 经济系统总策划案 v0.1 G2: the households, three classes a region.
var households := MarketHouseholds.new()
## G4: credit ratings.
var ratings := MarketRatings.new()
## 资金闭环与帧数策划案 v0.1 H1: every order's counterparty paid; the world accounts.
var clearing := MarketClearing.new()
## 地区本币计价修订案 v0.2: each holder's own currency; exchange on the books.
var money := MarketMoney.new()
## 玩家资金闭环修订案 v0.6 第二期: the central banks' tools, saving, the fair P/E,
## the currencies' character (MarketMonetary); 赤金's ledger (MarketGold).
var monetary := MarketMonetary.new()
## v0.6 第三期: imports, the lines' fair level, depth, spreads, swans (MarketCorner).
var corner := MarketCorner.new()
## v0.6 第五期: the regions' bond issues and register; the funds' real holdings.
var issues := MarketIssues.new()
var funds := MarketFunds.new()
var gold := MarketGold.new()
## H0: the money audit (tests and probes only: MoneyAudit.enabled).
var audit: MoneyAudit = null
var stocks := {}           # firm id -> Book
var rhodes: Object = null
## Off: the old random market only.
var actors_on := true
## on_news(entry: Dictionary, event: Dictionary), on_step(t: int, dt: int).
var on_news := Callable()
var on_step := Callable()
## Catch-up on a load: called with the share done (0–1), at most every 50 ms
## real time (时间缩放策划案 v0.2 §5, 用户 2026-11-20: 加读条).
var progress_hook := Callable()
## Bumped on every change the screens draw (a step, an event, a load, selling,
## news read), so a chart redraws only when this or its own inputs moved.
var version := 0

func _init() -> void:
	rng.randomize()
	actors = MarketActors.new()
	econ = EconomyCycle.new()
	credit = CreditPool.new()
	credit.hooks = hooks
	firms = Firms.new()
	regions = MarketRegions.new()
	influence = MarketInfluence.new()
	plans = MarketPlans.new()

## A fresh market at `now`, with two hours of history behind it.
## The world's scale this market was started or loaded at.
var scale := 0.0

func start(now: int, seed_value: int = 0) -> void:
	scale = WORLD_SCALE
	_by_cat.clear()
	if seed_value != 0: rng.seed = seed_value
	books.clear()
	policy.clear()
	pegs.clear()
	caps.clear()
	ripples.clear()
	field.clear()
	hooks.load_data({})
	clearing.load_data({})
	money.load_data({})
	monetary.load_data({})
	gold.load_data({})
	corner.load_data({})
	issues.load_data({})
	funds.load_data({})
	Currencies.spread_x = {}
	audit = MoneyAudit.new() if MoneyAudit.enabled else null
	_init_currencies()
	lines.clear()
	for cat in FactionCatalog.line_ids():
		var lb := Book.new()
		lb.setup_line(cat)
		lb.i = clampf(1.0 + rng.randfn(0.0, 0.04), 0.85, 1.15)
		lb.mu = lb.i
		lb.wp = lb.i
		_new_regime(lb)
		lines[cat] = lb
	for id in FactionCatalog.markets():
		var b := Book.new()
		b.setup(id)
		if b.fx:
			b.i = 1.0 if pegs.has(id) else clampf(1.0 + rng.randfn(0.0, 0.04), 0.85, 1.15)
			b.mu = b.i
			b.wp = b.i
			_new_regime(b)
		else:
			b.bs = clampf(rng.randfn(0.0, 0.02), -BASIS_CAP, BASIS_CAP)
		books[id] = b
	_index_quotes()
	for b in books.values():
		if not b.fx: _derive(b)
	t = now - 2 * 3600
	for b in books.values(): b.w0 = t
	for b in lines.values(): b.w0 = t
	plans.clear()
	pending_news.clear()
	_start_world()
	_schedule_swan()
	var cb := on_news
	on_news = Callable()        # the made-up history makes no headlines
	var sb := on_step
	on_step = Callable()
	advance_to(now)
	news.clear()
	on_news = cb
	on_step = sb
	version += 1

## The actors, the cycle and the firms from scratch (a new market, or a save from before them).
func _start_world() -> void:
	econ.start(t, rng)
	firms.start(self)
	actors.start(self)
	regions.start(self)
	households.start()
	fxflows.start(self)
	trade.start(self)
	credit.rebuild(actors, firms, 0.0, 0.0)
	influence.start(self)
	_mods_dirty = true

# --- Time ------------------------------------------------------------------------

static func tz() -> int:
	if tz_override >= 0: return tz_override
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60

## The real time Rhodes time `at` stands for, and back: off the clock's
## anchors only (not the wall clock), so a replayed market goes the same way.
static func real_of(at: int) -> int:
	BaseState.now()     # anchors a clock that has none yet
	return BaseState.anchor_real + floori(float(at + BaseState.stall - BaseState.rhodes_offset - BaseState.anchor_rhodes) / BaseState.time_scale)

static func rhodes_of(real: int) -> int:
	BaseState.now()
	return BaseState.anchor_rhodes + (real - BaseState.anchor_real) * BaseState.time_scale - BaseState.stall + BaseState.rhodes_offset

## "第 12 日 14:20": Rhodes time `at` (时间缩放策划案 v0.2 §6.1).
static func stamp(at: int) -> String:
	var day := floori(float(local(at)) / DAY) - floori(float(local(BaseState.born)) / DAY) + 1
	var sec := posmod(local(at), DAY)
	return "第 %d 日 %s" % [day, "%02d:%02d" % [sec / 3600, (sec % 3600) / 60]]

static func local(at: int) -> int:
	return at + tz()

static func hour_at(at: int) -> int:
	return int(posmod(local(at), DAY) / 3600)

## The trading day (local 08:00 to 08:00) `at` falls in.
static func day_key(at: int) -> int:
	return floori(float(local(at) - DAY_START) / DAY)

## Unix time of the next local 08:00 after `at`.
static func next_day_start(at: int) -> int:
	return (day_key(at) + 1) * DAY + DAY_START - tz()

## Runs the market up to `now` in the steps EXACT_WINDOW / MID_WINDOW / MAX_SIM
## describe: exact ticks last, coarser steps further back.
func advance_to(now: int) -> void:
	if t <= 0:
		start(now)
		return
	var k := BaseState.time_scale
	if now - t > MAX_SIM * k: t = now - MAX_SIM * k
	# Online a 2 s real tick is one step of 2 × scale Rhodes seconds.
	var tick := TICK * k
	var from := t
	var shown := Time.get_ticks_msec()
	while t + TICK <= now:
		var left := now - t
		var dt := mini(tick, left)
		if left > MID_WINDOW * k: dt = mini(mini(COARSE * k, COARSE_CAP), left - MID_WINDOW * k)
		elif left > EXACT_WINDOW * k: dt = mini(MID_STEP * k, left - EXACT_WINDOW * k)
		_step(maxi(dt, TICK))
		if progress_hook.is_valid() and Time.get_ticks_msec() - shown >= 50:
			shown = Time.get_ticks_msec()
			progress_hook.call(float(t - from) / float(maxi(1, now - from)))

func _step(dt: int) -> void:
	t += dt
	if _mods_dirty: _rebuild_mods()
	var lt := local(t)
	var minute_of_day := int(posmod(lt, DAY) / 60)
	var hour := minute_of_day / 60
	var fx_rate_before := fx_rate()
	# One shock for every book at once, bigger in a panic (contagion), and a
	# panic drags goods down and 赤金 up while it lasts.
	var panic := maxf(0.0, factor("panic"))
	_common = rng.randfn(0.0, COMMON_NOISE * (1.0 + PANIC_VOL * panic)) * sqrt(float(dt) / TICK)
	_crash = PANIC_DRIFT * panic * float(dt) / TICK
	for b: Book in books.values():
		if b.fx: _move(b, dt, hour, minute_of_day, lt)
	for b: Book in lines.values():
		_move(b, dt, hour, minute_of_day, lt)
	for b: Book in books.values():
		if not b.fx: _move_quote(b, dt)
	if actors_on:
		for b: Book in stocks.values(): _move_stock(b, dt, lt)
	_events(dt)
	# (Effects that expired this step: the books re-derived before anyone trades.)
	if _mods_dirty: _rebuild_mods()
	if actors_on:
		money.begin(self)
		_world_step(dt)
		money.end(self, dt)
	if audit != null: audit.close(self)
	_news_due()
	if fx_rate_before != fx_rate(): Economy.fx = fx_rate()
	_publish_rates()
	version += 1
	if on_step.is_valid(): on_step.call(t, dt)

func _move(b: Book, dt: int, hour: int, minute_of_day: int, lt: int) -> void:
	var m: Dictionary = _mods.get(b.id, EMPTY)
	var ticks := float(dt) / TICK
	b.rl -= dt
	if b.rl <= 0.0: _new_regime(b)
	var regime: Dictionary = REGIMES[b.rg]
	var vol := float(regime.noise) * float(m.get("vol", 1.0))
	if b.fx: pass
	elif b.is_line: vol *= b.noise
	else:
		vol *= b.noise
		if not _active_book(b, hour): vol *= OFF_HOURS.vol
		for h in b.switches:
			var gap := absi(minute_of_day - int(h) * 60)
			if mini(gap, 1440 - gap) <= 30: vol *= SWITCH_VOL
	var root := sqrt(ticks)
	var calm := FX_CALM * b.noise if b.fx else 1.0
	# A broken peg floats like an emerging currency until it is reset.
	if b.fx and pegs.has(b.id) and not pegged(b.id): calm = FX_CALM * PEG_FLOAT_VOL / FX_REF_VOL
	# Volatility clusters: after big moves, bigger moves.
	vol *= clampf(b.ew / CLUSTER_BASE, 0.7, CLUSTER_MAX) if b.ew > 0.0 else 1.0
	# Fat tails: now and then a move several times the usual.
	if rng.randf() < TAIL_CHANCE * ticks: vol *= TAIL_SIZE
	# A currency's hidden flash: no news, a few percent, fading back.
	if b.fx and rng.randf() < float(dt) / (FX_FLASH_DAYS * DAY):
		var size := rng.randf_range(FX_FLASH.x, FX_FLASH.y) * b.noise * (1.0 if rng.randf() < 0.5 else -1.0)
		b.pj += log(1.0 + size)
		b.sh += log(1.0 + size)
	# The day's mean wanders back to 1, slowly.
	# v0.6 第三期 §3.5 B: a pack line's mean wanders back to its fair level (its
	# cost × its scarcity, MarketCorner), the rest to 1.
	var home := log(corner.fair_of(b.id)) if b.is_line and actors_on else 0.0
	b.mu = exp(log(b.mu) * (1.0 - K_MEAN * dt) + home * K_MEAN * dt + rng.randfn(0.0, MEAN_NOISE * (FX_DAY * b.noise if b.fx else 1.0)) * root)
	if absf(b.sh) > 0.0001: b.sh *= pow(0.5, dt / SHOCK_HALF)
	var mult := float(m.get("mult", 1.0))
	if b.fx: mult = 1.0 + (mult - 1.0) * FX_JUMP * b.noise
	var target := b.mu * b.lt * mult * exp(b.sh) * (exp(clampf(FAIR_LEVEL * b.fe, -FAIR_RANGE, FAIR_RANGE)) if actors_on else 1.0)
	var x := log(b.i)
	# A running market forgets where "normal" is (bubbles): momentum weakens the pull back.
	var pull := K_INTRADAY / (1.0 + absf(b.mo) / MOMENTUM_REF)
	var beta := _fx_beta(b.cur) if b.fx else (BLACK_BETA if b.noise > 1.0 else 1.0)
	# §3.4: the actors' orders move the price; the noise left is about 4 tenths;
	# lasting buying or selling also moves where the book thinks fair is.
	var flow := 0.0
	if actors_on:
		vol *= NOISE_SCALE
		if b.fl != 0.0: flow = b.fl / _depth_cached(b.id)
		# Lasting buying or selling leans fair value, within bounds, and is forgotten over days.
		# A rate book's lean goes as its volatility, like the rest of its move
		# (货币与资金流修订案 v0.2: else money flows push a currency like goods).
		b.fe = b.fe * pow(0.5, dt / FAIR_HALF) + flow * calm
	var move := (log(target) - x) * minf(1.0, pull * dt) + calm * (b.tr * ticks + HERDING * b.mo * dt + rng.randfn(0.0, vol) * root + beta * (_common - _crash) + IMPACT * flow)
	# 里拉 weakens day by day (§1.4).
	# v0.6 第二期 §3.4 G: from its deficit now (里拉's 0.0003 a day is where it starts).
	if b.fx: move += (monetary.drift_of(b.cur) if actors_on else float(Currencies.info(b.cur).get("drift", 0.0))) * dt / DAY
	x += move
	# News moves come in under the rate limit, the rest next window.
	if t - b.w0 >= LIMIT_WINDOW:
		b.w0 = t
		b.wp = b.i
	var lo := log(b.wp * (1.0 - LIMIT))
	var hi := log(b.wp * (1.0 + LIMIT))
	if absf(b.pj) > 0.0001:
		var release := clampf(b.pj, minf(0.0, lo - x), maxf(0.0, hi - x))
		x += release
		b.pj -= release
	else: b.pj = 0.0
	x = clampf(x, lo, hi)
	x = _hold(b, x, dt)
	var old := b.i
	b.i = clampf(exp(x), 0.05, 20.0)
	var r := log(b.i / old)
	var keep_c := pow(CLUSTER_KEEP, ticks)
	b.ew = b.ew * keep_c + (1.0 - keep_c) * absf(r) / maxf(root, 1.0)
	var keep_m := pow(MOMENTUM_KEEP, dt)
	b.mo = b.mo * keep_m + (1.0 - keep_m) * r / float(dt)
	if b.p > 0.0001: b.p *= pow(0.5, dt / PRESSURE_HALF)
	b.candle(lt, old, b.va if actors_on else absf(b.i - old) * 4000.0 * rng.randf())
	b.fl = 0.0
	b.va = 0.0

## 统一行情 §4.3: a faction book follows its pack line; its basis fades back
## over BASIS_HALF and wanders a little (more on a black market).
func _move_quote(b: Book, dt: int) -> void:
	# A thin book (v0.2 §8.1) is its line, no basis of its own.
	if b.thin:
		if b.lq != 1.0: b.lq = 1.0 + (b.lq - 1.0) * pow(0.5, dt / MarketMoney.LQ_HALF)
		_derive(b)
		return
	b.bs = clampf(b.bs * pow(0.5, dt / BASIS_HALF) + rng.randfn(0.0, BASIS_NOISE * maxf(b.noise, 1.0)) * sqrt(float(dt)), -BASIS_CAP, BASIS_CAP)
	if b.p > 0.0001: b.p *= pow(0.5, dt / PRESSURE_HALF)
	if b.lq != 1.0: b.lq = 1.0 + (b.lq - 1.0) * pow(0.5, dt / MarketMoney.LQ_HALF)
	_derive(b)

## A faction book's index: its line × (1 + basis), the news basis included.
func _derive(b: Book) -> void:
	var line: Book = lines.get(b.category)
	if line == null: return
	var off := clampf(b.bs + float(_basis_mods.get(b.id, 0.0)), -BASIS_CAP, BASIS_CAP)
	b.i = clampf(line.i * (1.0 + off) * b.lq, 0.05, 20.0)
	b.ew = line.ew
	b.mo = line.mo

func _index_quotes() -> void:
	_quotes.clear()
	_quotes_all.clear()
	_by_cat.clear()
	for id in books:
		var b: Book = books[id]
		if b.fx or b.category.is_empty(): continue
		if not _quotes_all.has(b.category): _quotes_all[b.category] = []
		_quotes_all[b.category].append(id)
		# A thin book (v0.2 §8.1) follows its line but weighs nothing in it.
		if b.thin: continue
		if not _quotes.has(b.category): _quotes[b.category] = []
		_quotes[b.category].append(id)

## A share book: back toward the firm's fundamental value over a couple of
## days, pushed by orders, a little noise (§3.2, §3.4).
func _move_stock(b: Book, dt: int, lt: int) -> void:
	var fair_i: float = firms.fair_index(b.id)
	var x := log(b.i)
	var flow := b.fl / stock_depth(b.id)
	var noise := 0.0012 * NOISE_SCALE * sqrt(float(dt) / TICK)
	if absf(b.sh) > 0.0001: b.sh *= pow(0.5, dt / SHOCK_HALF)
	x += (log(maxf(fair_i, 0.01)) + b.sh - x) * minf(1.0, STOCK_PULL * dt) + IMPACT * flow + rng.randfn(0.0, noise) + HERDING * b.mo * dt * 0.5
	var old := b.i
	b.i = clampf(exp(x), 0.02, 50.0)
	var r := log(b.i / old)
	var keep_c := pow(CLUSTER_KEEP, float(dt) / TICK)
	b.ew = b.ew * keep_c + (1.0 - keep_c) * absf(r)
	var keep_m := pow(MOMENTUM_KEEP, dt)
	b.mo = b.mo * keep_m + (1.0 - keep_m) * r / float(dt)
	b.candle(lt, old, b.va)
	b.fl = 0.0
	b.va = 0.0

func _world_step(dt: int) -> void:
	var day := day_key(t)
	if day != _world_day:
		if _world_day >= 0:
			econ.day_close(self, _world_day)
			clearing.day_close(self)
		_world_day = day
	actors.step(self, dt)
	firms.step(self, dt)
	regions.step(self, dt)
	fxflows.step(self, dt)
	corner.step(self)
	issues.step(self)
	funds.step(self)
	trade.step(self)
	econ.step(self)
	influence.step(self, dt)
	plans.step(self, dt)
	if t % MarketActors.ROUND < dt:
		# 外部世界注资修订案: abroad gives back a share of what it holds.
		clearing.unwind(self, maxi(1, dt / MarketActors.ROUND))
		var debt := 0.0
		var deposits := 0.0
		if rhodes != null:
			# v0.6 §3.2: what 可露希尔 owes the pool (she lends Rhodes), and what
			# Rhodes keeps with her: the deposits and ACCOUNT_LEND of the balance.
			debt = float(clearing.closure.get("pool_debt", 0.0))
			deposits = RhodesLedger.pooled(self)
		credit.rebuild(actors, firms, debt, deposits)
		# G2: the households' deposits lend; G4: the regions' bonds borrow, each in its currency.
		credit.add_pools(households.deposits(self), regions.borrowing(issues), monetary.facility)

var _world_day := -1
var _depth_cache := {}
var _depth_slot := -1

## depth() for the flow, worked out once per 5 minutes (it only moves with the hour and events).
func _depth_cached(market: String) -> float:
	var slot := t / 300
	if slot != _depth_slot or _mods_dirty:
		_depth_slot = slot
		_depth_cache.clear()
	var d: Variant = _depth_cache.get(market)
	if d == null:
		d = depth(market)
		_depth_cache[market] = d
	return float(d)

## §3.4 order flow: `lmd` of base price (+ buying) into `market` this step.
## 统一行情 §4.4: a faction book's flow goes to its pack line; Rhodes' own
## trades half to the line and half to that venue's basis; an arbitrage
## ("arb:…") only to the basis.
## 用户 2026-11-26 (玩家买入的市场反应过高了，买10个就有很大的增幅): Rhodes'
## own trades meet a market this many times deeper than the factions' depth
## (a pack is worth 8,000–42,000 龙门币 now, the depth was set for less); the
## factions' own flows keep the depth they were tuned on.
const RHODES_DEPTH := 1.0

func add_flow(market: String, lmd: float, who: String = "", paid: float = NAN) -> void:
	var b: Book = books.get(market)
	if b == null:
		b = lines.get(market)
		if b == null: return
	var volume := absf(lmd)
	if who == "rhodes": lmd /= RHODES_DEPTH
	if not b.fx and not b.is_line:
		var line: Book = lines.get(b.category)
		var to_line := lmd
		if who.begins_with("arb:"): to_line = 0.0
		elif who == "rhodes": to_line = lmd * RHODES_LINE_SHARE
		if to_line != lmd: _push_basis(b, IMPACT * (lmd - to_line) / maxf(_depth_cached(b.id), 1000.0 * WORLD_SCALE))
		if line != null:
			line.fl += to_line
			line.va += volume
	else:
		b.fl += lmd
		b.va += volume
	if who == "rhodes_upkeep": actors.saw_upkeep(market)
	if (who == "rhodes" or who == "rhodes_upkeep") and actors_on: clearing.settle_rhodes(self, market, volume * signf(lmd), paid)
	version += 1

## A rate book moved by `fraction` whole (an emergency intervention), released
## under the rate limit like any jump, not scaled as news is.
func jump_book(market: String, fraction: float) -> void:
	var b: Book = books.get(market)
	if b == null: return
	var x := log(maxf(0.05, 1.0 + fraction))
	b.pj += x
	b.sh += x

func _push_basis(b: Book, x: float) -> void:
	b.bs = clampf(b.bs + x, -BASIS_CAP, BASIS_CAP)
	_derive(b)

func add_stock_flow(firm: String, lmd: float, _who: String = "") -> void:
	var b: Book = stocks.get(firm)
	if b == null: return
	b.fl += lmd
	b.va += absf(lmd)

## A share book's depth: the share of its market value that trades without moving it much.
func stock_depth(firm: String) -> float:
	var b: Book = stocks.get(firm)
	var cap := firms.base_lmd(firm) * (b.i if b != null else 1.0) * float(firms.f_of(firm).get("shares", 1.0))
	return maxf(20000.0 * WORLD_SCALE, cap * 0.02 * (1.0 + clampf(actors.maker_share, 0.0, 0.6)))

## Price of a share in 龙门币.
func stock_price(firm: String) -> float:
	var b: Book = stocks.get(firm)
	return firms.price_from_index(firm, b.i if b != null else 1.0)

const EMPTY := {}
## 运营策划案 §3.4: orders against depth; the noise left; how lasting flow moves fair.
const IMPACT := 0.5
const NOISE_SCALE := 0.4
const FAIR_LEVEL := 0.05
const FAIR_RANGE := 0.4
const FAIR_HALF := 86400.0
const STOCK_PULL := 0.693 / (2.0 * 86400.0)
## Market behaviour (用户: 股市的事情你知道的).
const CLUSTER_BASE := 0.0010
const CLUSTER_MAX := 3.0
const CLUSTER_KEEP := 0.97
const TAIL_CHANCE := 0.0008
const TAIL_SIZE := 6.0
## Herding: a share of the recent drift (per second, ~15 min memory) carries on.
## Below 1, so trends run and then tire instead of exploding.
const HERDING := 0.6
const MOMENTUM_KEEP := 0.9989
const MOMENTUM_REF := 0.00002
const COMMON_NOISE := 0.0005
const PANIC_VOL := 1.5
const PANIC_DRIFT := 0.00001
const FX_BETA := -0.8
const BLACK_BETA := 1.3
## In a panic 法郎 strengthens, the high-yield currencies fall harder (§1.4).
const HAVEN_BETA := 0.6
const RISKY_BETA := -1.6

## 货币与资金流修订案 v0.2 Q3: no written-in havens any more; who gains in a
## panic is the money's call (MarketFxFlows). The constants stay for reference.
static func _fx_beta(_cur: String) -> float:
	return 0.0
var _common := 0.0
var _crash := 0.0

func _active_book(b: Book, hour: int) -> bool:
	if _all_day.has(b.faction): return true
	match b.active_kind:
		"day": return hour >= 8 and hour < 20
		"night": return hour >= 20 or hour < 8
	return true

func _new_regime(b: Book) -> void:
	var roll := rng.randf()
	var acc := 0.0
	for k in range(REGIMES.size()):
		acc += float(REGIMES[k].odds)
		if roll <= acc or k == REGIMES.size() - 1:
			b.rg = k
			break
	var secs: Array = REGIMES[b.rg].secs
	b.rl = rng.randf_range(float(secs[0]), float(secs[1]))
	b.tr = float(REGIMES[b.rg].trend) * (1.0 if rng.randf() < 0.5 else -1.0)

# --- Candles -------------------------------------------------------------------------

## Candles of `market` at `period` ("1m", "5m", "15m", "1h", "4h", "1d", "1w"):
## [[o, h, l, c, v], …], oldest first, in display units (rate books in units
## per 赤金, crosses in 龙门币 per unit, goods ×100).
func candles(market: String, period: String, limit: int = 120) -> Array:
	if Currencies.is_cross(market): return _cross_candles(Currencies.cross_cur(market), period, limit)
	var b: Book = shown_book(market)
	if b == null: return []
	var src := b.c1
	var group := 1
	match period:
		"5m": group = 5
		"15m": src = b.c15
		"1h":
			src = b.c15
			group = 4
		"4h":
			src = b.c15
			group = 16
		"1d": src = b.cd
		"1w":
			src = b.cd
			group = 7
		_: pass
	var scale := display_scale_any(market, self)
	var out: Array = []
	var n := src.size() / FIELDS
	# Groups end at the newest candle; the oldest group may be partial.
	var end := n
	while end > 0 and out.size() < limit:
		var begin := maxi(0, end - group)
		var o := src[begin * FIELDS]
		var h := -INF
		var lo := INF
		var c := src[(end - 1) * FIELDS + 3]
		var v := 0.0
		for k in range(begin, end):
			h = maxf(h, src[k * FIELDS + 1])
			lo = minf(lo, src[k * FIELDS + 2])
			v += src[k * FIELDS + 4]
		out.append([o * scale, h * scale, lo * scale, c * scale, v])
		end = begin
	out.reverse()
	if out.size() > limit: out = out.slice(out.size() - limit)
	return out

## X / 龙门币 from 龙门币/赤金 over X/赤金, candle by candle (the books' candles
## share their times). Close and open are exact; high and low are the widest
## the two could make.
func _cross_candles(cur: String, period: String, limit: int) -> Array:
	var a := candles(FactionCatalog.FX, period, limit)
	var b := candles(Currencies.book(cur), period, limit)
	var n := mini(a.size(), b.size())
	var out: Array = []
	for k in range(n):
		var x: Array = a[a.size() - n + k]
		var y: Array = b[b.size() - n + k]
		out.append([x[0] / maxf(y[0], 1e-9), x[1] / maxf(y[2], 1e-9), x[2] / maxf(y[1], 1e-9), x[3] / maxf(y[3], 1e-9), x[4] + y[4]])
	return out

## 1 unit of `cur` in 龙门币 now.
func cross_rate(cur: String) -> float:
	return fx_rate() / maxf(rate_of(cur), 1e-9)

## Shares ("stock:<firm>") show their price in 龙门币 (用户 2026-11-26).
static func display_scale_any(market: String, m: MarketState) -> float:
	if market.begins_with("stock:") and m != null:
		return m.firms.base_lmd(market.substr(6))
	return display_scale(market)

static func display_scale(market: String) -> float:
	# A regional index shows 1000 × its level (v0.2 §5.5).
	if market.begins_with("reg:"): return 1000.0
	# A faction composite shows 100 × its level (Exchange.cfd_price).
	if market.begins_with("comp:"): return 100.0
	var cur := Currencies.of_book(market)
	if not cur.is_empty(): return Currencies.base(cur)
	# A pack line or a faction book ("<faction>:<category>") draws at its pack's quote.
	return Packs.quote_base(market.get_slice(":", 1) if ":" in market else market)

# --- Quotes ----------------------------------------------------------------------------

func active(faction: String, hour: int = -1) -> bool:
	if hour < 0: hour = hour_at(t)
	if _mods_dirty: _rebuild_mods()
	if _all_day.has(faction): return true
	return FactionCatalog.active_at(faction, hour)

func index(market: String) -> float:
	var b: Book = books.get(market)
	if b == null: b = lines.get(market)
	if b == null and (market.begins_with("reg:") or market.begins_with("comp:")) and regions != null: b = regions.books.get(market)
	if b == null and market.begins_with("comp:"): return composite(market.substr(5))
	return b.i if b != null else 1.0

## The book whose candles show `market`: a faction book shows its pack line.
func shown_book(market: String) -> Book:
	var b: Book = books.get(market)
	if b == null: b = lines.get(market)
	if b == null and market.begins_with("stock:"): b = stocks.get(market.substr(6))
	if b == null and (market.begins_with("reg:") or market.begins_with("comp:")) and regions != null: b = regions.books.get(market)
	if b != null and not b.fx and not b.is_line and lines.has(b.category): b = lines[b.category]
	return b

## The pack line under a faction book (itself for a line, the book for a rate).
func line_of(market: String) -> Book:
	var b: Book = books.get(market)
	if b == null: return lines.get(market)
	if b.fx: return b
	return lines.get(b.category, b)

func is_line(market: String) -> bool:
	return lines.has(market)

## Puts a book at `value` now, with nothing pending (tests and tools): a
## faction book through its line, its basis cleared.
func pin(market: String, value: float) -> void:
	var b: Book = books.get(market)
	if b == null: b = lines.get(market)
	if b == null: return
	if not b.fx and not b.is_line:
		b.bs = 0.0
		b.p = 0.0
		b.lock = 0
		b = lines.get(b.category)
		if _mods_dirty: _rebuild_mods()
		value /= (1.0 + clampf(float(_basis_mods.get(market, 0.0)), -BASIS_CAP, BASIS_CAP)) * maxf((books[market] as Book).lq, 0.01)
	b.i = value
	b.wp = value
	b.mu = value
	b.p = 0.0
	b.lock = 0
	b.pj = 0.0
	b.sh = 0.0
	b.mo = 0.0
	b.tr = 0.0
	if b.is_line:
		for q in quotes_all(b.id): _derive(books[q])

## The faction books on a pack line that make it (thin ones left out).
func quotes_of(cat: String) -> Array:
	return _quotes.get(cat, [])

## Every faction book quoting a pack, thin ones too (what Rhodes can trade at).
var _quotes_all := {}

func quotes_all(cat: String) -> Array:
	return _quotes_all.get(cat, [])

## A faction book's basis now (news included), fraction.
func basis(market: String) -> float:
	var b: Book = books.get(market)
	if b == null or b.fx: return 0.0
	if _mods_dirty: _rebuild_mods()
	return clampf(b.bs + float(_basis_mods.get(market, 0.0)), -BASIS_CAP, BASIS_CAP)

func price(market: String) -> float:
	if Currencies.is_cross(market): return cross_rate(Currencies.cross_cur(market))
	return index(market) * display_scale(market)

## The day's change of `market` (from the trading day's open).
func change(market: String) -> float:
	if Currencies.is_cross(market):
		var day := _cross_candles(Currencies.cross_cur(market), "1d", 1)
		return (price(market) - float(day[0][0])) / maxf(float(day[0][0]), 1e-9) if not day.is_empty() else 0.0
	var b: Book = shown_book(market)
	if b == null or b.cd.size() < FIELDS: return 0.0
	var o := b.cd[b.cd.size() - FIELDS]
	return (b.i - o) / maxf(o, 0.0001)

func mods(market: String) -> Dictionary:
	if _mods_dirty: _rebuild_mods()
	return _mods.get(market, {})

## Full bid/ask gap now (fraction).
func spread(market: String) -> float:
	var b: Book = books.get(market)
	if b == null: return 0.0
	if b.is_line: return 0.0
	if b.fx: return 0.0
	var s := float(FactionCatalog.info(b.faction).get("spread", 0.03)) * float(mods(market).get("spread", 1.0))
	if not active(b.faction): s *= OFF_HOURS.spread
	return s

func depth(market: String) -> float:
	var b: Book = books.get(market)
	if b == null:
		# 统一行情 §4.1: a line is as deep as its faction books together.
		if lines.has(market):
			var sum := 0.0
			for q in quotes_of(market):
				if not (books[q] as Book).thin: sum += depth(str(q))
			return maxf(sum, 1000.0 * WORLD_SCALE)
		return DEPTH_LMD
	var d := DEPTH_LMD * float(FactionCatalog.info(b.faction).get("depth", 1.0)) * float(mods(market).get("depth", 1.0))
	if not active(b.faction): d *= OFF_HOURS.depth
	# v0.6 第三期 §3.5 C: as deep as its keeper's stock, cash and nerve.
	if actors_on and not b.fx: d *= corner.depth_of(b.faction)
	# The makers' money deepens every book (§3.8.5).
	if actors_on: d *= 1.0 + clampf(actors.maker_share, 0.0, 0.6)
	return maxf(d, 1000.0 * WORLD_SCALE)

## What the faction pays, as a multiple of base price before preference.
func bid(market: String) -> float:
	var b: Book = books.get(market)
	if b == null: return index(market) if lines.has(market) else 0.0
	return b.i * (1.0 - b.p) * (1.0 - spread(market) * 0.5)

func ask(market: String) -> float:
	var b: Book = books.get(market)
	if b == null: return index(market) if lines.has(market) else 0.0
	return b.i * (1.0 + spread(market) * 0.5)

func halted(market: String) -> bool:
	if Currencies.is_cross(market): return halted(FactionCatalog.FX) or halted(Currencies.book(Currencies.cross_cur(market)))
	return int(mods(market).get("halt_until", 0)) > t

func locked(market: String) -> bool:
	var b: Book = books.get(market)
	return b != null and b.lock > t

func fee_extra(market: String) -> float:
	return float(mods(market).get("fee", 0.0))

func quota_mult(faction: String) -> float:
	var m := 1.0
	for e in effects:
		for item in e.items:
			if item.has("quota") and faction in item.get("factions", []): m = minf(m, float(item.quota))
	return m

## Selling `value` (龙门币 of base price) into `market` pushes it down; it
## is order flow too (§3.4), Rhodes' own unless `who` says otherwise.
func add_pressure(market: String, value: float, who: String = "rhodes", paid: float = NAN) -> void:
	var b: Book = books.get(market)
	if b == null: return
	var shown_value := value
	if who == "rhodes": value /= RHODES_DEPTH
	b.p = clampf(b.p + value / depth(market), 0.0, PRESSURE_CAP)
	var shown: Book = lines.get(b.category, b) if not b.fx else b
	if shown.c1.size() >= FIELDS: shown.c1[shown.c1.size() - 1] += absf(shown_value)
	if actors_on and value > 0.0:
		if b.fx: b.fl -= value
		else:
			var share := RHODES_LINE_SHARE if who == "rhodes" else 1.0
			shown.fl -= value * share
			if share < 1.0: _push_basis(b, -IMPACT * value * (1.0 - share) / maxf(depth(market), 1000.0 * WORLD_SCALE))
		if who == "rhodes" and rhodes != null:
			actors.rhodes_trade(self, b.faction, market, -shown_value)
		if who == "rhodes": clearing.settle_rhodes(self, market, -shown_value, paid)
	version += 1

## The books of a category the factions really trade (no thin ones), built
## once: the book set never changes after start or load.
var _by_cat := {}

func books_of_cat(category: String) -> Array:
	if _by_cat.is_empty():
		for b: Book in books.values():
			if b.fx or b.thin or b.category.is_empty(): continue
			if not _by_cat.has(b.category): _by_cat[b.category] = []
			_by_cat[b.category].append(b)
	return _by_cat.get(category, [])

## The faction's composite index: the mean of its markets.
func composite(faction: String) -> float:
	var total := 0.0
	var n := 0
	for b: Book in books.values():
		if b.faction == faction and not b.thin:
			total += b.i
			n += 1
	return total / maxf(n, 1)

func fx_rate() -> float:
	return index(FactionCatalog.FX) * 1000.0

func threat_mult(region: String) -> float:
	return float(field_mods(region).mult.get("threat", 1.0))

## Units of `cur` per 赤金 now (its book's index × base).
func rate_of(cur: String) -> float:
	return index(Currencies.book(cur)) * Currencies.base(cur)

## Policy rate a year (§1.3).
func policy_rate(cur: String) -> float:
	# The cycle leans every rate a little (§3.6).
	# v0.6 第二期 §3.4 H: the cycle is measured, it no longer leans the rates.
	return float(policy.get(cur, Currencies.info(cur).get("rate", 0.0)))

func _init_currencies() -> void:
	for cur in Currencies.ORDER:
		if not policy.has(cur): policy[cur] = float(Currencies.info(cur).rate)
		var id := Currencies.book(cur)
		if Currencies.info(cur).has("peg") and not pegs.has(id): pegs[id] = {"center": 1.0, "pressure": 0.0, "broken_until": 0, "next": 1.0}

func _publish_rates() -> void:
	for cur in Currencies.ORDER: Currencies.live[cur] = rate_of(cur)

# --- Pegs, the ceiling, intervention, contagion (§1.4) -----------------------------------

## The band's pressure builds by how far the market tried to leave it.
const PEG_GAIN := 25.0
const PEG_DECAY_HALF := 86400.0
## Once the pressure is full, the break comes within hours.
const PEG_BREAK_SECS := 6.0 * 3600.0
const PEG_FLOAT_DAYS := Vector2(7.0, 14.0)
const PEG_RESET := Vector2(0.10, 0.30)
## 龙门方面入市干预: beyond ±12% of 1000, 15% an hour.
const INTERVENE_AT := 0.12
const INTERVENE_ODDS := 0.15
## Contagion: an event moving a currency this much carries over (§3.3).
const RIPPLE_MIN := 0.03
const RIPPLE_DELAY := Vector2i(600, 3600)
const RIPPLE_SHARE := Vector2(0.3, 0.8)

## A rate book's band (第纳尔) or ceiling (法郎) holds the index in.
func _hold(b: Book, x: float, dt: int) -> float:
	if not b.fx: return x
	var peg: Dictionary = pegs.get(b.id, {})
	if not peg.is_empty() and int(peg.broken_until) <= t:
		var band := float(Currencies.info(b.cur).get("peg", 0.02))
		var lo := log(float(peg.center) * (1.0 - band))
		var hi := log(float(peg.center) * (1.0 + band))
		var excess := maxf(x - hi, lo - x)
		peg.pressure = float(peg.pressure) * pow(0.5, dt / PEG_DECAY_HALF) + maxf(0.0, excess) * PEG_GAIN
		x = clampf(x, lo, hi)
	var cap: Dictionary = caps.get(b.id, {})
	if not cap.is_empty():
		if int(cap.until) > t: x = maxf(x, log(float(cap.floor)))
		else: caps.erase(b.id)
	return x

func _peg_step(dt: int) -> void:
	for id in pegs:
		var peg: Dictionary = pegs[id]
		var broken := int(peg.broken_until)
		if broken > 0 and broken <= t:
			# Floated long enough: pegged again, weaker.
			peg.center = float(peg.next)
			peg.broken_until = 0
			peg.pressure = 0.0
			# 经济系统总策划案 G5 (压测: a peg broken every fortnight): the new parity is
			# the currency's anchor, or the macro fund keeps valuing it at the old one
			# and the bank spends its reserves holding a band nobody believes in.
			if books.has(id): (books[id] as Book).lt = float(peg.center)
			fire("F11", {}, "", 0, PEG_NEWS)
		# §3.8: the band breaks once the bank's reserves are spent.
		elif broken == 0 and float(peg.pressure) >= 1.0 and float(fxflows.reserves.get(Currencies.of_book(str(id)), 0.0)) <= 0.0 and rng.randf() < dt / PEG_BREAK_SECS:
			fire("F12", {}, "", 0, PEG_NEWS)

## 事件与模拟对接修订案 v0.2 §3.11: a band broken or set again by the systems.
const PEG_NEWS := 0.7
## G5: an intervention, a peg broken or a cap set moves a currency at most this much at once.
const REGIME_MAX := 0.35
const INTERVENE_NEWS := 0.7

func _break_peg(market: String) -> void:
	var peg: Dictionary = pegs.get(market, {})
	if peg.is_empty() or int(peg.broken_until) > t: return
	peg.broken_until = t + int(rng.randf_range(PEG_FLOAT_DAYS.x, PEG_FLOAT_DAYS.y) * DAY)
	peg.next = float(peg.center) * (1.0 + rng.randf_range(PEG_RESET.x, PEG_RESET.y))
	peg.pressure = 0.0

func pegged(market: String) -> bool:
	return pegs.has(market) and int(pegs[market].broken_until) <= t

func _intervene_step(dt: int) -> void:
	if t % 3600 >= dt: return
	if absf(index(FactionCatalog.FX) - 1.0) > INTERVENE_AT and rng.randf() < INTERVENE_ODDS: fire("F0", {}, "", 0, INTERVENE_NEWS)

## A currency's event jump `x` (index) carried to its ties after a delay.
func _ripple(cur: String, x: float) -> void:
	for tie in Currencies.TIES.get(cur, []):
		var markets := _resolve(str(tie[0]), [], "")
		# Ties are in value terms: a currency falling is its index rising.
		var follow := float(tie[1]) * x * (1.0 if Currencies.is_fx(str(tie[0])) else -1.0)
		ripples.append({"at": t + rng.randi_range(RIPPLE_DELAY.x, RIPPLE_DELAY.y), "markets": markets, "x": follow * rng.randf_range(RIPPLE_SHARE.x, RIPPLE_SHARE.y)})

func _ripple_step() -> void:
	if ripples.is_empty(): return
	for r in ripples.duplicate():
		if int(r.at) > t: continue
		ripples.erase(r)
		for m in r.markets: _jump(str(m), float(r.x))

# --- In the field (§2) --------------------------------------------------------------------

## Multiplying effects clamp here once stacked (拍板 #4); adding ones do not.
const FIELD_RANGE := Vector2(0.8, 1.2)
const FIELD_ADD := ["kannot_stock", "feature_add"]

## The field effects on `region` now: {mult: {key: x}, add: {key: n}, titles: […]}.
## Keys: threat, elite, enemy:<tag>, route:<node>, post:<faction>,
## post_price:<faction>, kannot_buy, kannot_stock, loot:<category>, gold_drop,
## feature_add, feature_rate, reward, camp_fx.
func field_mods(region: String) -> Dictionary:
	var mult := {}
	var add := {}
	var titles: Array = []
	for f in field:
		if int(f.until) <= t or f.get("pending", false): continue
		if str(f.region) != region and str(f.region) != "*": continue
		var key := str(f.key)
		if key in FIELD_ADD: add[key] = float(add.get(key, 0.0)) + float(f.get("add", 0.0))
		else: mult[key] = float(mult.get(key, 1.0)) * float(f.get("mult", 1.0))
		if not titles.has(f.title): titles.append(f.title)
	for key in mult: mult[key] = clampf(float(mult[key]), FIELD_RANGE.x, FIELD_RANGE.y)
	return {"mult": mult, "add": add, "titles": titles}

## The headlines on `region` for 调度台 (§2.3): [{title, harder, id, until, effects}],
## harder when any of its effects makes the field tougher or pays less; effects
## are [key, value, adds] for the hover.
const FIELD_HARDER := ["threat", "elite", "enemy", "feature_add", "feature_rate", "camp_fx"]

func field_news(region: String) -> Array:
	var out := {}
	var list: Array = []
	for f in field:
		if int(f.until) <= t or f.get("pending", false): continue
		if str(f.region) != region and str(f.region) != "*": continue
		var kind := str(f.key).get_slice(":", 0)
		var up := float(f.get("mult", 1.0)) > 1.0 or float(f.get("add", 0.0)) > 0.0
		var harder := up if kind in FIELD_HARDER else not up
		if not out.has(f.title):
			out[f.title] = {"title": f.title, "harder": false, "id": str(f.get("id", "")), "until": int(f.until), "effects": []}
			list.append(out[f.title])
		var n: Dictionary = out[f.title]
		n.harder = bool(n.harder) or harder
		n.until = maxi(int(n.until), int(f.until))
		var adds: bool = f.has("add")
		n.effects.append([str(f.key), float(f.add) if adds else float(f.get("mult", 1.0)), adds])
	return list

func _add_field(ev: Dictionary, id: String, title: String, until: int, pending: bool, picks: Dictionary) -> void:
	var specs: Array = ev.get("field", []).duplicate()
	# The old event-level threat (S5, S13, S20) is one of them now.
	if ev.has("threat"): specs.append({"region": str(ev.threat.region), "kind": "threat", "mult": float(ev.threat.mult)})
	for spec in specs:
		var region := str(spec.region)
		# "@" and "@2": the field maps of the regions the event picked (I27, I28).
		if region.begins_with("@"):
			region = str(picks.get("map" + region.substr(1), ""))
			if region.is_empty(): continue
		var key := str(spec.kind)
		for extra in ["tag", "node", "faction", "category"]:
			if spec.has(extra): key += ":" + (str(picks.get("faction", "")) if str(spec[extra]) == "#" else str(spec[extra]))
		var entry := {"until": until, "id": id, "title": title, "region": region, "key": key, "pending": pending}
		if spec.has("mult"): entry["mult"] = float(spec.mult)
		if spec.has("add"): entry["add"] = float(spec.add)
		field.append(entry)
	field = field.filter(func(f): return int(f.until) > t)

func consign_mult(anchor: String) -> float:
	var entry: Dictionary = consign.get(anchor, {})
	return float(entry.get("mult", 1.0)) if int(entry.get("until", 0)) > t else 1.0

func custody_rate() -> float:
	return float(custody.get("rate", 0.0)) if int(custody.get("until", 0)) > t else 0.0

func penguin_fee() -> float:
	return float(penguin.fee) if int(penguin.until) > t else 1.0

func penguin_risk() -> float:
	return float(penguin.risk) if int(penguin.until) > t else 0.0

func cfd_halted(issuer: String) -> bool:
	return int(cfd_halt.get(issuer, 0)) > t

func post_boosted(faction: String) -> bool:
	return int(post_boost.get(faction, 0)) > t

# --- Effects -------------------------------------------------------------------------

func _rebuild_mods() -> void:
	_depth_slot = -1
	_mods.clear()
	_all_day.clear()
	var now_effects: Array = []
	for e in effects:
		if int(e.until) > t: now_effects.append(e)
	effects = now_effects
	for e in effects:
		var scale := float(e.get("scale", 1.0))
		for item in e.items:
			for id in item.markets:
				var m: Dictionary = _mods.get(id, {})
				if item.has("mult"): m["mult"] = float(m.get("mult", 1.0)) * (1.0 + (float(item.mult) - 1.0) * scale)
				for key in ["spread", "depth", "vol"]:
					if item.has(key): m[key] = float(m.get(key, 1.0)) * float(item[key])
				if item.has("fee"): m["fee"] = float(m.get("fee", 0.0)) + float(item.fee)
				if item.has("halt_until"): m["halt_until"] = maxi(int(m.get("halt_until", 0)), int(item.halt_until))
				_mods[id] = m
			if item.get("active_all", false):
				for f in item.get("factions", []): _all_day[f] = true
	# Stacked news multipliers are clamped to 0.2–5×.
	for id in _mods:
		if _mods[id].has("mult"): _mods[id]["mult"] = clampf(float(_mods[id].mult), 0.2, 5.0)
	_split_mods()
	_mods_dirty = false

## 统一行情 §4.4: a pack line takes a "*:category" effect whole and a
## faction's by that faction's hidden share; the rest of a faction's price
## effect is its basis (capped at ±8%). Spread, depth, halts stay its own.
func _split_mods() -> void:
	_line_mods.clear()
	_basis_mods.clear()
	for e in effects:
		var scale := float(e.get("scale", 1.0))
		for item in e.items:
			if not item.has("mult") and not item.has("vol"): continue
			var d_mult := (float(item.mult) - 1.0) * scale if item.has("mult") else 0.0
			var d_vol := float(item.vol) - 1.0 if item.has("vol") else 0.0
			if item.get("global", false):
				for cat in item.get("cats", []):
					var lm: Dictionary = _line_mods.get(cat, {"mult": 0.0, "vol": 0.0})
					lm.mult = float(lm.mult) + d_mult
					lm.vol = float(lm.vol) + d_vol
					_line_mods[cat] = lm
				continue
			for q in item.markets:
				var b: Book = books.get(q)
				if b == null or b.fx: continue
				var s := influence.quote_share(self, str(q))
				var lm: Dictionary = _line_mods.get(b.category, {"mult": 0.0, "vol": 0.0})
				lm.mult = float(lm.mult) + d_mult * s
				lm.vol = float(lm.vol) + d_vol * s
				_line_mods[b.category] = lm
				_basis_mods[q] = clampf(float(_basis_mods.get(q, 0.0)) + d_mult * (1.0 - s), -BASIS_CAP, BASIS_CAP)
	for cat in _line_mods:
		_mods[cat] = {"mult": clampf(1.0 + float(_line_mods[cat].mult), 0.2, 5.0), "vol": maxf(0.2, 1.0 + float(_line_mods[cat].vol))}
	# The news bases apply at once.
	for b: Book in books.values():
		if not b.fx: _derive(b)

func _expire_effects() -> void:
	for e in effects:
		if int(e.until) <= t:
			_mods_dirty = true
			return

func _resolve(sel: String, region_factions: Array, picked: String) -> Array:
	var parts := sel.split(":")
	if Currencies.is_fx(sel): return [sel]
	if sel == "fx*": return Currencies.books()
	var faction_part := parts[0]
	var category_part := parts[1] if parts.size() > 1 else "*"
	var factions: Array = []
	match faction_part:
		"*": factions = FactionCatalog.trading()
		"@": factions = region_factions
		"#": factions = [picked]
		_: factions = [faction_part]
	var out: Array = []
	for f in factions:
		for c in FactionCatalog.info(f).get("prefs", {}):
			if category_part == "*" or category_part == c:
				out.append("%s:%s" % [f, c])
	return out

## Fires event `id` now; a rumor moves at RUMOR_FIRST until it is verified.
## `cause` is the headline it follows from (MarketLinks), "" for none;
## `depth` its generation down a chain (CHAIN_DAMP).
## `news_p` ≥ 0: the systems set it off (事件与模拟对接修订案 v0.2 §3.11) and
## its headline is shown with those odds; `market` false: news and its field
## and system effects only, the books moved by the systems that set it off.
func fire(id: String, picks: Dictionary = {}, cause: String = "", depth: int = 0, news_p: float = -1.0, market: bool = true) -> Dictionary:
	picks = picks.duplicate()
	var ev: Dictionary = MarketEvents.EVENTS.get(id, {})
	if ev.is_empty(): return {}
	var title := str(ev.title)
	var region_factions: Array = []
	var picked := ""
	var pick_cat := ""
	if ev.get("pick_region", false):
		var region: String = picks.get("region", "")
		if region.is_empty():
			var event_regions := MarketEvents.regions()
			region = event_regions[rng.randi() % event_regions.size()]
		region_factions = MarketEvents.factions_in(region)
		title = title % region
		picks["region"] = region
		if regions != null: regions.on_event(id, region)
	if ev.get("pick_maps", false):
		var maps: Array = MarketEvents.MAP_REGIONS.keys()
		var first: String = picks.get("map", maps[rng.randi() % maps.size()])
		maps.erase(first)
		var second: String = picks.get("map2", maps[rng.randi() % maps.size()])
		picks["map"] = first
		picks["map2"] = second
		var names := [str(MarketEvents.MAP_REGIONS[first]), str(MarketEvents.MAP_REGIONS[second])]
		region_factions = MarketEvents.factions_in(names[0]) + MarketEvents.factions_in(names[1])
		title = title % names
	if ev.get("pick_faction", false) or ev.get("pick_issuer", false) or ev.get("pick_post", false):
		picked = picks.get("faction", "")
		if picked.is_empty():
			var pool: Array = FactionCatalog.CFD_ISSUERS if ev.get("pick_issuer", false) else FactionCatalog.trading()
			if ev.get("pick_post", false): pool = pool.filter(func(f): return not MarketEvents.post_map(f).is_empty())
			picked = pool[rng.randi() % pool.size()]
		title = title % FactionCatalog.name_of(picked)
		picks["faction"] = picked
		if ev.get("pick_post", false): picks["map"] = MarketEvents.post_map(picked)
	# The actors' events (运营策划案 §3.4) name a listed firm.
	if ev.get("pick_firm", false):
		var firm := str(picks.get("firm", ""))
		if firm.is_empty():
			var pool: Array = (ev.get("firms", firms.listed_ids()) as Array).filter(func(x): return firms.is_listed(str(x)))
			if pool.is_empty(): pool = firms.listed_ids()
			firm = str(pool[rng.randi() % pool.size()])
			picks["firm"] = firm
		title = title % FirmCatalog.name_of(firm)
	if ev.has("pick"):
		var prefs: Array = FactionCatalog.info(str(ev.pick)).get("prefs", {}).keys()
		pick_cat = picks.get("category", prefs[rng.randi() % prefs.size()])
		title = title % FactionCatalog.CATEGORIES.get(pick_cat, pick_cat)
		picks["category"] = pick_cat
	var signs := {}
	var items: Array = []
	var until := t + int(float(ev.hours) * MarketEvents.HOUR)
	var rumor := str(ev.kind) == "rumor"
	var scale := RUMOR_FIRST if rumor else 1.0
	for spec in (ev.effects if market else []):
		var sel := str(spec.sel)
		if sel.contains("%s"): sel = sel % pick_cat
		var markets := _resolve(sel, region_factions, picked)
		var item := {"markets": markets, "factions": markets.map(func(m): return FactionCatalog.split(m)[0])}
		# 统一行情 §4.4: "*:category" moves the pack lines whole.
		if sel.begins_with("*:") and not Currencies.is_fx(sel):
			item["global"] = true
			var cats: Array = []
			for m in markets:
				var c := str(FactionCatalog.split(m)[1])
				if not cats.has(c): cats.append(c)
			item["cats"] = cats
		var link := str(spec.get("link", ""))
		var sign := 1.0 if rng.randf() < 0.5 else -1.0
		if not link.is_empty():
			if not signs.has(link): signs[link] = sign
			sign = signs[link]
		if spec.has("mult"): item["mult"] = float(spec.mult)
		if spec.has("mult_range"): item["mult"] = 1.0 + sign * rng.randf_range(float(spec.mult_range[0]), float(spec.mult_range[1]))
		for key in ["spread", "depth", "vol", "quota", "fee"]:
			if spec.has(key): item[key] = spec[key]
		if spec.has("halt_hours"): item["halt_until"] = t + int(float(spec.halt_hours) * MarketEvents.HOUR)
		if spec.get("active_all", false): item["active_all"] = true
		var jump := 0.0
		if spec.has("jump"): jump = float(spec.jump)
		if spec.has("jump_range"): jump = sign * rng.randf_range(float(spec.jump_range[0]), float(spec.jump_range[1]))
		# 龙门方面入市干预: back toward 1000 by this share of the gap (§1.4).
		if spec.has("revert") and not markets.is_empty(): jump = pow(1.0 / maxf(index(markets[0]), 0.05), float(spec.revert)) - 1.0
		# An intervention pulls back by its share, and a peg or cap set, broken
		# or lifted moves the whole way (瑞郎 2015, 泰铢 1997), whatever FX_JUMP
		# does to the news.
		var regime_move: bool = spec.has("revert") or str(spec.get("peg", "")) == "break" or spec.has("cap")
		if regime_move and not markets.is_empty() and books.has(markets[0]) and (books[markets[0]] as Book).fx:
			jump /= FX_JUMP * (books[markets[0]] as Book).noise
			# G5: a pegged currency barely moves day to day; its break is a step, not the rails (≤ REGIME_MAX).
			jump = clampf(jump, -REGIME_MAX, REGIME_MAX)
			# A peg broken or a ceiling lifted is a new level, not a shock that fades: the anchor moves with it.
			if not spec.has("revert"): (books[markets[0]] as Book).lt *= 1.0 + jump
		elif str(ev.kind) == "swan" and not markets.is_empty() and books.has(markets[0]) and (books[markets[0]] as Book).fx: jump *= FX_SWAN / FX_JUMP
		if jump != 0.0:
			item["jump"] = jump
			_jump_item(item, jump * scale)
			for m in markets:
				var cur := Currencies.of_book(m)
				if not cur.is_empty() and absf(jump * scale) >= RIPPLE_MIN: _ripple(cur, jump * scale)
		_currency_effects(spec, markets, sign, until)
		if spec.has("longterm"):
			if item.get("global", false):
				for c in item.cats:
					if lines.has(c): (lines[c] as Book).lt *= float(spec.longterm)
			else:
				for m in markets:
					var b: Book = books.get(m)
					if b == null: continue
					if b.fx: b.lt *= 1.0 + (float(spec.longterm) - 1.0) * FX_JUMP * b.noise
					elif lines.has(b.category): (lines[b.category] as Book).lt *= 1.0 + (float(spec.longterm) - 1.0) * influence.quote_share(self, str(m))
		for m in markets:
			var b: Book = books.get(m)
			if b != null: b.lock = t + LOCK_TICKS * TICK
		items.append(item)
	var entry := {"id": id, "title": title, "kind": ev.kind, "until": until, "scale": scale, "items": items, "picks": picks}
	influence.on_event(self, items, picks, id)
	if rumor:
		var creds := CREDIBILITY.keys()
		var cred: String = creds[rng.randi() % creds.size()]
		entry["rumor"] = {"cred": cred, "verify_at": t + rng.randi_range(60, 300), "truth": rng.randf() < float(CREDIBILITY[cred]), "false_mult": float(ev.get("false_mult", 1.0))}
	effects.append(entry)
	# The prices move at once (2026-11-30): left to the next mods() call, the
	# books were re-derived inside a trade, between the price its buyer paid
	# and the one it was settled at (the audit's ±0.5亿 days).
	_rebuild_mods()
	version += 1
	hooks.on_fire(self, id, ev, picks)
	# A rumor reaches the field only once it is confirmed (§2.2).
	_add_field(ev, id, title, until, rumor, picks)
	# Event-level extras.
	if ev.has("penguin_fee") or ev.has("penguin_risk"):
		penguin = {"fee": float(ev.get("penguin_fee", 1.0)), "risk": float(ev.get("penguin_risk", 0.0)), "until": until}
	if ev.has("cfd_halt"): cfd_halt[str(ev.cfd_halt)] = until
	for anchor in ev.get("consign", {}): consign[anchor] = {"mult": float(ev.consign[anchor]), "until": until}
	if ev.has("custody"): custody = {"rate": float(ev.custody), "until": until}
	if ev.has("rumors_low"): rumors_low_until = maxi(rumors_low_until, t + int(float(ev.rumors_low) * MarketEvents.HOUR))
	if ev.has("post_boost"): post_boost[str(ev.post_boost)] = until
	if ev.get("barter_reroll", false): barter_seed = rng.randi()
	var shown_cred := ""
	if rumor: shown_cred = "低" if rumors_low_until > t else str(entry.rumor.cred)
	var touched: Array = []
	var moves := {}   # market -> +1 / -1: the arrows the headline shows (§6.1)
	for item in items:
		var sign := 0
		if item.has("jump"): sign = 1 if float(item.jump) > 0.0 else -1
		elif item.has("mult") and absf(float(item.mult) - 1.0) > 0.001: sign = 1 if float(item.mult) > 1.0 else -1
		for m in item.markets:
			if not touched.has(m): touched.append(m)
			if sign != 0 and not moves.has(m): moves[m] = sign
	var region_label := str(ev.region)
	if region_label == "#":
		region_label = str(FirmCatalog.info(str(picks.get("firm", ""))).get("region", "")) if picks.has("firm") else str(FactionCatalog.info(str(picks.get("faction", ""))).get("region", ""))
	var headline := {"t": t, "id": id, "kind": ev.kind, "title": title, "region": region_label, "cred": shown_cred,
		"status": "待证实" if rumor else "", "unread": true, "markets": touched, "moves": moves, "cause": cause, "picks": picks}
	# §3.11: set off by the systems, it reaches the news only by its odds; the world reacts either way.
	var shown := news_p < 0.0 or hooks.news_roll(self, "event:" + id, news_p, 1.0)
	if shown:
		news.append(headline)
		if news.size() > NEWS_KEEP: news = news.slice(news.size() - NEWS_KEEP)
		if on_news.is_valid(): on_news.call(headline, ev)
	if actors_on:
		actors.on_news(self, headline, ev)
		plans.on_news(self, headline, ev)
		if id.begins_with("FE"): firms.on_event(self, id, picks)
	_follow(id, title, picks, "", depth)
	_push(id, float(MarketLinks.PUSH.get(str(ev.kind), 0.3)))
	return entry

## Policy rates, the band and the ceiling (§1.3–1.4): what an effect does to a currency.
func _currency_effects(spec: Dictionary, markets: Array, sign: float, until: int) -> void:
	for m in markets:
		var cur := Currencies.of_book(str(m))
		if cur.is_empty(): continue
		var step := 0.0
		if spec.has("rate"): step = float(spec.rate)
		if spec.has("rate_range"): step = sign * rng.randf_range(float(spec.rate_range[0]), float(spec.rate_range[1]))
		# The stored rate, without the cycle's lean (policy_rate adds that when read).
		if step != 0.0: policy[cur] = maxf(-0.01, float(policy.get(cur, Currencies.info(cur).get("rate", 0.0))) + step)
		match str(spec.get("peg", "")):
			"reset":
				if pegs.has(m): pegs[m].pressure = 0.0
			"break": _break_peg(str(m))
			"press":
				if pegs.has(m): pegs[m].pressure = maxf(0.0, float(pegs[m].pressure) + float(spec.get("pressure", 0.3)))
		match str(spec.get("cap", "")):
			"set": caps[m] = {"floor": index(str(m)) * (1.0 + float(spec.get("jump", 0.0))), "until": until}
			"lift": caps.erase(m)

## Moves the world state along an event's affinities (calming events pull it down).
func _push(id: String, amount: float) -> void:
	var sign := MarketLinks.push_sign(id)
	var aff := MarketLinks.affinity(id)
	for f in aff:
		var v := float(factors.get(f, 0.0))
		var step := float(aff[f]) * amount * sign
		# Saturation: the further it already leans that way, the less it moves.
		var room := (MarketLinks.FACTOR_RANGE.y - v) / MarketLinks.FACTOR_RANGE.y if step > 0.0 else (v - MarketLinks.FACTOR_RANGE.x) / -MarketLinks.FACTOR_RANGE.x
		factors[f] = clampf(v + step * clampf(room, 0.0, 1.0), MarketLinks.FACTOR_RANGE.x, MarketLinks.FACTOR_RANGE.y)

## How the world state leans an event's odds: exp(affinity · tanh(factors)), capped.
func lean(id: String) -> float:
	var aff := MarketLinks.affinity(id)
	var x := 0.0
	for f in aff: x += float(aff[f]) * tanh(float(factors.get(f, 0.0)))
	return clampf(exp(x * MarketLinks.LEAN_GAIN), MarketLinks.WEIGHT_RANGE.x, MarketLinks.WEIGHT_RANGE.y)

func factor(f: String) -> float:
	return float(factors.get(f, 0.0))

## What `id` sets off (MarketLinks): follow-ups by chance, odds for a while.
## `phase` is "" on firing, "true" / "false" when a rumor is settled.
## Each generation down a chain is less likely to go on (CHAIN_DAMP), so loops
## in the web die out instead of running away.
## Loose on purpose (用户: 不用过于考虑平衡): chains run long, odds stack.
const CHAIN_DAMP := 0.85
const BOOST_CAP := 8.0

func _follow(id: String, title: String, picks: Dictionary, phase: String, depth: int = 0) -> void:
	for link in MarketLinks.LINKS.get(id, []):
		if link.has("b"):
			if not phase.is_empty(): continue
			var list: Array = boosts.get(str(link.b), [])
			list.append({"x": float(link.x), "until": t + int(float(link.h) * 3600.0)})
			boosts[str(link.b)] = list
			continue
		if str(link.get("if", "")) != phase: continue
		if rng.randf() >= float(link.p) * pow(CHAIN_DAMP, depth): continue
		var at := t + int(rng.randf_range(float(link.h[0]), float(link.h[1])) * 3600.0)
		var to := str(link.f)
		# §3.10: not again so soon, nor twice on the way (the six two-way pairs).
		if to in MarketEventHooks.NO_DRAW or hooks.fired_lately(to, t) or chain.any(func(c): return str(c.id) == to) or calendar.any(func(c): return str(c.id) == to and c.get("linked", false)): continue
		var entry := {"at": at, "id": to, "cause": title, "picks": picks.duplicate(), "depth": depth + 1}
		# A follow-up announcement is on the calendar; anything else comes unannounced.
		if str(MarketEvents.EVENTS.get(to, {}).get("kind", "")) == "announce":
			entry["linked"] = true
			calendar.append(entry)
		else: chain.append(entry)

## The odds multiplier on drawing `id` now: everything in force, stacked, capped.
func boost_of(id: String) -> float:
	var x := 1.0
	for b in boosts.get(id, []):
		if int(b.until) > t: x *= float(b.x)
	return clampf(x, 1.0 / BOOST_CAP, BOOST_CAP)

func _weight(id: String) -> float:
	return boost_of(id) * lean(id) * (float(weight_hook.call(id)) if weight_hook.is_valid() else 1.0)

func _jump(market: String, fraction: float) -> void:
	var b: Book = books.get(market)
	if b == null: b = lines.get(market)
	if b == null: return
	if not b.fx and not b.is_line:
		# 统一行情 §4.4: the line by the faction's share, the rest its basis.
		var s := influence.quote_share(self, market)
		_jump(b.category, fraction * s)
		_push_basis(b, fraction * (1.0 - s))
		return
	var x := log(maxf(0.05, 1.0 + fraction * (FX_JUMP * b.noise if b.fx else 1.0)))
	b.pj += x
	b.sh += x

## An event item's jump: a "*:category" one on its lines whole, else book by book.
func _jump_item(item: Dictionary, fraction: float) -> void:
	if item.get("global", false):
		for c in item.get("cats", []): _jump(str(c), fraction)
		return
	for m in item.markets: _jump(str(m), fraction)

func _verify(e: Dictionary) -> void:
	var r: Dictionary = e.rumor
	r["verified"] = true
	_follow(str(e.id), str(e.title), e.get("picks", {}), "true" if r.truth else "false")
	# A confirmed rumor pushes the world state as hard again; a denied one takes it back.
	_push(str(e.id), float(MarketLinks.PUSH.rumor) * (1.0 if r.truth else -1.0))
	var headline := {}
	for n in news:
		if n.id == e.id and n.status == "待证实": headline = n
	if r.truth:
		hooks.on_fire(self, str(e.id), MarketEvents.EVENTS.get(str(e.id), {}), e.get("picks", {}), "true")
		e.scale = 1.0
		for item in e.items:
			if item.has("jump"): _jump_item(item, float(item.jump) * (1.0 - RUMOR_FIRST))
		if not headline.is_empty(): headline.status = "已证实"
		for f in field:
			if str(f.id) == str(e.id) and f.get("pending", false): f.pending = false
	else:
		field = field.filter(func(f): return not (str(f.id) == str(e.id) and f.get("pending", false)))
		for item in e.items:
			if item.has("jump"): _jump_item(item, -float(item.jump) * RUMOR_FIRST)
			if item.has("mult"): item["mult"] = float(r.false_mult)
		e.scale = 1.0
		if float(r.false_mult) == 1.0: e.until = t
		if not headline.is_empty(): headline.status = "已辟谣"
	for item in e.items:
		for m in item.markets:
			var b: Book = books.get(m)
			if b != null: b.lock = t + LOCK_TICKS * TICK
	_rebuild_mods()
	if on_news.is_valid() and not headline.is_empty():
		on_news.call({"t": t, "id": e.id, "kind": "verify", "title": "%s（%s）" % [e.title, headline.status], "region": "", "cred": "", "status": headline.status, "unread": true}, {})

# --- News generation ---------------------------------------------------------------------

func _events(dt: int) -> void:
	_expire_effects()
	hooks.prune(t)
	for e in effects:
		if e.has("rumor") and not e.rumor.get("verified", false) and int(e.rumor.verify_at) <= t: _verify(e)
	# §6.4 拍板 6: so many a real day, ÷ scale a Rhodes day.
	var share := BaseState.day_share()
	if rng.randf() < dt * BREAKING_PER_DAY * share / DAY: fire(MarketEvents.pick("breaking", rng, _weight))
	if rng.randf() < dt * RUMOR_PER_DAY * share / DAY: fire(MarketEvents.pick("rumor", rng, _weight))
	# Follow-ups come when their time comes.
	if not chain.is_empty() and chain.any(func(c): return int(c.at) <= t):
		for entry in chain.duplicate():
			if int(entry.at) <= t:
				chain.erase(entry)
				fire(str(entry.id), entry.get("picks", {}), str(entry.get("cause", "")), int(entry.get("depth", 0)))
	# Surprises only: the usual flow of news is taken off, then everything fades.
	var drift := MarketLinks.drift(BREAKING_PER_DAY * BaseState.day_share(), RUMOR_PER_DAY * BaseState.day_share())
	var fade := pow(0.5, dt / (MarketLinks.FACTOR_HALF_HOURS * 3600.0))
	for f in drift:
		factors[f] = clampf((float(factors.get(f, 0.0)) - float(drift[f]) * dt) * fade, MarketLinks.FACTOR_RANGE.x, MarketLinks.FACTOR_RANGE.y)
	if t % 3600 < dt:
		for id in boosts.keys():
			boosts[id] = boosts[id].filter(func(b): return int(b.until) > t)
			if boosts[id].is_empty(): boosts.erase(id)
	_calendar_step()
	_swan_step()
	_flash_step(dt)
	_peg_step(dt)
	_intervene_step(dt)
	_ripple_step()

## Weights hooked to the player's behaviour (事件表 §10), set by Exchange.
var weight_hook := Callable()

func _calendar_step() -> void:
	# Seasonal events on the real calendar, a week ahead (时间缩放策划案 v0.2
	# §6.1): seasonal_scanned is the real time scanned up to; each date is put
	# on the Rhodes clock where its real time falls.
	var real_t := real_of(t)
	if real_t > seasonal_scanned:
		var from := maxi(seasonal_scanned, real_t)
		for entry in MarketEvents.seasonal_between(local(from), local(real_t + 8 * DAY)):
			var at := rhodes_of(int(entry[0]) - tz())
			if not calendar.any(func(c): return c.id == entry[1] and absi(int(c.at) - at) < 3600 * BaseState.time_scale):
				calendar.append({"at": at, "id": entry[1], "seasonal": true})
		seasonal_scanned = real_t + 8 * DAY - 3600
	var random_count := 0
	for c in calendar:
		if not c.get("seasonal", false) and not c.get("linked", false): random_count += 1
	while random_count < RANDOM_ANNOUNCES:
		var id := MarketEvents.pick("announce", rng)
		if id.is_empty(): break
		calendar.append({"at": t + rng.randi_range(6 * 3600, 48 * 3600), "id": id, "seasonal": false})
		random_count += 1
	# Godot's sort is a plain insertion sort up to 16 entries, which leaves a
	# sorted list as it is; past that its order of equal times could differ.
	if calendar.size() > 16 or not _calendar_sorted(): calendar.sort_custom(func(a, b): return int(a.at) < int(b.at))
	while not calendar.is_empty() and int(calendar[0].at) <= t:
		var entry: Dictionary = calendar.pop_front()
		fire(str(entry.id), entry.get("picks", {}), str(entry.get("cause", "")), int(entry.get("depth", 0)))

func _calendar_sorted() -> bool:
	for k in range(1, calendar.size()):
		if int(calendar[k].at) < int(calendar[k - 1].at): return false
	return true

func _schedule_swan() -> void:
	# 拍板: about 21 real days apart, × scale on the Rhodes clock.
	# v0.6 第三期 §3.5 E: sooner in a fragile world (MarketCorner.swan_x).
	var wait := -log(maxf(1e-9, rng.randf())) * SWAN_MEAN * BaseState.time_scale / maxf(corner.swan_x, 0.1)
	var at := t + int(wait)
	var id := MarketEvents.pick("swan", rng)
	swan = {"at": at, "id": id, "precursor_at": (at - rng.randi_range(0, DAY)) if rng.randf() < 0.5 else -1, "precursor_done": false}

func _swan_step() -> void:
	if swan.is_empty(): _schedule_swan()
	if int(swan.precursor_at) > 0 and not swan.precursor_done and int(swan.precursor_at) <= t:
		swan.precursor_done = true
		var headline := {"t": t, "id": "omen", "kind": "rumor", "title": "传闻：%s方面有异动" % str(MarketEvents.EVENTS[swan.id].region), "region": MarketEvents.EVENTS[swan.id].region, "cred": "低", "status": "", "unread": true}
		news.append(headline)
		if on_news.is_valid(): on_news.call(headline, {})
	if int(swan.at) <= t:
		var id := str(swan.id)
		# Without an omen the odds of the moment decide which swan it is.
		if int(swan.precursor_at) == -1:
			var drawn := MarketEvents.pick("swan", rng, _weight)
			if not drawn.is_empty(): id = drawn
		_schedule_swan()
		fire(id)

func _flash_step(dt: int) -> void:
	if flash.any(func(f): return not (int(f.until) > t and int(f.left) > 0)):
		flash = flash.filter(func(f): return int(f.until) > t and int(f.left) > 0)
	if rng.randf() >= dt * FLASH_PER_DAY * BaseState.day_share() / DAY: return
	var factions := FactionCatalog.trading()
	var faction: String = factions[rng.randi() % factions.size()]
	if not active(faction) and rng.randf() < 0.5: return
	var info: Dictionary = FactionCatalog.info(faction)
	var offer := {"id": _next_flash_id, "faction": faction, "until": t + rng.randi_range(60, 120)}
	_next_flash_id += 1
	var shelf := FactionCatalog.packs_sold(faction)   # 交易包修订案 §6: flash sales are packs
	if rng.randf() < 0.6 or shelf.is_empty():
		var cats: Array = (info.prefs as Dictionary).keys()
		offer["kind"] = "buy"
		offer["category"] = cats[rng.randi() % cats.size()]
		offer["mult"] = rng.randf_range(1.3, 1.6)
		offer["left"] = 20000
	else:
		offer["kind"] = "sell"
		offer["material"] = shelf[rng.randi() % shelf.size()]
		offer["mult"] = rng.randf_range(0.6, 0.75)
		offer["left"] = rng.randi_range(5, 20)
	flash.append(offer)
	var what: String = FactionCatalog.CATEGORIES.get(offer.get("category", ""), str(offer.get("material", "")))
	var title := "%s限时%s%s" % [FactionCatalog.name_of(faction), "高价收购" if offer.kind == "buy" else "低价抛售", what]
	var headline := {"t": t, "id": "flash", "kind": "flash", "title": title, "region": info.region, "cred": "", "status": "", "unread": true, "flash": offer.id}
	news.append(headline)
	if news.size() > NEWS_KEEP: news = news.slice(news.size() - NEWS_KEEP)
	if on_news.is_valid(): on_news.call(headline, {})

func unread() -> int:
	return news.filter(func(n): return n.unread).size()

func mark_read() -> void:
	for n in news: n.unread = false
	version += 1

# --- Saving ------------------------------------------------------------------------------

func to_data() -> Dictionary:
	var b_data := {}
	for id in books: b_data[id] = books[id].to_data()
	var l_data := {}
	for id in lines: l_data[id] = lines[id].to_data()
	return {"version": 1, "clock_v": 2, "unified": 1, "lines": l_data, "influence": influence.to_data(), "plans": plans.to_data(), "pending_news": pending_news, "t": t, "seed": rng.seed, "state": rng.state, "books": b_data, "effects": effects, "news": news,
		"calendar": calendar, "flash": flash, "swan": swan, "rumors_low_until": rumors_low_until,
		"post_boost": post_boost, "penguin": penguin, "cfd_halt": cfd_halt, "seasonal_scanned": seasonal_scanned,
		"barter_seed": barter_seed, "next_flash": _next_flash_id, "chain": chain, "boosts": boosts, "factors": factors,
		"policy": policy, "pegs": pegs, "caps": caps, "ripples": ripples, "field": field, "consign": consign, "custody": custody,
		"world_scale": WORLD_SCALE, "fx_flows": fxflows.to_data(), "trade": trade.to_data(), "hooks": hooks.to_data(), "households": households.to_data(), "ratings": ratings.to_data(), "clearing": clearing.to_data(), "money": money.to_data(), "monetary": monetary.to_data(), "gold": gold.to_data(), "corner": corner.to_data(), "issues": issues.to_data(), "funds": funds.to_data(), "actors": actors.to_data(), "econ": econ.to_data(), "credit": credit.to_data(), "firms": firms.to_data(), "regions": regions.to_data(), "stocks": _stocks_data(), "world_day": _world_day}

func _stocks_data() -> Dictionary:
	var out := {}
	for id in stocks: out[id] = (stocks[id] as Book).to_data()
	return out

func load_data(d: Dictionary) -> void:
	# 用户 2026-11-30: a save keeps the scale it was made at.
	if saved_scale(d) > 0.0 and not is_equal_approx(saved_scale(d), WORLD_SCALE): set_scale(saved_scale(d))
	elif saved_scale(d) <= 0.0 and not is_equal_approx(WORLD_SCALE, SCALE_DEFAULT): set_scale(SCALE_DEFAULT)
	scale = WORLD_SCALE
	_by_cat.clear()
	t = int(d.get("t", 0))
	rng.seed = int(d.get("seed", rng.seed))
	rng.state = int(d.get("state", rng.state))
	policy = d.get("policy", {})
	pegs = d.get("pegs", {})
	caps = d.get("caps", {})
	ripples = d.get("ripples", [])
	field = d.get("field", [])
	consign = d.get("consign", {})
	custody = d.get("custody", {})
	# A save from before the currencies: the old threat entries go to the field.
	for region in d.get("threat", {}):
		var old: Dictionary = d.threat[region]
		if int(old.get("until", 0)) > t: field.append({"until": int(old.until), "id": "", "title": "", "region": region, "key": "threat", "mult": float(old.get("mult", 1.0)), "pending": false})
	_init_currencies()
	books.clear()
	var saved: Dictionary = d.get("books", {})
	for id in FactionCatalog.markets():
		var b := Book.new()
		b.setup(id)
		if saved.has(id): b.load(saved[id])
		else:
			b.w0 = t
			b.wp = b.i
			_new_regime(b)
		books[id] = b
	_index_quotes()
	# 统一行情: the pack lines; a save from before them is moved over at the end.
	var unified_save := int(d.get("unified", 0)) >= 1
	lines.clear()
	var saved_lines: Dictionary = d.get("lines", {})
	for cat in FactionCatalog.line_ids():
		var lb := Book.new()
		lb.setup_line(cat)
		if unified_save and saved_lines.has(cat): lb.load(saved_lines[cat])
		else:
			lb.w0 = t
			_new_regime(lb)
		lines[cat] = lb
	pending_news = d.get("pending_news", [])
	effects = d.get("effects", [])
	news = d.get("news", [])
	calendar = d.get("calendar", [])
	flash = d.get("flash", [])
	swan = d.get("swan", {})
	rumors_low_until = int(d.get("rumors_low_until", 0))
	post_boost = d.get("post_boost", {})
	penguin = d.get("penguin", {"fee": 1.0, "risk": 0.0, "until": 0})
	cfd_halt = d.get("cfd_halt", {})
	seasonal_scanned = int(d.get("seasonal_scanned", 0))
	# 时间缩放策划案 v0.2 §6.5: a one-to-one save. The next swan keeps its
	# real wait (Rhodes wait × scale); the seasonal dates are put again on
	# the new clock.
	var legacy_clock := int(d.get("clock_v", 1)) < 2 and t > 0
	if legacy_clock:
		var k := BaseState.time_scale
		if not swan.is_empty():
			swan.at = t + maxi(0, int(swan.at) - t) * k
			if int(swan.precursor_at) > 0: swan.precursor_at = t + maxi(0, int(swan.precursor_at) - t) * k
		calendar = calendar.filter(func(c): return not c.get("seasonal", false))
		seasonal_scanned = 0
	barter_seed = int(d.get("barter_seed", 1))
	_next_flash_id = int(d.get("next_flash", 1))
	chain = d.get("chain", [])
	boosts = d.get("boosts", {})
	factors = d.get("factors", {})
	# The world (§3.8): a save from before it starts one at its own time.
	_world_day = int(d.get("world_day", -1))
	# A world saved at another scale starts again at this one (the prices, the
	# lines and Rhodes' own positions are kept; the factions, firms and regions
	# begin anew, 用户 2026-11-26).
	var same_scale := is_equal_approx(float(d.get("world_scale", 1.0)), WORLD_SCALE)
	if same_scale and d.get("actors") is Dictionary and not (d.actors as Dictionary).is_empty():
		econ.load_data(d.get("econ", {}))
		if legacy_clock: econ.rescale_wave(t, BaseState.time_scale)
		credit.load_data(d.get("credit", {}))
		firms.load_data(d.get("firms", {}))
		# A save from before the regions starts their ledgers now (MarketRegions.step).
		regions.load_data(d.get("regions", {}) if d.get("regions") is Dictionary else {})
		actors.load_data(d.actors)
		stocks.clear()
		var saved_stocks: Dictionary = d.get("stocks", {})
		for id in firms.listed_ids():
			var sb := Book.new()
			sb.setup_stock(id)
			if saved_stocks.has(id): sb.load(saved_stocks[id])
			stocks[id] = sb
		if actors.factions.is_empty() or firms.firms.is_empty(): _start_world()
	else: _start_world()
	if same_scale and d.get("influence") is Dictionary and not (d.influence as Dictionary).is_empty():
		influence.load_data(d.influence)
		if influence.empty(): influence.recompute(self)
	else: influence.start(self)
	plans.load_data(d.get("plans", {}) if unified_save and same_scale else {})
	if same_scale and d.get("fx_flows") is Dictionary and not (d.fx_flows as Dictionary).is_empty(): fxflows.load_data(d.fx_flows)
	else: fxflows.start(self)
	if same_scale and d.get("trade") is Dictionary and not (d.trade as Dictionary).is_empty(): trade.load_data(d.trade)
	else: trade.start(self)
	hooks.load_data(d.get("hooks", {}) if d.get("hooks") is Dictionary else {})
	if same_scale and d.get("households") is Dictionary and not (d.households as Dictionary).is_empty(): households.load_data(d.households)
	else: households.start()
	ratings.load_data(d.get("ratings", {}) if d.get("ratings") is Dictionary else {})
	clearing.load_data(d.get("clearing", {}) if d.get("clearing") is Dictionary else {})
	money.load_data(d.get("money", {}) if d.get("money") is Dictionary else {})
	# v0.6 第二期: a save from before it starts them fresh; the households' savings
	# are topped up at the next day's close (§3.4 J 旧存档迁移).
	monetary.load_data(d.get("monetary", {}) if d.get("monetary") is Dictionary else {})
	gold.load_data(d.get("gold", {}) if d.get("gold") is Dictionary else {})
	corner.load_data(d.get("corner", {}) if d.get("corner") is Dictionary else {})
	issues.load_data(d.get("issues", {}) if d.get("issues") is Dictionary else {})
	funds.load_data(d.get("funds", {}) if d.get("funds") is Dictionary else {})
	monetary.reapply(self)
	if not unified_save: _migrate_unified()
	_mods_dirty = true
	for b in books.values():
		if not b.fx: _derive(b)
	Economy.fx = fx_rate()
	_publish_rates()
	version += 1

## 统一行情 v0.2 §6 (用户: K 线清空): each line at its faction books' index
## weighted by their shares, each book's basis what it was off that, no history.
func _migrate_unified() -> void:
	for cat in lines:
		var lb: Book = lines[cat]
		var sum := 0.0
		var w := 0.0
		for q in quotes_of(cat):
			var s := maxf(influence.quote_share(self, str(q)), 0.01)
			sum += (books[q] as Book).i * s
			w += s
		lb.i = sum / w if w > 0.0 else 1.0
		lb.mu = lb.i
		lb.wp = lb.i
		lb.lt = 1.0
		lb.w0 = t
		lb.c1 = PackedFloat32Array()
		lb.c15 = PackedFloat32Array()
		lb.cd = PackedFloat32Array()
		lb.b1 = -1
		lb.b15 = -1
		lb.bd = -1
		for q in quotes_of(cat):
			var b: Book = books[q]
			b.bs = clampf(b.i / maxf(lb.i, 0.01) - 1.0, -BASIS_CAP, BASIS_CAP)
	for b: Book in books.values():
		if b.fx: continue
		b.c1 = PackedFloat32Array()
		b.c15 = PackedFloat32Array()
		b.cd = PackedFloat32Array()
		b.b1 = -1
		b.b15 = -1
		b.bd = -1
		b.pj = 0.0
		b.sh = 0.0

## 统一行情 §4.3: a headline that is only news (an exposed plan, a production
## change, an ally's aid): shown and kept, no effect on any book.
## 事件与模拟对接修订案 v0.2 §3.11: what the systems work out makes the news by
## odds (`base` × `size`, one a day per `subject`); true if it was shown.
func post_computed(subject: String, base: float, size: float, title: String, region: String = "", markets: Array = [], moves: Dictionary = {}) -> bool:
	if not hooks.news_roll(self, subject, base, size): return false
	post_news(title, region, markets, moves)
	return true

func post_news(title: String, region: String = "", markets: Array = [], moves: Dictionary = {}) -> void:
	var headline := {"t": t, "id": "", "kind": "breaking", "title": title, "region": region, "cred": "", "status": "", "unread": true, "markets": markets, "moves": moves, "cause": "", "picks": {}}
	news.append(headline)
	if news.size() > NEWS_KEEP: news = news.slice(news.size() - NEWS_KEEP)
	if on_news.is_valid(): on_news.call(headline, {})
	version += 1

## A headline for later (an exposure comes 1–6 hours after the trades, §4.3).
func schedule_news(at: int, title: String, region: String = "", markets: Array = [], moves: Dictionary = {}) -> void:
	pending_news.append({"at": at, "title": title, "region": region, "markets": markets, "moves": moves})

func _news_due() -> void:
	if pending_news.is_empty(): return
	for n in pending_news.duplicate():
		if int(n.at) > t: continue
		pending_news.erase(n)
		post_news(str(n.title), str(n.get("region", "")), n.get("markets", []), n.get("moves", {}))

func save_file(path: String) -> void:
	SaveSlots.write_var(path, to_data())

func load_file(path: String) -> bool:
	if not FileAccess.file_exists(path): return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return false
	var data: Variant = file.get_var(false)
	file.close()
	if not data is Dictionary or int(data.get("version", 0)) != 1: return false
	load_data(data)
	return true
