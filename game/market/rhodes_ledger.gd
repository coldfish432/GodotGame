class_name RhodesLedger
extends RefCounted

## 玩家资金闭环与金融回归现实修订案 v0.6 (用户 2026-11-29: v0.6都按默认，开始实现)
## §3.1: Rhodes' money in the world's books. Rhodes (her 龙门币: the balance,
## the 金库, the deposits at 可露希尔) and 可露希尔 (§3.2, Rhodes' financier) are
## holders in the money audit. A flow with a counterparty in the world moves
## both sides inside a `begin()`…`end()` and nets to nothing; any other change
## to the balance is noted on its own as "rhodes_game" — the flows the later
## phases close (wages, rewards, the base's spending), a registered bucket
## until then. 赤金 bars are goods here (the 赤金 ledger is phase 2): a bar
## that passes between Rhodes and a holder's cash is noted as "gold_bars".

## Depth of the closed flows in progress (the balance's setter notes nothing then).
static var closing := 0

static func begin() -> void:
	closing += 1

static func end() -> void:
	closing = maxi(0, closing - 1)

## v0.6 第四期 §3.6: a change to the balance outside a closed flow
## (GameManager.gold's setter) has a counterparty, in the game as in the
## audit: the party named for it (`party`), else what Rhodes spends goes to
## the services of the region the ship lies at (建设、科研、医疗、投保、精英化…)
## and what she is paid comes from abroad. Only once the game is loaded (`live`):
## loading a save or starting one sets the balance, it is not a flow.
static var live := false
static var parties: Array = []

static func party(kind: String) -> void:
	parties.append(kind)

static func party_end() -> void:
	if not parties.is_empty(): parties.pop_back()

static func note_game(m: MarketState, delta: float) -> void:
	if m == null or delta == 0.0 or closing > 0: return
	if not live or not inside(m): return
	var p: String = str(parties[-1]) if not parties.is_empty() else ("services" if delta < 0.0 else "world")
	settle(m, p, -delta)

## Rhodes' place: the region of the anchor the ship lies at (the field's region in a run).
const PLACE_REGION := {"切尔诺伯格": "ursus", "龙门": "lungmen", "萨米": "sami", "叙拉古": "siracusa", "哥伦比亚": "columbia",
	"谢拉格": "kjerag", "卡西米尔": "kazimierz", "维多利亚": "victoria", "雷姆必拓": "rim", "乌萨斯": "ursus"}
static func here(m: MarketState) -> String:
	var ex: Exchange = m.rhodes
	if ex == null or ex.game == null: return "lungmen"
	var g: Object = ex.game
	var place := ""
	if g.get("consign") != null and g.consign.has_method("anchor_here"): place = str(g.consign.anchor_here())
	if place.is_empty() and g.get("voyage") != null and g.voyage.has_method("place"): place = str(g.voyage.place())
	var r := str(PLACE_REGION.get(place, ""))
	if r.is_empty():
		for rr in RegionCatalog.ORDER:
			if RegionCatalog.name_of(rr) == place: r = rr
	return r if not r.is_empty() else "lungmen"

## The other side of `amount` 龙门币 (+: Rhodes pays it, the party receives;
## −: the party pays Rhodes):
##   services — the services of the region she is at;   world — abroad;
##   faction:<id> — a faction's cash (abroad what it cannot pay);
##   wages:<region> — the region's households (clerks and rich), its income tax to its treasury;
##   treasury:<region> — the region's treasury.
static func settle(m: MarketState, p: String, amount: float) -> void:
	if amount == 0.0: return
	var kind := p.get_slice(":", 0)
	var id := p.get_slice(":", 1) if ":" in p else ""
	match kind:
		"services":
			if amount > 0.0:
				m.clearing.spend_services(here(m), amount)
				return
		"faction":
			if m.actors != null and m.actors.factions.has(id):
				var a: Dictionary = m.actors.factions[id]
				var take := amount
				if amount < 0.0: take = -minf(-amount, maxf(0.0, float(a.cash)))
				a.cash = float(a.cash) + take
				amount -= take
				if absf(amount) < 1e-6: return
		"wages":
			if amount > 0.0 and m.households.state.has(id):
				var tax := amount * float(RegionCatalog.info(id).get("income", 0.0))
				if m.regions != null and m.regions.state.has(id):
					var st: Dictionary = m.regions.state[id]
					st.treasury = float(st.treasury) + tax
				else: tax = 0.0
				var cash: Dictionary = m.households.state[id].cash
				var held := maxf(0.0, float(cash.clerk)) + maxf(0.0, float(cash.rich))
				for s in ["clerk", "rich"]:
					cash[s] = float(cash[s]) + (amount - tax) * (maxf(0.0, float(cash[s])) / held if held > 0.0 else 0.5)
				return
		"treasury":
			if m.regions != null and m.regions.state.has(id):
				var st2: Dictionary = m.regions.state[id]
				st2.treasury = float(st2.treasury) + amount
				return
	# Abroad (and what a party could not pay): the region's world account.
	m.clearing.world_pays(m, here(m), -amount, "rhodes_" + kind)

