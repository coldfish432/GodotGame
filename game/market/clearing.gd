class_name MarketClearing
extends RefCounted

## 资金闭环与帧数策划案 v0.1 H1 (用户 2026-11-27: 都默认，开始实现): the
## clearing. Before, a book was a market maker of bottomless depth: a buyer's
## money went nowhere and a seller's came from nowhere. Now every order placed
## on the books (MarketActors.place) has a counterparty who is paid:
##  · a faction's book: the faction that keeps it makes the market — it sells
##    from its stock, or buys into it up to its room and its cash;
##  · what it cannot (no stock, no room, no cash), and an order a faction puts
##    on its own book (its home economy), goes to the rest of Terra: the
##    region's world account (§5.3), whose balance is the region's trade gap;
##  · a share: the float, the crowds (the retail traders), abroad past what
##    they can pay; the float's dividends go to the region's households (§7.1).
## The one placing the order pays or is paid itself, as it always did (the
## callers move their own cash); the clearing moves only the other side.
## Interest (H3) is paid into a currency's pool and paid on to the depositors
## (DEPOSIT_SHARE), the rest the home region's (the banks' profit).
## Amounts are 龙门币.

const RETAIL := {"rich": 0.7, "clerk": 0.3}
## Of what the float buys at once, at most this share of the crowds' cash.
const RETAIL_BUY_CAP := 0.5
## Of a currency's interest received, the share paid on to the depositors.
const DEPOSIT_SHARE := 0.6
## A world account with no region (a book of a faction outside the nine).
const TERRA := "terra"

var world := {}       # region (or TERRA) -> 龙门币 it has received net (+: the region bought more than it sold)
var world_day := {}   # region -> today's net, for the probes
var pools := {}       # currency pool -> interest waiting to be paid on
var sales := {}       # faction -> 龙门币 its book's buyers paid it today (H2)
var last_pay := {}    # probes only: region -> [pool, factions' claim, firms' claim]
var why := {}         # probes only (MoneyAudit on): reason -> 龙门币 the world paid in
## 玩家资金闭环修订案 v0.6 §3.2: 可露希尔, Rhodes' financier (RhodesLedger).
var closure := {}

## The money the pools hold until the day pays it on (counted by the audit).
func pool_total() -> float:
	var t := 0.0
	for c in pools: t += float(pools[c])
	for r in services: t += float(services[r])
	for r in local_due: t += float(local_due[r])
	return t

static func region_of_faction(f: String) -> String:
	var r := RegionCatalog.of_faction(f)
	return r if not r.is_empty() else TERRA

## The faction behind an order's `who` ("faction:x", "hostile:x", "friend:x",
## "army:x", "plan:f:x"), "" for anyone else.
static func faction_of(who: String) -> String:
	for p in ["faction:", "hostile:", "friend:", "army:", "plan:f:"]:
		if who.begins_with(p): return who.substr(p.length())
	return ""

## 外部世界注资修订案 v0.1（用户 2026-11-27：都按默认）: abroad keeps what it
## took (the packs, base-price 龙门币 a category, short when negative, and the
## float it bought) and gives a share of it back each day (WORLD_UNWIND), as
## real orders on the books. Before, it bought without end and the goods
## vanished: a third of the world's GDP a year came in that way.
const WORLD_UNWIND := 0.03
var world_stock := {}   # category -> what abroad holds of it (+), or owes (-)
var world_shares := {}  # firm -> 龙门币 of the float abroad bought
var world_svc := {}     # region -> services bought abroad, paid back by the return

## Abroad buys `units` of `cat` (+) at `price`, paying for them, or sells (-).
func world_goods(m: MarketState, r: String, cat: String, units: float, price: float, reason := "") -> void:
	if absf(units) < 1e-9: return
	world_pays(m, r, units * price, reason)
	world_stock[cat] = float(world_stock.get(cat, 0.0)) + units
	# v0.6 第三期 §3.5 A: what abroad sells in today.
	if units < 0.0: m.corner.imported(cat, -units)

