class_name ExchangeScreen
extends RefCounted

## The exchange terminal (喀兰贸易, 势力与交易所策划案_v0_7.md §6), 加工部's
## workshop (§2), and a faction's post in the field (§12). Laid out after
## 《FX 简单!》: account on top, market list left, the chart in the middle,
## the order panel right. Data, state and buttons only (用户: 界面不写说明文字).
## Goods and currencies are two pages (用户 2026-10-25: 实物和货币分为两个界面):
## 行情 the factions' books, 外汇 the ten rate books, the accounts and the changer.

const TABS := ["行情", "外汇", "持仓", "新闻", "关系", "资产", "企业", "策略"]
const PERIODS := ["1m", "5m", "15m", "1h", "4h", "1d", "1w"]
const PERIOD_NAMES := ["1分", "5分", "15分", "1时", "4时", "日", "周"]
## 统一行情修订案: one row a pack; the faction books are its quote table.
const FILTERS := ["全部", "自选", "指数"]
const FX_MODES := ["换汇", "差价"]
## The 外汇 list: every currency against 赤金, or against 龙门币.
const FX_LISTS := ["对赤金", "对龙门币"]
const MODES := ["现货", "挂单", "远期", "差价"]
const TOP := BaseScreens.TOP
const BOTTOM := BaseScreens.BOTTOM

static var tab := 0
## The 追加保证金 card: the position's id (-1 none) and the typed amount.
static var margin_card := -1
static var margin_amount := 0.0
static var selected := ""
## The 外汇 page: its book, mode and the changer's two sides.
static var fx_selected := FactionCatalog.FX
static var fx_mode := 0
## 货币与资金流修订案 v0.2 §12.1: 对龙门币 first (龙门币 as the dollar); 对赤金 keeps its name.
static var fx_list := 1
static var fx_from := "lmd"
static var fx_to := "gold"
static var period := 2
static var filter := 0
static var mode := 0
# Order panel state.
static var pick := 0
static var order_kind := 0          # 0 限价卖, 1 止损卖, 2 限价买, 3 条件卖
static var order_term := 1
static var order_offset := 0.0      # % from the current price
static var qty := 5
## 现货 amounts she typed, by "sell:<market>", "buy:<material>", "fuel" (用户 2026-11-25).
static var spot_qty := {}
static var fwd_material := 0
## The proposed price against the faction's fair one, in % (谈判, v0.2 §4.2).
static var fwd_offset := 0.0
static var fwd_deliver := true
static var fwd_term := 1
static var lev := 1
static var cfd_dir := 1
static var cfd_margin := 5000.0
static var cfd_margin_currency := "lmd"
static var bars := 1
static var ship_pick := 0
static var ship_to := 0