## The faction behind a base department (势力特供: each faction one department):
## who pays a contract card of `dept` (a department's Chinese name or facility id).
const DEPT_FACTION := {"外勤部": "reunion", "工程部": "lungmen", "医疗部": "sami", "后勤部": "penguin", "加工部": "ursus", "商务部": "rat",
	"科研部": "kazimierz", "农业部": "rhine", "交易所": "rat", "人事部": "lungmen"}
static func dept_party(dept: String) -> String:
	var f := str(DEPT_FACTION.get(dept, ""))
	if f.is_empty():
		for mat in FactionSpecials.ITEMS:
			if str(FactionSpecials.ITEMS[mat][2]) == dept: f = str(FactionSpecials.ITEMS[mat][0])
	return "faction:" + f if not f.is_empty() else "world"

## Who stands behind 可露希尔's 代售 at an anchor: the region's trading faction, else its treasury.
static func anchor_party(anchor: String) -> String:
	var r := str(PLACE_REGION.get(anchor, ""))
	if r.is_empty(): return "world"
	for f in FactionCatalog.trading():
		if RegionCatalog.of_faction(f) == r: return "faction:" + f
	return "treasury:" + r

## Rhodes' 龙门币 the audit counts: the balance, the 金库, the deposits.
static func holdings(m: MarketState) -> float:
	var ex: Exchange = m.rhodes
	if ex == null or ex.game == null: return 0.0
	var t := float(ex.game.gold)
	if ex.fin != null:
		t += float(ex.fin.vault)
		t += float(ex.fin.demand.get("lmd", 0)) if ex.fin.demand is Dictionary else 0.0
		for d in ex.fin.terms:
			if str(d.cur) == "lmd": t += float(d.amount)
	# Hers still: what buy orders hold back, and sales on the road (paid by the
	# faction when shipped, hers on arrival).
	for o in ex.orders:
		if o.has("reserve") and str(o.get("currency", "lmd")) == "lmd": t += float(o.reserve)
	for s in ex.shipments:
		t += float(s.get("net_lmd", 0.0))
	# Her subscriptions waiting for a listing day, and for a bond issue to close.
	if m.firms != null:
		for e in m.firms.ipos: t += float(e.get("rhodes", 0.0))
	if ex.securities != null: t += ex.securities.subs_held()
	# v0.6 第六期: her strategies' accounts.
	if ex.strategies != null: t += ex.strategies.cash_all()
	return t

## What 可露希尔 keeps in the 龙门币 pool for Rhodes: her deposits and
## ACCOUNT_LEND of the balance (the pool's supply, the money's count).
static func pooled(m: MarketState) -> float:
	if m == null or m.rhodes == null or m.rhodes.get("fin") == null: return 0.0
	var ex: Exchange = m.rhodes
	return ex.fin.deposits_lmd() + float(ex.game.gold if ex.game != null else 0) * RhodesFinance.ACCOUNT_LEND

## Whether Rhodes is in the books: a world without her (the market's own
## tests) still notes her trades at the boundary, as before.
static func inside(m: MarketState) -> bool:
	return m != null and m.rhodes != null and (m.rhodes as Exchange).game != null

## Rhodes' side of a trade a world holder settles: noted at the boundary only
## when she is not in the books. `who` "rhodes_strategy": her strategies'
## accounts are not in the books yet (phase 6 gives them real positions), so
## theirs is a game flow.
static func boundary(m: MarketState, lmd: float, _who := "rhodes") -> void:
	# (v0.6 第六期: her strategies' and funds' accounts are in the books now.)
	if not inside(m): MoneyAudit.note(m, "rhodes", lmd)

