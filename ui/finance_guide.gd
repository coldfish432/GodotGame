class_name FinanceGuide
extends PanelContainer

## 金融档教程 (玩法选择策划案 v0.2, 用户 2026-11-26: 补详细的教程; 按prts口吻，叫玩家博士).
## PRTS speaking to the Doctor, as TutorialCard does. A finance
## save's own steps, shown over the exchange (the field's TutorialCard is off
## there): what each page does, with an objective that ticks itself when she
## does it, or 下一步 for a step that only reads. Progress is the save's
## (BaseState.finance_guide); 跳过教程 ends it. Like TutorialCard, one of the
## places with explanatory text. Only the real game shows it, or a test that
## sets `forced`.

## [id, title, text, objective ("" = read it, 下一步)]
const STEPS := [
	["market", "行情", "欢迎回来，博士。交易所终端已接入。行情页列出各势力收购的大类包，每个包有一条K线，各势力在它的基础上加减自己的基差报价。请在左侧列表切换商品，在上方切换K线周期。", "在行情页选中一个商品"],
	["buy", "现货买入", "博士，在右侧选择势力和数量即可买入现货。货物由企鹅物流运送，按钮上标有运费，运到后存入罗德岛仓库，途中不能拆包或转卖。买价中含点差，与该势力关系越好，价格越低。", "买入一个包"],
	["sell", "现货卖出", "低买高卖是基本原则，博士。价格上涨后，请在同一页卖出仓库里的包；偏好这一类货物的势力报价更高。", "卖出一个包"],
	["fx", "外汇", "外汇页显示十种货币对赤金或对龙门币的汇率。汇率每天通常只波动零点几个百分点，博士可以直接换汇，也可以用差价合约放大收益。各货币利率不同，持有高息货币每天可以收取息差。", "打开外汇页"],
	["cfd", "差价合约", "差价合约不交割实物，只结算涨跌。请选择做多或做空、杠杆和保证金。PRTS 提醒博士：杠杆越高，盈利越快，被强制平仓也越快。外汇差价合约不收手续费，成本只有点差。", "开一笔差价合约"],
	["margin", "维持率与强平", "持仓页显示每笔仓位的盈亏、平仓费用和维持率。维持率跌破 100% 时开始追加保证金倒计时，到下一个 08:00 仍不足将强制平仓；跌破 50% 立即强制平仓。博士开启自动追加后，PRTS 会将保证金补到刚好 100%。", ""],
	["close", "平仓", "博士在持仓页点击平仓后，盈亏将连同保证金一起结算。显示的盈亏已扣除平仓费用，平仓所得即为该数值。", "平掉一笔仓位"],
	["forward", "远期合约", "远期合约需要谈判，博士。调整约定价、数量、期限和杠杆，下方会列出对方倾向的每一项：价格、态度、需求、规模、期限、信誉、保证金等，合计为正才能签约。“让对方开价”可以把价格调到对方刚好接受的位置。按时完成合约，该势力对罗德岛的关系将会提升。", "签一份远期合约"],
	["ship", "企鹅物流交货", "交货合约需由企鹅物流送达。请博士在仓库备齐合约所需的包，在持仓页点击企鹅物流交货，支付运费后装车，10 分钟后送达并按合约价结算。到期前未装车视为违约，保证金将被没收，关系下降。", "用企鹅物流发出一份合约"],
	["relations", "势力关系", "关系页列出罗德岛与九大势力的关系、距下一档还差多少、每日修正和宿敌。关系越高，买价越低，谈判时态度一项越高；大宗买卖和完成合约都会提升关系。", "打开关系页"],
	["stocks", "企业与股票", "企业页是各地区上市企业的股票，价格以龙门币计。博士可以参考市盈率、PEG 和护城河判断价值，持股可以收取分红；新股日历可以申购新股，要约收购在相邻一页。", "买入一支股票"],
	["assets", "资产", "资产页的运营页是罗德岛的每日账单：每天 08:00 从龙门币中扣除运营开销，余额不足时设施将欠费停用。请博士留意。存款页可以存入闲置资金收取利息，信贷页可以借款扩大本金，但每天计息。", "打开资产页"],
	["strategy", "策略", "策略页可以挂载自动交易策略，按规则代替博士买卖，也可以通过回测查看策略过去的表现。", "打开策略页"],
	["news", "新闻", "新闻会推动行情：突发、公告、传闻各有可信度，传闻可能被证实，也可能被辟谣。黑天鹅事件和偶尔没有新闻的闪崩会让价格大幅跳动，PRTS 建议博士为高杠杆仓位留足保证金。", "打开新闻页"],
]
const DONE_TEXT := "交易所操作确认完毕。PRTS 将持续为您提供支援，博士。"
## 用户 2026-11-26: 完成教程或跳过教程后弹窗显示.
const FINISHED_TEXT := "博士已完成全部教程，fx，简单！"
const TICK_SECONDS := 0.8
const DONE_SECONDS := 4.0
const WIDTH := 300.0
## Bottom-left, over the end of the exchange's left list.
const LEFT := 24.0
const BOTTOM := 684.0
## The exchange's pages (ExchangeScreen.TABS).
const TAB_FX := 1
const TAB_NEWS := 3
const TAB_MONEY := 4
const TAB_ASSETS := 5
const TAB_STRATEGY := 7