## A compact segmented control: AK.toggle's look, sized to fit `width`.
static func _seg(names: Array, current: int, on_pick: Callable, size: int = 12, width: float = 0.0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	var each := (width / names.size()) if width > 0.0 else maxf(44.0, 12.0 + size * 0.62 * 4)
	for i in range(names.size()):
		var b := AK.button(str(names[i]), "paper" if i == current else "plain", size)
		b.custom_minimum_size = Vector2(each, 28)
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.tooltip_text = str(names[i])
		var index := i
		b.pressed.connect(func(): on_pick.call(index))
		row.add_child(b)
	return row

static func _redraw(menu: FieldMenu) -> void:
	build(menu)

## Why the player may not act here (a read-only terminal, 交易终端策划案 §0-3), "" if they may.
static var _blocked := ""

static func build(menu: FieldMenu) -> void:
	var game := menu.game
	var ex := game.exchange
	_blocked = game.trade_block()
	var stage := BaseScreens.shell(menu, "交易所", "EXCHANGE · KARLAN TRADE", TABS, tab, func(i):
		tab = i
		margin_card = -1
		if i == 3: game.market.mark_read()
		build(menu), "MARKET",
		[["lmd", Economy.format(game.gold)], ["gold", Economy.format(ex.home_bars())]])
	_account_bar(stage, game)
	_app_corner(menu, stage)
	if not ex.unlocked():
		# The standing the exchange waits for, as at its build site (用户 2026-10-24).
		var gate: Dictionary = BaseCatalog.FACILITIES.exchange.gate
		BaseScreens.gate_bar(stage, game, str(gate.faction), int(gate.rank), Vector2(240, 330), 800)
		return
	match tab:
		0: _market_page(menu, stage)
		1: _fx_page(menu, stage)
		2: _positions_page(menu, stage)
		3: _news_page(menu, stage)
		4: _money_page(menu, stage)
		# 罗德岛运营与资产管理策划案 §6.
		5: AssetsScreen.assets_page(menu, stage)
		6: AssetsScreen.firms_page(menu, stage)
		7: AssetsScreen.strategies_page(menu, stage)

## Top right, under the money: the terminal's state (可交易 / 只读 · …), or in
## the game the button that opens the ticker (§1).
static func _app_corner(menu: FieldMenu, stage: Control) -> void:
	var game := menu.game
	if game.app_mode.is_empty():
		var b := AK.button("盯盘小窗", "plain", 11)
		b.pressed.connect(func(): game.launch_app("ticker"))
		AK.put(stage, b, Vector2(1160, TOP + 2), Vector2(100, 26))
		return
	AK.put(stage, AK.tag(_blocked if not _blocked.is_empty() else "可交易", AK.SP if not _blocked.is_empty() else AK.GREEN), Vector2(1160, TOP + 5))

## A button that changes the account: off while read-only.
static func _act(b: Button) -> Button:
	if not _blocked.is_empty(): b.disabled = true
	return b

static func _account_bar(stage: Control, game: GameManager) -> void:
	var ex := game.exchange
	stage.add_child(AK.rect(AK.PLATE_2, Vector2(16, TOP), Vector2(1248, 30)))
	var line := MarketWidgets.live(func():
		return "龙门币 %s   赤金 %s   待还贷款 %s   保证金 %s   浮动盈亏 %s   账户总值 %s   龙门币 / 赤金 %.1f" % [
			Economy.format(game.gold), Economy.format(ex.home_bars()), Economy.format(ex.loan), Economy.format(roundi(ex.margin_total())),
			("+" if ex.floating() >= 0 else "") + Economy.format(roundi(ex.floating())), Economy.format(roundi(ex.account_value())), Economy.fx], 13)
	AK.put(stage, line, Vector2(28, TOP + 6))

# --- 行情 -------------------------------------------------------------------------------

## The goods page's list: the pack lines (no rate books: they are on 外汇).
static func _list_ids(game: GameManager) -> Array:
	var out: Array = []
	match filter:
		1:
			for w in game.exchange.watch:
				if Currencies.is_fx(w): continue
				var id := _row_of(game, w)
				if not out.has(id): out.append(id)
		2:
			for f in FactionCatalog.trading():
				if not FactionCatalog.info(f).get("field_only", false): out.append("comp:" + f)
			for r in RegionCatalog.ORDER: out.append(MarketRegions.index_id(r))
		_:
			for cat in game.market.lines: out.append(str(cat))
	return out

## A list row for a market: a faction book shows as its pack's line.
static func _row_of(game: GameManager, id: String) -> String:
	if game.market.books.has(id) and not Currencies.is_fx(id): return str(FactionCatalog.split(id)[1])
	return id

## The faction book to trade a pack at: the one already picked if it trades
## the pack, else the first that is not field-only.
static func _venue_for(game: GameManager, cat: String) -> String:
	var quotes: Array = game.market.quotes_all(cat)
	if quotes.is_empty(): return cat
	var keep := "%s:%s" % [_faction(), cat] if game.market.books.has(selected) else ""
	if quotes.has(keep): return keep
	for q in quotes:
		if not FactionCatalog.info(str(FactionCatalog.split(str(q))[0])).get("field_only", false): return str(q)
	return str(quotes[0])

static func _market_page(menu: FieldMenu, stage: Control) -> void:
	var game := menu.game
	AK.put(stage, _seg(FILTERS, filter, func(i): filter = i; build(menu), 11, 330.0), Vector2(16, TOP + 36))
	var list := MarketWidgets.MarketList.new()
	list.game = game
	list.ids = _list_ids(game)
	if game.market.is_line(selected): selected = _venue_for(game, selected)
	if selected.is_empty() or Currencies.is_fx(selected) or not (game.market.books.has(selected) or _is_index(selected)):
		var first := str(list.ids[0]) if not list.ids.is_empty() else str(game.market.lines.keys()[0])
		selected = _venue_for(game, first) if game.market.is_line(first) else first
	list.selected = _row_of(game, selected)
	list.on_pick = func(id):
		selected = _venue_for(game, str(id)) if game.market.is_line(str(id)) else str(id)
		pick = 0
		fwd_material = 0
		build(menu)
	AK.put(stage, list, Vector2(16, TOP + 78), Vector2(330, BOTTOM - TOP - 78))
	# Chart: the pack's one line (统一行情修订案).
	var x := 356.0
	var row_id := _row_of(game, selected)
	AK.put(stage, AK.label(Exchange.cfd_name(row_id), 18, AK.FG), Vector2(x, TOP + 38))
	var star := AK.button("★ 自选" if game.exchange.watch.has(row_id) or game.exchange.watch.has(selected) else "☆ 自选", "plain", 11)
	star.pressed.connect(func():
		if game.exchange.watch.has(selected) and selected != row_id: game.exchange.toggle_watch(selected)
		else: game.exchange.toggle_watch(row_id)
		game.save_base()
		build(menu))
	AK.put(stage, star, Vector2(x + 510, TOP + 38), Vector2(80, 26))
	AK.put(stage, _seg(PERIOD_NAMES, period, func(i): period = i; build(menu), 10, 590.0), Vector2(x, TOP + 70))
	var chart := KLineChart.new()
	chart.game = game
	chart.market_id = row_id
	chart.period = PERIODS[period]
	var chart_h := 330.0 if _is_index(selected) else 250.0
	AK.put(stage, chart, Vector2(x, TOP + 104), Vector2(590, chart_h))
	var y := TOP + 104 + chart_h + 8
	if _is_index(selected):
		var info := MarketWidgets.live(func(): return _quote_line(game), 12, AK.MUTE)
		AK.put(stage, info, Vector2(x, y))
		y += 22
	else: y = _quote_table(menu, stage, Vector2(x, y), 590)
	var ticker := MarketWidgets.live(func():
		var n: Array = game.market.news
		return ("PRTS 快讯：" + str(n[-1].title)) if not n.is_empty() else "", 12, AK.CYAN)
	AK.put(stage, ticker, Vector2(x, y))
	_recent_news(stage, game, Vector2(x, y + 26), 590, clampi(int((BOTTOM - y - 26) / 20.0), 1, 5))
	_order_panel(menu, stage, Vector2(956, TOP + 36))

## The pack's faction books (统一行情修订案 v0.2 §5): who, currency, bid, ask,
## basis, quota, state; a click trades there. Returns the y below it.
static func _quote_table(menu: FieldMenu, stage: Control, at: Vector2, width: float) -> float:
	var game := menu.game
	var cat := str(FactionCatalog.split(selected)[1])
	var cols := [0.0, 150.0, 230.0, 310.0, 390.0, 470.0]
	var heads := ["势力", "币种", "买", "卖", "基差", "状态"]
	for k in range(heads.size()):
		AK.put(stage, AK.label(heads[k], 11, AK.MUTE), at + Vector2(cols[k] + 6, 0))
	var y := at.y + 18
	for q in game.market.quotes_all(cat):
		var quote := str(q)
		var faction := str(FactionCatalog.split(quote)[0])
		var on := quote == selected
		var row := Button.new()
		row.flat = true
		row.focus_mode = Control.FOCUS_NONE
		row.add_theme_stylebox_override("normal", AK.box(Color("313a41") if on else Color(0, 0, 0, 0.0), AK.LINE if on else Color(0, 0, 0, 0.0), 1))
		row.add_theme_stylebox_override("hover", AK.box(Color("262d33"), AK.LINE, 1))
		row.add_theme_stylebox_override("pressed", AK.box(Color("313a41"), AK.HOLO, 1))
		row.set_meta("quote", quote)
		row.pressed.connect(func(): selected = quote; pick = 0; fwd_material = 0; build(menu))
		AK.put(stage, row, Vector2(at.x, y), Vector2(width, 21))
		var name := FactionCatalog.name_of(faction)
		if FactionCatalog.info(faction).get("field_only", false): name += " · 局内据点"
		# Each column keeps to its width: a long (English) name shrinks, then is cut.
		AK.put(stage, _clip(AK.label(name, 12, AK.FG if on else AK.MUTE)), Vector2(at.x + cols[0] + 6, y + 2), Vector2(cols[1] - cols[0] - 10, 18))
		AK.put(stage, _clip(AK.label(Currencies.name_of(FactionCatalog.currency(faction)), 11, AK.MUTE)), Vector2(at.x + cols[1] + 6, y + 3), Vector2(cols[2] - cols[1] - 10, 16))
		var cells := [
			[cols[2], func(): return pack_price(game.market.bid(quote) * MarketState.display_scale(quote), FactionCatalog.currency(faction))],
			[cols[3], func(): return pack_price(game.market.ask(quote) * MarketState.display_scale(quote), FactionCatalog.currency(faction))],
			[cols[4], func(): return "%+.1f%%" % (game.market.basis(quote) * 100.0)],
			[cols[5], func(): return "暂停收货" if game.market.halted(quote) else ("活跃" if game.market.active(faction) else "盘口薄")],
		]
		for c in cells:
			var l := MarketWidgets.live(c[1], 11, AK.FG if on else AK.MUTE)
			l.add_theme_font_override("font", AK.en() if float(c[0]) < cols[5] else AK.cn())
			AK.put(stage, l, Vector2(at.x + float(c[0]) + 6, y + 3))
		y += 22
	return y + 6

## A label held to the size it is put at: AK.fit shrinks it first, the rest is cut.
static func _clip(l: Label) -> Label:
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l

## One pack at a book's level in the faction's money: 龙门币 whole, others to 0.01.
static func pack_price(lmd: float, currency: String) -> String:
	if currency == "lmd": return Economy.format(roundi(lmd))
	return "%.2f" % Exchange.from_lmd(currency, lmd)

## A faction composite or a regional index: no goods, no spot or orders.
static func _is_index(id: String) -> bool:
	return id.begins_with("comp:") or id.begins_with("reg:")

static func _quote_line(game: GameManager) -> String:
	var m := game.market
	if selected.begins_with("comp:"): return "综合指数 %.2f   本日 %+.2f%%" % [game.exchange.cfd_price(selected), MarketWidgets.change_of(game, selected) * 100]
	if selected.begins_with("reg:"): return "地区指数 %.2f   本日 %+.2f%%" % [game.exchange.cfd_price(selected), MarketWidgets.change_of(game, selected) * 100]
	var faction: String = FactionCatalog.split(selected)[0]
	var cur := FactionCatalog.currency(faction)
	return "买 %s   卖 %s   价差 %.1f%%   深度 %s   手续费 %.1f%%   %s" % [pack_price(m.bid(selected) * MarketState.display_scale(selected), cur), pack_price(m.ask(selected) * MarketState.display_scale(selected), cur), m.spread(selected) * 100,
		Economy.format(roundi(m.depth(selected))), game.exchange.remote_fee(faction, selected) * 100,
		"暂停收货" if m.halted(selected) else ("活跃" if m.active(faction) else "盘口薄")]

static func _recent_news(stage: Control, game: GameManager, at: Vector2, width: float, count: int) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var news: Array = game.market.news.slice(maxi(0, game.market.news.size() - count))
	news.reverse()
	for n in news: box.add_child(_news_row(game, n, width))
	AK.put(stage, box, at, Vector2(width, 0))

## A headline's moves by pack only (用户 2026-11-25: 只标某某包, no "@ 势力"):
## "源石包 ↑"; a pack pushed both ways shows ↕. Three at most, then "…".
static func news_arrows(moves: Dictionary) -> Array[String]:
	var ups := {}
	var downs := {}
	var order: Array[String] = []
	for m in moves.keys():
		var parts := FactionCatalog.split(str(m))
		var pack := Packs.pack_for(parts[1]) if not parts[1].is_empty() else ""
		var name := pack if not pack.is_empty() else FactionCatalog.market_name(str(m))
		if not name in order: order.append(name)
		if int(moves[m]) > 0: ups[name] = true
		elif int(moves[m]) < 0: downs[name] = true
	var out: Array[String] = []
	for name in order.slice(0, 3):
		out.append(name + (" ↕" if ups.has(name) and downs.has(name) else (" ↑" if ups.has(name) else " ↓")))
	if order.size() > 3: out.append("…")
	return out

static func _news_row(game: GameManager, n: Dictionary, width: float) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var colour: Color = {"swan": AK.RED, "announce": AK.SP, "rumor": AK.SPECIAL, "flash": AK.GREEN}.get(str(n.kind), AK.CYAN)
	var when := MarketState.stamp(int(n.t))
	row.add_child(AK.label(when, 11, AK.MUTE, AK.en()))
	row.add_child(AK.tag(MarketEvents.KIND_NAMES.get(str(n.kind), "快讯") if str(n.kind) != "flash" else "限时", colour))
	var title := str(n.title)
	# Which markets it moves, and which way (§6.1: 方向箭头).
	var moves: Dictionary = n.get("moves", {})
	var arrows := news_arrows(moves)
	if not arrows.is_empty(): title += "  ·  " + "  ".join(arrows)
	if not str(n.get("cred", "")).is_empty(): title += "  ·  可信度 " + str(n.cred)
	if not str(n.get("status", "")).is_empty(): title += "  ·  " + str(n.status)
	if n.has("peek") and str(n.get("status", "")) == "待证实": title += "  ·  耳目：" + str(n.peek)
	if not str(n.get("cause", "")).is_empty(): title += "  ·  ← " + str(n.cause)
	var l := AK.label(title, 12, AK.FG if n.get("unread", false) else AK.MUTE)
	l.clip_text = true
	l.custom_minimum_size.x = width - 150
	row.add_child(l)
	# 鼠王's 下城区耳目 (势力特供策划案 §二): learn a rumor's truth before it settles.
	if str(n.get("status", "")) == "待证实" and not n.has("peek") and game.material_count(GameManager.SPECIAL_EARS) > 0:
		l.custom_minimum_size.x = width - 210
		var b := _act(AK.button("耳目", "yellow", 11))
		b.disabled = b.disabled or not game.peek_refusal(n).is_empty()
		b.pressed.connect(func():
			game.peek_rumor(n)
			var menu := game.menu
			if is_instance_valid(menu) and menu.visible: menu._refresh())
		row.add_child(b)
	return row

# --- The order panel ----------------------------------------------------------------------

static func _order_panel(menu: FieldMenu, stage: Control, at: Vector2) -> void:
	var game := menu.game
	stage.add_child(AK.rect(AK.PLATE_2, at, Vector2(308, BOTTOM - at.y)))
	AK.put(stage, _seg(MODES, mode, func(i): mode = i; build(menu), 12, 292.0), at + Vector2(8, 8))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	AK.put(stage, body, at + Vector2(10, 52), Vector2(288, 0))
	match mode:
		0: _spot_form(menu, body)
		1: _order_form(menu, body)
		2: _forward_form(menu, body)
		# A pack is traded on its line (统一行情): the faction book picked is its venue.
		3: _cfd_form(menu, body, _row_of(game, selected))
	TutorialSpotlight.screen(game, ["交易所", "交易所/行情", "交易所/行情/" + MODES[mode]])  # i18n: skip
	# Alerts at ±2% of now.
	var alert := HBoxContainer.new()
	for op in [">=", "<="]:
		alert.add_child(_alert_button(menu, selected, op))
	AK.put(stage, alert, Vector2(at.x + 10, BOTTOM - 40))

## An alert at ±2% of now on `id`.
static func _alert_button(menu: FieldMenu, id: String, op: String) -> Button:
	var game := menu.game
	var b := AK.button("提醒 %s %s" % [op, KLineChart._fmt(game.exchange.cfd_price(id) * (1.02 if op == ">=" else 0.98))], "plain", 11)
	b.pressed.connect(func():
		game.exchange.add_alert(id, op, game.exchange.cfd_price(id) * (1.02 if op == ">=" else 0.98))
		game.save_base()
		build(menu))
	return b

static func _faction() -> String:
	if Currencies.is_fx(selected): return ""
	if selected.begins_with("comp:"): return selected.substr(5)
	if selected.begins_with("reg:"): return ""
	return FactionCatalog.split(selected)[0]

static func _category() -> String:
	return "" if Currencies.is_fx(selected) or _is_index(selected) else FactionCatalog.split(selected)[1]

## A choice among things (商品, 物品, 货物, 送往): ◀ the name ▶ (用户 2026-10-21).
static func _picker(parent: Node, caption: String, value: String, on_prev: Callable, on_next: Callable) -> void:
	_stepper(parent, caption, value, on_prev, on_next, true)

## An amount she can type (用户 2026-10-21: 改为能输入数字，赤金、龙门币都可以小数后二位):
## − [value] +, `decimals` places, at least `lo`; − and + move by `step`.
## Enter or leaving the field sets it through on_set(value). `suffix` follows.
## With `all` (用户 2026-10-21: 添加全部选项) a 全部 button sets it to all.call().
static func _number(parent: Node, caption: String, value: float, decimals: int, step: float, lo: float, on_set: Callable, suffix: String = "", all: Callable = Callable()) -> LineEdit:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var c := AK.label(caption, 12, AK.MUTE)
	c.custom_minimum_size.x = 64
	row.add_child(c)
	var put := func(v: float): on_set.call(maxf(lo, snappedf(v, pow(10.0, -decimals))))
	var minus := AK.button("−", "plain", 13)
	minus.custom_minimum_size = Vector2(30, 26)
	minus.pressed.connect(func(): put.call(value - step))
	row.add_child(minus)
	var field := typed_field(value, decimals, put)
	field.custom_minimum_size = Vector2(120, 26)
	row.add_child(field)
	var plus := AK.button("+", "plain", 13)
	plus.custom_minimum_size = Vector2(30, 26)
	plus.pressed.connect(func(): put.call(value + step))
	row.add_child(plus)
	if all.is_valid():
		var whole := AK.button("全部", "plain", 12)
		whole.custom_minimum_size = Vector2(44, 26)
		whole.pressed.connect(func(): put.call(floorf(float(all.call()) * pow(10.0, decimals)) / pow(10.0, decimals)))
		row.add_child(whole)
	if not suffix.is_empty(): row.add_child(AK.label(suffix, 12, AK.MUTE))
	parent.add_child(row)
	_fit_field(parent, row, c, field)
	return field

## The typed box itself: shows `value` with `decimals` places; Enter or leaving
## it calls on_set(number) when she typed a different one.
static func typed_field(value: float, decimals: int, on_set: Callable) -> LineEdit:
	var field := LineEdit.new()
	field.text = number_text(value, decimals)
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.add_theme_font_override("font", AK.en())
	field.add_theme_font_size_override("font_size", 13)
	field.add_theme_color_override("font_color", AK.FG)
	field.add_theme_stylebox_override("normal", AK.box(Color(0, 0, 0, 0.45), AK.LINE, 1))
	field.add_theme_stylebox_override("focus", AK.box(Color(0, 0, 0, 0.6), AK.HOLO, 1))
	field.select_all_on_focus = true
	# Deferred: leaving the box by a click lands while the GUI is busy with that
	# click, and on_set rebuilds the page (it left the panel half built).
	var commit := func(_t = ""):
		var v := parse_number(field.text)
		if is_nan(v) or is_equal_approx(v, value):
			field.text = number_text(value, decimals)
			return
		on_set.call_deferred(v)
	field.text_submitted.connect(commit)
	field.focus_exited.connect(commit)
	return field

## A whole-number box for a row that places its own − and + (用户 2026-11-25).
static func count_field(value: int, on_set: Callable) -> LineEdit:
	var field := typed_field(value, 0, on_set)
	field.custom_minimum_size = Vector2.ZERO
	return field

## The typed field gives way when the row would run past its column (the
## order panel is 288 wide; 用户 2026-10-23: 修复界面超出): 120 at most, 64
## at least; below that the caption column drops to its text's width.
static func _fit_field(parent: Node, row: HBoxContainer, caption: Label, field: LineEdit) -> void:
	var room := (parent as Control).custom_minimum_size.x if parent is Control else 0.0
	if room <= 0.0: return
	var others := row.get_combined_minimum_size().x - field.get_combined_minimum_size().x
	if room - others < 64.0:
		caption.custom_minimum_size.x = 0.0
		others = row.get_combined_minimum_size().x - field.get_combined_minimum_size().x
	field.custom_minimum_size.x = clampf(room - others, 48.0, 120.0)

## "1,234.50" with `decimals` places (none for counts).
static func number_text(v: float, decimals: int) -> String:
	if decimals <= 0: return Economy.format(roundi(v))
	var whole := Economy.format(int(floor(absf(v) + 0.0000001)))
	var cents := ("%.*f" % [decimals, absf(v)]).split(".")[1]
	return ("-" if v < 0 else "") + whole + "." + cents

## What she typed as a number (commas and spaces allowed); NAN if not one.
static func parse_number(text: String) -> float:
	var s := text.replace(",", "").replace(" ", "").strip_edges()
	return s.to_float() if s.is_valid_float() else NAN

static func _stepper(parent: Node, caption: String, value: String, on_minus: Callable, on_plus: Callable, arrows: bool = false) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var c := AK.label(caption, 12, AK.MUTE)
	c.custom_minimum_size.x = 64
	row.add_child(c)
	var minus := AK.button("◀" if arrows else "−", "plain", 13)
	minus.custom_minimum_size = Vector2(30, 26)
	minus.pressed.connect(on_minus)
	row.add_child(minus)
	var v := AK.label(value, 13, AK.FG, AK.en())
	v.custom_minimum_size.x = 120
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(v)
	var plus := AK.button("▶" if arrows else "+", "plain", 13)
	plus.custom_minimum_size = Vector2(30, 26)
	plus.pressed.connect(on_plus)
	row.add_child(plus)
	parent.add_child(row)

static func _go(parent: Node, text: String, enabled: bool, on_press: Callable, kind: String = "blue") -> void:
	if not _blocked.is_empty() and enabled:
		enabled = false
		text = _blocked
	var b := AK.button(text, kind if enabled else "plain", 13)
	b.custom_minimum_size = Vector2(288, 34)
	b.disabled = not enabled
	b.pressed.connect(on_press)
	parent.add_child(b)

## The packs of `category` she holds (the terminal trades packs only, 交易包修订案 §6).
static func _matching_items(game: GameManager, category: String) -> Array[Item]:
	var out: Array[Item] = []
	for item in game.deliverable_items():
		if Packs.is_pack(item.material_id) and FactionCatalog.category_of(item) == category: out.append(item)
	return out

static func _spot_form(menu: FieldMenu, body: VBoxContainer) -> void:
	var game := menu.game
	var ex := game.exchange
	if _is_index(selected):
		body.add_child(AK.label("选择商品市场", 12, AK.MUTE))
		return
	var faction := _faction()
	var category := _category()
	# The faction's name is long in English; the small subtitle would only repeat it.
	body.add_child(AK.section("卖给" + FactionCatalog.name_of(faction), "" if I18n.is_english() else "SELL"))
	# Fuel sells by the barrel out of the warehouse's cans (燃料储备修订案 v0.6 §2).
	if Packs.is_barrel(Packs.pack_for(category)):
		_fuel_sell_row(menu, body, faction)
	var items := _matching_items(game, category)
	if items.is_empty() and not Packs.is_barrel(Packs.pack_for(category)): body.add_child(AK.label("可卖 0", 12, AK.MUTE))
	if not items.is_empty():
		var held := 0
		for item in items: held += item.quantity
		var key := "sell:" + selected
		var n := clampi(int(spot_qty.get(key, held)), 1, held)
		body.add_child(AK.label("%s  %s %d" % [items[0].display_name(), "持有", held], 11, AK.FG))
		_number(body, "数量", n, 0, 1, 1, func(v): spot_qty[key] = clampi(int(v), 1, held); build(menu), "", func(): return held)
		var q := ex.quote_sell_count(items, faction, n, true)
		var fare_out := ex.fare_of(Exchange.lmd_eq(str(q.currency), float(q.net))) if q.ok else 0
		_go(body, "卖出 ×%d  →  %s  ·  运费 %s" % [n, Exchange.format_money(str(q.currency), float(q.net)), Economy.format(fare_out)] if q.ok else str(q.why), q.ok, func():
			if ex.sell_count(items, faction, n, true) > 0: game.save_base()
			build(menu))
	body.add_child(AK.section("买入", "" if I18n.is_english() else "BUY"))
	var shelf: Array = FactionCatalog.packs_sold(faction).filter(func(p): return Packs.category_of(p) == category)
	# 势力特供 are sold at 可露希尔 now (用户 2026-11-25), not here.
	for material in shelf:
		var q := ex.quote_buy(faction, material)
		if not q.ok: continue
		body.add_child(AK.label("%s  %s" % [material, Exchange.format_money(str(q.currency), float(q.unit))], 11, AK.FG))
		var key := "buy:" + str(material)
		var n := maxi(1, int(spot_qty.get(key, 1)))
		_number(body, "数量", n, 0, 1, 1, func(v): spot_qty[key] = maxi(1, int(v)); build(menu))
		var cost := float(q.unit) * n * (1.0 + ex.remote_fee(faction, str(q.market)))
		var chosen_material: String = material
		var fare_in := ex.fare_of(Exchange.lmd_eq(str(q.currency), cost))
		_go(body, "买入 ×%d  →  %s  ·  运费 %s" % [n, Exchange.format_money(str(q.currency), cost), Economy.format(fare_in)], true, func():
			if ex.buy_material(faction, chosen_material, n): game.save_base()
			build(menu))
	# Flash offers on this faction.
	for offer in game.market.flash:
		if offer.faction != faction: continue
		var tag := "限时%s %s ×%.2f" % ["收购" if offer.kind == "buy" else "抛售", FactionCatalog.CATEGORIES.get(offer.get("category", ""), str(offer.get("material", ""))), float(offer.mult)]
		body.add_child(MarketWidgets.live(func(): return "%s   %ds" % [tag, BaseState.real_left(int(offer.until))], 12, AK.GREEN))
		var id := int(offer.id)
		var key := "flash:%d" % id
		if offer.kind == "buy":
			var goods := _matching_items(game, str(offer.category))
			if goods.is_empty(): continue
			var held := 0
			for item in goods: held += item.quantity
			var most := mini(held, ex.flash_room(id, goods[0].material_id))
			if most <= 0: continue
			var n := clampi(int(spot_qty.get(key, most)), 1, most)
			_number(body, "数量", n, 0, 1, 1, func(v): spot_qty[key] = clampi(int(v), 1, most); build(menu), "", func(): return most)
			_go(body, "卖出 %s ×%d" % [goods[0].display_name(), n], true, func():
				if ex.sell_count_to_flash(id, goods, n) > 0: game.save_base()
				build(menu), "yellow")
		else:
			var most := int(offer.left)
			if most <= 0: continue
			var n := clampi(int(spot_qty.get(key, mini(5, most))), 1, most)
			_number(body, "数量", n, 0, 1, 1, func(v): spot_qty[key] = clampi(int(v), 1, most); build(menu), "", func(): return most)
			_go(body, "买入 %s ×%d" % [offer.material, n], true, func():
				if ex.buy_from_flash(id, n): game.save_base()
				build(menu), "yellow")

## 燃料桶 held in the warehouse's cans, and how many to sell (用户 2026-11-25: 可自填数字).
static func _fuel_sell_row(menu: FieldMenu, body: VBoxContainer, faction: String) -> void:
	var game := menu.game
	var ex := game.exchange
	var held := ex.barrels_held()
	body.add_child(AK.label("%s  %s %d" % [Fuel.BARREL, "持有", held], 11, AK.FG))
	if held <= 0: return
	var n := clampi(int(spot_qty.get("fuel", 1)), 1, held)
	_number(body, "数量", n, 0, 1, 1, func(v): spot_qty["fuel"] = clampi(int(v), 1, held); build(menu), "", func(): return held)
	var q := ex.quote_fuel(faction, n)
	_go(body, "卖出 ×%d  →  %s" % [n, Exchange.format_money(str(q.currency), float(q.net))] if q.ok else str(q.why), q.ok, func():
		if ex.sell_fuel(faction, n): game.save_base()
		build(menu))

static func _order_form(menu: FieldMenu, body: VBoxContainer) -> void:
	var game := menu.game
	var ex := game.exchange
	if _is_index(selected):
		body.add_child(AK.label("选择商品市场", 12, AK.MUTE))
		return
	var faction := _faction()
	var category := _category()
	body.add_child(_seg(["限价卖", "止损卖", "限价买", "条件卖"], order_kind, func(i): order_kind = i; build(menu), 11, 288.0))
	var now := game.market.price(selected)
	var price := now * (1.0 + order_offset / 100.0)
	_number(body, "价格", price, 2, now * 0.01, 0.01, func(v): order_offset = (v / maxf(now, 0.01) - 1.0) * 100.0; build(menu), "%+.0f%%" % order_offset)
	body.add_child(_seg(["当日", "1日", "3日", "7日", "结算"], order_term, func(i): order_term = i; build(menu), 10, 288.0))
	var term: String = ["session", "1d", "3d", "7d", "settle"][order_term]
	if order_kind == 2:
		var material := Packs.pack_for(category)
		if material.is_empty():
			body.add_child(AK.label("不出售", 12, AK.MUTE))
			return
		body.add_child(AK.label(material, 12, AK.FG))
		_number(body, "数量", qty, 0, 1, 1, func(v): qty = int(v); build(menu))
		_go(body, "挂单", true, func():
			if ex.place_buy_order(faction, material, qty, price, term): game.save_base()
			build(menu))
		return
	var items := _matching_items(game, category)
	if items.is_empty():
		body.add_child(AK.label("可卖 0", 12, AK.MUTE))
		return
	var item: Item = items[posmod(pick, items.size())]
	_picker(body, "物品", item.display_name() + item.stack_suffix(), func(): pick -= 1; build(menu), func(): pick += 1; build(menu))
	if order_kind == 3:
		var watched: Array = ex.watch.filter(func(w): return game.market.books.has(w))
		if watched.is_empty():
			body.add_child(AK.label("自选 0", 12, AK.MUTE))
			return
		var w: String = watched[0]
		body.add_child(AK.label("条件：%s ≥ %.2f" % [FactionCatalog.market_name(w), game.market.price(w) * (1.0 + order_offset / 100.0)], 11, AK.FG))
		_go(body, "挂条件单", true, func():
			if ex.place_conditional(w, ">=", game.market.price(w) * (1.0 + order_offset / 100.0), item, faction, term): game.save_base()
			build(menu))
		return
	var kind := "limit" if order_kind == 0 else "stop"
	_go(body, "挂单", true, func():
		if ex.place_sell_order(item, faction, kind, price, term): game.save_base()
		build(menu))

static func _forward_form(menu: FieldMenu, body: VBoxContainer) -> void:
	var game := menu.game
	var ex := game.exchange
	var faction := _faction()
	if faction.is_empty():
		body.add_child(AK.label("选择势力市场", 12, AK.MUTE))
		return
	# 交易包报价与实物合约谈判修订案 v0.2 §5: the pack picked on the left.
	var material := Packs.pack_for(_category())
	if material.is_empty() or not Exchange.forward_side_refusal(faction, material, fwd_deliver).is_empty():
		body.add_child(AK.label("不签合约", 12, AK.MUTE))
		return
	body.add_child(AK.label("%s · %s" % [material, FactionCatalog.name_of(faction)], 12, AK.FG))
	body.add_child(_seg(["交货合约", "收货合约"], 0 if fwd_deliver else 1, func(i): fwd_deliver = i == 0; fwd_offset = 0.0; build(menu), 11, 288.0))
	body.add_child(_seg(Exchange.TERM_NAMES, fwd_term, func(i): fwd_term = i; build(menu), 10, 288.0))
	_lev_seg(menu, body, "goods")
	_number(body, "数量", qty, 0, 1, 1, func(v): qty = int(v); build(menu), "", func(): return maxi(1, game.material_count(material)))
	var currency := FactionCatalog.currency(faction)
	var fair := ex.forward_price(faction, material, fwd_term, fwd_deliver)
	fwd_offset = clampf(fwd_offset, -Exchange.PRICE_RANGE * 100.0, Exchange.PRICE_RANGE * 100.0)
	var k := fair * (1.0 + fwd_offset / 100.0)
	_number(body, "约定价", k, 2, maxf(0.01, fair * 0.005), 0.01, func(v): fwd_offset = (v / maxf(fair, 1e-6) - 1.0) * 100.0; build(menu), "%+.1f%%" % fwd_offset)
	var terms := ex.forward_terms(faction, material, qty, fwd_term, fwd_deliver, lev, k)
	var notional := k * qty
	body.add_child(AK.label("名义 %s   保证金 %s   开仓费 %s" % [Exchange.format_money(currency, notional), Exchange.format_money(currency, notional / lev), Exchange.format_money(currency, notional * Exchange.FORWARD_FEE)], 11, AK.MUTE))
	body.add_child(AK.label("企鹅物流运费 %s" % Economy.format(int(terms.fare)), 11, AK.MUTE))
	# 倾向: each factor and the sum (十字军之王3 / 战锤3).
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 1)
	for f in terms.factors:
		if int(f[1]) == 0 and not str(f[0]) in ["价格", "态度"]: continue
		var nm := AK.label(str(f[0]), 11, AK.MUTE)
		nm.custom_minimum_size.x = 84
		grid.add_child(nm)
		var v := AK.label("%+d" % int(f[1]), 11, KLineChart.UP if int(f[1]) > 0 else (KLineChart.DOWN if int(f[1]) < 0 else AK.MUTE), AK.en())
		v.custom_minimum_size.x = 50
		grid.add_child(v)
	body.add_child(grid)
	var total := int(terms.total)
	body.add_child(AK.label("倾向 %+d" % total, 14, KLineChart.UP if total > 0 else KLineChart.DOWN))
	var refusal := ex.forward_refusal(faction, lev)
	if not refusal.is_empty(): body.add_child(AK.label(refusal, 12, AK.RED))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	body.add_child(row)
	var ask := AK.button("让对方开价", "plain", 12)
	ask.custom_minimum_size = Vector2(120, 34)
	ask.pressed.connect(func():
		fwd_offset = (ex.asking_price(faction, material, qty, fwd_term, fwd_deliver, lev) / maxf(fair, 1e-6) - 1.0) * 100.0
		build(menu))
	row.add_child(ask)
	var ok := refusal.is_empty() and total > 0
	var sign := AK.button("签约" if ok or not refusal.is_empty() else "对方不接受", "blue", 13)
	sign.disabled = not ok
	sign.custom_minimum_size = Vector2(162, 34)
	sign.pressed.connect(func():
		if ex.open_forward(faction, material, qty, fwd_term, fwd_deliver, lev, k):
			fwd_offset = 0.0
			game.save_base()
		build(menu))
	row.add_child(sign)

