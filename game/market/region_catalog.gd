class_name RegionCatalog
extends RefCounted

## 势力与企业经济模型策划案 v0.2 §1 (用户 2026-11-25 拍板): the nine regions
## with a ledger of their own. Taxes are shares; procure is what the region's
## authorities buy a day (龙门币 of base price, index 1, as MarketLedgers);
## stability is where it rests (0–100). Numbers are first drafts (待校准).
## Rhodes pays none of these taxes (Q3).
const REGIONS := {
	"lungmen": {"name": "龙门", "cur": "lmd", "corp": 0.16, "turnover": 0.01, "wht": 0.10, "income": 0.12, "budget": 1.0, "stability": 70.0,
		"procure": {"build": 1500.0, "medical": 800.0}},
	"columbia": {"name": "哥伦比亚", "cur": "col", "corp": 0.21, "turnover": 0.012, "wht": 0.15, "income": 0.18, "budget": 1.03, "stability": 75.0,
		"procure": {"weapon": 1200.0, "electronic": 1000.0}},
	"kazimierz": {"name": "卡西米尔", "cur": "kaz", "corp": 0.25, "turnover": 0.015, "wht": 0.12, "income": 0.15, "budget": 1.02, "stability": 65.0,
		"procure": {"armor": 1000.0, "build": 1000.0}},
	"siracusa": {"name": "叙拉古", "cur": "sir", "corp": 0.12, "turnover": 0.02, "wht": 0.05, "income": 0.08, "budget": 1.06, "stability": 55.0,
		"procure": {"crop": 800.0, "build": 600.0}},
	"ursus": {"name": "乌萨斯", "cur": "urs", "corp": 0.20, "turnover": 0.01, "wht": 0.10, "income": 0.15, "budget": 1.08, "stability": 45.0,
		"procure": {"weapon": 1500.0, "armor": 1200.0, "fuel": 800.0}},
	"kjerag": {"name": "谢拉格", "cur": "kje", "corp": 0.10, "turnover": 0.005, "wht": 0.05, "income": 0.1, "budget": 0.97, "stability": 80.0,
		"procure": {"build": 500.0}},
	"sami": {"name": "萨米", "cur": "sam", "corp": 0.0, "turnover": 0.0, "wht": 0.0, "income": 0.05, "budget": 1.0, "stability": 60.0,
		"procure": {"medical": 200.0}},
	"rim": {"name": "雷姆必拓", "cur": "gold", "corp": 0.08, "turnover": 0.005, "wht": 0.05, "income": 0.05, "budget": 1.02, "stability": 50.0,
		"procure": {"fuel": 800.0, "build": 600.0}},
	"victoria": {"name": "维多利亚", "cur": "vic", "corp": 0.18, "turnover": 0.012, "wht": 0.10, "income": 0.15, "budget": 1.08, "stability": 50.0,
		"procure": {"build": 800.0, "weapon": 800.0}},
}
## 经济系统总策划案 v0.1 G1 (用户 2026-11-26: 都按默认): "income" is the tax
## on wages; "budget" what the authorities spend against their trailing
## revenue (over 1: a deficit in an ordinary year; 乌萨斯 its armies, 维多利亚
## its dukes, 谢拉格 thrifty). 萨米 has no state to tax profits: its clans'
## levy on wages is all it raises besides the tariffs.
## §6.1: what a catastrophe event does to the stability of the region it names.
const EVENT_STABILITY := {"X2": -6.0, "X7": -15.0}

const ORDER: Array[String] = ["lungmen", "columbia", "kazimierz", "siracusa", "ursus", "kjerag", "sami", "rim", "victoria"]

## §2.1: each faction's industries (names for the region page; the money is
## worked out in MarketRegions.faction_income).
const INDUSTRIES := {
	"lungmen": ["港口仓储", "城区建设", "商会贸易抽成"],
	"rat": ["地下钱庄", "走私线", "保护费"],
	"rhine": ["研究所", "医药线"],
	"karlan": ["雪山商路", "登山物资"],
	"ursus": ["源石矿", "炼制"],
	"reunion": ["劫掠", "黑市"],
	"sami": ["采集", "狩猎"],
	"kazimierz": ["骑士赛事", "装备工坊", "商会抽成"],
	"penguin": ["运输"],
}

## A region at the world's scale (MarketState.WORLD_SCALE): its public buying.
static var _scaled := {}

static func info(id: String) -> Dictionary:
	if _scaled.has(id): return _scaled[id]
	var d: Dictionary = (REGIONS.get(id, {}) as Dictionary).duplicate(true)
	if d.has("procure"):
		for c in d.procure: d.procure[c] = float(d.procure[c]) * MarketState.WORLD_SCALE
	_scaled[id] = d
	return d

static func name_of(id: String) -> String:
	return str(info(id).get("name", id))

## The name its index goes by (用户 2026-11-28: 地区指数龙门改名为炎国).
const INDEX_NAMES := {"lungmen": "炎国"}
static func index_name(id: String) -> String:
	return str(INDEX_NAMES.get(id, name_of(id)))

## The region a place name belongs to ("龙门" -> "lungmen"), "" if none has a ledger.
static func by_name(place: String) -> String:
	for id in ORDER:
		if str(REGIONS[id].name) == place: return id
	return ""

static func of_faction(faction: String) -> String:
	return by_name(str(FactionCatalog.info(faction).get("region", "")))

static func of_firm(firm: String) -> String:
	return by_name(str(FirmCatalog.info(firm).get("region", "")))
