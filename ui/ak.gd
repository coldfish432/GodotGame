class_name AK
extends RefCounted

## The Arknights-client look (界面策划案 v1.1 §2): palette, fonts and the small
## pieces every screen is built from. Colours are the spec's tokens; fonts are
## system fonts (no font files are bundled until the user decides, spec §8 #5).

## Hull neutrals (界面美术与布局策划案 v2 §1.2): the base's deck plate R1
## (#3b4146) darkened and lightened, so every screen sits on the ship's steel.
const BG := Color("0f1316")
const PLATE := Color(0.086, 0.106, 0.122, 0.92)
const PLATE_SOLID := Color("1a2126")
const PLATE_2 := Color("1f262b")
const PLATE_3 := Color("2a3238")
const LINE := Color("3b4146")
const LINE_2 := Color("5a666e")
const FG := Color("eef3f5")
const MUTE := Color("9aa7ae")
const DIM := Color("5f6b72")
const INK := Color("101518")
const PAPER := Color("e4eaec")
const HOLO := Color("3fd2f2")       # the ship's light strips: header lines, focus, brackets
const HAZARD := Color("e8b730")     # hazard chips, locked or dangerous
const BLUE := Color("0098dc")       # confirm, start, selected
const HP := Color("27a6ef")         # her life
const SP := Color("f5c000")         # skill points, ready, stars, claimable
const RED := Color("e23c3c")        # enemy, elite, failure
const ORI := Color("e0782a")        # contamination and originium only
const GREEN := Color("8fc31f")      # extraction, kept
const CYAN := Color("5fd0d8")       # Rhodes squad, base markers
const TRADER := Color("e6c25a")     # 坎诺特
## The rarity ladder (Item.RARITY_COLORS), grey to orange; red is Item.LEGEND_COLOR.
const TIER := Item.RARITY_COLORS
## Vaults and caches on the map (the old gold tier colour, kept for them).
const VAULT := Color("ffc400")
const SPECIAL := Color("c48cff")
## Region codes on the floor plate (LG-04).
const REGION_CODE := {"mine": "CH", "city": "LG", "snow": "SM", "siracusa": "SR"}

static var _cn: SystemFont
static var _en: SystemFont

static func cn() -> Font:
	if _cn == null:
		_cn = SystemFont.new()
		_cn.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans SC", "PingFang SC", "Source Han Sans SC"])
		_cn.font_weight = 700
	return _cn

static func en() -> Font:
	if _en == null:
		_en = SystemFont.new()
		_en.font_names = PackedStringArray(["Bahnschrift", "Saira", "Arial Narrow", "Microsoft YaHei UI"])
		_en.font_weight = 700
	return _en

static var _italic: SystemFont
static func italic() -> Font:
	if _italic == null:
		_italic = SystemFont.new()
		_italic.font_names = cn().font_names
		_italic.font_italic = true
	return _italic

static func floor_code(region: String, depth: int) -> String:
	return "%s-%02d" % [REGION_CODE.get(region, "LG"), depth]

static func box(color: Color, border: Color = Color.TRANSPARENT, border_width: int = 0, margin: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	if border_width > 0:
		style.border_color = border
		style.set_border_width_all(border_width)
	for side in ["left", "right", "top", "bottom"]: style.set("content_margin_" + side, margin)
	return style

## An item's name with each prefix in its grade's colour (装备前缀策划案 §2.1).
static func item_name(item: Item, size: int = 14) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_OFF
	r.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_override("normal_font", cn())
	r.add_theme_font_size_override("normal_font_size", size)
	r.text = item.name_bbcode()
	return r

static func label(text: String, size: int = 14, color: Color = FG, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font if font != null else cn())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	fit(l, size)
	return l

## English runs wider than the Chinese a fixed box was laid out for: when the
## shown text overflows its control, the font steps down (to 70 %). Controls
## laid out by a container are sized to their text and never shrink (so no
## ellipsis either: it would shrink their minimum size and feed back). Chinese
## keeps `size` untouched.
static func fit(control: Control, size: int) -> void:
	control.set_meta("fit_size", size)
	control.add_to_group("ak_fit")
	control.resized.connect(refit.bind(control))

static func refit(control: Control) -> void:
	if not is_instance_valid(control) or not control.has_meta("fit_size"): return
	var size: int = control.get_meta("fit_size")
	var text: String = control.get("text")
	var font := control.get_theme_font("font")
	var room := control.size.x
	if control is Button:
		var style := control.get_theme_stylebox("normal")
		if style != null: room -= style.content_margin_left + style.content_margin_right
	var shown := I18n.t(text)
	var lines := shown.split("\n")
	var widest := func(s: int) -> float:
		var w := 0.0
		for line in lines: w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x)
		return w
	var pick := size
	if I18n.is_english() and room > 4.0:
		var floor_size := maxi(9, roundi(size * 0.7))
		while pick > floor_size and float(widest.call(pick)) > room + 0.5: pick -= 1
	control.add_theme_font_size_override("font_size", pick)

