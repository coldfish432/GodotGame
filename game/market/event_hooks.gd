class_name MarketEventHooks
extends RefCounted

## 事件与模拟对接修订案 v0.2 (用户 2026-11-26: 全部默认): events are the
## outside shocks; what follows from them the simulated systems work out. An
## event here writes into those systems — a trade embargo, a tariff, a fare
## multiplier (MarketTrade), a region's stability and prices (MarketRegions),
## a production multiplier (MarketLedgers.pm, MarketTrade.balances), a credit
## pool's tightness or supply (CreditPool), the 第纳尔 bank's reserves
## (MarketFxFlows) — besides the quote moves it always had (the market's first
## reaction). It also keeps who fired when (§3.10) and the news odds (§3.11).
##
## Regions are RegionCatalog ids; "*" is every other region, "@" the event's own.

## §3.1 / §3.2: what the systems now do themselves, no longer drawn at random.
const NO_DRAW := ["F16", "F21", "F28", "F4", "F25"]
## §3.2: background news, its rate moves taken out.
const STRIP_RATE := ["F1", "F14", "U15", "F20", "F4", "F25"]
## §3.1: capital-flight rumors shake stability instead of jumping a currency.
const STRIP_FX_JUMP := ["F6", "F9", "F3"]
## 经济系统总策划案 v0.1 G5 (拍板 Q9): weights changed (F9: 维多利亚 kept too low).
const WEIGHT := {"F9": 1}
## §3.5: inflation goes into prices; the currency's jump is a third.
const FX_JUMP_SCALE := {"F5": 1.0 / 3.0, "F33": 1.0 / 3.0}