## A round (MarketState._world_step): a share of what abroad holds back to the
## books: sold to a keeper with room and cash (on its book, the price feels
## it), what it owes bought from a keeper with stock past its use; the float
## sold back to the crowds.
func unwind(m: MarketState, rounds: int) -> void:
	if m.actors == null: return
	var share := 1.0 - pow(1.0 - WORLD_UNWIND, float(rounds) * float(MarketActors.ROUND) / 86400.0)
	for cat in world_stock.keys():
		var held := float(world_stock[cat])
		var want := held * share
		if absf(want) < 1.0: continue
		var market := MarketActors.best_buyer(m, "", str(cat)) if want > 0.0 else MarketActors.best_seller(m, "", str(cat))
		var b: MarketState.Book = m.books.get(market)
		if b == null or b.faction.is_empty() or not m.actors.factions.has(b.faction): continue
		var a: Dictionary = m.actors.factions[b.faction]
		var price := maxf(m.index(market), 0.05)
		var have := float(a.inv.get(cat, 0.0))
		var done := 0.0
		if want > 0.0:
			done = minf(want, minf(maxf(0.0, MarketLedgers.target(m, "f:" + b.faction, str(cat)) - have), maxf(0.0, float(a.cash)) / price))
			if done <= 0.0: continue
			MarketLedgers.add_inv(m, "f:" + b.faction, str(cat), done, price)
			a.cash = float(a.cash) - done * price
			m.add_flow(market, -done, "world")
			world_goods(m, region_of_faction(b.faction), str(cat), -done, price, "unwind")
		else:
			done = minf(-want, maxf(0.0, have - reserve(m, b.faction, str(cat))))
			if done <= 0.0: continue
			a.inv[cat] = have - done
			a.cash = float(a.cash) + done * price
			sales[b.faction] = float(sales.get(b.faction, 0.0)) + done * price
			m.add_flow(market, done, "world")
			world_goods(m, region_of_faction(b.faction), str(cat), done, price, "unwind")
	for firm in world_shares.keys():
		if not m.stocks.has(firm):
			world_shares.erase(firm)
			continue
		var lmd := float(world_shares[firm]) * share
		if lmd < 1.0: continue
		var groups: Dictionary = m.actors.groups
		var cash := 0.0
		for g in groups: cash += maxf(0.0, float(groups[g].cash))
		var sold := minf(lmd, cash * 0.01)
		if sold <= 0.0: continue
		for g in groups: groups[g].cash = float(groups[g].cash) - sold * maxf(0.0, float(groups[g].cash)) / cash
		world_shares[firm] = float(world_shares[firm]) - sold
		m.add_stock_flow(str(firm), sold, "world")
		world_pays(m, TERRA, -sold, "unwind_float")

## Money from the region's world account into the books (+), or to it (−).
func world_pays(m: MarketState, r: String, lmd: float, reason := "") -> void:
	if lmd == 0.0: return
	if m.audit != null:
		var k := reason if not reason.is_empty() else str(get_stack()[1].function) if get_stack().size() > 1 else "?"
		why[k] = float(why.get(k, 0.0)) + lmd
		why[k + "@" + r] = float(why.get(k + "@" + r, 0.0)) + lmd
	world[r] = float(world.get(r, 0.0)) - lmd
	world_day[r] = float(world_day.get(r, 0.0)) - lmd
	MoneyAudit.note(m, "world", lmd)

