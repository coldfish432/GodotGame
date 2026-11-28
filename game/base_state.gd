class_name BaseState
extends RefCounted

## Where every item at the base is, and the rules for moving it
## (基地玩法策划案_v1_0.md §3.1, 仓库修订 用户 2026-10-23): the warehouse
## (`shelf`, was GameManager.stash) is one SHELF_COLUMNS-wide grid for every
## kind of item, each item taking its own shape (仓库形状修订案 v1.0); a
## material stack holds up to its limit × stack_mult().
## What comes home stays in the bags until it is put away (at settlement's
## 仓库 page or the 仓管台); what the base itself brings back (insured gear,
## the workshop, a parcel) goes in where it fits, else into the PRTS mail.
## No crates, staging or carrying.
##
## The deployed operator's gear, the pack and the safe bag belong to
## GameManager and the player; only the other operators' sets (gear_sets) are
## kept here. Every move checks first and changes nothing when it fails, so a
## refused move never loses or duplicates an item.

var shelf: Array[Item] = []
## Category -> racks drawn in the warehouse room (by 仓储部 level, _show_racks).
var racks := {}
## Facility id -> level (BaseCatalog.FACILITIES). Levels unlock convenience and
## capacity only, never combat strength.
var facilities := {}
## Facilities connected to the 基建总控台 (upgraded from there as well as on site).
var connected: Array[String] = []
## 合同板 (合同板修订案_v0_1.md): the departments' cards and what she has taken.
var board := ContractBoard.new()
## Medical (§4). An injury belongs to the operator who fell and stays on her
## until it is treated (博士主角叙事修订案 §5, 用户 2026-10-15); contamination
## does not leave the field (用户 2026-10-15: 污染不带出局外). id -> the tier
## of the floor she fell on (true in saves from before tiers: tier 1).
var injuries := {}
## Whether the operator who deploys next is injured.
var injured: bool:
	get: return injuries.has(operator)
	set(value):
		if value: injuries[operator] = maxi(1, int(injuries.get(operator, 1)))
		else: injuries.erase(operator)
## Free 标准急救剂 still to be issued for the next contract (药剂进背包). They go
## into the pack at departure; reset after every settlement.
var free_potions := BaseCatalog.FREE_POTIONS
## 可露希尔特供 left this window, and when she restocks (unix seconds;
## 用户 2026-10-21: 每日不限量，单位时间限量，需要时间补货).
var closure_stock := {}
var closure_restock_at := 0
## What the medical report adds to the item list: whether this settlement
## left an injury. Unread until she opens it.
var medical_report := {}
var report_unread := false
## Saves from before 仓库修订 bought a drone; it only lifts their 仓储部 level now.
var drone := false
## The 仓管台 always browses the whole warehouse (仓库修订: no console to buy).
var console := true
## Contract offers at the dispatch desk, region -> [contract] (局内节奏与目标策划案 §6 B1).
## Expansion levels into BaseCatalog.PACK_PAGES / SAFE_SIZES.
var pack_level := 0
var safe_level := 0
## A free order reroll (仓库修订 took 仓储部 Lv4's away; nothing grants one now).
var reroll_available := false
## Bad-luck protection for drops (掉落物策划案 §5.2), kept across contracts.
var loot_pity := {"rare_gear": 0.0, "rare_material": 0.0}
## 定向重铸's failures in a row (GameManager.directed_chance).
var directed_fails := 0
## Region bosses fallen at each tier, "region:tier" -> true (Boss与守卫者策划案 §10).
var boss_falls := {}
## "<region>:<tier>" a boss was first met at: its full intro played (BossShow).
var boss_intro_seen := {}
## Insured items lost on a death, waiting to come back (保全系统修订案 §3):
## {"item": Item, "due": unix seconds}. tick_insurance hands each one to
## receive() once its time has come (2–4 real hours, 保全系统修订).
var insurance_queue: Array[Dictionary] = []
## Camps reached (撤离与营地修订案 §3), per region: the deepest one unlocked (0 none).
## Any unlocked camp is a start point for that region.
var camps := {}
## Where Rhodes Island is on Terra (TerraMap place): it sails to whichever
## region a contract is run in, and the sand table shows it there.
var ship_at := TerraMap.START
## The camp upgrade, bought once for every region.
var camp_upgraded := false
## The first time she ever reaches floor 5 it has a random extraction for sure
## (用户 2026-10-22: 第一次下图 5 层必定有一个随机撤离点); set once that is given.
var first_extract_given := false
## She has extracted at least once (GameManager.first_run_lock).
var extracted_once := false
## 主线引导 (Story.fresh()).
var story := Story.fresh()
## 随队物资 bought from 可露希尔 (地图特色策划案 §8): "kit id@tier" -> count
## (tiers: v1.1 §4.1). Kept at the base, off the shelves; one taken per contract.
var kits := {}

## Kits of `id` in stock, every tier.
func kit_stock(id: String) -> int:
	var n := 0
	for key in kits:
		if str(key).get_slice("@", 0) == id: n += int(kits[key])
	return n

## The highest tier of `id` in stock (0 with none).
func kit_best_tier(id: String) -> int:
	var best := 0
	for key in kits:
		if str(key).get_slice("@", 0) == id and int(kits[key]) > 0: best = maxi(best, int(str(key).get_slice("@", 1)))
	return best

func add_kit(id: String, tier: int) -> void:
	var key := "%s@%d" % [id, tier]
	kits[key] = int(kits.get(key, 0)) + 1

## Takes one of `id`, the highest tier; returns its tier (0 with none).
func take_kit(id: String) -> int:
	var tier := kit_best_tier(id)
	if tier <= 0: return 0
	var key := "%s@%d" % [id, tier]
	kits[key] = int(kits[key]) - 1
	if int(kits[key]) <= 0: kits.erase(key)
	return tier