## Per event. "stab": {region: delta}; "stab_true": again when a rumor is
## confirmed. "trade": [{a, b, embargo / tariff / freight, cats, hours}].
## "infl": {region: extra share on the next price reading}. "supply": [{region,
## cats, mult, hours}]; "supply_clear": an event whose supply entries a confirmed
## rumor lifts. "credit": [{cur, tight / supply}]; "credit_true" on confirmation.
## "reserve": {cur: depth units}. Without "hours" an entry lasts the event's hours.
const HOOKS := {
	# §3.1
	"F6": {"stab": {"columbia": -3.0}, "stab_true": {"columbia": -3.0}},
	"F9": {"stab": {"victoria": -3.0}, "stab_true": {"victoria": -3.0}},
	"F3": {"stab": {"lungmen": -3.0}, "stab_true": {"lungmen": -3.0}},
	# §3.2
	"F14": {"credit": [{"cur": "lei", "tight": -0.1}]},
	"F20": {"credit": [{"cur": "*", "tight": -0.1}]},
	# §3.3
	"I32": {"trade": [{"a": "ursus", "b": "lungmen", "embargo": true}]},
	"I3": {"trade": [{"a": "ursus", "b": "lungmen", "embargo": true, "cats": ["originium"]}]},
	"U27": {"trade": [{"a": "ursus", "b": "*", "embargo": true}]},
	"I10": {"trade": [{"a": "columbia", "b": "kazimierz", "tariff": 0.10, "cats": ["build", "weapon"]}]},
	"K12": {"trade": [{"a": "kjerag", "b": "*", "tariff": 0.03}]},
	"C11": {"trade": [{"a": "columbia", "b": "kazimierz", "freight": 2.0}]},
	"C22": {"trade": [{"a": "columbia", "b": "kazimierz", "freight": 2.0}]},
	"S11": {"trade": [{"a": "sami", "b": "*", "freight": 2.0}]},
	"I31": {"trade": [{"a": "ursus", "b": "kjerag", "freight": 2.0}, {"a": "ursus", "b": "sami", "freight": 2.0}, {"a": "kjerag", "b": "sami", "freight": 2.0}]},
	"I26": {"trade": [{"a": "siracusa", "b": "*", "freight": 1.5}, {"a": "siracusa", "b": "*", "tariff": 0.05, "cats": ["contraband"]}]},
	"I30": {"trade": [{"a": "ursus", "b": "kjerag", "freight": 0.5, "hours": 720}, {"a": "ursus", "b": "sami", "freight": 0.5, "hours": 720}, {"a": "kjerag", "b": "sami", "freight": 0.5, "hours": 720}]},
	"K6": {"trade": [{"a": "kjerag", "b": "*", "embargo": true}]},
	# §3.4
	"K21": {"stab": {"kjerag": -20.0}},
	"V18": {"stab": {"victoria": -25.0}},
	"U5": {"stab": {"ursus": -8.0}},
	"U26": {"stab": {"ursus": -4.0}, "supply": [{"region": "ursus", "cats": ["originium"], "mult": 0.7}]},
	"X12": {"stab": {"*": -2.0}, "stab_true": {"*": -2.0}},
	"I33": {"stab": {"columbia": -6.0, "victoria": -6.0}},
	# §3.5
	"F5": {"infl": {"columbia": 0.03}},
	"F33": {"infl": {"siracusa": 0.08}},
	# §3.6
	"U6": {"supply": [{"region": "ursus", "cats": ["originium"], "mult": 0.5, "hours": 168}]},
	"U17": {"supply_clear": "U6"},
	"S8": {"supply": [{"region": "sami", "cats": ["crop", "cold"], "mult": 1.5, "hours": 72}]},
	"F34": {"credit": [{"cur": "sam", "tight": 0.3}]},
	# §3.7
	"F10": {"credit": [{"cur": "vic", "tight": 0.5}], "stab": {"victoria": -5.0}},
	"F32": {"credit_true": [{"cur": "kaz", "supply": 0.1}]},
	# §3.8
	"F11": {"reserve": {"sar": MarketFxFlows.CB_RESERVES}},
	# 经济系统总策划案 v0.1 G1: emergencies the authorities pay for, in days of
	# the region's budget, spent on 建材 and 医疗 ("@": the region it names).
	"X2": {"spend": {"@": 10.0}},
	"X7": {"spend": {"@": 30.0}},
}
## G1: these events' emergency spending, merged into HOOKS below.
const SPEND := {"V18": {"victoria": 30.0}, "U5": {"ursus": 5.0}, "I32": {"ursus": 5.0}, "K21": {"kjerag": 10.0}}
## §3.4: a calming event (MarketLinks.CALMING) steadies its own region.
const CALM_STAB := 3.0
## §3.10: a follow-up already fired this recently is not scheduled again.
const FOLLOW_GAP := 48 * 3600
## §3.11: one computed headline per subject a day.
const NEWS_GAP := 24 * 3600
const NEWS_SIZE_MAX := 3.0

var trade_mods: Array = []    # {id, a, b, embargo, tariff, freight, cats, until}
var supply_mods: Array = []   # {id, region, cats, mult, until}
var credit_mods: Array = []   # {id, cur, tight, supply, until}
var infl := {}                # region -> extra inflation for its next reading
var last_fired := {}          # event id -> when
var news_cool := {}           # subject -> no computed headline before

## MarketEvents._all(): the table as these rules leave it.
static func patch(events: Dictionary) -> void:
	for id in events.keys():
		var touched: bool = id in NO_DRAW or id in STRIP_RATE or id in STRIP_FX_JUMP or FX_JUMP_SCALE.has(id) or WEIGHT.has(id)
		if not touched: continue
		var ev: Dictionary = (events[id] as Dictionary).duplicate(true)
		if id in NO_DRAW: ev.weight = 0
		if WEIGHT.has(id): ev.weight = WEIGHT[id]
		var specs: Array = []
		for spec in ev.get("effects", []):
			var s: Dictionary = spec
			var fx := str(s.sel).begins_with("fx")
			if id in STRIP_RATE:
				s.erase("rate")
				s.erase("rate_range")
			if id in STRIP_FX_JUMP and fx:
				s.erase("jump")
				s.erase("jump_range")
			if FX_JUMP_SCALE.has(id) and fx and s.has("jump"): s.jump = float(s.jump) * float(FX_JUMP_SCALE[id])
			# An entry left with only its selector does nothing.
			if s.keys().size() > 1 and not (s.keys().size() == 2 and s.has("link")): specs.append(s)
		ev.effects = specs
		events[id] = ev