## An order of `amount` (龙门币 of base price, + buying) placed on `market` by
## `who`. `pay`: the share of the price the other side pays for what it buys
## (a faction reselling what it does not make takes less, MarketActors.resale).
func settle(m: MarketState, market: String, amount: float, who: String, stock: bool, pay: float = 1.0) -> void:
	if absf(amount) < 1e-6: return
	if stock:
		_settle_share(m, market, amount, who)
		return
	# The crowds speculate among themselves: a crowd's trade on a pack, a line
	# or a currency meets the other crowds (their total only moves with the
	# others' trades; against abroad they drew ~2000 亿 a day from it).
	if who.begins_with("crowd:"):
		crowds_take(m, -amount * m.index(market), who.substr(6))
		return
	var b: MarketState.Book = m.books.get(market)
	if b == null or b.fx:
		# A pack line or a currency: the market at large, abroad.
		if b == null and not m.lines.has(market): return
		if b == null: world_goods(m, TERRA, market, -amount, m.index(market), "line")
		else: world_pays(m, TERRA, -amount * m.index(market), "fx_book")
		return
	var price := m.index(market) * (pay if amount < 0.0 else 1.0)
	var value := amount * price
	var owner := b.faction
	if owner.is_empty() or m.actors == null or not m.actors.factions.has(owner) or owner == faction_of(who):
		world_goods(m, region_of_faction(owner) if not owner.is_empty() else TERRA, b.category, -amount, price, ("own_book_sell" if amount < 0.0 else "own_book_buy") + ":" + who.get_slice(":", 0))
		return
	var a: Dictionary = m.actors.factions[owner]
	var cat := b.category
	var have := float(a.inv.get(cat, 0.0))
	if amount > 0.0:
		# A buyer: the keeper sells from its stock past what it keeps for its own
		# use; the rest comes from abroad.
		var from_stock := minf(amount, maxf(0.0, have - reserve(m, owner, cat)))
		if from_stock > 0.0:
			a.inv[cat] = have - from_stock
			a.cash = float(a.cash) + from_stock * price
			sales[owner] = float(sales.get(owner, 0.0)) + from_stock * price
		world_goods(m, region_of_faction(owner), cat, -(amount - from_stock), price, "keeper_empty:" + who.get_slice(":", 0))
	else:
		# A seller: the keeper buys into its stock up to what it wants on hand (its
		# target, not its room: past it, it sold what it took at a loss) and its cash.
		var want := -amount
		var room := maxf(0.0, MarketLedgers.target(m, "f:" + owner, cat) - have)
		var afford := maxf(0.0, float(a.cash)) / maxf(price, 0.05)
		var take := minf(want, minf(room, afford))
		if take > 0.0:
			MarketLedgers.add_inv(m, "f:" + owner, cat, take, price)
			a.cash = float(a.cash) - take * price
		world_goods(m, region_of_faction(owner), cat, want - take, price, "keeper_full:" + who.get_slice(":", 0))

## What a keeper holds back from its book for its own use (its use × its target days).
static func reserve(m: MarketState, f: String, cat: String) -> float:
	var use := float((FactionAICatalog.info(f).get("use", {}) as Dictionary).get(cat, 0.0))
	if use <= 0.0 or m.actors == null or not m.actors.factions.has(f): return 0.0
	return use * MarketActors._target_days(m.actors.factions[f].traits)

## A share traded: the float on the other side — the crowds (价值型 / 趋势型 /
## 做市型 / 噪声型, the retail traders), by their cash; a crowd's own trade
## meets the other crowds. What they cannot pay for, abroad. (The dividends on
## the float go to the region's households, Firms._pay_holders, §7.1.)
func _settle_share(m: MarketState, firm: String, amount: float, who: String = "") -> void:
	var sb: MarketState.Book = m.stocks.get(firm)
	var value := amount * (sb.i if sb != null else 1.0)
	crowds_take(m, -value, who.substr(6) if who.begins_with("crowd:") else "", firm)

## The crowds' money is the households' (职员 / 富裕, by their cash): `lmd` into
## the crowds (+) from them, as far as they have it, abroad the rest; or out (−) to them.
## v0.6 第五期 §3.7 B: the crowds keep their four styles, but whose money it is
## goes by country (`crowd_owner`, what each country's households put in); paid
## out, it goes back to those households.
var crowd_owner := {}

func households_fund(m: MarketState, lmd: float) -> void:
	if lmd == 0.0: return
	var held := 0.0
	for r in m.households.state:
		for s in ["clerk", "rich"]: held += maxf(0.0, float(m.households.state[r].cash[s]))
	if lmd < 0.0 or held <= 0.0:
		if held <= 0.0:
			world_pays(m, TERRA, lmd, "crowd_fund")
			return
		var w := crowd_weights(m)
		for r in w:
			var x := -lmd * float(w[r])
			var c: Dictionary = m.households.state[r].cash
			var rh := maxf(0.0, float(c.clerk)) + maxf(0.0, float(c.rich))
			for s in ["clerk", "rich"]: c[s] = float(c[s]) + x * (maxf(0.0, float(c[s])) / rh if rh > 0.0 else 0.5)
			crowd_owner[r] = maxf(0.0, float(crowd_owner.get(r, 0.0)) - x)
		return
	var take := minf(lmd, held * RETAIL_BUY_CAP)
	for r in m.households.state:
		var put := 0.0
		for s in ["clerk", "rich"]:
			var c: Dictionary = m.households.state[r].cash
			var x := take * maxf(0.0, float(c[s])) / held
			c[s] = float(c[s]) - x
			put += x
		crowd_owner[r] = float(crowd_owner.get(r, 0.0)) + put
	if lmd > take: world_pays(m, TERRA, lmd - take, "crowd_fund")