## The operator who deploys next (Operators.ORDER), picked at the departure screen.
var operator := default_operator()
## Who has joined (干员寻访策划案 §9): a new Doctor has only Amiya, the debug
## build too (用户 2026-10-23).
var roster: Array[String] = []
## 踪迹 per operator (§2.1): a counter, never an item; a fall loses none.
var recruit_clues := {}
## id -> the trace keys of hers found so far (RecruitCatalog.TRACE_SMALL/BIG).
var recruit_found := {}
## Each operator's growth (精英化与加点策划案_v0_2.md): id -> OperatorProgress.
var progress := {}
## 作战记录 (§4.2): counters at 人事部. They drop in the field as items and
## turn into counters when they come home (龙门币平衡与科研部策划案 v1.1 §2.1).
var records := {}
## 科研部 (v1.1 §5): finished node ids; running research [{id, start, end}];
## signed projects id -> sorties left; endless line -> level; the projects
## charged for the contract under way.
var research := {"done": [], "active": [], "projects": {}, "endless": {}, "run": []}
## 农业部 and 食堂 (Provisions): basins, the kitchen queue, the 补给 eaten and the one mailed.
var farm := Provisions.fresh_state()
## Rhodes standard gear's rarity, raised by 工程部 2/4 阶 (复利清单 D): 0 white, 1 blue, 2 gold.
var rhodes_rarity := 0
## 外勤部 2 阶: one free contract reroll per return.
var contract_reroll := false
## A medical stay has run at least an hour (医疗部 3 阶's requirement).
var stayed := false

## Whether research node `key` ("rack_cells") or id ("logistics_3") is done.
func researched(key: String) -> bool:
	var id := key if ResearchCatalog.valid(key) else ResearchCatalog.id_of_key(key)
	return id in (research.done as Array)

func endless_level(line: String) -> int:
	return int((research.endless as Dictionary).get(line, 0))

## A project paid for on the contract under way.
func project_on(project: String) -> bool:
	return project in (research.run as Array)

## 合同板: how many cards she can have taken at once (外勤部 1 阶 +1).
func contract_cap() -> int:
	return ContractBoard.CAP + (1 if researched("offer_slot") else 0)

## A new save's board: nothing posted yet, the first contract (主线 苏醒:
## 工程部 · 切尔诺伯格 · 回收 源岩 ×6) already taken.
func start_board() -> void:
	board = ContractBoard.new()
	var first := board.add_active({"type": "recover", "region": "mine", "material": "源岩", "count": 6, "roll": 1.0}, "工程部")
	first.gold = Economy.contract_reward(first, 1)

## Free 标准急救剂 per contract: 4 with 医疗部 1 阶.
func free_potion_count() -> int:
	# 高浓度配方 gave a tier higher; flasks have no tiers now (§19), so two more.
	return BaseCatalog.FREE_POTIONS + (1 if researched("free_potion") else 0) + (2 if researched("potion_grade") else 0)

func progress_for(id: String) -> OperatorProgress:
	if not progress.has(id): progress[id] = OperatorProgress.create(id)
	return progress[id]

func add_records(found: Dictionary) -> void:
	for name in found: records[name] = int(records.get(name, 0)) + int(found[name])

func unlock_camp(region: String, depth: int) -> void:
	if depth > 0 and depth % FieldCatalog.CAMP_INTERVAL == 0:
		camps[region] = maxi(int(camps.get(region, 0)), depth)

func camp_unlocked(region: String, depth: int) -> bool:
	return depth > 0 and depth % FieldCatalog.CAMP_INTERVAL == 0 and depth <= int(camps.get(region, 0))

func unlocked_camps(region: String) -> Array[int]:
	var out: Array[int] = []
	for depth in range(FieldCatalog.CAMP_INTERVAL, int(camps.get(region, 0)) + 1, FieldCatalog.CAMP_INTERVAL): out.append(depth)
	return out

func _init() -> void:
	reset_clock()
	roster = starting_roster()
	lost_found.assign(LostCatalog.LOST.keys())
	for category in range(Item.Category.size()):
		racks[category] = BaseCatalog.STARTING_RACKS
	start_board()
	reset_facilities()

func reset_facilities() -> void:
	facilities = {}
	for id in BaseCatalog.FACILITY_ORDER: facilities[id] = BaseCatalog.facility_start(id)
	connected = []
	_show_racks()

## The racks the warehouse room draws: three a level, every zone alike.
func _show_racks() -> void:
	for category in range(Item.Category.size()):
		racks[category] = clampi(facility_level("warehouse") * 3 - 2, BaseCatalog.STARTING_RACKS, BaseCatalog.RACK_SLOTS)

func hub_built() -> bool:
	return facility_level("hub") >= 1

func is_connected_to_hub(id: String) -> bool:
	return id == "hub" or id in connected

func connect_facility(id: String) -> void:
	if not is_connected_to_hub(id) and id in BaseCatalog.connectable(): connected.append(id)

## `id` at `level`, clamped (tools, tests and old saves).
func set_facility(id: String, level: int) -> void:
	facilities[id] = clampi(level, BaseCatalog.facility_start(id), BaseCatalog.facility_max(id))
	_show_racks()

## Every facility at its top level (tools and tests).
func max_facilities() -> void:
	for id in BaseCatalog.FACILITY_ORDER: facilities[id] = BaseCatalog.facility_max(id)
	connected.assign(BaseCatalog.connectable())
	_show_racks()

func facility_level(id: String) -> int:
	return int(facilities.get(id, BaseCatalog.facility_start(id)))

## Why `id` cannot go up a level now ("" if it can, given the gold; materials
## are GameManager's to check).
func facility_refusal(id: String, money: int) -> String:
	var step := BaseCatalog.facility_step(id, facility_level(id) + 1)
	if step.is_empty(): return "已满级"
	if money < int(step.price): return "龙门币不足"
	return ""

## Raises `id` one level; the caller pays. Returns the new level.
func raise_facility(id: String) -> int:
	facilities[id] = mini(facility_level(id) + 1, BaseCatalog.facility_max(id))
	_show_racks()
	return facility_level(id)

## Max HP lost on the next contract: the injury's.
func hp_penalty() -> float:
	return BaseCatalog.hp_penalty(0.0, injured)

## Price of one flask (龙门币), or -1 when 可露希尔商店 does not stock it yet. A
## 标准急救剂 is free while some of this contract's free issue is left.
func potion_price(type: String) -> int:
	var p: Dictionary = BaseCatalog.POTIONS[type]
	if facility_level("store") < int(p.store): return -1
	if type == "A": return 0 if free_potions > 0 else BaseCatalog.POTION_A_PRICE
	return int(p.price)

## Who deploys on a new save: Amiya, the only operator a new Doctor has.
static func default_operator() -> String:
	return Operators.AMIYA_GUARD

## 失散干员 (失散干员与主线流程策划案 v0.2): the special operators back on
## board, and whether a department waits for its own. Only a new save is
## locked (GameManager.load_base); a save from before has everyone back and
## nothing shut, and so has a bare BaseState (tools, tests).
var lost_found: Array[String] = []
var dept_lock := false
## 玩法选择策划案 v0.2: "full" (the whole game) or "finance" (股市、fx！简单！),
## asked once on a new save; a save from before is "full".
var play_mode := "full"
## The finance save's own tutorial (FinanceGuide): the step reached, kept with the save.
var finance_guide := 0