## The leverage steps of `underlying`'s kind (地区货币策划案 §9.2); the pick
## falls back to the first step when it is not one of them.
static func _lev_seg(menu: FieldMenu, body: VBoxContainer, underlying: String) -> void:
	var steps := Exchange.leverage_steps(underlying)
	if not lev in steps: lev = int(steps[0])
	var names: Array = steps.map(func(x): return "%d×" % int(x))
	body.add_child(_seg(names, steps.find(lev), func(i): lev = int(steps[i]); build(menu), 10, 288.0))

## 差价合约的杠杆 (用户 2026-11-24: 倍率做成滑动选取，最高888): a slider over
## 1–888 (logarithmic, so the low end stays pickable) with − / + for one step.
static func _lev_slider(menu: FieldMenu, body: VBoxContainer) -> void:
	lev = clampi(lev, 1, Exchange.CFD_LEVERAGE_MAX)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var caption := AK.label("杠杆", 12, AK.MUTE)
	caption.custom_minimum_size.x = 64
	row.add_child(caption)
	var shown := AK.label("%d×" % lev, 14, AK.FG, AK.en())
	shown.custom_minimum_size.x = 52
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var redraw := func(): (func(): build(menu)).call_deferred()
	var minus := AK.button("−", "plain", 13)
	minus.custom_minimum_size = Vector2(30, 26)
	minus.disabled = lev <= 1
	minus.pressed.connect(func(): lev = maxi(1, lev - 1); redraw.call())
	row.add_child(minus)
	var slider := HSlider.new()
	slider.min_value = 1
	slider.max_value = Exchange.CFD_LEVERAGE_MAX
	slider.step = 1
	slider.exp_edit = true
	slider.value = lev
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(80, 26)
	slider.add_theme_stylebox_override("slider", AK.box(Color(0, 0, 0, 0.45), AK.LINE, 1))
	slider.add_theme_stylebox_override("grabber_area", AK.box(AK.HOLO, AK.HOLO, 1))
	slider.add_theme_stylebox_override("grabber_area_highlight", AK.box(AK.HOLO, AK.HOLO, 1))
	var dragging := [false]
	slider.drag_started.connect(func(): dragging[0] = true)
	slider.drag_ended.connect(func(_changed: bool):
		dragging[0] = false
		redraw.call())
	slider.value_changed.connect(func(v: float):
		lev = int(v)
		shown.text = "%d×" % lev
		if not dragging[0]: redraw.call())
	row.add_child(slider)
	var plus := AK.button("+", "plain", 13)
	plus.custom_minimum_size = Vector2(30, 26)
	plus.disabled = lev >= Exchange.CFD_LEVERAGE_MAX
	plus.pressed.connect(func(): lev = mini(Exchange.CFD_LEVERAGE_MAX, lev + 1); redraw.call())
	row.add_child(plus)
	row.add_child(shown)
	body.add_child(row)