## Whose the crowds' money is: each country's share (by the households' cash before any came in).
func crowd_weights(m: MarketState) -> Dictionary:
	var total := 0.0
	for r in crowd_owner: total += maxf(0.0, float(crowd_owner[r]))
	var out := {}
	if total <= 0.0:
		for r in m.households.state:
			var c: Dictionary = m.households.state[r].cash
			total += maxf(0.0, float(c.clerk)) + maxf(0.0, float(c.rich))
		if total <= 0.0: return out
		for r in m.households.state:
			var c: Dictionary = m.households.state[r].cash
			out[r] = (maxf(0.0, float(c.clerk)) + maxf(0.0, float(c.rich))) / total
		return out
	for r in crowd_owner:
		if m.households.state.has(r): out[r] = maxf(0.0, float(crowd_owner[r])) / total
	return out

## The crowds pay `lmd` (+: they buy) or are paid (−), shared by their cash,
## `except` one of them; abroad what they cannot pay.
## `firm`: the shares they are buying, if any; what they cannot pay for abroad
## holds (外部世界注资修订案: and sells back to them a share a day).
func crowds_take(m: MarketState, lmd: float, except: String = "", firm: String = "") -> void:
	if lmd == 0.0 or m.actors == null: return
	var groups: Dictionary = m.actors.groups
	var total := 0.0
	for g in groups:
		if str(g) != except: total += maxf(0.0, float(groups[g].get("cash", 0.0)))
	if lmd < 0.0:
		for g in groups:
			if str(g) == except: continue
			var share := maxf(0.0, float(groups[g].cash)) / total if total > 0.0 else 1.0 / maxf(1.0, groups.size() - (1 if except != "" else 0))
			groups[g].cash = float(groups[g].cash) - lmd * share
		return
	var pay := minf(lmd, total * RETAIL_BUY_CAP)
	for g in groups:
		if str(g) == except or total <= 0.0: continue
		groups[g].cash = float(groups[g].cash) - pay * maxf(0.0, float(groups[g].cash)) / total
	if lmd > pay:
		world_pays(m, TERRA, lmd - pay, "float")
		if not firm.is_empty(): world_shares[firm] = float(world_shares.get(firm, 0.0)) + (lmd - pay)

## Rhodes' own trade at a faction's book (the terminal, the upkeep, the field):
## `value` 龙门币 of base price, + Rhodes bought. Her money is her own; the
## faction on the other side sells from its stock (or the region's world does).
## v0.6 §3.3 A: `paid` is the 龙门币 Rhodes really paid (+, a buy) or got (−,
## a sale), fee and spread in — the faction's (the local exchange's) all of it.
## Without it (a flow not closed yet) the faction settles at the index and the
## difference shows as "rhodes_game"; without Rhodes in the books, "rhodes".
func settle_rhodes(m: MarketState, market: String, value: float, paid: float = NAN) -> void:
	var b: MarketState.Book = m.books.get(market)
	if b == null or b.fx or absf(value) < 1e-6: return
	var owner := b.faction
	var price := maxf(m.index(market), 0.05)
	var units := value
	var money := units * price if is_nan(paid) else paid
	if not RhodesLedger.inside(m): MoneyAudit.note(m, "rhodes", money)
	elif is_nan(paid): MoneyAudit.note(m, "rhodes_game", money)
	# What Rhodes pays a unit (for the share abroad and the faction's books).
	var unit := money / units
	if owner.is_empty() or m.actors == null or not m.actors.factions.has(owner):
		world_goods(m, TERRA, b.category, -units, unit, "rhodes")
		return
	var a: Dictionary = m.actors.factions[owner]
	var cat := b.category
	var have := float(a.inv.get(cat, 0.0))
	if units > 0.0:
		var from_stock := minf(units, maxf(0.0, have - reserve(m, owner, cat)))
		a.inv[cat] = have - from_stock
		a.cash = float(a.cash) + from_stock * unit
		sales[owner] = float(sales.get(owner, 0.0)) + from_stock * unit
		# What its stock could not cover came from abroad (the faction keeps the
		# fee on it: Rhodes bought at its book).
		var rest := units - from_stock
		if rest > 0.0:
			world_goods(m, region_of_faction(owner), cat, -rest, price, "rhodes")
			var fee := rest * (unit - price)
			a.cash = float(a.cash) + fee
	else:
		var take := minf(-units, maxf(0.0, MarketLedgers.target(m, "f:" + owner, cat) - have))
		take = minf(take, maxf(0.0, float(a.cash)) / maxf(unit, 0.05))
		if take > 0.0:
			MarketLedgers.add_inv(m, "f:" + owner, cat, take, unit)
			a.cash = float(a.cash) - take * unit
		var rest := -units - take
		if rest > 0.0:
			# Abroad takes the rest at the index; the faction keeps what it paid
			# Rhodes under it (its spread and fee).
			world_goods(m, region_of_faction(owner), cat, rest, price, "rhodes")
			a.cash = float(a.cash) + rest * (price - unit)