func finance() -> bool:
	return play_mode == "finance"

## A new save: everyone is missing and their departments are shut.
func start_locked() -> void:
	dept_lock = true
	lost_found.clear()

func lost_back(id: String) -> bool:
	return id in lost_found

## Whoever runs `dept` and is still missing ("" when it is open).
func dept_missing(dept: String) -> String:
	if not dept_lock: return ""
	var id := LostCatalog.owner_of(dept)
	return "" if id.is_empty() or lost_back(id) else id

func find_lost(id: String) -> void:
	if not LostCatalog.valid(id) or lost_back(id): return
	lost_found.append(id)
	Story.note(story, "found_" + id)

## Everyone else is recruited (干员寻访策划案).
static func starting_roster() -> Array[String]:
	var out: Array[String] = [Operators.AMIYA_GUARD]
	return out

func recruited(id: String) -> bool:
	return id in roster

## Who can deploy: recruited, with her kit built (Operators.has_kit).
func deployable() -> Array[String]:
	var out: Array[String] = []
	for id in Operators.ORDER:
		if id in roster and Operators.has_kit(id): out.append(id)
	return out

func clues(id: String) -> int:
	return int(recruit_clues.get(id, 0))

## One more trace of `id`; true when it was her first.
func add_clue(id: String) -> bool:
	if recruited(id) or clues(id) >= RecruitCatalog.CLUES_NEEDED: return false
	recruit_clues[id] = clues(id) + 1
	return clues(id) == 1

## Trace `key` of `id` found on the floor: what it adds (a small one found
## before adds nothing, a big one found before half), kept within the need.
func add_trace(id: String, key: String) -> int:
	if recruited(id) or clues(id) >= RecruitCatalog.CLUES_NEEDED: return 0
	var found: Array = recruit_found.get(id, [])
	var gain := RecruitCatalog.trace_value(key, key in found)
	if not key in found:
		found.append(key)
		recruit_found[id] = found
	recruit_clues[id] = mini(RecruitCatalog.CLUES_NEEDED, clues(id) + gain)
	return gain

func found_before(id: String, key: String) -> bool:
	return key in (recruit_found.get(id, []) as Array)

## Her contract is on offer: enough traces, not yet joined.
func recruit_ready(id: String) -> bool:
	return not recruited(id) and clues(id) >= RecruitCatalog.CLUES_NEEDED

func recruit(id: String) -> void:
	if not Operators.valid(id) or recruited(id): return
	roster.append(id)
	Story.note(story, "joined")
	recruit_clues.erase(id)
	recruit_found.erase(id)

func reset_potions() -> void:
	free_potions = free_potion_count()

## Any operator still carrying an injury (the reception's marker).
func any_injured() -> bool:
	return not injuries.is_empty()

## Injured operators in Operators.ORDER.
func injured_operators() -> Array[String]:
	var out: Array[String] = []
	for id in Operators.ORDER:
		if injuries.has(id): out.append(id)
	return out

## After a settlement: a fall injures the operator who fell; an injury already
## there stays until treated. Returns the report it records.
## `tier` is the floor's she fell on: it sets the treatment's price.
func settle_medical(died: bool, tier: int = 1) -> Dictionary:
	if died: injuries[operator] = tier
	reset_potions()
	medical_report = {"injured": died, "operator": operator}
	report_unread = true
	return medical_report

## The wall clock insurance runs on (unix seconds); tests move it with clock_offset.
static var clock_offset := 0
## Tests that need the clock to stand still between their own moves pin it here (0: live).
static var frozen_clock := 0
## 可露希尔特供 on her base shelf: what is left of `type` this window. The
## whole line refills to its caps once the window has run out (real time,
## 时间缩放策划案 v0.2 §4.1).
func closure_left(type: String) -> int:
	if real_now() >= closure_restock_at:
		closure_stock = {}
		for id in BaseCatalog.CLOSURE_LINE: closure_stock[id] = int(BaseCatalog.POTIONS[id].cap)
		closure_restock_at = real_now() + BaseCatalog.RESTOCK_SECONDS
	return int(closure_stock.get(type, 0))

## Real seconds until she restocks.
func closure_restock_in() -> int:
	return maxi(0, closure_restock_at - real_now())

# --- The two clocks (罗德岛时间缩放策划案 v0.2 §3) ---------------------------------

## Rhodes seconds per real second (拍板 1: 现实 3 小时 = 罗德岛 1 天).
const TIME_SCALE := 8
## The scale in force; tests that keep the old one-to-one clock set 1 (set_time_scale).
static var time_scale := TIME_SCALE
## Rhodes seconds the clock stood still while nobody was aboard (§5): offline
## beyond one real day is not simulated.
static var stall := 0
## Rhodes = anchor_rhodes + (real − anchor_real) × scale − stall + rhodes_offset.
static var anchor_real := 0
static var anchor_rhodes := 0
## Tests only: moves the Rhodes clock and nothing on the real one.
static var rhodes_offset := 0
## The old one-to-one save being read now: its stall (real = Rhodes + stall).
## −1 when the save already runs on the two clocks. Loaders of the other
## parts of the save (voyage, exchange, market) read it for their migration.
static var legacy_stall := -1
## Rhodes time the save began (its 第 1 日).
static var born := 0

## The wall clock: insurance, crops, her restocks, voyages and parcels (§4.1).
static func real_now() -> int:
	return (frozen_clock if frozen_clock > 0 else int(Time.get_unix_time_from_system())) + clock_offset

## The Rhodes clock: everything else.
static func now() -> int:
	var real := real_now()
	if anchor_real == 0: _anchor(real, real)
	return anchor_rhodes + (real - anchor_real) * time_scale - stall + rhodes_offset

static func _anchor(real: int, rhodes: int) -> void:
	anchor_real = real
	anchor_rhodes = rhodes

## A new save: the Rhodes clock starts at the real time of now.
static func reset_clock() -> void:
	stall = 0
	rhodes_offset = 0
	legacy_stall = -1
	_anchor(real_now(), real_now())
	born = real_now()

## Changes the scale from this moment; the clock does not jump.
static func set_time_scale(scale: int) -> void:
	var at := now() + stall - rhodes_offset
	time_scale = maxi(1, scale)
	_anchor(real_now(), at)