static func _cfd_form(menu: FieldMenu, body: VBoxContainer, underlying: String) -> void:
	var game := menu.game
	var ex := game.exchange
	if not underlying in ex.cfd_underlyings():
		body.add_child(AK.label("局内据点不发行", 12, AK.MUTE))
		return
	var currency := Exchange.cfd_currency(underlying)
	# A sensible first margin: about 5,000 龙门币, whole (bars or 龙门币).
	if currency != cfd_margin_currency:
		cfd_margin_currency = currency
		cfd_margin = maxf(1.0, roundf(Exchange.from_lmd(currency, 5000.0)))
	var unit := maxf(1.0, roundf(Exchange.from_lmd(currency, 1000.0)))
	body.add_child(AK.label(Exchange.cfd_name(underlying) + " · " + FactionCatalog.name_of(Exchange.cfd_issuer(underlying)), 12, AK.FG))
	body.add_child(_seg(["做多", "做空"], 0 if cfd_dir > 0 else 1, func(i): cfd_dir = 1 if i == 0 else -1; build(menu), 12, 288.0))
	_lev_slider(menu, body)
	_number(body, "保证金", cfd_margin, 0, unit, 1, func(v): cfd_margin = roundf(v); build(menu), "赤金" if currency == "gold" else "龙门币",
		func(): return ex.free_for_margin(currency))
	body.add_child(AK.label("名义 %s" % Exchange.format_money(currency, cfd_margin * lev), 11, AK.MUTE))
	# 赤金 short: the rest comes out of 龙门币 (用户 2026-11-25: 用龙门币补).
	var topup := ex.margin_lmd(currency, cfd_margin * (1.0 + ex.cfd_fee(underlying) * lev))
	if topup > 0: body.add_child(AK.label("龙门币补足 %s" % Economy.format(topup), 11, AK.SP))
	var refusal := ex.cfd_refusal(underlying, lev, cfd_margin)
	if not refusal.is_empty(): body.add_child(AK.label(refusal, 12, AK.RED))
	_go(body, "开仓", refusal.is_empty(), func():
		if ex.open_cfd(underlying, cfd_dir, lev, cfd_margin): game.save_base()
		build(menu))