## Buttons: "plain" grey, "blue" confirm, "yellow", "paper" (selected tab), "ghost".
static func button(text: String, kind: String = "plain", size: int = 14) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", cn())
	b.add_theme_font_size_override("font_size", size)
	style_button(b, kind)
	fit(b, size)
	return b

## A10 front door: a menu button the keyboard can reach. Focus is on (arrow
## keys move it, Enter/Space press it), a white focus frame shows where it is,
## and the button carries an English accessible name. Only the title, slot,
## new-save, save-card and pause menus use it: everywhere else buttons stay
## FOCUS_NONE, so Space (the skill key) never presses a button in play.
static var _focus_frame: StyleBoxFlat

static func keyboard(b: Button, accessible: String) -> Button:
	b.focus_mode = Control.FOCUS_ALL
	b.accessibility_name = accessible
	if _focus_frame == null:
		_focus_frame = StyleBoxFlat.new()
		_focus_frame.draw_center = false
		_focus_frame.set_border_width_all(2)
		_focus_frame.border_color = FG
		_focus_frame.set_expand_margin_all(2)
	b.add_theme_stylebox_override("focus", _focus_frame)
	return b

## The button boxes per kind, shared by every button (nothing changes a
## button's box in place: a screen that wants other margins duplicates it).
static var _button_styles := {}

static func style_button(b: Button, kind: String) -> void:
	var base: Color = {"plain": PLATE_3, "blue": BLUE, "yellow": SP, "paper": PAPER, "ghost": Color(0, 0, 0, 0.55), "green": GREEN}.get(kind, PLATE_3)
	var text_color := INK if kind in ["yellow", "paper", "green"] else FG
	if not _button_styles.has(kind):
		var styles := {}
		for state in ["normal", "hover", "pressed", "disabled"]:
			var c := base
			if state == "hover": c = base.lightened(0.12)
			elif state == "pressed": c = base.darkened(0.15)
			elif state == "disabled": c = Color(base.r, base.g, base.b, 0.35)
			var style: StyleBox = box(c, Color.TRANSPARENT, 0, 0)
			style.content_margin_left = 14
			style.content_margin_right = 14
			style.content_margin_top = 7
			style.content_margin_bottom = 7
			styles[state] = style
		styles["focus"] = StyleBoxEmpty.new()
		_button_styles[kind] = styles
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, _button_styles[kind][state])
	b.add_theme_color_override("font_color", text_color)
	b.add_theme_color_override("font_hover_color", text_color)
	b.add_theme_color_override("font_pressed_color", text_color)
	# A10 keyboard focus: the focused text keeps its colour (the default focus
	# colour is white, unreadable on a light box).
	b.add_theme_color_override("font_focus_color", text_color)
	b.add_theme_color_override("font_hover_pressed_color", text_color)
	b.add_theme_color_override("font_disabled_color", Color(text_color.r, text_color.g, text_color.b, 0.45))

## A small tag: dark text on a colour, or light on dark.
static func tag(text: String, color: Color = PAPER, dark_text: bool = true) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(color, Color.TRANSPARENT, 0, 0))
	var style: StyleBoxFlat = p.get_theme_stylebox("panel")
	style.content_margin_left = 6
	style.content_margin_right = 6
	p.add_child(label(text, 11, INK if dark_text else FG))
	return p

## A section heading: white bar, bold Chinese, small wide English.
static func section(text: String, en_text: String = "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var bar := ColorRect.new()
	bar.color = FG
	bar.custom_minimum_size = Vector2(4, 14)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	row.add_child(label(text, 14, FG))
	if not en_text.is_empty():
		var e := label(en_text, 10, DIM, en())
		e.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(e)
	return row

## Draws a horizontal bar on `canvas`.
static func draw_bar(canvas: CanvasItem, rect: Rect2, ratio: float, fill: Color, back: Color = Color(0, 0, 0, 0.75)) -> void:
	canvas.draw_rect(rect, back)
	canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(ratio, 0.0, 1.0), rect.size.y)), fill)