## Rhodes seconds `real_seconds` of real time make.
static func rhodes_seconds(real_seconds: float) -> float:
	return real_seconds * time_scale

## Real seconds until Rhodes time `at` (countdowns are shown in real time, §7).
static func real_left(at: int) -> int:
	return ceili(maxf(0.0, float(at - now())) / time_scale)

## The share of a trading day's amounts Rhodes pays or earns (§6.3): a day's
## sum ÷ scale, so an hour of real time costs and earns what it did.
static func day_share() -> float:
	return 1.0 / time_scale

## §5: after `gap` Rhodes seconds away, [caught up, stood still]: at most one
## real day (罗德岛 8 天) is caught up, the rest stands still.
static func catch_up_split(gap: int) -> Array:
	var cap := 86400 * time_scale
	if gap <= cap: return [gap, 0]
	return [cap, gap - cap]

## The clock's save fields.
static func clock_data() -> Dictionary:
	return {"clock_v": 2, "stall": stall, "anchor_real": anchor_real, "anchor_rhodes": anchor_rhodes + rhodes_offset, "time_scale": time_scale, "born": born}

## Reads the clock back. A save from before the two clocks ran one to one:
## its Rhodes time was real − stall, and the clock goes on from there.
static func load_clock(data: Dictionary) -> void:
	rhodes_offset = 0
	if int(data.get("clock_v", 1)) < 2:
		legacy_stall = maxi(0, int(data.get("stall", 0)))
		stall = 0
		_anchor(real_now(), real_now() - legacy_stall)
		born = now()
		return
	legacy_stall = -1
	stall = maxi(0, int(data.get("stall", 0)))
	var saved_scale := maxi(1, int(data.get("time_scale", time_scale)))
	var ar := int(data.get("anchor_real", 0))
	var real := real_now()
	var at := real - stall if ar == 0 else int(data.get("anchor_rhodes", 0)) + (real - ar) * saved_scale - stall
	# Rebased on the scale in force: the clock goes on without a jump.
	stall = 0
	_anchor(real, at)
	born = int(data.get("born", 0))
	if born <= 0: born = at

## A real-clock time stamp of a one-to-one save, on the real clock.
static func legacy_to_real(at: int) -> int:
	return at + legacy_stall if legacy_stall >= 0 and at > 0 else at

## Everything insured whose time has come arrives at receiving; returns those items.
func tick_insurance() -> Array[Item]:
	var arrived: Array[Item] = []
	var t := real_now()
	for entry in insurance_queue.duplicate():
		if int(entry.due) <= t:
			insurance_queue.erase(entry)
			if receive(entry.item): arrived.append(entry.item)
	return arrived

## `item` comes back `seconds` of real time from now (§4.1).
func queue_insured(item: Item, seconds: int) -> void:
	insurance_queue.append({"item": item, "due": real_now() + maxi(seconds, 1)})

## 送回 and other arrivals (the squad, the workshop, a parcel): the same as
## receive(), into the warehouse or, when it is full, the PRTS mail.
func receive_to_staging(item: Item) -> bool:
	return receive(item)

# --- Expansion (§3.5) -------------------------------------------------------------

## "" when the next pack ("pack") or safe-bag ("safe") level can be bought.
func upgrade_refusal(kind: String, money: int) -> String:
	var level := pack_level if kind == "pack" else safe_level
	var prices: Array = BaseCatalog.PACK_PRICES if kind == "pack" else BaseCatalog.SAFE_PRICES
	var needs: Array = BaseCatalog.PACK_LEVELS if kind == "pack" else BaseCatalog.SAFE_LEVELS
	if level + 1 >= prices.size(): return "已满配"
	if facility_level("outfit") < int(needs[level + 1]): return "需要整备部 Lv%d" % int(needs[level + 1])
	if money < int(prices[level + 1]): return "龙门币不足"
	return ""

func can_upgrade(kind: String, money: int) -> bool:
	return upgrade_refusal(kind, money).is_empty()

## Nothing to sort any more (仓库修订): kept so old callers read an empty result.
func sort_all() -> Dictionary:
	return {"revealed": [], "shelved": [], "staged": [], "left": []}

func sort_staging() -> Dictionary:
	return sort_all()

# --- Queries -----------------------------------------------------------------

## The warehouse grid's cells (仓库形状修订案 v1.0: a fixed SHELF_COLUMNS ×
## shelf_height() grid for every kind of item; each item takes its own shape).
## The category argument is kept for old callers and ignored.
func capacity(_category: int = 0) -> int:
	return SHELF_COLUMNS * shelf_height()

## Rows of the grid at this 仓储部 level, 立体货架 adding a fifth.
func shelf_height() -> int:
	var rows := int(BaseCatalog.WAREHOUSE_ROWS[clampi(facility_level("warehouse"), 1, BaseCatalog.WAREHOUSE_ROWS.size() - 1)])
	if researched("rack_cells"): rows = roundi(rows * (1.0 + BaseCatalog.RESEARCH_CELLS))
	return rows

## How many times a stack's own limit one warehouse cell holds.
func stack_mult() -> int:
	return int(BaseCatalog.WAREHOUSE_STACK[clampi(facility_level("warehouse"), 1, BaseCatalog.WAREHOUSE_STACK.size() - 1)])

## Cells in use (each item its width × height).
func shelf_count(_category: int = 0) -> int:
	var cells := 0
	for item in shelf: cells += item.width * item.height
	return cells

## Room for `item` somewhere (either way round); with none given, for one cell.
func shelf_has_room(item: Variant = null) -> bool:
	if item is Item: return shelf_spot(item as Item).x >= 0
	return shelf_count() < capacity()

## Cells on one rack, for the racks drawn in the warehouse room.
func rack_cells() -> int:
	return BaseCatalog.RACK_CELLS

func staging_has_room() -> bool:
	return false

func location_of(item: Item) -> String:
	if item == null: return ""
	if shelf.has(item) or case_of(item) != null: return "shelf"
	return ""

## The 整理箱 on the shelves holding `item`, null when none does (整理箱与收藏品策划案 v0.2 §2).
func case_of(item: Item) -> Item:
	if item == null: return null
	for box in shelf:
		if box.is_case() and box.contents.items.has(item): return box
	return null

## Everything in the warehouse: the shelves and what their boxes hold (§2.1:
## what is boxed counts as being in the warehouse).
func stock() -> Array[Item]:
	var out: Array[Item] = []
	for item in shelf:
		out.append(item)
		if item.is_case(): out.append_array(item.contents.items)
	return out