# --- 可露希尔: Rhodes' financier (§3.2) ----------------------------------------------------

## Her books live with the clearing (saved there): cash, what she owes the
## 龙门币 pool, what the central bank lent her.
static func closure(m: MarketState) -> Dictionary:
	var c := m.clearing
	if c.closure.is_empty(): c.closure = {"cash": 0.0, "pool_debt": 0.0, "cb_debt": 0.0, "seeded": false}
	return c.closure

## Her capital at the start: CLOSURE_SEED × the credit line she would give.
const CLOSURE_SEED := 2.0
static func seed_closure(m: MarketState, line: float) -> void:
	var c := closure(m)
	if bool(c.get("seeded", false)): return
	c.cash = float(c.cash) + maxf(line, 0.0) * CLOSURE_SEED
	c.seed_line = maxf(line, 0.0)
	c.seeded = true
	MoneyAudit.note(m, "credit", maxf(line, 0.0) * CLOSURE_SEED)

## She pays out `lmd` (a loan to Rhodes, interest on her deposits): her cash
## first, then the 龙门币 pool, then the central bank (the lender of last resort).
static func closure_pay(m: MarketState, lmd: float) -> void:
	if lmd <= 0.0: return
	var c := closure(m)
	var short := lmd - maxf(0.0, float(c.cash))
	if short > 0.0:
		var from_pool := 0.0
		if m.credit != null and m.credit.can_lend(short):
			from_pool = short
			m.credit.borrowed(short)
			c.pool_debt = float(c.pool_debt) + short
			MoneyAudit.note(m, "credit", short)
		var rest := short - from_pool
		if rest > 0.0:
			c.cb_debt = float(c.cb_debt) + rest
			MoneyAudit.note(m, "central", rest, "lmd")
			if m.has_method("post_computed"): m.post_computed("closure_lolr", 1.0, 1.0, "可露希尔向央行申请紧急资金", "龙门", [], {})
		c.cash = float(c.cash) + short
	c.cash = float(c.cash) - lmd

## She takes `lmd` in (Rhodes repays, pays fees): the central bank first, then the pool.
static func closure_take(m: MarketState, lmd: float) -> void:
	if lmd <= 0.0: return
	var c := closure(m)
	c.cash = float(c.cash) + lmd
	var cb := minf(float(c.cb_debt), maxf(0.0, float(c.cash)))
	if cb > 0.0:
		c.cb_debt = float(c.cb_debt) - cb
		c.cash = float(c.cash) - cb
		MoneyAudit.note(m, "central", -cb, "lmd")
	var pool := minf(float(c.pool_debt), maxf(0.0, float(c.cash) - CLOSURE_KEEP * float(c.get("seed_line", 0.0))))
	if pool > 0.0:
		c.pool_debt = float(c.pool_debt) - pool
		c.cash = float(c.cash) - pool
		if m.credit != null: m.credit.repaid(pool)
		MoneyAudit.note(m, "credit", -pool)

## What she keeps on hand before paying the pool back (× her seed line).
const CLOSURE_KEEP := 1.0

## Her day: interest on what she owes the pool (into the pool's interest) and
## the central bank (a penalty rate, CB_PENALTY over policy).
const CB_PENALTY := 0.03
static func closure_day(m: MarketState) -> void:
	var c := closure(m)
	if float(c.pool_debt) > 0.0 and m.credit != null:
		var i := float(c.pool_debt) * m.credit.base_rate(m) * BaseState.day_share()
		c.cash = float(c.cash) - i
		m.clearing.pay_interest(CreditPool.LMD, i)
	if float(c.cb_debt) > 0.0:
		var j := float(c.cb_debt) * (m.policy_rate("lmd") + CB_PENALTY) / 365.0
		c.cash = float(c.cash) - j
		MoneyAudit.note(m, "central", -j, "lmd")

## Her room to lend: her cash and what the pool would lend her.
static func closure_room(m: MarketState) -> float:
	var c := closure(m)
	var room := maxf(0.0, float(c.cash))
	if m.credit != null: room += maxf(0.0, m.credit.lendable(CreditPool.LMD))
	return room