# --- Firing ------------------------------------------------------------------------------------

## Event `id` fired (phase "") or its rumor confirmed ("true").
func on_fire(m: MarketState, id: String, ev: Dictionary, picks: Dictionary, phase: String = "") -> void:
	if phase.is_empty(): last_fired[id] = m.t
	var own := own_region(ev, picks)
	var until := m.t + int(float(ev.get("hours", 24)) * MarketEvents.HOUR)
	var h: Dictionary = HOOKS.get(id, {})
	# 资金闭环 H6: the infected's share.
	m.households.on_event(m, id, own, phase)
	# v0.6 第二期 §3.4 I: a find or a mine accident, on 赤金's outlook and output.
	if phase.is_empty(): m.gold.on_event(id)
	if phase == "true":
		_stability(m, h.get("stab_true", {}), own)
		_credit(m, id, h.get("credit_true", []), until)
		if h.has("supply_clear"): supply_mods = supply_mods.filter(func(x): return str(x.id) != str(h.supply_clear))
		return
	_stability(m, h.get("stab", {}), own)
	if MarketLinks.push_sign(id) < 0.0 and not own.is_empty(): _stability(m, {own: CALM_STAB}, own)
	for e in h.get("trade", []):
		var x: Dictionary = (e as Dictionary).duplicate(true)
		x["id"] = id
		x["until"] = m.t + int(float(x.hours) * MarketEvents.HOUR) if x.has("hours") else until
		trade_mods.append(x)
	for r in h.get("infl", {}): infl[r] = float(infl.get(r, 0.0)) + float(h.infl[r])
	for e in h.get("supply", []):
		var x: Dictionary = (e as Dictionary).duplicate(true)
		x["id"] = id
		x["until"] = m.t + int(float(x.hours) * MarketEvents.HOUR) if x.has("hours") else until
		supply_mods.append(x)
	_credit(m, id, h.get("credit", []), until)
	var spend: Dictionary = h.get("spend", SPEND.get(id, {}))
	if m.regions != null:
		for r in spend: m.regions.emergency(own if str(r) == "@" else str(r), float(spend[r]))
	for c in h.get("reserve", {}):
		m.fxflows.reserves[c] = minf(MarketFxFlows.CB_RESERVES * 2.0, float(m.fxflows.reserves.get(c, MarketFxFlows.CB_RESERVES)) + float(h.reserve[c]))

func _stability(m: MarketState, d: Dictionary, own: String) -> void:
	if m.regions == null: return
	for r in d:
		var key := own if str(r) == "@" else str(r)
		if key == "*":
			for x in RegionCatalog.ORDER: m.regions.shake(str(x), float(d[r]))
		else: m.regions.shake(key, float(d[r]))

func _credit(m: MarketState, id: String, list: Array, until: int) -> void:
	for e in list:
		var x: Dictionary = (e as Dictionary).duplicate(true)
		x["id"] = id
		x["until"] = until
		credit_mods.append(x)

## The region an event happens in: the one it picked, else its own if it has a ledger.
static func own_region(ev: Dictionary, picks: Dictionary) -> String:
	var place := str(picks.get("region", ev.get("region", "")))
	return RegionCatalog.by_name(place)

func prune(t: int) -> void:
	if not trade_mods.is_empty(): trade_mods = trade_mods.filter(func(x): return int(x.until) > t)
	if not supply_mods.is_empty(): supply_mods = supply_mods.filter(func(x): return int(x.until) > t)
	if not credit_mods.is_empty(): credit_mods = credit_mods.filter(func(x): return int(x.until) > t)