## Every item at the base, each exactly once.
func all_items() -> Array[Item]:
	var out := stock()
	for letter in mail: out.append_array(letter.items)
	return out

func sealed_count() -> int:
	return 0

# --- Moves -------------------------------------------------------------------

## Rhodes standard gear is never kept (制式保底修订): pieces a save from before
## holds in the warehouse or on the way back are handed back. Returns how many.
func purge_bound() -> int:
	var before := shelf.size() + insurance_queue.size()
	shelf.assign(shelf.filter(func(it): return not GearCatalog.bound(it)))
	insurance_queue.assign(insurance_queue.filter(func(e): return not GearCatalog.bound(e.item)))
	return before - (shelf.size() + insurance_queue.size())

## Something brought back by the base itself: into the warehouse where it
## fits, else into the PRTS mail (用户 2026-11-04: 放在prts（邮件里）暂存，像
## 塔科夫那样). `from` names the mail's sender. False if already here.
func receive(item: Item, keep_cell: bool = false, from: String = "罗德岛后勤") -> bool:
	if item == null or not location_of(item).is_empty() or mail_has(item): return false
	if _merge_onto_shelf(item): return true
	if not _shelf_add(item, keep_cell): post_mail(item, from)
	return true

# --- PRTS 邮件 (仓库形状修订案 §七) --------------------------------------------

## 干员独立装备修订案 v1.0 (用户 2026-11-04: 每个干员可穿一套装备): what each
## operator but the deployed one wears, id -> {Item.Category: Item}. The
## deployed one's set is on the Player. Saved; the pack and safe bag are shared.
var gear_sets := {}

func gear_of(id: String) -> Dictionary:
	return gear_sets.get(id, {})

## Every piece in the stored sets (insurance and the like look past them).
func gear_set_items() -> Array[Item]:
	var out: Array[Item] = []
	for id in gear_sets:
		for item in (gear_sets[id] as Dictionary).values(): out.append(item)
	return out

## Every PRTS broadcast, oldest first, [date and time, text, unix time] (the
## PRTS terminal's inbox, with the letters). Kept across contracts and saved.
var prts_history: Array = []
const HISTORY_MAX := 300

## Letters, newest last: {from, time, items: Array[Item]}. What does not fit
## the warehouse waits here, never expiring.
var mail: Array[Dictionary] = []
## Items sent to the mail since GameManager last announced them.
var mailed: Array[Item] = []
## Letters from one sender within this many seconds become one.
const MAIL_MERGE := 60

func post_mail(item: Item, from: String) -> void:
	item.grid_x = -1
	mailed.append(item)
	var now_s := now()
	if not mail.is_empty() and str(mail[-1].from) == from and now_s - int(mail[-1].time) <= MAIL_MERGE:
		(mail[-1].items as Array).append(item)
		return
	mail.append({"from": from, "time": now_s, "items": [item]})

func mail_has(item: Item) -> bool:
	for letter in mail:
		if (letter.items as Array).has(item): return true
	return false

func mail_count() -> int:
	var n := 0
	for letter in mail: n += (letter.items as Array).size()
	return n

## Out of its letter (an empty letter goes).
func take_from_mail(item: Item) -> bool:
	for letter in mail:
		if (letter.items as Array).has(item):
			(letter.items as Array).erase(item)
			if (letter.items as Array).is_empty(): mail.erase(letter)
			return true
	return false

## A letter's item into the warehouse, if it fits there.
func claim_mail(item: Item) -> bool:
	if not mail_has(item) or not (shelf_merge_room(item) >= item.quantity or shelf_has_room(item)): return false
	take_from_mail(item)
	if not _merge_onto_shelf(item): _shelf_add(item)
	return true

# --- The warehouse grid (用户 2026-10-24: 仓库自动整理不留空隙，但玩家可以随意
# 摆放，物体可以旋转) -------------------------------------------------------------

## The warehouse is SHELF_COLUMNS × shelf_height(); every item keeps its cell
## (Item.grid_x / grid_y, saved), the player moves and turns them, 整理 packs
## them without gaps.
const SHELF_COLUMNS := 10

## Whether `item` could lie at (x, y) on the warehouse grid, ignoring itself.
func shelf_fits(item: Item, x: int, y: int) -> bool:
	if x < 0 or y < 0 or x + item.width > SHELF_COLUMNS or y + item.height > shelf_height(): return false
	for other in shelf:
		if other == item or other.grid_x < 0: continue
		if x < other.grid_x + other.width and other.grid_x < x + item.width and y < other.grid_y + other.height and other.grid_y < y + item.height: return false
	return true

## The first free cell for `item` as it is turned, row by row; (-1, -1) when
## there is none.
func shelf_first_free(item: Item) -> Vector2i:
	for y in range(shelf_height() - item.height + 1):
		for x in range(SHELF_COLUMNS - item.width + 1):
			if shelf_fits(item, x, y): return Vector2i(x, y)
	return Vector2i(-1, -1)

## The first free cell for `item` either way round; turns it when only the
## other way fits. (-1, -1) when neither does.
func shelf_spot(item: Item) -> Vector2i:
	var at := shelf_first_free(item)
	if at.x >= 0 or item.width == item.height: return at
	item.rotate()
	at = shelf_first_free(item)
	if at.x < 0: item.rotate()
	return at

## A new arrival goes to the first free cell; a loaded one keeps its own
## (`keep_cell`) when it is still free. False (and nothing changes) when it
## fits nowhere.
func _shelf_add(item: Item, keep_cell: bool = false) -> bool:
	if not (keep_cell and item.grid_x >= 0 and shelf_fits(item, item.grid_x, item.grid_y)):
		var at := shelf_spot(item)
		if at.x < 0: return false
		item.grid_x = at.x
		item.grid_y = at.y
	shelf.append(item)
	return true

## The player puts `item` at (x, y); false (and nothing moves) if it does not fit.
func shelf_move(item: Item, x: int, y: int) -> bool:
	if not shelf.has(item) or not shelf_fits(item, x, y): return false
	item.grid_x = x
	item.grid_y = y
	return true

## The shelf item lying over `cell`, null when the cell is free.
func shelf_at(cell: Vector2i) -> Item:
	for item in shelf:
		if item.grid_x >= 0 and Rect2i(item.grid_x, item.grid_y, item.width, item.height).has_point(cell): return item
	return null

## Turns `item` a quarter where it lies, if it fits so.
func shelf_rotate(item: Item) -> bool:
	if not shelf.has(item): return false
	item.rotate()
	if shelf_fits(item, item.grid_x, item.grid_y): return true
	item.rotate()
	return false