## A star polygon centred on `c`.
static func star(c: Vector2, r: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(10):
		var radius := r if i % 2 == 0 else r * 0.45
		var a := -PI / 2.0 + i * PI / 5.0
		points.append(c + Vector2(cos(a), sin(a)) * radius)
	return points

static func diamond(c: Vector2, r: float) -> PackedVector2Array:
	return PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])

## The interact key's prompt (用户 2026-11-06: E更明显一些，周围做动态的收缩/扩大蓝框):
## a paper key cap with the bound key, and a blue frame around it that
## breathes out and in, fading as it opens. `c` is the cap's centre.
const KEY_PROMPT_PERIOD := 1.2
static func draw_key_prompt(canvas: CanvasItem, c: Vector2, key: String) -> void:
	var font := en()
	var size := 18 if key.length() <= 2 else 13
	var text_w := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var half := Vector2(maxf(15.0, text_w * 0.5 + 8.0), 15.0)
	canvas.draw_rect(Rect2(c - half - Vector2(3, 3), (half + Vector2(3, 3)) * 2.0), Color(0, 0, 0, 0.8))
	canvas.draw_rect(Rect2(c - half, half * 2.0), PAPER)
	canvas.draw_string(font, Vector2(c.x - text_w * 0.5, c.y + size * 0.36), key, HORIZONTAL_ALIGNMENT_LEFT, -1, size, INK)
	# 0 → 1 → 0 over the period: the frame from just outside the cap to 9 px further.
	var t := fmod(Time.get_ticks_msec() / 1000.0, KEY_PROMPT_PERIOD) / KEY_PROMPT_PERIOD
	var swell := 0.5 - 0.5 * cos(t * TAU)
	var grow := Vector2.ONE * (6.0 + 9.0 * swell)
	var frame := Rect2(c - half - grow, (half + grow) * 2.0)
	var colour := Color(HOLO, 1.0 - 0.55 * swell)
	canvas.draw_rect(frame, colour, false, 2.0)
	# Brighter corner brackets ride on the frame.
	var arm := 7.0
	for corner in [frame.position, Vector2(frame.end.x, frame.position.y), frame.end, Vector2(frame.position.x, frame.end.y)]:
		var sx := 1.0 if corner.x < c.x else -1.0
		var sy := 1.0 if corner.y < c.y else -1.0
		canvas.draw_line(corner, corner + Vector2(arm * sx, 0), Color(HOLO, colour.a), 3.0)
		canvas.draw_line(corner, corner + Vector2(0, arm * sy), Color(HOLO, colour.a), 3.0)

const KIND_NAMES := {"attack": "攻击", "defense": "防守", "fortune": "机缘", "life": "生存", "tempo": "节奏", "wave": "技能"}

## AK's big confirm button: bold Chinese over small wide English (获取 / ACQUIRE).
## The Chinese is also kept as the "label" meta so tests can find it.
static func go_button(cn_text: String, en_text: String, kind: String = "blue", cn_size: int = 20) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.set_meta("label", cn_text)
	style_button(b, kind)
	var dark := kind in ["yellow", "paper", "green"]
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", -2)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cn_label := label(cn_text, cn_size, INK if dark else FG)
	cn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cn_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(cn_label)
	if not en_text.is_empty():
		var en_label := label(en_text, 9, Color(INK, 0.7) if dark else Color(FG, 0.7), en())
		en_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		en_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(en_label)
	b.add_child(column)
	return b

## Placed absolutely: `node` at `at`, sized `size` when given.
static func put(parent: Node, node: Control, at: Vector2, size: Vector2 = Vector2.ZERO) -> Control:
	node.position = at
	if size != Vector2.ZERO:
		node.custom_minimum_size = size
		node.size = size
	parent.add_child(node)
	return node

static func rect(color: Color, at: Vector2, size: Vector2) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.position = at
	r.size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## Tier colour of an item tile: potions green, materials and legend pieces
## their own colour, gear by rarity.
static func tier_color(item: Item) -> Color:
	if item.is_potion(): return GREEN
	if not item.material_id.is_empty() or item.is_legend(): return item.rarity_color()
	return TIER[clampi(item.rarity, 0, Item.RARITY_MAX)]