# --- 持仓 ---------------------------------------------------------------------------------

static func _positions_page(menu: FieldMenu, stage: Control) -> void:
	var game := menu.game
	var ex := game.exchange
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	AK.put(stage, scroll, Vector2(16, TOP + 40), Vector2(1248, BOTTOM - TOP - 40))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.custom_minimum_size.x = 1230
	scroll.add_child(box)
	box.add_child(AK.section("远期合约", "FORWARDS  %d" % ex.forwards.size()))
	for f in ex.forwards:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var pos: Dictionary = f
		row.add_child(MarketWidgets.live(func():
			var pnl := ex.forward_pnl(pos)
			return "%s  %s ×%d @ %s  ·  %s  ·  约定 %s  现价 %s  ·  盈亏 %s  ·  维持率 %d%%%s  ·  剩 %s" % [
				"交货" if pos.dir == "deliver" else "收货", pos.material, int(pos.count), FactionCatalog.name_of(str(pos.faction)), "%d×" % int(pos.lev),
				Exchange.format_money(str(pos.currency), float(pos.k)), Exchange.format_money(str(pos.currency), ex.material_spot(str(pos.faction), str(pos.material), pos.dir == "deliver")),
				Exchange.format_money(str(pos.currency), pnl), roundi(ex.margin_ratio(pos, pnl) * 100), _call_text(game, pos), _rleft(int(pos.expires))], 12))
		# 玩法选择策划案 v0.2 §3.4: a finance save delivers by 企鹅物流 only;
		# the whole game can do either. On the road, nothing to press.
		if pos.has("shipping"):
			var road := _act(AK.button("运输中 %s" % _left(int(pos.shipping) - BaseState.real_now()), "plain", 12))
			road.disabled = true
			row.add_child(road)
		else:
			if pos.dir != "deliver":
				var act := _act(AK.button("收货  ·  运费 %s" % Economy.format(ex.forward_ship_fee(pos)), "blue", 12))
				act.pressed.connect(func():
					if (ex.deliver_forward(int(pos.id)) if pos.dir == "deliver" else ex.take_forward(int(pos.id))): game.save_base()
					build(menu))
				row.add_child(act)
			if pos.dir == "deliver":
				var why := ex.ship_forward_refusal(int(pos.id))
				var ship := _act(AK.button(("企鹅物流交货 %s" % Economy.format(ex.forward_ship_fee(pos))) if why.is_empty() else why, "blue", 12))
				ship.disabled = not why.is_empty()
				ship.pressed.connect(func():
					if ex.ship_forward(int(pos.id)): game.save_base()
					build(menu))
				row.add_child(ship)
		_margin_buttons(menu, row, pos)
		box.add_child(_buttons_right(row))
	box.add_child(AK.section("差价合约", "CFD  %d" % ex.cfds.size()))
	for c in ex.cfds:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var pos: Dictionary = c
		row.add_child(MarketWidgets.live(func():
			var pnl := ex.cfd_pnl(pos)
			var u := str(pos.underlying)
			var q := func(v: float) -> String: return KLineChart.fx_quote(v) if KLineChart._is_money(u) else "%.2f" % v
			return "%s %s %d×  ·  开仓 %s  现价 %s  ·  盈亏 %s  ·  平仓费用 %s  ·  维持率 %d%%%s%s" % [Exchange.cfd_name(u), "做多" if int(pos.dir) > 0 else "做空", int(pos.lev),
				q.call(float(pos.entry)), q.call(ex.cfd_price(u)), Exchange.format_money(str(pos.currency), ex.cfd_net(pos)), Exchange.format_money(str(pos.currency), ex.cfd_close_cost(pos)), roundi(ex.margin_ratio(pos, pnl) * 100), _call_text(game, pos),
				("  ·  止盈 %.2f 止损 %.2f" % [float(pos.tp), float(pos.sl)]) if float(pos.tp) > 0 or float(pos.sl) > 0 else ""], 12))
		var close := _act(AK.button("平仓", "blue", 12))
		close.pressed.connect(func(): ex.close_cfd(int(pos.id)); game.save_base(); build(menu))
		row.add_child(close)
		var limits := _act(AK.button("止盈止损 ±5%", "plain", 12))
		limits.pressed.connect(func():
			var p := ex.cfd_price(str(pos.underlying))
			ex.set_cfd_limits(int(pos.id), p * (1.0 + 0.05 * int(pos.dir)), p * (1.0 - 0.05 * int(pos.dir)))
			game.save_base()
			build(menu))
		row.add_child(limits)
		_margin_buttons(menu, row, pos)
		box.add_child(_buttons_right(row))
	box.add_child(AK.section("挂单", "ORDERS  %d" % ex.orders.size()))
	for o in ex.orders:
		var row := HBoxContainer.new()
		var order: Dictionary = o
		var what := Item.from_data(order.item).display_name() if order.has("item") else "%s ×%d" % [order.material, int(order.count)]
		var kind: String = {"limit": "限价", "stop": "止损", "cond": "条件"}.get(str(order.type), "")
		row.add_child(MarketWidgets.live(func(): return "%s%s  %s  ·  %s  ·  %.2f  ·  现价 %.2f  ·  %s" % [kind, "卖" if order.side == "sell" else "买", what,
			FactionCatalog.market_name(str(order.market)), float(order.price), game.market.price(str(order.market)),
			"到结算" if int(order.expires) == 0 else "剩 " + _rleft(int(order.expires))], 12))
		var cancel := _act(AK.button("撤单", "plain", 12))
		cancel.pressed.connect(func(): ex.cancel_order(int(order.id)); game.save_base(); build(menu))
		row.add_child(cancel)
		box.add_child(_buttons_right(row))
	box.add_child(AK.section("运单", "PENGUIN LOGISTICS  %d" % ex.shipments.size()))
	# 用户 2026-11-26: 运单列出并显示时间倒计时.
	for s in ex.shipments:
		var what := str(s.what) if s.has("what") else (Item.from_data(s.item).display_name() if s.has("item") else "")
		var route := ("%s → 罗德岛" if s.has("buy") else "罗德岛 → %s") % FactionCatalog.name_of(str(s.faction))
		var ship: Dictionary = s
		box.add_child(MarketWidgets.live(func(): return "%s  ·  %s  ·  剩 %s" % [what, route, _left(int(ship.due) - BaseState.real_now())], 12, AK.FG))
	box.add_child(AK.section("提醒", "ALERTS  %d" % ex.alerts.size()))
	for a in ex.alerts:
		var row := HBoxContainer.new()
		row.add_child(AK.label("%s %s %.2f" % [Exchange.cfd_name(str(a.market)), a.op, float(a.price)], 12, AK.FG))
		var id := int(a.id)
		var drop := AK.button("删除", "plain", 11)
		drop.pressed.connect(func(): ex.remove_alert(id); game.save_base(); build(menu))
		row.add_child(drop)
		box.add_child(_buttons_right(row))
	box.add_child(AK.section("最近结算", "HISTORY"))
	var history := ex.history.duplicate()
	history.reverse()
	for h in history:
		box.add_child(AK.label("%s  %s  %s  ·  %s  ·  %s" % [MarketState.stamp(int(h.t)), _history_kind(str(h.kind)),
			str(h.what), FactionCatalog.name_of(str(h.faction)), Exchange.format_money(str(h.currency), float(h.amount))], 11, AK.MUTE))
	if margin_card >= 0: _margin_card(menu, stage)

