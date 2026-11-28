class_name FirmCatalog
extends RefCounted

## 罗德岛运营与资产管理策划案 v0.12 §3.2.1: the fifteen listed firms, checked
## against the official CN text (handbook_info_table, act13side). Only named
## firms list; the factions do not (企鹅物流 is both). Production numbers are
## mine (§3.8.4, 待校准): revenue a day in 龙门币 at full use, the share of it
## spent on inputs, overheads, R&D, depreciation of capital, payout.

## in / out: category -> share of the input bill / of the output sold onto
## the books. service: what drives a firm that sells no goods.
## dividend: "cash" (its currency), "none", "gold" (实物赤金), or a material family.
## tone: §3.2 growth class at the start (cycle, slow, stable, fast).
const FIRMS := {
	"blacksteel": {"tier": "resident", "name": "黑钢国际", "region": "哥伦比亚", "cur": "col", "industry": "私人安保、防务承包",
		"in": {"weapon": 0.4, "armor": 0.4, "medical": 0.2}, "out": {}, "service": "defense", "dividend": "cash", "tone": "stable",
		"revenue": 120000.0, "input": 0.35, "sga": 0.18, "rd": 0.05, "capital": 2500000.0, "payout": 0.35, "shares": 1000000.0},
	"raythean": {"tier": "resident", "name": "雷神工业", "region": "哥伦比亚", "cur": "col", "industry": "军工、作业机器人",
		"in": {"build": 0.5, "electronic": 0.5}, "out": {"weapon": 0.6, "electronic": 0.4}, "dividend": "cash", "tone": "fast",
		"revenue": 160000.0, "input": 0.4, "sga": 0.12, "rd": 0.18, "capital": 3200000.0, "payout": 0.15, "shares": 1200000.0},
	"volvotech": {"tier": "resident", "name": "沃尔沃特科钦斯基", "region": "哥伦比亚", "cur": "col", "industry": "电控设备",
		"in": {"electronic": 0.6, "build": 0.4}, "out": {"electronic": 1.0}, "dividend": "material:装置", "tone": "stable",  # i18n: skip
		"revenue": 90000.0, "input": 0.45, "sga": 0.14, "rd": 0.08, "capital": 1800000.0, "payout": 0.3, "shares": 800000.0},
	"brian": {"tier": "small", "name": "布莱恩创生科技", "region": "哥伦比亚", "cur": "col", "industry": "源石工程研究",
		"in": {"originium": 1.0}, "out": {"elite": 0.6, "electronic": 0.4}, "dividend": "none", "tone": "fast", "volatile": true,
		"revenue": 70000.0, "input": 0.3, "sga": 0.15, "rd": 0.3, "capital": 1400000.0, "payout": 0.0, "shares": 600000.0},
	"mieszko": {"tier": "resident", "name": "梅什科工业", "region": "卡西米尔", "cur": "kaz", "industry": "重工、移动城市地块、建材",
		"in": {"build": 0.6, "fuel": 0.4}, "out": {"build": 1.0}, "dividend": "material:建材", "tone": "slow",  # i18n: skip
		"revenue": 140000.0, "input": 0.5, "sga": 0.1, "rd": 0.03, "capital": 4000000.0, "payout": 0.4, "shares": 1500000.0, "depreciation": 0.0012},
	"sunherb": {"tier": "resident", "name": "太阳草制药集团", "region": "卡西米尔", "cur": "kaz", "industry": "制药",
		"in": {"crop": 0.5, "medical": 0.5}, "out": {"medical": 1.0}, "dividend": "material:医疗", "tone": "stable",  # i18n: skip
		"revenue": 100000.0, "input": 0.35, "sga": 0.16, "rd": 0.12, "capital": 2000000.0, "payout": 0.3, "shares": 900000.0},
	"rose": {"tier": "small", "name": "玫瑰报业联合集团", "region": "卡西米尔", "cur": "kaz", "industry": "报业、传媒",
		"in": {}, "out": {}, "service": "news", "dividend": "cash", "tone": "slow",
		"revenue": 50000.0, "input": 0.1, "sga": 0.35, "rd": 0.02, "capital": 700000.0, "payout": 0.45, "shares": 500000.0},
	"swire": {"tier": "resident", "name": "施怀雅集团", "region": "龙门", "cur": "lmd", "industry": "地产、综合财团",
		"in": {"build": 1.0}, "out": {}, "service": "rent", "dividend": "cash", "tone": "slow",
		"revenue": 180000.0, "input": 0.2, "sga": 0.12, "rd": 0.01, "capital": 6000000.0, "payout": 0.6, "shares": 2000000.0},
	"penguin": {"tier": "resident", "name": "企鹅物流", "region": "龙门", "cur": "lmd", "industry": "物流、代运",
		"in": {"fuel": 1.0}, "out": {}, "service": "freight_penguin", "dividend": "cash", "tone": "stable",
		"revenue": 80000.0, "input": 0.3, "sga": 0.2, "rd": 0.02, "capital": 1200000.0, "payout": 0.3, "shares": 700000.0},
	"fengchi": {"tier": "small", "name": "峯驰物流", "region": "龙门", "cur": "lmd", "industry": "物流",
		"in": {"fuel": 1.0}, "out": {}, "service": "freight", "dividend": "cash", "tone": "stable",
		"revenue": 70000.0, "input": 0.32, "sga": 0.18, "rd": 0.01, "capital": 1100000.0, "payout": 0.3, "shares": 650000.0},
	"saluzzo": {"tier": "small", "name": "萨卢佐酒业", "region": "叙拉古", "cur": "sir", "industry": "酒业",
		"in": {"crop": 1.0}, "out": {}, "service": "liquor", "dividend": "cash", "tone": "stable",
		"revenue": 60000.0, "input": 0.3, "sga": 0.2, "rd": 0.01, "capital": 900000.0, "payout": 0.4, "shares": 500000.0},
	"venezia": {"tier": "resident", "name": "威尼斯载具公司", "region": "叙拉古", "cur": "sir", "industry": "载具制造",
		"in": {"build": 0.4, "fuel": 0.3, "electronic": 0.3}, "out": {}, "service": "vehicles", "dividend": "cash", "tone": "cycle",
		"revenue": 110000.0, "input": 0.5, "sga": 0.12, "rd": 0.06, "capital": 2600000.0, "payout": 0.25, "shares": 1000000.0},
	"longitudinal": {"tier": "resident", "name": "纵贯红土公司", "region": "雷姆必拓", "cur": "gold", "industry": "远程通讯",
		"in": {"electronic": 1.0}, "out": {}, "service": "telecom", "dividend": "cash", "tone": "stable",
		"revenue": 75000.0, "input": 0.25, "sga": 0.18, "rd": 0.08, "capital": 1600000.0, "payout": 0.35, "shares": 600000.0},
	"sunvalley": {"tier": "resident", "name": "太阳谷工业", "region": "雷姆必拓", "cur": "gold", "industry": "采矿",
		"in": {"fuel": 1.0}, "out": {"originium": 0.6, "build": 0.4}, "dividend": "gold", "tone": "cycle",
		"revenue": 130000.0, "input": 0.4, "sga": 0.1, "rd": 0.02, "capital": 3500000.0, "payout": 0.35, "shares": 1100000.0, "depreciation": 0.001},
	"fastrun": {"tier": "small", "name": "跑得快运输公司", "region": "雷姆必拓", "cur": "gold", "industry": "运输",
		"in": {"fuel": 1.0}, "out": {}, "service": "freight", "dividend": "cash", "tone": "slow",
		"revenue": 50000.0, "input": 0.35, "sga": 0.2, "rd": 0.01, "capital": 800000.0, "payout": 0.35, "shares": 450000.0},
	# 势力与企业经济模型策划案 v0.2 §3.3: the small firms, all named in the game's
	# own text (ArknightsGameData zh_CN), private until they list (§3.4). Sizes
	# are 0.4 of the first draft (2026-11-26: the thin 寒地物资 line doubled).
	"fenglian": {"name": "峯联贸易", "region": "龙门", "cur": "lmd", "industry": "跨国贸易", "tier": "small",
		"in": {"build": 0.3, "electronic": 0.3, "medical": 0.4}, "out": {}, "service": "trade", "dividend": "cash", "tone": "stable",
		"revenue": 12000.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 240000.0, "payout": 0.3, "shares": 72000.0},
	"lishi": {"name": "鲤氏侦探事务所", "region": "龙门", "cur": "lmd", "industry": "侦探、情报", "tier": "small",
		"in": {}, "out": {}, "service": "detective", "dividend": "cash", "tone": "slow",
		"revenue": 1600.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 32000.0, "payout": 0.3, "shares": 9600.0},
	"xingyu": {"name": "行裕物流", "region": "龙门", "cur": "lmd", "industry": "物流、押镖", "tier": "small",
		"in": {"fuel": 1.0}, "out": {}, "service": "freight", "dividend": "cash", "tone": "stable",
		"revenue": 6000.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 120000.0, "payout": 0.3, "shares": 36000.0},
	"tashan": {"name": "塔山生物科技", "region": "哥伦比亚", "cur": "col", "industry": "生物科技、制药", "tier": "small",
		"in": {"originium": 0.5, "electronic": 0.5}, "out": {"medical": 1.0}, "dividend": "cash", "tone": "fast",
		"revenue": 14000.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 280000.0, "payout": 0.3, "shares": 84000.0},
	"sandbrella": {"name": "沙滩伞制药", "region": "哥伦比亚", "cur": "col", "industry": "制药", "tier": "small",
		"in": {"crop": 0.6, "medical": 0.4}, "out": {"medical": 1.0}, "dividend": "cash", "tone": "stable",
		"revenue": 8000.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 160000.0, "payout": 0.3, "shares": 48000.0},
	"trayton": {"name": "特莱顿化工", "region": "哥伦比亚", "cur": "col", "industry": "化工", "tier": "small",
		"in": {"fuel": 1.0}, "out": {"originium": 0.5, "build": 0.5}, "dividend": "cash", "tone": "cycle",
		"revenue": 10000.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 200000.0, "payout": 0.3, "shares": 60000.0},
	"simon": {"name": "西蒙公司", "region": "哥伦比亚", "cur": "col", "industry": "物流转建材", "tier": "small",
		"in": {"fuel": 1.0}, "out": {"build": 1.0}, "dividend": "cash", "tone": "slow",
		"revenue": 4800.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 96000.0, "payout": 0.3, "shares": 28800.0},
	"hyde": {"name": "海德兄弟", "region": "哥伦比亚", "cur": "col", "industry": "建材", "tier": "small",
		"in": {"fuel": 1.0}, "out": {"build": 1.0}, "dividend": "cash", "tone": "cycle",
		"revenue": 7200.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 144000.0, "payout": 0.3, "shares": 43200.0},
	"excellence": {"name": "卓越影业", "region": "哥伦比亚", "cur": "col", "industry": "电影", "tier": "small",
		"in": {"electronic": 1.0}, "out": {}, "service": "film", "dividend": "cash", "tone": "fast",
		"revenue": 6000.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 120000.0, "payout": 0.3, "shares": 36000.0},
	"johnma": {"name": "约翰老妈", "region": "哥伦比亚", "cur": "col", "industry": "甜甜圈连锁", "tier": "small",
		"in": {"crop": 1.0}, "out": {}, "service": "food", "dividend": "cash", "tone": "stable",
		"revenue": 5600.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 112000.0, "payout": 0.3, "shares": 33600.0},
	"uniondonut": {"name": "联合甜甜圈集团", "region": "哥伦比亚", "cur": "col", "industry": "食品连锁", "tier": "small",
		"in": {"crop": 1.0}, "out": {}, "service": "food", "dividend": "cash", "tone": "slow",
		"revenue": 4000.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 80000.0, "payout": 0.3, "shares": 24000.0},
	"bluebox": {"name": "蓝盒子公司", "region": "哥伦比亚", "cur": "col", "industry": "电子游戏", "tier": "small",
		"in": {"electronic": 1.0}, "out": {}, "service": "games", "dividend": "cash", "tone": "fast",
		"revenue": 3200.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 64000.0, "payout": 0.3, "shares": 19200.0},
	"westin": {"name": "威斯丁安保公司", "region": "哥伦比亚", "cur": "col", "industry": "安保", "tier": "small",
		"in": {"weapon": 0.5, "armor": 0.5}, "out": {}, "service": "defense", "dividend": "cash", "tone": "stable",
		"revenue": 4000.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 80000.0, "payout": 0.3, "shares": 24000.0},
	"gael": {"name": "盖尔工业", "region": "卡西米尔", "cur": "kaz", "industry": "城建承包", "tier": "small",
		"in": {"fuel": 1.0}, "out": {"build": 1.0}, "dividend": "cash", "tone": "cycle",
		"revenue": 8800.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 176000.0, "payout": 0.3, "shares": 52800.0},
	"vistulan": {"name": "维斯图兰公司", "region": "卡西米尔", "cur": "kaz", "industry": "建材", "tier": "small",
		"in": {"fuel": 1.0}, "out": {"build": 1.0}, "dividend": "cash", "tone": "slow",
		"revenue": 3600.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 72000.0, "payout": 0.3, "shares": 21600.0},
	"howling": {"name": "呼啸守卫公司", "region": "卡西米尔", "cur": "kaz", "industry": "骑士护甲", "tier": "small",
		"in": {"build": 1.0}, "out": {"armor": 1.0}, "dividend": "cash", "tone": "stable",
		"revenue": 5600.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 112000.0, "payout": 0.3, "shares": 33600.0},
	"swoma": {"name": "斯沃玛食品公司", "region": "卡西米尔", "cur": "kaz", "industry": "食品", "tier": "small",
		"in": {"fuel": 1.0}, "out": {"crop": 1.0}, "dividend": "cash", "tone": "stable",
		"revenue": 4800.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 96000.0, "payout": 0.3, "shares": 28800.0},
	"goldplain": {"name": "黄金平原酒业", "region": "卡西米尔", "cur": "kaz", "industry": "酒业", "tier": "small",
		"in": {"crop": 1.0}, "out": {}, "service": "liquor", "dividend": "cash", "tone": "stable",
		"revenue": 6400.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 128000.0, "payout": 0.3, "shares": 38400.0},
	"slanthouse": {"name": "斜屋百货", "region": "卡西米尔", "cur": "kaz", "industry": "百货零售", "tier": "small",
		"in": {"medical": 0.3, "cold": 0.3, "build": 0.4}, "out": {}, "service": "retail", "dividend": "cash", "tone": "slow",
		"revenue": 4000.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 80000.0, "payout": 0.3, "shares": 24000.0},
	"goldbrown": {"name": "金棕银行", "region": "卡西米尔", "cur": "kaz", "industry": "银行", "tier": "small",
		"in": {}, "out": {}, "service": "bank", "dividend": "cash", "tone": "slow",
		"revenue": 4800.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 96000.0, "payout": 0.3, "shares": 28800.0},
	"verdi": {"name": "维尔蒂酒庄", "region": "叙拉古", "cur": "sir", "industry": "葡萄酒", "tier": "small",
		"in": {"crop": 1.0}, "out": {}, "service": "liquor", "dividend": "cash", "tone": "stable",
		"revenue": 3600.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 72000.0, "payout": 0.3, "shares": 21600.0},
	"aldo": {"name": "阿尔多金厅大酒店", "region": "叙拉古", "cur": "sir", "industry": "酒店", "tier": "small",
		"in": {"crop": 1.0}, "out": {}, "service": "hotel", "dividend": "cash", "tone": "slow",
		"revenue": 3200.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 64000.0, "payout": 0.3, "shares": 19200.0},
	"boris": {"name": "鲍里斯集团", "region": "乌萨斯", "cur": "urs", "industry": "矿业、工业", "tier": "small",
		"in": {"fuel": 0.6, "crop": 0.4}, "out": {"originium": 0.6, "build": 0.4}, "dividend": "cash", "tone": "cycle",
		"revenue": 16000.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 320000.0, "payout": 0.3, "shares": 96000.0},
	"courier": {"name": "讯使物流", "region": "谢拉格", "cur": "kje", "industry": "物流", "tier": "small",
		"in": {"fuel": 1.0}, "out": {}, "service": "freight", "dividend": "cash", "tone": "stable",
		"revenue": 2400.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 48000.0, "payout": 0.3, "shares": 14400.0},
	"tuofeng": {"name": "驮峰酒店", "region": "谢拉格", "cur": "kje", "industry": "酒店", "tier": "small",
		"in": {"cold": 1.0}, "out": {}, "service": "hotel", "dividend": "cash", "tone": "slow",
		"revenue": 2400.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 48000.0, "payout": 0.3, "shares": 14400.0},
	"firewhistle": {"name": "火哨安保公司", "region": "雷姆必拓", "cur": "gold", "industry": "私人安保", "tier": "small",
		"in": {"weapon": 0.5, "armor": 0.5}, "out": {}, "service": "defense", "dividend": "cash", "tone": "stable",
		"revenue": 3200.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 64000.0, "payout": 0.3, "shares": 19200.0},
	"mills": {"name": "米尔斯工业", "region": "维多利亚", "cur": "vic", "industry": "工业制造", "tier": "small",
		"in": {"fuel": 1.0}, "out": {"build": 0.5, "electronic": 0.5}, "dividend": "cash", "tone": "cycle",
		"revenue": 10000.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 200000.0, "payout": 0.3, "shares": 60000.0},
	"bolton": {"name": "博尔顿化工", "region": "维多利亚", "cur": "vic", "industry": "源石加工", "tier": "small",
		"in": {"fuel": 1.0}, "out": {"originium": 1.0}, "dividend": "cash", "tone": "cycle",
		"revenue": 7200.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 144000.0, "payout": 0.3, "shares": 43200.0},
	"coppola": {"name": "科波拉食品厂", "region": "维多利亚", "cur": "vic", "industry": "食品", "tier": "small",
		"in": {"fuel": 1.0}, "out": {"crop": 1.0}, "dividend": "cash", "tone": "stable",
		"revenue": 4000.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 80000.0, "payout": 0.3, "shares": 24000.0},
	"southwark": {"name": "南华克货运", "region": "维多利亚", "cur": "vic", "industry": "货运", "tier": "small",
		"in": {"fuel": 1.0}, "out": {}, "service": "freight", "dividend": "cash", "tone": "stable",
		"revenue": 3600.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 72000.0, "payout": 0.3, "shares": 21600.0},
	"barron": {"name": "巴伦工厂", "region": "维多利亚", "cur": "vic", "industry": "制造", "tier": "small",
		"in": {"fuel": 1.0}, "out": {"build": 1.0}, "dividend": "cash", "tone": "slow",
		"revenue": 4800.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 96000.0, "payout": 0.3, "shares": 28800.0},
	"sunsetst": {"name": "日落街酒店", "region": "维多利亚", "cur": "vic", "industry": "酒店", "tier": "small",
		"in": {"crop": 1.0}, "out": {}, "service": "hotel", "dividend": "cash", "tone": "slow",
		"revenue": 2800.0, "input": 0.35, "sga": 0.15, "rd": 0.03, "capital": 56000.0, "payout": 0.3, "shares": 16800.0},
}
## v0.2 §3.2 (用户 2026-11-25): ten residents, never delisted.
const RESIDENTS: Array[String] = ["swire", "raythean", "mieszko", "sunvalley", "blacksteel", "venezia", "sunherb", "volvotech", "penguin", "longitudinal"]
## The five demoted to small firms, listed at the start (Q17).
const DEMOTED: Array[String] = ["brian", "fengchi", "saluzzo", "rose", "fastrun"]
## Every firm the market runs: residents, then the small ones.
const ORDER: Array[String] = ["swire", "raythean", "mieszko", "sunvalley", "blacksteel", "venezia", "sunherb", "volvotech", "penguin", "longitudinal",
	"brian", "fengchi", "saluzzo", "rose", "fastrun",
	"fenglian", "lishi", "xingyu", "tashan", "sandbrella", "trayton", "simon", "hyde", "excellence", "johnma", "uniondonut", "bluebox", "westin", "gael", "vistulan", "howling", "swoma", "goldplain", "slanthouse", "goldbrown", "verdi", "aldo", "boris", "courier", "tuofeng", "firewhistle", "mills", "bolton", "coppola", "southwark", "barron", "sunsetst"]