# --- What the systems read ---------------------------------------------------------------------

static func _pair_hit(x: Dictionary, a: String, b: String) -> bool:
	var xa := str(x.a)
	var xb := str(x.b)
	if xb == "*": return (a == xa or b == xa) and a != b
	return (a == xa and b == xb) or (a == xb and b == xa)

static func _cat_hit(x: Dictionary, cat: String) -> bool:
	return not x.has("cats") or cat.is_empty() or cat in x.cats

func embargoed(a: String, b: String, cat: String = "") -> bool:
	for x in trade_mods:
		if x.get("embargo", false) and _pair_hit(x, a, b) and (not x.has("cats") or cat in x.cats): return true
	return false

func tariff_add(a: String, b: String, cat: String = "") -> float:
	var out := 0.0
	for x in trade_mods:
		if x.has("tariff") and _pair_hit(x, a, b) and (not x.has("cats") or cat in x.cats): out += float(x.tariff)
	return out

func freight(a: String, b: String) -> float:
	var out := 1.0
	for x in trade_mods:
		if x.has("freight") and _pair_hit(x, a, b): out *= float(x.freight)
	return out

func supply(region: String, cat: String) -> float:
	var out := 1.0
	for x in supply_mods:
		if str(x.region) == region and cat in x.cats: out *= float(x.mult)
	return out

func credit_tight(cur: String) -> float:
	var out := 0.0
	for x in credit_mods:
		if (str(x.cur) == cur or str(x.cur) == "*") and x.has("tight"): out += float(x.tight)
	return out

func credit_supply(cur: String) -> float:
	var out := 1.0
	for x in credit_mods:
		if (str(x.cur) == cur or str(x.cur) == "*") and x.has("supply"): out *= 1.0 + float(x.supply)
	return out

## The extra inflation a region's next price reading carries, taken once.
func take_infl(region: String) -> float:
	var x := float(infl.get(region, 0.0))
	infl.erase(region)
	return x

## §3.10: was `id` fired within FOLLOW_GAP?
func fired_lately(id: String, t: int) -> bool:
	return last_fired.has(id) and t - int(last_fired[id]) < FOLLOW_GAP

## §3.11: whether a computed headline about `subject` is shown: base odds ×
## its size (its magnitude over the threshold, 1–3), at most one a day.
func news_roll(m: MarketState, subject: String, base: float, size: float) -> bool:
	if int(news_cool.get(subject, 0)) > m.t: return false
	var p := minf(1.0, base * clampf(size, 1.0, NEWS_SIZE_MAX))
	if m.rng.randf() >= p: return false
	news_cool[subject] = m.t + NEWS_GAP
	return true

# --- Save ------------------------------------------------------------------------------------

func to_data() -> Dictionary:
	return {"trade": trade_mods.duplicate(true), "supply": supply_mods.duplicate(true), "credit": credit_mods.duplicate(true),
		"infl": infl.duplicate(), "fired": last_fired.duplicate(), "news_cool": news_cool.duplicate()}

func load_data(d: Dictionary) -> void:
	trade_mods = (d.get("trade", []) as Array).duplicate(true) if d.get("trade") is Array else []
	supply_mods = (d.get("supply", []) as Array).duplicate(true) if d.get("supply") is Array else []
	credit_mods = (d.get("credit", []) as Array).duplicate(true) if d.get("credit") is Array else []
	infl = (d.get("infl", {}) as Dictionary).duplicate() if d.get("infl") is Dictionary else {}
	last_fired = (d.get("fired", {}) as Dictionary).duplicate() if d.get("fired") is Dictionary else {}
	news_cool = (d.get("news_cool", {}) as Dictionary).duplicate() if d.get("news_cool") is Dictionary else {}
