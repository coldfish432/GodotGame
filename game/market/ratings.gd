class_name MarketRatings
extends RefCounted

## 经济系统总策划案 v0.1 G4: credit ratings (AAA–C) for the regions, the firms
## and the factions, from the spread their numbers call for: a region's bond
## premium (MarketRegions.premium: debt and unrest), a firm's leverage, interest
## cover and a recent default, a faction's debt against its means. A firm's
## spread is added to what it pays on its debt and to its bonds' coupon; a
## change of grade may make the news (by odds, 事件与模拟对接修订案 §3.11).

const GRADES := ["AAA", "AA", "A", "BBB", "BB", "B", "CCC", "C"]
## The spread (a year) up to which each grade holds.
const BANDS := [0.015, 0.025, 0.04, 0.06, 0.09, 0.13, 0.2]
const FIRM_BASE := 0.005
const FIRM_LEVER := 0.02
const FIRM_LEVER_FREE := 0.3
const FIRM_THIN_COVER := 0.03
const FIRM_DEFAULTED := 0.08
const FIRM_DEFAULT_DAYS := 30
const FACTION_LEVER := 0.03
const NEWS_ODDS := 0.5
const NEWS_ODDS_SOVEREIGN := 0.7

var grades := {}    # "region:x" / "firm:x" / "faction:x" -> grade

static func grade_of(spread: float) -> String:
	for i in range(BANDS.size()):
		if spread < float(BANDS[i]): return str(GRADES[i])
	return str(GRADES[-1])

static func firm_spread(m: MarketState, id: String) -> float:
	var f := m.firms.f_of(id)
	if f.is_empty(): return FIRM_BASE
	var lever := float(f.debt) / maxf(float(f.capital), 1.0)
	var s := FIRM_BASE + FIRM_LEVER * maxf(0.0, lever - FIRM_LEVER_FREE)
	var q: Array = f.get("quarters", [])
	if not q.is_empty():
		var interest := float(q[-1].get("interest", 0.0))
		var ebit := float(q[-1].get("ni", 0.0)) + interest
		if interest > 0.0 and ebit / interest < 1.5: s += FIRM_THIN_COVER
	if f.has("defaulted") and m.t - int(f.defaulted) < FIRM_DEFAULT_DAYS * 86400: s += FIRM_DEFAULTED
	return s

static func faction_spread(m: MarketState, f: String) -> float:
	var a: Dictionary = m.actors.factions.get(f, {})
	if a.is_empty(): return FIRM_BASE
	return FIRM_BASE + FACTION_LEVER * float(a.get("debt", 0.0)) / maxf(float(a.get("start", 1.0)), 1.0)

## A quarter's grades; news when one moves (sovereigns likelier to be reported).
func review(m: MarketState) -> void:
	for r in RegionCatalog.ORDER:
		if m.regions != null: _grade(m, "region:" + r, grade_of(m.regions.premium(r)), RegionCatalog.name_of(r), NEWS_ODDS_SOVEREIGN)
	for id in m.firms.firms:
		if m.firms.is_listed(str(id)): _grade(m, "firm:" + str(id), grade_of(firm_spread(m, str(id))), FirmCatalog.name_of(str(id)), NEWS_ODDS)
	for f in m.actors.factions:
		_grade(m, "faction:" + str(f), grade_of(faction_spread(m, str(f))), FactionCatalog.name_of(str(f)), NEWS_ODDS)

func _grade(m: MarketState, key: String, g: String, name: String, odds: float) -> void:
	var was := str(grades.get(key, ""))
	grades[key] = g
	if was.is_empty() or was == g: return
	var down := GRADES.find(g) > GRADES.find(was)
	var steps := absi(GRADES.find(g) - GRADES.find(was))
	m.post_computed("rating:" + key, odds, float(steps), "%s信用评级%s至 %s" % [name, "下调" if down else "上调", g])

func grade(key: String) -> String:
	return str(grades.get(key, "BBB"))

func to_data() -> Dictionary:
	return {"grades": grades.duplicate()}

func load_data(d: Dictionary) -> void:
	grades = (d.get("grades", {}) as Dictionary).duplicate() if d.get("grades") is Dictionary else {}