## v0.2 §3.4: at most this many small firms listed at once.
const SMALL_LISTED_MAX := 10

static func is_resident(id: String) -> bool:
	return str(FIRMS.get(id, {}).get("tier", "")) == "resident"
const TONE_NAMES := {"cycle": "周期反转", "slow": "慢增长", "stable": "稳健", "fast": "快增长"}
## A firm's starting price: about 15× a year's starting earnings a share.
const START_PE := 15.0
## A firm's year, for P/E, yields and returns on capital: 8 reported quarters of
## QUARTER_DAYS (calibrated 2026-11-14). With 365 a share earned 0.003% a day,
## far under a deposit (§3.5 wants dividends at 0.03–0.10% a day); with 56 a
## share at a P/E of 15 earns about 0.12% a day, about what credit costs.
const YEAR_DAYS := 56.0
const DEPRECIATION := 0.0006

## A firm at the world's scale (MarketState.WORLD_SCALE): revenue, capital and
## shares together, so a share costs what it did.
static var _scaled := {}

static func info(id: String) -> Dictionary:
	if _scaled.has(id): return _scaled[id]
	var d: Dictionary = (FIRMS.get(id, {}) as Dictionary).duplicate(true)
	for key in ["revenue", "capital", "shares"]:
		if d.has(key): d[key] = float(d[key]) * MarketState.WORLD_SCALE
	_scaled[id] = d
	return d

static func name_of(id: String) -> String:
	return str(FIRMS.get(id, {}).get("name", id))

static func currency(id: String) -> String:
	return str(FIRMS.get(id, {}).get("cur", "lmd"))

## The material a firm pays dividends in, by family (§3.3).
const DIVIDEND_MATERIALS := {"装置": "装置", "建材": "螺栓", "医疗": "医用耗材包"}  # i18n: skip