# --- Sales off the books: retail packs, services (H2 / H3) -------------------------------

## A faction's sales since it last took them (its book's buyers, its retail, the
## services its region had no firm for): its industries' revenue (H2).
func take_sales(f: String) -> float:
	var v := float(sales.get(f, 0.0))
	sales.erase(f)
	return v

## The region's trading factions and their weight for `cat` (what they make of
## it; any of them by their use when none makes it).
static func makers(m: MarketState, r: String, cat: String) -> Dictionary:
	var out := {}
	if m.actors == null: return out
	for f in m.actors.factions:
		if RegionCatalog.of_faction(str(f)) != r: continue
		var info := FactionAICatalog.info(str(f))
		if bool(info.get("carrier", false)): continue
		var w := float((info.get("make", {}) as Dictionary).get(cat, 0.0))
		if w > 0.0: out[str(f)] = w
	if out.is_empty():
		for f in m.actors.factions:
			if RegionCatalog.of_faction(str(f)) != r or bool(FactionAICatalog.info(str(f)).get("carrier", false)): continue
			var u := 0.0
			for c in FactionAICatalog.info(str(f)).get("use", {}): u += float(FactionAICatalog.info(str(f)).use[c])
			out[str(f)] = maxf(u, 1.0)
	return out

## The households' packs bought off the books (the shops): the region's makers
## of the pack are paid, abroad when it has none (§6 H2).
func retail(m: MarketState, r: String, cat: String, lmd: float) -> void:
	if lmd <= 0.0: return
	var mk := makers(m, r, cat)
	var total := 0.0
	for f in mk: total += float(mk[f])
	if total <= 0.0:
		# No faction of the region makes or uses it: its own small trades
		# (paid straight to its firms, it was all profit, no stock, no pay —
		# paid out as dividends and spent again, round and round).
		local_industry(m, r, lmd, cat)
		return
	for f in mk:
		var part := lmd * float(mk[f]) / total
		var a: Dictionary = m.actors.factions[f]
		a.cash = float(a.cash) + part
		sales[f] = float(sales.get(f, 0.0)) + part

var services := {}    # region -> 龙门币 spent on services today (households, the authorities, the firms' overheads, storage)
var industry := {}    # faction -> what its industries served since the region's last day (H2: they are services, 港口仓储 / 城区建设 / 钱庄)

## 用户 2026-11-27 (维多利亚加生产者): the region's own small trades, the shops
## and workshops no book or firm stands for. What its people buy that no
## faction or firm of the region makes or serves is theirs (before, it went
## abroad: 维多利亚, with no faction, drained 4–5 quarters of its GDP in two
## years): LOCAL_PAY of it their staff (the households' wage bill: jobs),
## LOCAL_TAX the region's tax, the rest their stock bought abroad. (All of it
## kept at home, 80% pay and 20% tax, fed the region's budget and its people
## round and round: 维多利亚's own trades grew 26-fold in 200 days, nobody out
## of work, prices up 130% a year.)
const LOCAL_PAY := 0.5
const LOCAL_TAX := 0.1