## The 追加保证金 card over the 持仓 page: the position, its margin and
## maintenance, the least to clear a call, a typed amount, 确认 / 取消.
static func _margin_card(menu: FieldMenu, stage: Control) -> void:
	var game := menu.game
	var ex := game.exchange
	var pos: Dictionary = {}
	for p in ex.cfds + ex.forwards:
		if int(p.id) == margin_card: pos = p
	if pos.is_empty():
		margin_card = -1
		return
	var cur := str(pos.currency)
	var screen := Control.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_STOP
	stage.add_child(screen)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(shade)
	var at := Vector2(420, 220)
	screen.add_child(AK.rect(AK.PLATE_SOLID, at, Vector2(440, 270)))
	AK.put(screen, AK.label("MARGIN", 10, AK.MUTE, AK.en()), at + Vector2(24, 18))
	AK.put(screen, AK.label("追加保证金", 20, AK.FG), at + Vector2(24, 34))
	var name := Exchange.cfd_name(str(pos.underlying)) if pos.has("underlying") else str(pos.get("material", ""))
	AK.put(screen, AK.label(name, 13, AK.FG), at + Vector2(24, 70))
	var info := MarketWidgets.live(func():
		var pnl := ex.cfd_pnl(pos) if ex.cfds.has(pos) else ex.forward_pnl(pos)
		var after := pos.duplicate()
		after.margin = float(pos.margin) + margin_amount
		return "保证金 %s  ·  维持率 %d%% → %d%%  ·  最少追加 %s" % [Exchange.format_money(cur, float(pos.margin)), roundi(ex.margin_ratio(pos, pnl) * 100),
			roundi(ex.margin_ratio(after, pnl) * 100), Exchange.format_money(cur, ex.min_top_up(pos, pnl))], 12, AK.MUTE)
	AK.put(screen, info, at + Vector2(24, 96))
	var body := VBoxContainer.new()
	AK.put(screen, body, at + Vector2(24, 128), Vector2(392, 30))
	_number(body, "金额", margin_amount, 0, maxf(1.0, roundf(Exchange.from_lmd(cur, 1000.0))), 0, func(v): margin_amount = roundf(v); build(menu),
		"赤金" if cur == "gold" else "龙门币", func(): return ex.free_for_margin(cur))
	var least := AK.button("最少", "plain", 12)
	least.pressed.connect(func(): margin_amount = ceilf(ex.min_top_up(pos)); build(menu))
	AK.put(screen, least, at + Vector2(24, 172), Vector2(80, 28))
	var ok_amount := margin_amount > 0.0 and ex.free_for_margin(cur) >= margin_amount
	var ok := AK.button("确认" if ok_amount else "保证金不足" if margin_amount > 0.0 else "确认", "blue", 15)
	ok.disabled = not ok_amount
	ok.pressed.connect(func():
		if ex.add_margin(margin_card, margin_amount): game.save_base()
		margin_card = -1
		build(menu))
	AK.put(screen, ok, at + Vector2(24, 214), Vector2(190, 40))
	var cancel := AK.button("取消", "plain", 15)
	cancel.pressed.connect(func(): margin_card = -1; build(menu))
	AK.put(screen, cancel, at + Vector2(226, 214), Vector2(190, 40))