## A depot-style item square of `box` size: rarity glow from the bottom, the icon
## scaled to fit (nearest), or the name when there is no icon; stack count box.
static func item_icon(item: Item, box: Vector2) -> ItemSquare:
	var tile := ItemSquare.new()
	tile.item = item
	tile.custom_minimum_size = box
	tile.size = box
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tile

## A relic square: dark plate, rarity line at the bottom, and the relic's icon at
## a whole multiple of its 72 px (RelicIcons); relics without art show the first
## character big in the rarity colour.
static func relic_icon(relic: Dictionary, side: float) -> Control:
	var tile := Panel.new()
	tile.custom_minimum_size = Vector2(side, side)
	tile.size = Vector2(side, side)
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c: Color = RelicCatalog.RARITY_COLORS[relic.rarity]
	var style := box(PLATE_SOLID, LINE, 1)
	style.border_width_bottom = 3
	style.border_color = c
	tile.add_theme_stylebox_override("panel", style)
	var texture := RelicIcons.texture_for(relic)
	if texture != null:
		var scale := maxi(1, floori(side / RelicIcons.NATIVE))
		var art := TextureRect.new()
		art.texture = texture
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_SCALE
		art.size = texture.get_size() * scale
		art.position = ((Vector2(side, side) - art.size) * 0.5).floor()
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(art)
		return tile
	var glyph := label(I18n.t(str(relic.name)).replace("\"", "").replace("《", "").replace("“", "").left(1), int(side * 0.4), c)
	glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(glyph)
	return tile

## A row of AK segmented buttons; the current one is paper. `on_pick(index)`.
static func toggle(names: Array, current: int, on_pick: Callable, size: int = 14) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	for i in range(names.size()):
		var b := button(str(names[i]), "paper" if i == current else "plain", size)
		b.custom_minimum_size = Vector2(88, 38)
		var index := i
		b.pressed.connect(func(): on_pick.call(index))
		row.add_child(b)
	return row

## The page each paged container shows (the pack: main pack and bags,
## 用户 2026-11-02, 恐怖黎明), kept across rebuilds.
static var _shown_pages := {}

static func shown_page(bag: ItemContainer) -> int:
	return clampi(int(_shown_pages.get(bag.get_instance_id(), 0)), 0, bag.page_count() - 1)

static func show_page(bag: ItemContainer, page: int) -> void:
	_shown_pages[bag.get_instance_id()] = page

## One numbered tab per page, the shown one lit. With `accept` (data, page)
## -> bool and `take` (data, page), an item dragged onto a tab goes to that page.
static func page_tabs(bag: ItemContainer, on_pick: Callable, accept: Callable = Callable(), take: Callable = Callable()) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	var shown := shown_page(bag)
	for i in range(bag.page_count()):
		var tab := PageTab.new()
		tab.text = str(i + 1)
		tab.focus_mode = Control.FOCUS_NONE
		style_button(tab, "blue" if i == shown else "ghost")
		tab.add_theme_font_override("font", en())
		tab.add_theme_font_size_override("font_size", 12)
		tab.custom_minimum_size = Vector2(34, 26)
		tab.page = i
		tab.accept = accept
		tab.take = take
		var index := i
		tab.pressed.connect(func(): show_page(bag, index); on_pick.call(index))
		row.add_child(tab)
	return row

class PageTab extends Button:
	var page := 0
	var accept: Callable
	var take: Callable

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		return accept.is_valid() and bool(accept.call(data, page))

	func _drop_data(_at: Vector2, data: Variant) -> void:
		if take.is_valid(): take.call(data, page)

## 赤金 / 龙门币 amount with its glyph, for screen corners.
static func money(kind: String, amount: String, size: int = 20) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var glyph := Glyph.new()
	glyph.kind = kind
	glyph.custom_minimum_size = Vector2(16, 16)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(glyph)
	row.add_child(label(amount, size, SP if kind == "gold" else FG, en()))
	return row

## A selected-state frame (AK's yellow corner box) over `parent`.
static func frame(parent: Control, color: Color = SP, width: float = 2.0) -> void:
	var f := ReferenceRect.new()
	f.border_color = color
	f.border_width = width
	f.editor_only = false
	f.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(f)


class Glyph extends Control:
	var kind := "gold"
	func _draw() -> void:
		var c := size * 0.5
		if kind == "gold":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-8, 4), c + Vector2(-5, -3), c + Vector2(5, -3), c + Vector2(8, 4)]), AK.SP)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -3), c + Vector2(5, -3), c + Vector2(4, -1), c + Vector2(-4, -1)]), Color("fff6c2"))
		else:
			draw_circle(c, 7, AK.FG)
			draw_circle(c, 4.5, AK.INK)