func local_industry(m: MarketState, r: String, lmd: float, cat: String = "") -> void:
	if lmd <= 0.0: return
	if m.regions == null or not m.regions.state.has(r):
		world_pays(m, r, -lmd, "local")
		return
	# They hire as far as hands are free: none at or under the usual
	# unemployment (below it the wages climb, G2), all of it at 1.5 × the usual,
	# in between by the share, moving slowly (`hiring`); the
	# rest of what is asked of them comes from abroad. (All or nothing at the
	# usual, the big days hired in lumps, the week's wage bill read as more jobs
	# than people, and the wages climbed a quarter at a time, G2.)
	var hire := float(hiring.get(r, 0.5))
	_import(m, r, cat, lmd * (1.0 - hire * (LOCAL_PAY + LOCAL_TAX)))
	# The pay and the tax booked on the region's next day (it may come at its
	# close, after the households and the budget have read this one).
	local_due[r] = float(local_due.get(r, 0.0)) + lmd * hire * (LOCAL_PAY + LOCAL_TAX)

## What a region's own trades bring in: a pack bought on the books from the
## other regions' makers (their keepers paid, the price feels it), abroad past
## what the books take, or when it is not a pack.
func _import(m: MarketState, r: String, cat: String, lmd: float) -> void:
	if lmd <= 0.0: return
	if not cat.is_empty() and m.actors != null:
		var market := MarketActors.best_seller(m, "", cat)
		if not market.is_empty():
			var price := maxf(m.index(market), 0.05)
			var done := m.actors.place(m, market, lmd / price, "region:" + r)
			lmd -= done * price
	if lmd <= 0.0: return
	if cat.is_empty():
		# Services bought abroad (no goods to give back): paid back by the return (5.3).
		world_pays(m, r, -lmd, "local_stock")
		world_svc[r] = float(world_svc.get(r, 0.0)) + lmd
	else:
		var p := maxf(m.index(cat) if m.lines.has(cat) else 1.0, 0.05)
		world_goods(m, r, cat, -lmd / p, p, "local_stock")

var local_due := {}   # region -> what its own trades took, for its next day
var hiring := {}      # region -> the share of what is asked of its own trades they staff (moves slowly)

## The region's day: its own trades' hiring moves toward the free hands (a
## week's half-life: day to day it swung, all or nothing, in lumps).
func _hiring_day(m: MarketState) -> void:
	var k := 1.0 - pow(0.5, 1.0 / 7.0)
	for r in m.households.state:
		var nat := m.households.natural(str(r))
		var want := clampf((m.households.unemployment(str(r)) - nat) / maxf(nat * 0.5, 1e-6), 0.0, 1.0)
		hiring[r] = float(hiring.get(r, 0.5)) * (1.0 - k) + want * k

## The region's new day takes what its own trades took (MarketRegions._day_close).
func take_local(m: MarketState, r: String) -> void:
	var lmd := float(local_due.get(r, 0.0))
	local_due.erase(r)
	if lmd <= 0.0: return
	var today: Dictionary = m.regions.state[r].today
	var pay_share := LOCAL_PAY / (LOCAL_PAY + LOCAL_TAX)
	today["wages"] = float(today.get("wages", 0.0)) + lmd * pay_share
	today.tax = float(today.get("tax", 0.0)) + lmd * (1.0 - pay_share)
	today.gdp = float(today.get("gdp", 0.0)) + lmd
	today["local"] = float(today.get("local", 0.0)) + lmd

## A faction's industries served `lmd` today (its old gross: MarketRegions.faction_income).
func serve_industry(f: String, lmd: float) -> void:
	if lmd > 0.0: industry[f] = float(industry.get(f, 0.0)) + lmd

## Money spent on the region's services (H3 §7).
func spend_services(r: String, lmd: float) -> void:
	if lmd <= 0.0: return
	services[r] = float(services.get(r, 0.0)) + lmd

## The region's day (MarketRegions._day_close, after the budget): what was spent
## on services goes to its service firms by what they served (up to it, at
## most what they served is worth); the rest to its factions' own services;
## abroad when it has neither.
# --- 用户 2026-11-30 (按建议的修法): the services sized to what is spent on them ----------

## The opening's service firms and factions' industries were sized by the
## catalog's revenue, but a region spends on services a fraction of it (龙门
## 293亿 a day against 3,496亿 of its service firms' catalog revenue): paid pro
## rata (H3), they lost money every day and their shares fell ~90% in the
## second week. Once SVC_DAYS of a region's spending and claims are in, its
## service firms (capacity, capital, demand: Firms.svc_k; their share's base
## price by the profit expected at that size) and its factions' industries
## (MarketRegions.caps) are sized by k = what is spent ÷ what they claim.
const SVC_DAYS := 6
## A region's first day is skipped (its households' spending is still filling in).
const SVC_SKIP := 1
const SVC_K_MIN := 0.05
var svc_hist := {}     # region -> [[pool, claims] a day]
var svc_done := {}     # region -> k once calibrated