## Items without a cell (put on the list directly) get the first free one;
## one that fits nowhere goes to the mail.
func shelf_normalize() -> void:
	for item in shelf.duplicate():
		if item.grid_x < 0 or not shelf_fits(item, item.grid_x, item.grid_y):
			item.grid_x = -1
			shelf.erase(item)
			if not _shelf_add(item): post_mail(item, "罗德岛后勤")

## Rows the warehouse grid takes now.
func shelf_rows() -> int:
	var rows := 0
	for item in shelf: rows = maxi(rows, item.grid_y + item.height)
	return rows

## 整理: tallest first, then widest, then by kind and rarity, each at the
## first cell it fits, so the small pieces fill the gaps and nothing is left
## open between them.
func shelf_sort() -> void:
	var order := shelf.duplicate()
	order.sort_custom(func(a: Item, b: Item) -> bool:
		if a.height != b.height: return a.height > b.height
		if a.width != b.width: return a.width > b.width
		if Item.group_of(a.category) != Item.group_of(b.category): return Item.group_of(a.category) < Item.group_of(b.category)
		if a.rarity != b.rarity: return a.rarity > b.rarity
		return a.item_name < b.item_name)
	var before: Array = shelf.map(func(it: Item): return [it, it.grid_x, it.grid_y, it.width])
	for item: Item in shelf: item.grid_x = -1
	for item: Item in order:
		var at := shelf_spot(item)
		if at.x < 0:
			# Packed this way they do not all fit: leave them as they lay.
			for b in before:
				var it: Item = b[0]
				if it.width != int(b[3]): it.rotate()
				it.grid_x = int(b[1])
				it.grid_y = int(b[2])
			return
		item.grid_x = at.x
		item.grid_y = at.y

## Units of `item`'s material that the warehouse's matching stacks still take.
func shelf_merge_room(item: Item) -> int:
	if not item.is_stackable(): return 0
	var room := 0
	for other in shelf:
		if other.can_stack_with(item): room += _cell_room(other)
	return room

## What one warehouse cell's stack still takes (its limit × stack_mult()).
func _cell_room(stack: Item) -> int:
	return maxi(0, stack.max_stack * stack_mult() - stack.quantity)

## Pours a stack onto the warehouse's matching stacks. True when nothing is left of it.
func _merge_onto_shelf(item: Item) -> bool:
	if not item.is_stackable(): return false
	for other in shelf:
		if not other.can_stack_with(item): continue
		var moved := mini(_cell_room(other), item.quantity)
		if moved <= 0: continue
		other.set_quantity(other.quantity + moved)
		item.set_quantity(item.quantity - moved)
		if item.quantity <= 0: return true
	return false

## Takes `count` of material `id` off the warehouse; false (nothing taken) when short.
func take_material(id: String, count: int) -> bool:
	var held := stock().filter(func(i): return i.material_id == id)
	if held.reduce(func(n, i): return n + i.quantity, 0) < count: return false
	var left := count
	for item: Item in held:
		if left <= 0: break
		var used := mini(left, item.quantity)
		left -= used
		if used < item.quantity: item.set_quantity(item.quantity - used)
		else: take_from_shelf(item)
	return true

## Out of the warehouse (or the 整理箱 holding it), for the caller to put in the pack.
func take_from_shelf(item: Item) -> bool:
	var box := case_of(item)
	if box != null:
		box.contents.remove(item)
		return true
	if not shelf.has(item): return false
	shelf.erase(item)
	return true

## The piece of a warehouse stack that fits a bag: the stack itself, or one
## bag-sized stack split off it (仓库修订: cells stack past a bag's limit).
func bag_piece(item: Item) -> Item:
	if not shelf.has(item) or item.quantity <= item.max_stack: return item
	return item.split(item.max_stack)

## Where an item from the loadout would be stored: "shelf", or "" when the
## warehouse has no room for it.
func store_target(item: Item) -> String:
	if item == null or not location_of(item).is_empty(): return ""
	if shelf_merge_room(item) >= item.quantity or shelf_has_room(item): return "shelf"
	return ""

func store(item: Item) -> String:
	var target := store_target(item)
	if target == "shelf" and not _merge_onto_shelf(item) and not _shelf_add(item): return ""
	return target

## Out of the base.
func remove_item(item: Item) -> bool:
	if location_of(item).is_empty(): return false
	return take_from_shelf(item)

## Undo of take_from_shelf when the pack refuses the item: back to its cell if
## that is still free, else the first free one, else the mail.
func put_back(item: Item, _where: String = "shelf") -> void:
	if not location_of(item).is_empty(): return
	if not _merge_onto_shelf(item) and not _shelf_add(item, true): post_mail(item, "罗德岛后勤")

## Loose items from a load or a migration: into the warehouse, keeping their
## cells where free; what does not fit goes to the mail. Never drops one.
func place_loose(items: Array) -> void:
	for item: Item in items:
		receive(item, true)

# --- Save --------------------------------------------------------------------

func to_data() -> Dictionary:
	return {"shelf": shelf.map(func(x): return x.to_data()), "prts_history": prts_history.duplicate(true), "gear_sets": _gear_sets_data(), "mail": mail.map(func(l): return {"from": l.from, "time": l.time, "items": (l.items as Array).map(func(x): return x.to_data())}), "facilities": facilities.duplicate(), "connected": connected.duplicate(), "contract_board": board.to_data(),
		"injuries": injuries.duplicate(), "free_potions": free_potions, "closure_stock": closure_stock.duplicate(), "closure_restock_at": closure_restock_at,
		"medical_report": medical_report, "report_unread": report_unread,
		"pack_level": pack_level, "safe_level": safe_level, "loot_pity": loot_pity.duplicate(), "directed_fails": directed_fails,
		"insurance_queue": insurance_queue.map(func(e): return {"item": e.item.to_data(), "due": e.due}),
		"camps": camps.duplicate(), "ship_at": ship_at, "camp_upgraded": camp_upgraded, "first_extract_given": first_extract_given, "extracted_once": extracted_once, "story": story.duplicate(true), "kits": kits.duplicate(), "operator": operator,
		"roster": roster.duplicate(), "lost_found": lost_found.duplicate(), "dept_lock": dept_lock, "play_mode": play_mode, "finance_guide": finance_guide, "recruit_clues": recruit_clues.duplicate(), "recruit_found": recruit_found.duplicate(true),
		"progress": _progress_data(), "records": records.duplicate(), "boss_falls": boss_falls.duplicate(), "boss_intro_seen": boss_intro_seen.duplicate(),
		"research": research.duplicate(true), "rhodes_rarity": rhodes_rarity, "contract_reroll": contract_reroll, "stayed": stayed, "farm": farm.duplicate(true)}.merged(clock_data())

