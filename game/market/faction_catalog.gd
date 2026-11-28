class_name FactionCatalog
extends RefCounted

## The outside factions of the exchange (势力与交易所策划案_v0_7.md §3), checked
## against PRTS on 2026-10-16 (交易所事件表_v1_0.md §0). Names marked 原 in the
## spec are this game's own.
##
## A market is one faction's book for one category of goods ("rhine:originium").
## Its quote in the faction's currency is base price × preference × index ×
## pressure, with the spread on top (§4). Gear can only be sold (用户: 不卖装备).

## Goods categories the markets trade in.
const CATEGORIES := {
	"weapon": "武器", "armor": "防具", "trinket": "饰品",
	"elite": "养成材料", "originium": "源石类", "medical": "医疗物资",
	"build": "建材", "electronic": "电子", "fuel": "燃料",
	"cold": "寒地物资", "contraband": "违禁品", "crop": "作物",
}

## currency: "lmd" 龙门币 / "gold" 赤金 (its 赤金账户) / a Currencies id held in
## its foreign account (莱茵生命: 哥伦比亚金券, 地区货币策划案 §1.5). active: "day" 08–20,
## "night" 20–08, "all". spread: full bid/ask gap in the active hours. depth:
## the market's size against selling pressure. noise: volatility multiplier.
## prefs: category -> preference (absent = not traded). sells: material ids on
## its shelf. field_only: only traded at its posts in the field or by 企鹅物流.
const FACTIONS := {
	"lungmen": {"name": "龙门商会", "region": "龙门", "currency": "lmd", "active": "day", "spread": 0.03, "depth": 1.0, "noise": 1.0,
		"prefs": {"armor": 1.25, "medical": 1.2, "crop": 0.9, "build": 1.1, "electronic": 1.0, "fuel": 1.0, "weapon": 0.9, "trinket": 0.9, "elite": 0.9},
		"sells": ["螺栓", "金属板", "胶带", "电线", "灯泡", "蓄电池", "医用耗材包", "代糖", "糖", "玄纹墨", "近卫局通行证"]},
	"rat": {"name": "鼠王的下城区", "region": "龙门", "currency": "lmd", "active": "night", "spread": 0.10, "depth": 0.5, "noise": 1.5, "black": true,
		"prefs": {"contraband": 1.6, "weapon": 1.2, "crop": 0.95, "armor": 0.95, "trinket": 1.0, "elite": 0.95, "electronic": 1.0, "medical": 1.05, "originium": 1.1},
		"sells": ["装置", "全新装置", "研磨石", "化合切削液", "电路板", "继电器", "下城区耳目", "下城区黑市名录"]},
	"rhine": {"name": "莱茵生命", "region": "哥伦比亚", "currency": "col", "active": "all", "spread": 0.04, "depth": 0.8, "noise": 1.0,
		"prefs": {"originium": 1.5, "medical": 1.2, "crop": 0.9, "elite": 1.25, "electronic": 1.15, "cold": 1.3, "trinket": 0.9},
		"sells": ["全新装置", "凝胶", "晶体元件", "糖", "聚酸酯", "闪耀作物种子", "闪耀作物·变种种子", "莱茵实验抑制剂"]},
	"karlan": {"name": "喀兰贸易", "region": "谢拉格", "currency": "gold", "active": "all", "spread": 0.03, "depth": 1.0, "noise": 1.0,
		"prefs": {"trinket": 1.3, "weapon": 1.1, "armor": 1.05, "cold": 1.4, "build": 0.9, "fuel": 1.05},
		"sells": ["帆布", "固体燃料", "密封泡沫", "碳素", "高能燃料", "雪山向导绳"]},
	"ursus": {"name": "乌萨斯西北矿场", "region": "乌萨斯", "currency": "gold", "active": "day", "spread": 0.05, "depth": 0.7, "noise": 1.0,
		"prefs": {"originium": 1.3, "electronic": 1.2, "weapon": 1.15, "fuel": 1.1, "build": 1.0, "elite": 1.0},
		"sells": ["源岩", "固源岩", "异铁", "异铁碎片", "燃料罐", "高纯源岩助熔剂", "矿场勘探图"]},
	"reunion": {"name": "整合运动残党", "region": "乌萨斯", "currency": "gold", "active": "night", "spread": 0.10, "depth": 0.4, "noise": 1.5, "black": true, "field_only": true,
		"prefs": {"medical": 1.5, "originium": 1.2, "weapon": 1.2, "fuel": 1.2, "contraband": 1.3},
		"sells": ["源岩", "固源岩", "固源岩组", "残党向导", "残党暗号"]},
	"sami": {"name": "萨米林地部族", "region": "萨米", "currency": "gold", "active": "day", "spread": 0.08, "depth": 0.3, "noise": 1.0, "barter": true, "field_only": true,
		"prefs": {"fuel": 1.4, "medical": 1.3, "build": 1.2},
		"sells": ["林地草药", "鞣制兽皮", "萨米冰原苔", "冰原熏肉"]},
	"kazimierz": {"name": "卡西米尔商业联合会", "region": "卡西米尔", "currency": "gold", "active": "all", "spread": 0.03, "depth": 1.5, "noise": 1.0, "fee_extra": 0.01,
		"prefs": {"trinket": 1.35, "weapon": 1.2, "armor": 1.15, "build": 1.2, "electronic": 1.0},
		"sells": ["螺栓", "螺母", "钉子", "电源线", "骑士工坊专利授权", "商业联合会担保函"]},
	"penguin": {"name": "企鹅物流", "region": "龙门", "currency": "lmd", "active": "all", "spread": 0.0, "depth": 1.0, "noise": 0.0, "transport": true,
		"prefs": {}, "sells": []},
}
const ORDER: Array[String] = ["lungmen", "rat", "rhine", "karlan", "ursus", "reunion", "sami", "kazimierz", "penguin"]
## Selling contraband to one side costs relation with the other (§3).
const RIVALS := {"rat": ["lungmen"], "lungmen": ["rat"], "reunion": ["ursus", "lungmen"], "ursus": ["reunion"]}
## The relation each faction settles back to (沙盘航行策划案 §1.1, 用户 2026-10-19:
## 按各地态度不同): above it, a daily correction pulls the relation down.
## 谢拉格 and 萨米 are Rhodes' old friends; 乌萨斯, 整合运动 and 卡西米尔 keep it at arm's length.
const RELATION_EXPECTED := {
	"karlan": 1500, "sami": 1500,
	"lungmen": 1000, "rat": 1000, "rhine": 1000, "penguin": 1000,
	"ursus": 500, "reunion": 500, "kazimierz": 500,
}
## Who issues 差价合约 (§9.1).
const CFD_ISSUERS := ["karlan", "kazimierz"]
## Field posts by region (§12): who can be met where.
const POSTS := {"city": ["rat"], "mine": ["reunion", "ursus"], "snow": ["sami"]}
## The LMD/赤金 rate's market id; the other currencies' books are in Currencies.
const FX := "fx"