func _service_history(m: MarketState, r: String, pool: float, claims: float) -> void:
	if svc_done.has(r): return
	var h: Array = svc_hist.get(r, [])
	h.append([pool, claims])
	svc_hist[r] = h
	if h.size() < SVC_DAYS + SVC_SKIP: return
	var p := 0.0
	var c := 0.0
	for i in range(SVC_SKIP, h.size()):
		p += float(h[i][0])
		c += float(h[i][1])
	var k := clampf(p / maxf(c, 1.0), SVC_K_MIN, 1.0)
	svc_done[r] = k
	svc_hist.erase(r)
	if k >= 0.999: return
	if m.firms != null: m.firms.size_services(m, r, k)
	if m.regions != null:
		for f in FactionCatalog.ORDER:
			if RegionCatalog.of_faction(str(f)) == r: m.regions.caps[f] = float(m.regions.caps.get(f, 1.0)) * k
	m.post_news("%s服务业按实际需求调整规模" % RegionCatalog.name_of(r), RegionCatalog.name_of(r), [], {})

func pay_services(m: MarketState, r: String) -> void:
	var pool := float(services.get(r, 0.0))
	services.erase(r)
	if pool <= 0.0: return
	var served := {}
	var total := 0.0
	if m.firms != null:
		for id in m.firms.firms:
			if RegionCatalog.of_firm(str(id)) != r: continue
			var v := float(m.firms.firms[id].get("served", 0.0))
			m.firms.firms[id]["served"] = 0.0
			m.firms.firms[id]["served_day"] = v
			if v > 0.0:
				served[id] = v
				total += v
	# H2: the region's factions' industries serve it too, by what they served
	# (their old gross), alongside the firms; all paid pro rata when it falls
	# short (the firms' custom then follows: Firms.demand, paid_ratio).
	var fserved := {}
	if m.actors != null:
		for f in m.actors.factions:
			if RegionCatalog.of_faction(str(f)) != r: continue
			var v := float(industry.get(f, 0.0))
			industry.erase(f)
			if v > 0.0:
				fserved[str(f)] = v
				total += v
	if m.audit != null: last_pay[r] = [pool, total]
	_service_history(m, r, pool, total)
	var paid := minf(pool, total)
	for id in served:
		m.firms.book_service(m, str(id), paid * float(served[id]) / total)
	for f in fserved:
		var part := paid * float(fserved[f]) / total
		m.actors.factions[f].cash = float(m.actors.factions[f].cash) + part
		sales[f] = float(sales.get(f, 0.0)) + part
	var rest := pool - paid
	if rest <= 0.0: return
	var mk := makers(m, r, "")
	var wsum := 0.0
	for f in mk: wsum += float(mk[f])
	if wsum <= 0.0:
		local_industry(m, r, rest)
		return
	for f in mk:
		var part := rest * float(mk[f]) / wsum
		m.actors.factions[f].cash = float(m.actors.factions[f].cash) + part
		sales[f] = float(sales.get(f, 0.0)) + part

# --- Interest (H3 §7) ----------------------------------------------------------------------

## Interest paid by a borrower into its lender's pool.
func pay_interest(pool: String, lmd: float) -> void:
	if lmd <= 0.0: return
	pools[pool] = float(pools.get(pool, 0.0)) + lmd

## §5.3 (as flows, not prices): each day WORLD_RETURN of what abroad holds
## against a region comes back — a region that bought more than it sold is paid
## it again (visitors, remittances: its services); one that sold more spends it
## abroad (its households' imports). Without it the small importers (萨米,
## 维多利亚, 谢拉格) drained for good: 16 quarters of 萨米's GDP in two years.
const WORLD_RETURN := 0.02

func _world_return(m: MarketState) -> void:
	# (外部世界注资修订案 Q4: only the services bought abroad; the goods come back as stock.)
	for r in world_svc.keys():
		if not m.households.state.has(str(r)): continue
		var bal := float(world_svc[r])
		var back := bal * WORLD_RETURN
		world_svc[r] = bal - back
		if absf(back) < 1.0: continue
		if back > 0.0:
			world_pays(m, str(r), back, "return")
			spend_services(str(r), back)
			continue
		var cash: Dictionary = m.households.state[r].cash
		var held := 0.0
		for c in cash: held += maxf(0.0, float(cash[c]))
		var take := minf(-back, held * 0.01)
		if take <= 0.0: continue
		for c in cash: cash[c] = float(cash[c]) - take * maxf(0.0, float(cash[c])) / held
		world_pays(m, str(r), -take, "return")