## A 持仓 row: its text takes the room, its buttons sit at the right edge (用户 2026-11-26).
static func _buttons_right(row: HBoxContainer) -> HBoxContainer:
	if row.get_child_count() > 0: (row.get_child(0) as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return row

## "  ·  追加保证金 3时12分" while a call runs (§9.3).
static func _call_text(game: GameManager, pos: Dictionary) -> String:
	if int(pos.get("call_until", 0)) <= 0: return ""
	return "  ·  追加保证金 " + _rleft(int(pos.call_until))

static func _history_kind(kind: String) -> String:
	return {"sell": "卖出", "buy": "买入", "fill": "成交", "forward": "签约", "delivered": "交割", "default": "违约", "liquidated": "强平",
		"cfd": "开仓", "closed": "平仓", "arrived": "送达"}.get(kind, kind)

static func _margin_buttons(menu: FieldMenu, row: HBoxContainer, pos: Dictionary) -> void:
	var game := menu.game
	var add := _act(AK.button("追加保证金", "plain", 12))
	# 用户 2026-11-26 (点击追加保证金后弹出自填数字): a card with a typed amount,
	# starting at the least that clears a call.
	add.pressed.connect(func():
		margin_card = int(pos.id)
		var least := game.exchange.min_top_up(pos)
		margin_amount = ceilf(least) if least > 0.0 else roundf(float(pos.margin) * 0.5)
		build(menu))
	row.add_child(add)
	var auto := _act(AK.button("自动追加 %s" % ("开" if float(pos.get("auto", 0.0)) > 0.0 else "关"), "plain", 12))
	auto.pressed.connect(func():
		game.exchange.set_auto_margin(int(pos.id), 0.0 if float(pos.get("auto", 0.0)) > 0.0 else 0.5)
		game.save_base()
		build(menu))
	row.add_child(auto)

## Real time left until Rhodes time `at` (时间缩放策划案 v0.2 §7).
static func _rleft(at: int) -> String:
	return _left(BaseState.real_left(at))

static func _left(seconds: int) -> String:
	seconds = maxi(0, seconds)
	if seconds >= 86400: return "%d天%d时" % [seconds / 86400, (seconds % 86400) / 3600]
	if seconds >= 3600: return "%d时%d分" % [seconds / 3600, (seconds % 3600) / 60]
	return "%d分%d秒" % [seconds / 60, seconds % 60]

# --- 新闻 -----------------------------------------------------------------------------------

static func _news_page(menu: FieldMenu, stage: Control) -> void:
	var game := menu.game
	AK.put(stage, AK.section("新闻中心", "NEWS  %d" % game.market.news.size()), Vector2(16, TOP + 40))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	AK.put(stage, scroll, Vector2(16, TOP + 70), Vector2(820, BOTTOM - TOP - 70))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	scroll.add_child(box)
	var news: Array = game.market.news.duplicate()
	news.reverse()
	for n in news: box.add_child(_news_row(game, n, 820))
	AK.put(stage, AK.section("财经日历", "CALENDAR"), Vector2(852, TOP + 40))
	var cal := VBoxContainer.new()
	cal.add_theme_constant_override("separation", 4)
	AK.put(stage, cal, Vector2(852, TOP + 70), Vector2(412, 0))
	for c in game.market.calendar.slice(0, 10):
		var entry: Dictionary = c
		var ev: Dictionary = MarketEvents.EVENTS.get(str(entry.id), {})
		var title := str(ev.get("title", entry.id)).replace("%s", "…")
		var when := MarketWidgets.live(func(): return "%s  %s  ·  %s" % [MarketState.stamp(int(entry.at)), title, _rleft(int(entry.at))], 12)
		# A long (English) title is cut to the column, the whole of it on hover.
		when.clip_text = true
		when.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		when.tooltip_text = title
		when.mouse_filter = Control.MOUSE_FILTER_PASS
		cal.add_child(when)
	AK.put(stage, AK.section("态势", "WORLD STATE"), Vector2(852, TOP + 330))
	var bars := MarketWidgets.FactorBars.new()
	bars.game = game
	var rows := ceili(MarketLinks.FACTORS.size() / 2.0)
	AK.put(stage, bars, Vector2(852, TOP + 358), Vector2(412, rows * MarketWidgets.FactorBars.ROW))
	var flash_y := TOP + 368.0 + rows * MarketWidgets.FactorBars.ROW
	AK.put(stage, AK.section("限时", "FLASH  %d" % game.market.flash.size()), Vector2(852, flash_y))
	var fl := VBoxContainer.new()
	AK.put(stage, fl, Vector2(852, flash_y + 28), Vector2(412, 0))
	for f in game.market.flash:
		var offer: Dictionary = f
		var row := HBoxContainer.new()
		row.add_child(MarketWidgets.live(func(): return "%s %s %s ×%.2f  %ds" % [FactionCatalog.name_of(str(offer.faction)), "收购" if offer.kind == "buy" else "抛售",
			FactionCatalog.CATEGORIES.get(offer.get("category", ""), str(offer.get("material", ""))), float(offer.mult), BaseState.real_left(int(offer.until))], 12, AK.GREEN))
		var go := AK.button("去交易", "plain", 11)
		go.pressed.connect(func():
			tab = 0
			mode = 0
			var faction := str(offer.faction)
			selected = "%s:%s" % [faction, offer.get("category", FactionCatalog.material_category(str(offer.get("material", ""))))]
			if not game.market.books.has(selected): selected = ""
			build(menu))
		row.add_child(go)
		fl.add_child(row)

# --- 外汇 -----------------------------------------------------------------------------------

## The money side (用户 2026-10-25: 实物和货币分为两个界面): the ten rate books,
## the chart, and on the right the changer or a CFD on the rate.
static func _fx_page(menu: FieldMenu, stage: Control) -> void:
	var game := menu.game
	var ex := game.exchange
	var ids: Array = Currencies.books() if fx_list == 0 else Currencies.crosses()
	if not fx_selected in ids: fx_selected = str(ids[0])
	AK.put(stage, _seg(FX_LISTS, fx_list, func(i): fx_list = i; build(menu), 11, 330.0), Vector2(16, TOP + 36))
	var list := MarketWidgets.MarketList.new()
	list.game = game
	list.ids = ids
	list.selected = fx_selected
	list.on_pick = func(id):
		fx_selected = id
		var picked := _fx_cur(id)
		if picked != "lmd":
			fx_to = picked
			if Currencies.is_cross(id): fx_from = "lmd"
		build(menu)
	AK.put(stage, list, Vector2(16, TOP + 78), Vector2(330, BOTTOM - TOP - 78))
	var x := 356.0
	var cur := _fx_cur(fx_selected)
	AK.put(stage, AK.label(Currencies.name_of(cur) + (" / 龙门币" if Currencies.is_cross(fx_selected) else " / 赤金"), 18, AK.FG), Vector2(x, TOP + 38))
	var star := AK.button("★ 自选" if ex.watch.has(fx_selected) else "☆ 自选", "plain", 11)
	star.pressed.connect(func(): ex.toggle_watch(fx_selected); game.save_base(); build(menu))
	AK.put(stage, star, Vector2(x + 510, TOP + 38), Vector2(80, 26))
	AK.put(stage, _seg(PERIOD_NAMES, period, func(i): period = i; build(menu), 10, 590.0), Vector2(x, TOP + 70))
	var chart := KLineChart.new()
	chart.game = game
	chart.market_id = fx_selected
	chart.period = PERIODS[period]
	AK.put(stage, chart, Vector2(x, TOP + 104), Vector2(590, 330))
	AK.put(stage, MarketWidgets.live(func(): return _cross_quote(game, cur) if Currencies.is_cross(fx_selected) else _fx_quote(game, cur), 12, AK.MUTE), Vector2(x, TOP + 440))
	var ticker := MarketWidgets.live(func():
		var n: Array = game.market.news
		return ("PRTS 快讯：" + str(n[-1].title)) if not n.is_empty() else "", 12, AK.CYAN)
	AK.put(stage, ticker, Vector2(x, TOP + 462))
	_recent_news(stage, game, Vector2(x, TOP + 490), 590, 5)
	var at := Vector2(956, TOP + 36)
	stage.add_child(AK.rect(AK.PLATE_2, at, Vector2(308, BOTTOM - at.y)))
	AK.put(stage, _seg(FX_MODES, fx_mode, func(i): fx_mode = i; build(menu), 12, 292.0), at + Vector2(8, 8))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	AK.put(stage, body, at + Vector2(10, 52), Vector2(288, 0))
	if fx_mode == 0: _changer(menu, body)
	else: _cfd_form(menu, body, fx_selected)
	TutorialSpotlight.screen(game, ["交易所", "交易所/外汇", "交易所/外汇/" + FX_MODES[fx_mode]])  # i18n: skip
	var alert := HBoxContainer.new()
	for op in [">=", "<="]: alert.add_child(_alert_button(menu, fx_selected, op))
	AK.put(stage, alert, Vector2(at.x + 10, BOTTOM - 40))

## The currency a 外汇 list row is about.
static func _fx_cur(id: String) -> String:
	return Currencies.cross_cur(id) if Currencies.is_cross(id) else Currencies.of_book(id)

static func _cross_quote(game: GameManager, cur: String) -> String:
	var m := game.market
	var id := Currencies.cross(cur)
	var line := "%s / 龙门币 %s   息差 %+.2f%%   换汇价差 %.2f%%   本日 %+.2f%%" % [Currencies.name_of(cur), KLineChart.fx_quote(m.price(id)),
		(m.policy_rate(cur) - m.policy_rate("lmd")) * 100.0, Currencies.spread("lmd", cur) * 100.0, m.change(id) * 100.0]
	if m.halted(id): line += "   暂停换出"
	return line

static func _fx_quote(game: GameManager, cur: String) -> String:
	var m := game.market
	var book := Currencies.book(cur)
	var line := "%s / 赤金 %s   年息 %.2f%%   换汇价差 %.2f%%   本日 %+.2f%%" % [Currencies.name_of(cur), KLineChart.fx_quote(m.rate_of(cur)), m.policy_rate(cur) * 100.0,
		Currencies.spread(cur, "gold") * float(m.mods(book).get("spread", 1.0)) * 100.0 if cur != "lmd" else Economy.EXCHANGE_FX_SPREAD * 100.0, m.change(book) * 100.0]
	if m.pegged(book):
		var c := float(m.pegs[book].center) * Currencies.base(cur)
		var band := float(Currencies.info(cur).get("peg", 0.02))
		line += "   挂钩 %s–%s" % [KLineChart.fx_quote(c * (1.0 - band)), KLineChart.fx_quote(c * (1.0 + band))]
	if m.caps.has(book): line += "   上限 %s" % KLineChart._fmt(float(m.caps[book].floor) * Currencies.base(cur))
	if m.halted(book): line += "   暂停换出"
	return line

## 龙门币 and whole 赤金 bars changed at the live rate (货币精简与取整修订案
## v1.0: the foreign currencies are quotes only, never held).
static func _changer(menu: FieldMenu, body: VBoxContainer) -> void:
	var game := menu.game
	var ex := game.exchange
	body.add_child(AK.section("账户", "ACCOUNTS"))
	body.add_child(MarketWidgets.live(func(): return "龙门币 %s   赤金 %s" % [Economy.format(game.gold), Economy.format(ex.home_bars())], 12, AK.FG))
	body.add_child(AK.section("换汇", "EXCHANGE"))
	_number(body, "赤金", bars, 0, 1, 1, func(v): bars = maxi(1, int(v)); build(menu), "块", func(): return maxi(ex.home_bars(), 1))
	body.add_child(MarketWidgets.live(func():
		return "买入 %s 龙门币   ·   卖出 %s 龙门币" % [Economy.format(ex.convert_lmd(true, bars)), Economy.format(ex.convert_lmd(false, bars))], 12, AK.MUTE))
	var buy_cost := ex.convert_lmd(true, bars)
	_go(body, "买入赤金" if game.gold >= buy_cost else "龙门币不足", game.gold >= buy_cost, func():
		if ex.convert(true, bars): game.save_base()
		build(menu))
	_go(body, "卖出赤金" if ex.home_bars() >= bars else "赤金不足", ex.home_bars() >= bars, func():
		if ex.convert(false, bars): game.save_base()
		build(menu))

# --- 资金 -----------------------------------------------------------------------------------

static func _money_page(menu: FieldMenu, stage: Control) -> void:
	var game := menu.game
	var ex := game.exchange
	AK.put(stage, AK.section("势力关系", "RELATIONS"), Vector2(16, TOP + 44))
	var cols := [0.0, 220.0, 310.0, 450.0, 560.0, 680.0, 940.0]
	var heads := ["势力", "档位", "关系", "距下档", "每日修正", "宿敌", "违约冷却"]
	var y := TOP + 78.0
	for k in range(heads.size()):
		AK.put(stage, AK.label(heads[k], 11, AK.MUTE), Vector2(22 + cols[k], y))
	y += 22.0
	for f in FactionCatalog.ORDER:
		var rel := ex.relation(f)
		var next := Exchange.next_rank_at(rel)
		var rivals: Array = FactionCatalog.RIVALS.get(f, []).map(func(r): return FactionCatalog.name_of(str(r)))
		var cool := int(ex.forward_cooldown.get(f, 0))
		var cells := [FactionCatalog.name_of(f), Exchange.rank_name(ex.rank(f)), "%d / %d" % [rel, Exchange.RELATION_MAX], "—" if rel >= Exchange.RELATION_MAX else "%d" % maxi(0, next - rel),
			("−%d" % ex.relation_drift(f)) if ex.relation_drift(f) > 0 else "—", "、".join(rivals) if not rivals.is_empty() else "—",
			_rleft(cool) if cool > game.market.t else "—"]
		for k in range(cells.size()):
			var w: float = (cols[k + 1] if k + 1 < cols.size() else 1240.0) - cols[k] - 8.0
			AK.put(stage, _clip(AK.label(str(cells[k]), 12, AK.FG if k != 0 else AK.FG)), Vector2(22 + cols[k], y), Vector2(w, 20))
		y += 26.0

# --- 加工部 (§2) ----------------------------------------------------------------------------

static var workshop_count := 1
static var workshop_pick := ""
static var workshop_tab := 0
## The collectibles picked for the next 收藏品礼包 (整理箱与收藏品策划案 v0.2 §3.1).
static var gift_pick: Array = []

## 礼品包: the collectibles on the left (a click picks or drops one), the
## pick's worth and 打包 on the right.
static func _gift_page(menu: FieldMenu, stage: Control) -> void:
	var game := menu.game
	var pool := game.giftable()
	gift_pick = gift_pick.filter(func(it): return pool.has(it))
	TraderScreen._game = game
	var grid := BaseScreens.FlowGrid.packed(pool, 16, 12, func(item: Item):
		if gift_pick.has(item): gift_pick.erase(item)
		else: gift_pick.append(item)
		workshop(menu))
	AK.put(stage, AK.section("收藏品", "COLLECTIBLES  %d" % pool.size()), Vector2(16, TOP + 8))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	AK.put(stage, scroll, Vector2(16, TOP + 40), Vector2(16 * 40 + 12, BOTTOM - TOP - 40))
	grid.ready.connect(func():
		for tile in grid.get_children():
			if tile.has_meta("item") and gift_pick.has(tile.get_meta("item")): AK.frame(tile))
	scroll.add_child(grid)
	var worth := 0
	for it: Item in gift_pick: worth += Economy.price(it)
	AK.put(stage, AK.section("礼品包", "GIFT"), Vector2(700, TOP + 8))
	AK.put(stage, AK.label("%d" % gift_pick.size(), 28, AK.FG, AK.en()), Vector2(700, TOP + 44))
	AK.put(stage, AK.money("lmd", Economy.format(worth), 18), Vector2(700, TOP + 92))
	var pack := AK.go_button("打包", "PACK", "blue", 18)
	pack.disabled = gift_pick.is_empty() or not game.base.shelf_has_room()
	pack.pressed.connect(func():
		game.make_gift(gift_pick.duplicate())
		gift_pick.clear()
		workshop(menu))
	AK.put(stage, pack, Vector2(700, BOTTOM - 72), Vector2(380, 56))
## 打包 (交易所交易包修订案 §3): the pack picked, the pieces chosen by hand in
## order, and how many one-key packing makes.
static var pack_pick := "建材包"
static var pack_chosen: Array = []
static var pack_count := 1

static func workshop(menu: FieldMenu) -> void:
	var game := menu.game
	var stage := BaseScreens.shell(menu, "加工站", "WORKSHOP · PROCESSING DEPT", ["加工", "打包", "礼品包"], workshop_tab, func(i): workshop_tab = i; workshop(menu), "PROCESS",
		[["lmd", Economy.format(game.gold)]])
	# 失散干员: the 加工部 is shut until 机械师 is back.
	var lost := game.base.dept_missing("workshop")
	if not lost.is_empty():
		BaseScreens.lost_bar(stage, lost, true, Vector2(16, TOP + 8), 560, game)
		return
	if workshop_tab == 1:
		_pack_page(menu, stage)
		return
	if workshop_tab == 2:
		_gift_page(menu, stage)
		return
	var names: Array = Workshop.RECIPES.keys()
	if workshop_pick.is_empty(): workshop_pick = names[0]
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	AK.put(stage, scroll, Vector2(16, TOP + 8), Vector2(560, BOTTOM - TOP - 8))
	scroll.add_child(list)
	for output in names:
		var r := Workshop.recipe(output)
		var inputs: Array[String] = []
		for id in r["in"]: inputs.append("%s×%d（%d）" % [id, int(r["in"][id]), game.material_count(id)])
		var b := AK.button("%s   ←   %s   ·   %s 龙门币" % [output, "  ".join(inputs), Economy.format(int(r.lmd))], "blue" if output == workshop_pick else "plain", 12)
		b.custom_minimum_size = Vector2(540, 34)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var chosen: String = output
		b.pressed.connect(func(): workshop_pick = chosen; workshop(menu))
		list.add_child(b)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	AK.put(stage, right, Vector2(600, TOP + 8), Vector2(660, 0))
	right.add_child(AK.section(workshop_pick, "RECIPE"))
	var have := MaterialCatalog.create(workshop_pick, 1) if MaterialCatalog.MATERIALS.has(workshop_pick) else null
	if have != null:
		var holder := HBoxContainer.new()
		var icon := AK.item_icon(have, Vector2(72, 72))
		icon.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		icon.custom_minimum_size = Vector2(72, 72)
		holder.add_child(icon)
		right.add_child(holder)
	_number(right, "数量", workshop_count, 0, 1, 1, func(v): workshop_count = int(v); workshop(menu))
	var r := Workshop.recipe(workshop_pick)
	right.add_child(AK.label("耗时 %d 分   ·   %s 龙门币" % [int(r.minutes) * workshop_count, Economy.format(int(r.lmd) * workshop_count)], 12, AK.MUTE))
	var refusal := game.workshop_refusal(workshop_pick, workshop_count)
	if not refusal.is_empty(): right.add_child(AK.label(refusal, 12, AK.RED))
	var go := AK.button("开始加工", "blue" if refusal.is_empty() else "plain", 15)
	go.custom_minimum_size = Vector2(300, 44)
	go.disabled = not refusal.is_empty()
	go.pressed.connect(func(): game.workshop_start(workshop_pick, workshop_count); workshop(menu))
	right.add_child(go)
	_queue(menu, right)

static func _queue(menu: FieldMenu, right: VBoxContainer) -> void:
	var game := menu.game
	right.add_child(AK.section("队列", "QUEUE  %d / %d" % [game.workshop.busy(), game.workshop_slots()]))
	for j in game.workshop.jobs:
		var job: Dictionary = j
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var line := MarketWidgets.live(func(): return "%s ×%d  ·  %s" % [job.output, int(job.count), "完成" if int(job.due) <= BaseState.now() else ExchangeScreen._left(BaseState.real_left(int(job.due)))], 13)
		line.custom_minimum_size.x = 360
		row.add_child(line)
		# 乌萨斯西北矿场's 助熔剂 (势力特供策划案 §二), once a job.
		if game.material_count(GameManager.SPECIAL_FLUX) > 0 or job.get("flux", false):
			var flux := game.flux_refusal(job)
			var b := AK.button("助熔剂" if flux.is_empty() else flux, "yellow" if flux.is_empty() else "plain", 11)
			b.disabled = not flux.is_empty()
			b.pressed.connect(func(): game.use_flux(job); workshop(menu))
			row.add_child(b)
		right.add_child(row)

# --- 打包 (交易所交易包修订案 §3) --------------------------------------------------------------

## The shelf goods that may go into `pack`, cheapest first.
static func _pack_pool(game: GameManager, pack: String) -> Array:
	var out: Array = game.stash.filter(func(x: Item): return Packs.packable(x) and FactionCatalog.category_of(x) == Packs.category_of(pack))
	out.sort_custom(func(a, b): return Packs.unit_points(a) < Packs.unit_points(b))
	return out

static func _pack_page(menu: FieldMenu, stage: Control) -> void:
	var game := menu.game
	pack_chosen = pack_chosen.filter(func(x): return game.stash.has(x))
	# Left: every pack the 加工部 makes (Packs.packing_order: not the fuel barrel).
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 4)
	AK.put(stage, left, Vector2(16, TOP + 8), Vector2(220, 0))
	for pack in Packs.packing_order():
		var b := AK.button("%s   %d" % [pack, Packs.face(pack)], "blue" if pack == pack_pick else "plain", 13)
		b.custom_minimum_size = Vector2(220, 34)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var chosen: String = pack
		b.pressed.connect(func(): pack_pick = chosen; pack_chosen.clear(); pack_count = 1; workshop(menu))
		left.add_child(b)
	# Middle: the shelf's goods of its category; a click puts one in or takes it out.
	var pool := _pack_pool(game, pack_pick)
	AK.put(stage, AK.section("仓库", "%s  %d" % [FactionCatalog.CATEGORIES.get(Packs.category_of(pack_pick), ""), pool.size()]), Vector2(252, TOP + 8))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	AK.put(stage, scroll, Vector2(252, TOP + 40), Vector2(536, BOTTOM - TOP - 48))
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)
	for item: Item in pool:
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 0)
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(58, 58)
		var picked := pack_chosen.has(item)
		b.add_child(AK.rect(Color(AK.HOLO, 0.35) if picked else Color(0, 0, 0, 0.35), Vector2.ZERO, Vector2(58, 58)))
		var icon := AK.item_icon(item, Vector2(54, 54))
		icon.position = Vector2(2, 2)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(icon)
		var shown: Item = item
		b.mouse_entered.connect(func(): BaseScreens.hovered = shown)
		b.pressed.connect(func():
			if pack_chosen.has(shown): pack_chosen.erase(shown)
			else: pack_chosen.append(shown)
			workshop(menu))
		b.tooltip_text = "%s%s" % [item.display_name(), item.stack_suffix()]
		cell.add_child(b)
		var pts := AK.label(str(Packs.points(item)), 11, AK.HOLO if picked else AK.MUTE, AK.en())
		pts.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pts.custom_minimum_size.x = 58
		cell.add_child(pts)
		grid.add_child(cell)
	# Right: by hand, one-key, the queue.
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	AK.put(stage, right, Vector2(804, TOP + 8), Vector2(460, 0))
	right.add_child(AK.section(pack_pick, "FACE %d" % Packs.face(pack_pick)))
	var face := Packs.face(pack_pick)
	var manual := Packs.manual_packs(pack_pick, pack_chosen)
	var bar := FieldPanels.Bar.new()
	bar.ratio = clampf(float(manual.points) / face, 0.0, 1.0)
	bar.colour = AK.HOLO
	bar.custom_minimum_size = Vector2(440, 8)
	right.add_child(bar)
	right.add_child(AK.label("已装 %d / %d   ·   %d 包   ·   溢出 %d" % [int(manual.points), face, int(manual.packs), int(manual.overflow) if int(manual.packs) > 0 else 0], 13, AK.FG))
	var by_hand := "只能购买" if game.base.finance() else "未装满" if int(manual.packs) <= 0 else ("加工队列已满" if game.workshop.busy() >= game.workshop_slots() else ("龙门币不足" if game.gold < Packs.PACK_LMD * int(manual.packs) else ""))
	_go(right, ("打包 ×%d" % int(manual.packs)) if by_hand.is_empty() else by_hand, by_hand.is_empty(), func():
		if game.pack_manual(pack_pick, pack_chosen): pack_chosen.clear()
		workshop(menu))
	right.add_child(AK.section("一键打包", "QUICK"))
	_quick_form(menu, right, func(): workshop(menu))
	_queue(menu, right)