static func info(id: String) -> Dictionary:
	return FACTIONS.get(id, {})

static func name_of(id: String) -> String:
	var cur := Currencies.of_book(id)
	if not cur.is_empty(): return "%s / 赤金" % Currencies.name_of(cur)
	if Currencies.is_cross(id): return "%s / 龙门币" % Currencies.name_of(Currencies.cross_cur(id))
	return str(FACTIONS.get(id, {}).get("name", id))

static func currency(id: String) -> String:
	return str(FACTIONS.get(id, {}).get("currency", "lmd"))

static func trading() -> Array[String]:
	var out: Array[String] = []
	for id in ORDER:
		if not FACTIONS[id].get("transport", false): out.append(id)
	return out

## Every market id: "faction:category" for each traded category, then the
## currency books ("fx" first).
static func markets() -> Array[String]:
	var out: Array[String] = []
	# 交易包报价与实物合约谈判修订案 v0.2 §8.1 (各势力收所有包和包的合约):
	# every trading faction has a book on every pack's category.
	for id in trading():
		for category in FACTIONS[id].prefs:
			out.append("%s:%s" % [id, category])
		for category in line_ids():
			if not FACTIONS[id].prefs.has(category): out.append("%s:%s" % [id, category])
	out.append_array(Currencies.books())
	return out

## 统一行情修订案 v0.3: the pack lines, one a category some faction trades,
## in the packs' order.
static var _line_ids: Array[String] = []

static func line_ids() -> Array[String]:
	if not _line_ids.is_empty(): return _line_ids
	var out: Array[String] = []
	for pack in Packs.ORDER:
		var cat := Packs.category_of(pack)
		if cat.is_empty() or out.has(cat): continue
		for id in trading():
			if FACTIONS[id].prefs.has(cat):
				out.append(cat)
				break
	_line_ids = out
	return out

static func is_line(market: String) -> bool:
	return CATEGORIES.has(market)

static func split(market: String) -> Array:
	if Currencies.is_fx(market): return [market, ""]
	var parts := market.split(":")
	return [parts[0], parts[1] if parts.size() > 1 else ""]