## The day: each pool's interest to the depositors of its currency (by their
## cash), the rest the home region's treasury.
func day_close(m: MarketState) -> void:
	world_day.clear()
	if not closure.is_empty(): RhodesLedger.closure_day(m)
	_world_return(m)
	_hiring_day(m)
	m.money.central_day(m)
	for pool in pools.keys():
		var lmd := float(pools[pool])
		if lmd <= 0.0: continue
		pools[pool] = 0.0
		var regions: Array = []
		var held := 0.0
		for r in m.households.state:
			if CreditPool.home_of_firm(str(RegionCatalog.info(str(r)).get("cur", "lmd"))) != str(pool): continue
			regions.append(str(r))
			for s in m.households.state[r].cash: held += float(m.households.state[r].cash[s])
		var to_hh := lmd * DEPOSIT_SHARE if held > 0.0 else 0.0
		if held > 0.0:
			for r in regions:
				var cash: Dictionary = m.households.state[r].cash
				for s in cash: cash[s] = float(cash[s]) + to_hh * float(cash[s]) / held
		var rest := lmd - to_hh
		var home := ""
		for r in RegionCatalog.ORDER:
			if CreditPool.home_of_firm(str(RegionCatalog.info(r).get("cur", "lmd"))) == str(pool):
				home = r
				break
		if home.is_empty() and not regions.is_empty(): home = str(regions[0])
		if m.regions != null and m.regions.state.has(home):
			m.regions.state[home].treasury = float(m.regions.state[home].treasury) + rest
		else: world_pays(m, TERRA, -rest)

func to_data() -> Dictionary:
	return {"world": world.duplicate(), "pools": pools.duplicate(), "sales": sales.duplicate(), "services": services.duplicate(), "industry": industry.duplicate(), "local_due": local_due.duplicate(), "hiring": hiring.duplicate(), "world_stock": world_stock.duplicate(), "world_shares": world_shares.duplicate(), "world_svc": world_svc.duplicate(), "closure": closure.duplicate(), "crowd_owner": crowd_owner.duplicate(), "svc_hist": svc_hist.duplicate(true), "svc_done": svc_done.duplicate()}

func load_data(d: Dictionary) -> void:
	world = (d.get("world", {}) as Dictionary).duplicate() if d.get("world") is Dictionary else {}
	pools = (d.get("pools", {}) as Dictionary).duplicate() if d.get("pools") is Dictionary else {}
	sales = (d.get("sales", {}) as Dictionary).duplicate() if d.get("sales") is Dictionary else {}
	services = (d.get("services", {}) as Dictionary).duplicate() if d.get("services") is Dictionary else {}
	industry = (d.get("industry", {}) as Dictionary).duplicate() if d.get("industry") is Dictionary else {}
	local_due = (d.get("local_due", {}) as Dictionary).duplicate() if d.get("local_due") is Dictionary else {}
	hiring = (d.get("hiring", {}) as Dictionary).duplicate() if d.get("hiring") is Dictionary else {}
	world_stock = (d.get("world_stock", {}) as Dictionary).duplicate() if d.get("world_stock") is Dictionary else {}
	world_shares = (d.get("world_shares", {}) as Dictionary).duplicate() if d.get("world_shares") is Dictionary else {}
	world_svc = (d.get("world_svc", {}) as Dictionary).duplicate() if d.get("world_svc") is Dictionary else {}
	closure = (d.get("closure", {}) as Dictionary).duplicate() if d.get("closure") is Dictionary else {}
	crowd_owner = (d.get("crowd_owner", {}) as Dictionary).duplicate() if d.get("crowd_owner") is Dictionary else {}
	svc_hist = (d.get("svc_hist", {}) as Dictionary).duplicate(true) if d.get("svc_hist") is Dictionary else {}
	svc_done = (d.get("svc_done", {}) as Dictionary).duplicate() if d.get("svc_done") is Dictionary else {}
	world_day = {}