## Pack kind, count (− / slider / + / 全部), what it uses and costs, and 打包 (§3.4).
static func _quick_form(menu: FieldMenu, parent: VBoxContainer, redraw: Callable, with_picker: bool = false) -> void:
	var game := menu.game
	if with_picker:
		_picker(parent, "包", pack_pick, func():
			var order := Packs.packing_order()
			pack_pick = order[posmod(order.find(pack_pick) - 1, order.size())]
			pack_count = 1
			redraw.call(), func():
			var order := Packs.packing_order()
			pack_pick = order[posmod(order.find(pack_pick) + 1, order.size())]
			pack_count = 1
			redraw.call())
	var most := Packs.max_packs(pack_pick, game.stash)
	pack_count = clampi(pack_count, 1, maxi(1, most))
	_number(parent, "数量", pack_count, 0, 1, 1, func(v): pack_count = clampi(int(v), 1, maxi(1, most)); redraw.call(), "/ %d" % most, func(): return most)
	var slider := HSlider.new()
	slider.min_value = 1
	slider.max_value = maxi(1, most)
	slider.step = 1
	slider.value = pack_count
	slider.editable = most > 1
	slider.custom_minimum_size = Vector2(288, 20)
	slider.drag_ended.connect(func(_changed): pack_count = int(slider.value); redraw.call())
	parent.add_child(slider)
	var plan := _plan(game)
	var pieces := 0
	for item in plan.take: pieces += int(plan.take[item])
	parent.add_child(AK.label("用掉 %d 件   ·   溢出 %d 点   ·   %s 龙门币" % [pieces, int(plan.overflow), Economy.format(Packs.PACK_LMD * pack_count)], 12, AK.MUTE))
	var refusal := game.pack_refusal(pack_pick, pack_count)
	_go(parent, "打包" if refusal.is_empty() else refusal, refusal.is_empty(), func():
		if game.pack_quick(pack_pick, pack_count):
			pack_count = 1
			menu.close_quick_pack()
		redraw.call())

## The one-key plan for the pick and count, kept while the shelves stay as they are
## (the window redraws on every step of the count).
static var _plan_key := ""
static var _plan_cache := {}

static func _plan(game: GameManager) -> Dictionary:
	var points := 0
	for item: Item in game.stash: points += Packs.points(item)
	var key := "%s|%d|%d|%d" % [pack_pick, pack_count, game.stash.size(), points]
	if key != _plan_key:
		_plan_key = key
		_plan_cache = Packs.auto_pick(pack_pick, game.stash, pack_count)
	return _plan_cache

## The one-key packing window over the warehouse (§3.4): the
## pack of the piece under the pointer, else the last one used.
static func quick_pack(menu: FieldMenu, hovered: Item) -> Control:
	if hovered != null and Packs.packable(hovered):
		var pack := Packs.pack_for(FactionCatalog.category_of(hovered))
		if not pack.is_empty() and pack != pack_pick:
			pack_pick = pack
			pack_count = 1
	var panel := QuickPack.new()
	panel.menu = menu
	panel.redraw()
	return panel

## The window itself: Enter packs, Esc (GameManager.go_back) closes it.
class QuickPack extends Control:
	var menu: FieldMenu

	func redraw() -> void:
		if not is_instance_valid(menu): return
		for c in get_children(): c.queue_free()
		position = Vector2.ZERO
		size = Vector2(1280, 720)
		mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(AK.rect(Color(0, 0, 0, 0.55), Vector2.ZERO, size))
		var panel := Panel.new()
		panel.add_theme_stylebox_override("panel", AK.box(Color(0.03, 0.04, 0.05, 0.98), AK.HOLO, 1, 0))
		panel.position = Vector2(420, 200)
		panel.size = Vector2(440, 290)
		add_child(panel)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 8)
		box.position = Vector2(20, 14)
		box.custom_minimum_size.x = 400
		panel.add_child(box)
		box.add_child(AK.section("一键打包", "QUICK PACK"))
		ExchangeScreen._quick_form(menu, box, redraw, true)
		var cancel := AK.button("取消", "plain", 13)
		cancel.custom_minimum_size = Vector2(288, 30)
		cancel.pressed.connect(func(): menu.close_quick_pack())
		box.add_child(cancel)

	func _unhandled_key_input(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			get_viewport().set_input_as_handled()
			if menu.game.pack_quick(ExchangeScreen.pack_pick, ExchangeScreen.pack_count):
				ExchangeScreen.pack_count = 1
				menu.close_quick_pack()

# --- A faction's post in the field (§12) ---------------------------------------------------

static func post(menu: FieldMenu) -> void:
	TraderScreen.post(menu)
