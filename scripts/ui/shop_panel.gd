class_name ShopPanel
extends PanelContainer
## Магазин бесконечного режима между секторами: улучшения за кредиты, «В следующий сектор».
## Сам ничего не покупает — сообщает purchase(id); игра списывает кредиты и вызывает refresh().

signal purchase(id: String)
signal closed

const C := preload("res://scripts/core/game_config.gd")
const WIDTH := 660.0
## Все строки одной высоты — под название и описание в две строки; короткое описание
## центрируется по вертикали.
const ROW_HEIGHT := 78.0

var credits := 0
var levels := {}
var lives := 0
var next_sector := 2

var _credits_label: Label
var _rows: VBoxContainer
var _buttons := {}


func _ready() -> void:
	var col := UI.column(WIDTH, 10)
	add_child(col)
	col.add_child(UI.title("МАГАЗИН", 44))
	_credits_label = UI.label("", 28, C.COLOR_YELLOW, Fonts.BOLD)
	col.add_child(_credits_label)
	col.add_child(UI.label("Улучшения действуют до конца партии", 18, Color(1, 1, 1, 0.5)))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(WIDTH, 560)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rows = UI.column(WIDTH - 20, 8)
	scroll.add_child(_rows)
	col.add_child(scroll)
	for it in Upgrades.CATALOG:
		_rows.add_child(_make_row(it))
	col.add_child(UI.button("В сектор %d  →" % next_sector, func() -> void: closed.emit()))
	refresh(credits, levels, lives)


func open_focus() -> void:
	var f := UI.first_focusable(self)
	if f:
		f.grab_focus()


func refresh(p_credits: int, p_levels: Dictionary, p_lives: int) -> void:
	credits = p_credits
	levels = p_levels
	lives = p_lives
	if _credits_label == null:
		return
	_credits_label.text = "Кредиты: %d" % credits
	for id in _buttons:
		var row: Dictionary = _buttons[id]
		var cost := Upgrades.price(id, levels)
		var lv := Upgrades.level_of(levels, id)
		var it := Upgrades.item(id)
		var b: Button = row["button"]
		var title: Label = row["title"]
		var desc: Label = row["desc"]
		var dots := ""
		if not it.get("repeat", false):
			var mx := Upgrades.max_level(id)
			dots = "  " + "●".repeat(lv) + "○".repeat(mx - lv)
		title.text = it["name"] + dots
		desc.text = Upgrades.next_desc(id, levels)
		if cost < 0:
			b.text = "Куплено" if not it.get("consumable", false) else "Есть"
			b.disabled = true
		elif id == "life" and lives >= C.MAX_LIVES:
			b.text = "Максимум"
			b.disabled = true
		else:
			b.text = "%d" % cost
			b.disabled = cost > credits
		b.add_theme_color_override("font_color", C.COLOR_YELLOW if not b.disabled else Color(1, 1, 1, 0.3))


func _make_row(it: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.custom_minimum_size.y = ROW_HEIGHT
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(52, 52)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var item_id: String = it["id"]
	icon.draw.connect(func() -> void:
		var r := Rect2(Vector2(2, 8), Vector2(48, 36))
		icon.draw_rect(r, Color(BonusIcons.POSITIVE_COLOR, 0.12))
		icon.draw_rect(r, Color(BonusIcons.POSITIVE_COLOR, 0.8), false, 1.5)
		Upgrades.draw_icon(icon, item_id, r.get_center(), 10.0, Color.WHITE, 2.0, Fonts.weight(Fonts.BOLD)))
	row.add_child(icon)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	var title := UI.label(it["name"], 22, Color(1, 1, 1, 0.92), Fonts.SEMIBOLD, HORIZONTAL_ALIGNMENT_LEFT)
	var desc := UI.label("", 17, Color(C.COLOR_CHROME, 0.8), Fonts.REGULAR, HORIZONTAL_ALIGNMENT_LEFT)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(title)
	text.add_child(desc)
	row.add_child(text)
	var id: String = it["id"]
	var b := UI.button("", func() -> void: purchase.emit(id), 140.0)
	b.custom_minimum_size.y = 52
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 22)
	row.add_child(b)
	_buttons[id] = {"button": b, "title": title, "desc": desc}
	return row