var game: GameManager
var forced := false
var _index := -1
var _tick_left := 0.0
var _done_left := 0.0
var _next_pressed := false
var _start := {}
var _count: Label
var _title: Label
var _text: Label
var _box: Panel
var _goal: Label
var _goal_row: HBoxContainer
var _next: Button
## The card over the screen once it is finished or skipped.
var finished_card: Control

func _ready() -> void:
	custom_minimum_size = Vector2(WIDTH, 0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var plate := AK.box(AK.PLATE, AK.BLUE, 0, 12)
	plate.border_width_left = 3
	add_theme_stylebox_override("panel", plate)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	column.add_child(head)
	var badge := AK.label("PRTS", 11, AK.INK, AK.en())
	var badge_plate := AK.box(AK.BLUE, Color.TRANSPARENT, 0, 0)
	badge_plate.content_margin_left = 6
	badge_plate.content_margin_right = 6
	badge.add_theme_stylebox_override("normal", badge_plate)
	head.add_child(badge)
	_title = AK.label("", 15, AK.FG)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_count = AK.label("", 11, AK.MUTE, AK.en())
	head.add_child(_count)
	column.add_child(AK.rect(AK.LINE, Vector2.ZERO, Vector2(WIDTH - 24, 1)))
	_text = AK.label("", 13, AK.FG)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.remove_meta("fit_size")
	_text.custom_minimum_size = Vector2(WIDTH - 24, 0)
	column.add_child(_text)
	_goal_row = HBoxContainer.new()
	_goal_row.add_theme_constant_override("separation", 6)
	column.add_child(_goal_row)
	_box = Panel.new()
	_box.custom_minimum_size = Vector2(14, 14)
	_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_goal_row.add_child(_box)
	_goal = AK.label("", 13, AK.FG)
	_goal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_goal_row.add_child(_goal)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override("separation", 6)
	column.add_child(foot)
	_next = AK.button("下一步", "blue", 11)
	_next.pressed.connect(func(): _next_pressed = true)
	foot.add_child(_next)
	var skip := AK.button("跳过教程", "ghost", 11)
	skip.pressed.connect(skip_all)
	foot.add_child(skip)
	visible = false

func skip_all() -> void:
	game.base.finance_guide = STEPS.size()
	_done_left = 0.0
	_tick_left = 0.0
	visible = false
	game.save_base()
	show_finished()

## 博士已完成全部教程: a card in the middle with its one line and 确定.
func show_finished() -> void:
	if is_instance_valid(finished_card): finished_card.queue_free()
	var screen := Control.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_STOP
	get_parent().add_child(screen)
	finished_card = screen
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(shade)
	screen.add_child(AK.rect(AK.PLATE_SOLID, Vector2(390, 270), Vector2(500, 170)))
	var badge := AK.label("PRTS", 11, AK.INK, AK.en())
	var badge_plate := AK.box(AK.BLUE, Color.TRANSPARENT, 0, 0)
	badge_plate.content_margin_left = 6
	badge_plate.content_margin_right = 6
	badge.add_theme_stylebox_override("normal", badge_plate)
	AK.put(screen, badge, Vector2(414, 290))
	AK.put(screen, AK.label(FINISHED_TEXT, 20, AK.FG), Vector2(414, 318))
	var ok := AK.button("确定", "blue", 15)
	ok.pressed.connect(func(): screen.queue_free())
	AK.put(screen, ok, Vector2(414, 374), Vector2(452, 44))

func _process(delta: float) -> void:
	if not is_instance_valid(game) or not game.base.finance() or not (forced or is_instance_valid(game.system_screens)):
		visible = false
		return
	reset_size()
	position = Vector2(LEFT, BOTTOM - size.y)
	if _done_left > 0.0:
		_done_left -= delta
		visible = _done_left > 0.0 and _calm()
		return
	var at := game.base.finance_guide
	if at >= STEPS.size():
		visible = false
		_index = -1
		return
	if _tick_left > 0.0:
		_tick_left -= delta
		if _tick_left <= 0.0: _advance(at)
		return
	if at != _index: _begin(at)
	if _met(str(STEPS[at][0])):
		_tick_left = TICK_SECONDS
		_tick(true)
		return
	visible = _calm()

## Over the exchange or the base, not over a first-sight card or a load.
func _calm() -> bool:
	if game.transitioning or game.modal == "title" or game.modal == "tutorial": return false
	var spot := game.tutorial_spotlight
	return not (is_instance_valid(spot) and not spot.showing.is_empty())

func _advance(at: int) -> void:
	game.base.finance_guide = at + 1
	game.save_base()
	if at + 1 < STEPS.size(): return
	show_finished()
	_done_left = DONE_SECONDS
	_count.text = ""
	_title.text = "教程完成"
	_text.text = DONE_TEXT
	_goal_row.visible = false
	_next.visible = false

## Where each step's check counts from.
func _begin(at: int) -> void:
	_index = at
	_next_pressed = false
	_start = {"kinds": _kinds(), "selected": ExchangeScreen.selected, "held": _held(), "ships": _ships()}
	var reading: bool = str(STEPS[at][3]).is_empty()
	_next.visible = reading
	_count.text = "%d/%d" % [at + 1, STEPS.size()]
	_title.text = STEPS[at][1]
	_text.text = STEPS[at][2]
	_goal.text = STEPS[at][3]
	_goal_row.visible = not reading
	_tick(false)

func _tick(done: bool) -> void:
	_box.add_theme_stylebox_override("panel", AK.box(AK.GREEN if done else Color.TRANSPARENT, AK.GREEN if done else AK.FG, 2, 0))
	_goal.add_theme_color_override("font_color", AK.GREEN if done else AK.FG)

## How many of each kind of entry the exchange's history holds.
func _kinds() -> Dictionary:
	var out := {}
	for h in game.exchange.history: out[str(h.kind)] = int(out.get(str(h.kind), 0)) + 1
	return out

func _more(kind: String) -> bool:
	return int(_kinds().get(kind, 0)) > int((_start.kinds as Dictionary).get(kind, 0))

func _held() -> int:
	var n := 0
	for firm in game.exchange.securities.shares:
		if game.exchange.securities.held(str(firm)) > 0.0: n += 1
	return n

func _ships() -> int:
	return game.exchange.shipments.filter(func(s): return s.has("forward")).size() + game.exchange.forwards.filter(func(f): return f.has("shipping")).size()

func _on_tab(tab: int) -> bool:
	return game.modal == "station" and ExchangeScreen.tab == tab

func _met(id: String) -> bool:
	match id:
		"market": return game.modal == "station" and ExchangeScreen.tab == 0 and ExchangeScreen.selected != str(_start.selected)
		"buy": return _more("buy")
		"sell": return _more("sell")
		"fx": return _on_tab(TAB_FX)
		"cfd": return _more("cfd")
		"close": return _more("closed") or _more("liquidated")
		"forward": return _more("forward")
		"ship": return _ships() > int(_start.ships)
		"relations": return _on_tab(TAB_MONEY)
		"stocks": return _held() > int(_start.held)
		"assets": return _on_tab(TAB_ASSETS)
		"strategy": return _on_tab(TAB_STRATEGY)
		"news": return _on_tab(TAB_NEWS)
	return _next_pressed