func _gear_sets_data() -> Dictionary:
	var out := {}
	for id in gear_sets:
		var pieces: Array = (gear_sets[id] as Dictionary).values().map(func(x): return x.to_data())
		if not pieces.is_empty(): out[id] = pieces
	return out

func _progress_data() -> Dictionary:
	var out := {}
	for id in progress: out[id] = (progress[id] as OperatorProgress).to_data()
	return out

## Version 2 data. `seen` holds uids already loaded elsewhere; duplicates are
## skipped and new uids are added to it.
func load_data(data: Dictionary, seen: Dictionary) -> void:
	shelf.clear()
	mail.clear()
	gear_sets = {}
	var saved_sets: Variant = data.get("gear_sets", {})
	if saved_sets is Dictionary:
		for id in saved_sets:
			if not Operators.valid(str(id)): continue
			var set := {}
			for entry in saved_sets[id]:
				var piece := _fresh(entry, seen)
				if piece != null and piece.is_equippable(): set[piece.category] = piece
			if not set.is_empty(): gear_sets[str(id)] = set
	prts_history = (data.get("prts_history", []) as Array).duplicate(true) if data.get("prts_history") is Array else []
	for entry in data.get("mail", []):
		var items: Array = []
		for it in entry.get("items", []):
			var item := _fresh(it, seen)
			if item: items.append(item)
		if not items.is_empty(): mail.append({"from": str(entry.get("from", "罗德岛后勤")), "time": int(entry.get("time", 0)), "items": items})
	boss_falls = (data.get("boss_falls", {}) as Dictionary).duplicate()
	boss_intro_seen = (data.get("boss_intro_seen", {}) as Dictionary).duplicate()
	injuries = {}
	var saved_injuries: Variant = data.get("injuries", [])
	for id in saved_injuries:
		var tier: int = int(saved_injuries[id]) if saved_injuries is Dictionary and (saved_injuries[id] is float or saved_injuries[id] is int) else 1
		if Operators.valid(str(id)): injuries[str(id)] = maxi(tier, 1)
	_load_research(data)
	load_clock(data)
	farm = Provisions.load_state(data.get("farm"))
	for p in farm.plots:
		if p is Dictionary and p.has("at"): p.at = legacy_to_real(int(p.at))
	reset_potions()
	free_potions = clampi(int(data.get("free_potions", free_potion_count())), 0, free_potion_count())
	closure_stock = (data.get("closure_stock", {}) as Dictionary).duplicate() if data.get("closure_stock") is Dictionary else {}
	closure_restock_at = legacy_to_real(int(data.get("closure_restock_at", 0)))
	medical_report = data.get("medical_report", {})
	report_unread = bool(data.get("report_unread", false))
	# Saves from before 仓库修订 had a drone (it counts toward 仓储部 below).
	drone = bool(data.get("drone", false))
	pack_level = clampi(int(data.get("pack_level", 0)), 0, BaseCatalog.PACK_PAGES.size() - 1)
	safe_level = clampi(int(data.get("safe_level", 0)), 0, BaseCatalog.SAFE_SIZES.size() - 1)
	directed_fails = maxi(0, int(data.get("directed_fails", 0)))
	var pity: Dictionary = data.get("loot_pity", {})
	loot_pity = {"rare_gear": clampf(float(pity.get("rare_gear", 0.0)), 0.0, LootTables.RARE_GEAR_PITY_CAP),
		"rare_material": clampf(float(pity.get("rare_material", 0.0)), 0.0, LootTables.RARE_MATERIAL_PITY_CAP)}
	# Saves from before recruiting had both operators.
	roster = starting_roster()
	for id in data.get("roster", [Operators.AMIYA_GUARD, Operators.LAPPLAND]):
		if Operators.valid(str(id)) and not str(id) in roster: roster.append(str(id))
	# A save from before 失散干员: everyone is back, nothing is shut.
	dept_lock = bool(data.get("dept_lock", false))
	play_mode = "finance" if str(data.get("play_mode", "full")) == "finance" else "full"
	finance_guide = int(data.get("finance_guide", 0))
	lost_found.clear()
	for id in data.get("lost_found", LostCatalog.LOST.keys()):
		if LostCatalog.valid(str(id)) and not str(id) in lost_found: lost_found.append(str(id))
	recruit_clues = {}
	var saved_clues: Dictionary = data.get("recruit_clues", {})
	for id in saved_clues:
		if RecruitCatalog.RECRUITS.has(str(id)): recruit_clues[str(id)] = clampi(int(saved_clues[id]), 0, RecruitCatalog.CLUES_NEEDED)
	recruit_found = {}
	var saved_found: Dictionary = data.get("recruit_found", {})
	for id in saved_found:
		if not RecruitCatalog.RECRUITS.has(str(id)): continue
		var keys: Array = []
		for key in saved_found[id]:
			if str(key) in RecruitCatalog.TRACE_SMALL or str(key) in RecruitCatalog.TRACE_BIG: keys.append(str(key))
		recruit_found[str(id)] = keys
	operator = str(data.get("operator", default_operator()))
	if not operator in deployable(): operator = default_operator()
	# Saves from before per-operator injuries: the one injury was whoever deploys.
	if bool(data.get("injured", false)): injured = true
	# Saves from before growth: every operator starts at 精英 0, level 1.
	progress = {}
	var saved_progress: Dictionary = data.get("progress", {})
	for id in saved_progress:
		if Operators.valid(str(id)): progress[str(id)] = OperatorProgress.from_data(str(id), saved_progress[id])
	records = {}
	var saved_records: Dictionary = data.get("records", {})
	for name in saved_records:
		if Progression.RECORD_EXP.has(str(name)): records[str(name)] = maxi(0, int(saved_records[name]))
	insurance_queue.clear()
	camps = {}
	ship_at = str(data.get("ship_at", TerraMap.START))
	if not TerraMap.has_place(ship_at): ship_at = TerraMap.START
	var saved_camps: Dictionary = data.get("camps", {})
	for region in saved_camps:
		if FieldCatalog.REGIONS.has(str(region)): unlock_camp(str(region), int(saved_camps[region]))
	camp_upgraded = bool(data.get("camp_upgraded", false))
	first_extract_given = bool(data.get("first_extract_given", false))
	# A save from before these: she has been out before, the thread is behind her.
	extracted_once = bool(data.get("extracted_once", true))
	var saved_story: Variant = data.get("story", null)
	story = Story.fresh()
	if saved_story is Dictionary:
		for key in story: story[key] = (saved_story as Dictionary).get(key, story[key])
	else: story = Story.finished_state()
	# A thread finished before 失散干员 (its last goal was the exchange) stays finished.
	if not data.has("dept_lock") and "exchange" in (story.done as Array): story = Story.finished_state()
	kits = {}
	var saved_kits: Dictionary = data.get("kits", {})
	for id in saved_kits:
		# Saves from before tiers hold plain ids: tier 1.
		var kit_id := str(id).get_slice("@", 0)
		var tier := clampi(int(str(id).get_slice("@", 1)) if "@" in str(id) else 1, 1, Economy.INCOME_INDEX.size())
		if FeatureCatalog.KITS.has(kit_id) and int(saved_kits[id]) > 0: kits["%s@%d" % [kit_id, tier]] = int(saved_kits[id])
	for entry in data.get("insurance_queue", []):
		var queued := _fresh(entry.get("item", {}), seen)
		# Saves from before the clock counted contracts left: an hour each.
		var due := legacy_to_real(int(entry["due"])) if entry.has("due") else real_now() + maxi(int(entry.get("left", 1)), 1) * 3600
		if queued: insurance_queue.append({"item": queued, "due": due})
	var racks_in: Dictionary = data.get("racks", {})
	for category in racks:
		racks[category] = clampi(int(racks_in.get(str(category), BaseCatalog.STARTING_RACKS)), BaseCatalog.STARTING_RACKS, BaseCatalog.RACK_SLOTS)
	_load_facilities(data)
	_show_racks()
	board = ContractBoard.new()
	if data.has("contract_board"): board.load_data(data.contract_board)
	elif data.has("orders"): board.migrate_orders(data.orders)
	else: start_board()
	# Saves from before 仓库修订: crates and staging go into the warehouse too.
	var loose: Array[Item] = []
	for entry in data.get("crates", []):
		var item := _fresh(entry.get("item", {}), seen)
		if item: loose.append(item)
	for key in ["shelf", "staging"]:
		for entry in data.get(key, []):
			var item := _fresh(entry, seen)
			if item: loose.append(item)
	place_loose(loose)
	# Mail from loading is old news, not this session's arrivals.
	mailed.clear()