## "建材包 @ 龙门商会": a book trades its category's pack (交易包修订案 §6).
static func market_name(market: String) -> String:
	if Currencies.is_money(market): return name_of(market)
	if market.begins_with("comp:"): return "%s综合指数" % name_of(market.substr(5))
	if market.begins_with("reg:"): return "%s指数" % RegionCatalog.index_name(market.substr(4))
	if is_line(market):
		var p := Packs.pack_for(market)
		return p if not p.is_empty() else str(CATEGORIES[market])
	var parts := split(market)
	var pack := Packs.pack_for(parts[1])
	return "%s @ %s" % [pack if not pack.is_empty() else CATEGORIES.get(parts[1], parts[1]), name_of(parts[0])]

## The packs `faction` sells at the exchange (交易包修订案 §6): one per category
## of its plain shelf, and every pack it buys (用户 2026-11-25).
static func packs_sold(faction: String) -> Array[String]:
	# 用户 2026-11-25: every pack can be bought on the spot — a faction sells
	# each pack it buys, and the packs of what is on its shelf; buying low and
	# selling high is allowed.
	# 交易包报价与实物合约谈判修订案 v0.2 §8.1: every pack, at every trading
	# faction (企鹅物流 carries, it does not trade).
	var out: Array[String] = []
	if info(faction).get("transport", false): return out
	for pack in Packs.ORDER:
		if not Packs.category_of(pack).is_empty(): out.append(pack)
	return out

## The packs `faction` writes forwards on: what it buys and what it sells.
static func packs_traded(faction: String) -> Array[String]:
	return packs_sold(faction)

static func preference(faction: String, category: String) -> float:
	return float(FACTIONS.get(faction, {}).get("prefs", {}).get(category, 0.0))

## The market category of an item, "" when no market takes it (potions, 赤金,
## Rhodes standard gear, cases).
static func category_of(item: Item) -> String:
	# Rhodes standard gear is issued, not owned (制式保底修订): no market takes it.
	if item == null or item.is_potion() or GearCatalog.bound(item): return ""
	match item.effect:
		"raw_ore", "sealed_ore": return "contraband"
		"frozen_relic": return "cold"
	match Item.group_of(item.category):
		Item.Category.WEAPON: return "weapon"
		Item.Category.ARMOR: return "armor"
		Item.Category.TRINKET: return "trinket"
		# No book trades them: 可露希尔 buys at their value (整理箱与收藏品策划案 v0.2 §3.3).
		Item.Category.COLLECTIBLE: return "collectible"
		Item.Category.CASE: return ""
	return material_category(item.material_id)

const ORIGINIUM := ["源岩", "固源岩", "固源岩组", "提纯源岩", "源石碎片"]
const MEDICAL := ["代糖", "糖", "糖组", "糖聚块", "医用耗材包", "林地草药"]
const ELECTRONIC_PRTS := ["破损装置", "装置", "全新装置", "改量装置", "晶体元件"]

static func material_category(id: String) -> String:
	if id.is_empty() or id == Economy.GOLD_ID: return ""
	if not MaterialCatalog.MATERIALS.has(id): return ""
	if id in ORIGINIUM: return "originium"
	if id in MEDICAL: return "medical"
	if id in ELECTRONIC_PRTS: return "electronic"
	var data: Dictionary = MaterialCatalog.MATERIALS[id]
	if str(data.get("source", "")) == "pack": return Packs.category_of(id)
	if str(data.get("source", "")) == "trade": return Packs.category_of(str(Packs.LEGACY.get(id, "")))
	# 势力特供 are not traded back. Crops have their own 作物包, priced so it pays
	# no more than delivery (用户 2026-10-23); 补给 go with the medical goods.
	if str(data.get("source", "")) == "special": return ""
	if str(data.get("source", "")) == "farm": return "crop"
	if str(data.get("source", "")) == "meal": return "medical"
	match str(data.get("group", "")):
		"电子", "能源": return "electronic"
		"燃料": return "fuel"
		"医疗": return "medical"
		"建材", "日用", "工具": return "cold" if id in ["帆布", "鞣制兽皮"] else "build"
	if id == "鞣制兽皮": return "cold"
	return "build" if str(data.get("kind", "")) == "base" else "elite"

## Factions that take this category, in ORDER.
static func buyers(category: String, include_field_only: bool = true) -> Array[String]:
	var out: Array[String] = []
	for id in trading():
		if preference(id, category) <= 0.0: continue
		if not include_field_only and FACTIONS[id].get("field_only", false): continue
		out.append(id)
	return out

## Whether the faction is in its active hours at local hour `hour` (0–23).
static func active_at(faction: String, hour: int) -> bool:
	match str(FACTIONS.get(faction, {}).get("active", "all")):
		"day": return hour >= 8 and hour < 20
		"night": return hour >= 20 or hour < 8
	return true

## Hours (local) where the active window opens or closes: ±30 min busy.
static func switch_hours(faction: String) -> Array[int]:
	match str(FACTIONS.get(faction, {}).get("active", "all")):
		"day", "night": return [8, 20]
	return []