## A 燃料罐's fill (燃料储备修订案 §1): a bar up its left edge and "36/60" at the foot.
static func draw_fuel(control: Control, item: Item) -> void:
	var s := control.size
	var share := float(item.fuel) / Fuel.TANK_FULL
	var h := s.y - 8.0
	control.draw_rect(Rect2(3, 4, 4, h), Color(0, 0, 0, 0.6))
	control.draw_rect(Rect2(3, 4 + h * (1.0 - share), 4, h * share), AK.SP if share > 0.0 else AK.DIM)
	var label := "%d/%d" % [item.fuel, Fuel.TANK_FULL]
	var w := en().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	control.draw_rect(Rect2(s.x - w - 6, s.y - 18, w + 6, 14), Color.BLACK)
	control.draw_string(en(), Vector2(s.x - w - 3, s.y - 7), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)


class ItemSquare extends Control:
	var item: Item
	var dim := false
	## A shop tile draws its own price and stock instead of the stack count.
	var hide_count := false
	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	func _draw() -> void:
		if item == null: return
		var s := size
		draw_rect(Rect2(Vector2.ZERO, s), AK.PLATE_2)
		var c := AK.tier_color(item)
		for i in range(8):
			var t := float(i) / 8
			draw_rect(Rect2(0, s.y * (0.4 + 0.6 * t), s.x, s.y * 0.6 / 8 + 1), Color(c.r, c.g, c.b, 0.06 + 0.32 * t))
		draw_rect(Rect2(0, s.y - 3, s.x, 3), c)
		var texture := ItemIcons.texture_for(item)
		if texture != null:
			# A turned item (Item.rotate) fits its art the other way round.
			var art := Vector2(texture.get_height(), texture.get_width()) if item.rotated else texture.get_size()
			var k := minf(1.0, minf((s.x - 6) / art.x, (s.y - 8) / art.y))
			if s.x >= art.x * 2 + 6 and s.y >= art.y * 2 + 8: k = 2.0
			var shown := texture.get_size() * k
			if item.rotated:
				draw_set_transform((s * 0.5).floor(), PI * 0.5)
				draw_texture_rect(texture, Rect2((-shown * 0.5).floor(), shown), false)
				draw_set_transform(Vector2.ZERO)
			else:
				draw_texture_rect(texture, Rect2(((s - shown) * 0.5).floor(), shown), false)
		else:
			# No icon yet: as many characters of the name as fit.
			var font_size := 12 if s.x < 60 else 14
			var shown_name := I18n.t(item.item_name)
			# English drops whole words from the end (then shrinks); Chinese, characters.
			while I18n.is_english() and shown_name.contains(" ") and AK.cn().get_string_size(shown_name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > s.x - 6:
				shown_name = shown_name.substr(0, shown_name.rfind(" "))
			while I18n.is_english() and font_size > 9 and AK.cn().get_string_size(shown_name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > s.x - 6:
				font_size -= 1
			while shown_name.length() > 1 and AK.cn().get_string_size(shown_name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > s.x - 6:
				shown_name = shown_name.left(shown_name.length() - 1)
			var w := AK.cn().get_string_size(shown_name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			draw_string(AK.cn(), Vector2((s.x - w) * 0.5, s.y * 0.5 + 5), shown_name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, AK.FG)
		if Fuel.is_tank(item): AK.draw_fuel(self, item)
		if item.is_stackable() and not hide_count:
			var count := str(item.quantity)
			var cw := AK.en().get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_rect(Rect2(s.x - cw - 6, s.y - 18, cw + 6, 14), Color.BLACK)
			draw_string(AK.en(), Vector2(s.x - cw - 3, s.y - 7), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
		# 镶嵌槽 (抗性为王修订案 v0.4 §7.1), as on the inventory's tiles.
		if InlayCatalog.has_slot(item): InlayCatalog.draw_mark(self, item, Vector2(s.x - (20.0 if not item.exclusive_region.is_empty() else 8.0), 8.0))
		if dim: draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.62))


## A clickable bag (pack or safe bag) for shop and camp screens: tiles where the
## items lie, those `allowed` refuses dimmed, the `selected` one outlined yellow.
## `on_pick(item)` fires on a click on an allowed item.
class BagGrid extends Control:
	const CELL := 40
	var container: ItemContainer
	var allowed: Callable
	var on_pick: Callable
	var selected: Item
	## Drag trading (TraderScreen): drag_out(item) -> payload or null; accept(data)
	## -> bool and take(data) for what is dropped on the grid.
	var drag_out: Callable
	var accept: Callable
	var take: Callable
	## Each tile shows the item's hover card (TraderScreen.ShelfTile); on_hover(item) on entering.
	var cards := false
	var on_hover: Callable
	## Right click on a piece (the workbench: into the warehouse).
	var on_alt: Callable
	## The 出售 page: tag_of(item) -> its price ("" = no tag), in tag_currency.
	var tag_of: Callable
	var tag_currency := "gold"
	## The page shown (the pack's pages: tabs above the grid's right end).
	var page := 0

	static func make(bag: ItemContainer, allow: Callable = Callable(), pick: Callable = Callable(), current: Item = null) -> BagGrid:
		var grid := BagGrid.new()
		grid.container = bag
		grid.allowed = allow
		grid.on_pick = pick
		grid.selected = current
		grid.page = AK.shown_page(bag)
		grid.custom_minimum_size = Vector2(bag.width, bag.height) * CELL
		return grid

	func _ready() -> void:
		_fill()

	func _show(p_page: int) -> void:
		page = p_page
		for child in get_children():
			remove_child(child)
			child.queue_free()
		_fill()
		queue_redraw()

	func _fill() -> void:
		if container.page_count() > 1:
			var tabs := AK.page_tabs(container, _show)
			tabs.alignment = BoxContainer.ALIGNMENT_END
			tabs.position = Vector2(0, -30)
			tabs.size = Vector2(custom_minimum_size.x, 26)
			add_child(tabs)
		for item in container.items_on(page):
			var ok: bool = not allowed.is_valid() or allowed.call(item)
			var tile: Button = TraderScreen.ShelfTile.new() if cards else Button.new()
			if cards: tile.item = item
			tile.focus_mode = Control.FOCUS_NONE
			tile.flat = true
			tile.position = Vector2(item.grid_x, item.grid_y) * CELL
			tile.size = Vector2(item.width, item.height) * CELL - Vector2.ONE
			tile.set_meta("item", item)
			var square := AK.item_icon(item, tile.size)
			square.dim = not ok
			tile.add_child(square)
			var price: String = str(tag_of.call(item)) if tag_of.is_valid() else ""
			if not price.is_empty():
				square.hide_count = true
				var tag := TraderScreen.PriceTag.new()
				tag.text = price
				tag.currency = tag_currency
				tag.stock = "×%d" % item.quantity if item.is_stackable() and item.quantity > 1 else ""
				tag.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
				tile.add_child(tag)
			if item == selected: AK.frame(tile)
			if ok and on_pick.is_valid():
				var shown := item
				tile.pressed.connect(func(): on_pick.call(shown))
			if on_hover.is_valid():
				var hovered := item
				tile.mouse_entered.connect(func(): on_hover.call(hovered))
			if ok and on_alt.is_valid():
				var alt := item
				tile.gui_input.connect(func(event: InputEvent):
					if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT: on_alt.call(alt))
			var dragged := item
			tile.set_drag_forwarding((func(_at: Vector2) -> Variant: return _drag(dragged, tile.size)) if ok and drag_out.is_valid() else Callable(),
				_can_drop_data if accept.is_valid() else Callable(), _drop_data if accept.is_valid() else Callable())
			add_child(tile)

	func _drag(item: Item, cells: Vector2) -> Variant:
		var data: Variant = drag_out.call(item)
		if data != null:
			var ghost := AK.item_icon(item, cells)
			ghost.modulate.a = 0.8
			set_drag_preview(ghost)
		return data

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		return accept.is_valid() and bool(accept.call(data))

	func _drop_data(_at: Vector2, data: Variant) -> void:
		if take.is_valid(): take.call(data)

	func _draw() -> void:
		var cells := container.page_size(page)
		draw_rect(Rect2(Vector2.ZERO, Vector2(cells) * CELL), Color(0, 0, 0, 0.55))
		for x in range(cells.x + 1): draw_line(Vector2(x * CELL, 0), Vector2(x * CELL, cells.y * CELL), Color(1, 1, 1, 0.07))
		for y in range(cells.y + 1): draw_line(Vector2(0, y * CELL), Vector2(cells.x * CELL, y * CELL), Color(1, 1, 1, 0.07))