## Saves from before facilities had prestige ranks: each facility gets the
## level that opens what the rank opened, and at least what was built.
func _load_facilities(data: Dictionary) -> void:
	reset_facilities()
	var saved: Variant = data.get("facilities")
	if saved is Dictionary:
		for id in BaseCatalog.FACILITY_ORDER:
			facilities[id] = clampi(int(saved.get(id, BaseCatalog.facility_start(id))), BaseCatalog.facility_start(id), BaseCatalog.facility_max(id))
		if saved.has("hub"):
			for id in data.get("connected", []):
				if str(id) in BaseCatalog.connectable(): connect_facility(str(id))
		else:
			# v1.0 saves (no hub yet): the hub built and everything connected;
			# their exchange was open from the start (v1.1 §七).
			facilities.hub = 1
			facilities.exchange = maxi(1, int(saved.get("exchange", 1)))
			connected.assign(BaseCatalog.connectable())
		return
	var prestige := maxi(int(data.get("prestige", 0)), 0)
	var rank := 0
	for threshold in [20, 60, 120, 200]:
		if prestige >= threshold: rank += 1
	var warehouse := 1 + mini(rank, 3)
	if drone: warehouse = maxi(warehouse, BaseCatalog.DRONE_LEVEL)
	for category in racks: warehouse = maxi(warehouse, int(BaseCatalog.RACK_LEVELS[int(racks[category]) - 1]))
	var outfit := maxi(1 + mini(rank, 3), maxi(int(BaseCatalog.PACK_LEVELS[pack_level]), int(BaseCatalog.SAFE_LEVELS[safe_level])))
	facilities = {"hub": 1, "warehouse": warehouse, "outfit": outfit, "store": 1 + rank, "workshop": 2 if rank >= 3 else 1,
		"lab": 2 if rank >= 4 else (1 if rank >= 2 or not (research.done as Array).is_empty() else 0), "exchange": 1 + rank}
	connected.assign(BaseCatalog.connectable())

## 科研部 state; saves from before it start empty.
func _load_research(data: Dictionary) -> void:
	var saved: Dictionary = data.get("research", {})
	research = {"done": [], "active": [], "projects": {}, "endless": {}, "run": []}
	for id in saved.get("done", []):
		if ResearchCatalog.valid(str(id)) and not str(id) in research.done: research.done.append(str(id))
	for entry in saved.get("active", []):
		if entry is Dictionary and ResearchCatalog.valid(str(entry.get("id", ""))) and not str(entry.id) in research.done:
			research.active.append({"id": str(entry.id), "start": int(entry.get("start", 0)), "end": int(entry.get("end", 0))})
	var projects: Dictionary = saved.get("projects", {})
	for id in projects:
		if ResearchCatalog.PROJECTS.has(str(id)) and int(projects[id]) > 0: research.projects[str(id)] = int(projects[id])
	var endless: Dictionary = saved.get("endless", {})
	for line in endless:
		if ResearchCatalog.ENDLESS.has(str(line)): research.endless[str(line)] = clampi(int(endless[line]), 0, ResearchCatalog.ENDLESS_CAP)
	for id in saved.get("run", []):
		if ResearchCatalog.PROJECTS.has(str(id)): research.run.append(str(id))
	rhodes_rarity = clampi(int(data.get("rhodes_rarity", 0)), 0, 2)
	contract_reroll = bool(data.get("contract_reroll", false))
	stayed = bool(data.get("stayed", false))

## Version 1 had one flat warehouse list; it goes on the shelves, overflow to the mail.
func migrate_v1(stash_data: Array, seen: Dictionary) -> void:
	reset_facilities()
	start_board()
	shelf.clear()
	var loose: Array[Item] = []
	for entry in stash_data:
		var item := _fresh(entry, seen)
		if item: loose.append(item)
	place_loose(loose)

static func _fresh(entry: Dictionary, seen: Dictionary) -> Item:
	var item := Item.from_data(entry)
	if seen.has(item.uid): return null
	seen[item.uid] = true
	return item
