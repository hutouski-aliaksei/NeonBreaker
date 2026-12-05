class_name LeaderboardView
extends PanelContainer
## Таблица лидеров: вкладки «Кампания» / «Бесконечный», топ-10 (место, имя, очки, уровень, дата).
## highlight — строка только что добавленного результата (подсвечивается и мерцает).

signal closed

const C := preload("res://scripts/core/game_config.gd")
const WIDTH := 640.0

var mode_key := "CAMPAIGN"
var highlight := -1
## Кнопки внизу (по умолчанию — «Назад»); игра после партии подставляет свои.
var actions: Array = []

var _grid: GridContainer
var _tabs := {}
var _rows_highlight: Array[Label] = []
var _t := 0.0


func _ready() -> void:
	var col := UI.column(WIDTH, 14)
	add_child(col)
	col.add_child(UI.title("РЕКОРДЫ", 44))
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 12)
	for key in Leaderboard.MODES:
		var b := UI.button("Кампания" if key == "CAMPAIGN" else "Бесконечный", func() -> void: _show(key), 220.0)
		b.custom_minimum_size.y = 50
		tabs.add_child(b)
		_tabs[key] = b
	col.add_child(tabs)

	_grid = GridContainer.new()
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 22)
	_grid.add_theme_constant_override("v_separation", 6)
	col.add_child(UI.centered(_grid))
	_grid.get_parent().custom_minimum_size = Vector2(WIDTH, 420)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	if actions.is_empty():
		buttons.add_child(UI.button("Назад", func() -> void: closed.emit(), 260.0))
	else:
		for a in actions:
			buttons.add_child(UI.button(a[0], a[1], 260.0))
	col.add_child(buttons)
	_show(mode_key)


func open_focus() -> void:
	# Фокус — на первую кнопку внизу (после партии это «Заново»), иначе на вкладку.
	var bottom: Node = get_child(0).get_child(get_child(0).get_child_count() - 1)
	var f := UI.first_focusable(bottom)
	if f:
		f.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if visible and actions.is_empty() and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _show(key: String) -> void:
	mode_key = key
	for k in _tabs:
		var b: Button = _tabs[k]
		b.add_theme_color_override("font_color", C.COLOR_CYAN if k == key else Color(1, 1, 1, 0.5))
	for ch in _grid.get_children():
		ch.queue_free()
	_rows_highlight.clear()
	var head_col := Color(C.COLOR_CHROME, 0.7)
	for h in ["#", "ИМЯ", "ОЧКИ", "УР.", "ДАТА"]:
		var l := UI.header(h)
		l.add_theme_color_override("font_color", head_col)
		_grid.add_child(l)
	var rows := Leaderboard.table(key)
	if rows.is_empty():
		for i in 5:
			_grid.add_child(UI.label("—" if i == 1 else "", 22, Color(1, 1, 1, 0.3)))
		return
	for i in rows.size():
		var r: Dictionary = rows[i]
		var hl := i == highlight and key == mode_key
		var base := C.COLOR_YELLOW if hl else (C.COLOR_GOLD if i == 0 else Color(1, 1, 1, 0.85))
		var cells := [
			["%d" % (i + 1), HORIZONTAL_ALIGNMENT_RIGHT, Fonts.BOLD],
			[r["name"], HORIZONTAL_ALIGNMENT_LEFT, Fonts.SEMIBOLD],
			["%07d" % r["score"], HORIZONTAL_ALIGNMENT_RIGHT, Fonts.BOLD],
			["%d" % r["level"], HORIZONTAL_ALIGNMENT_CENTER, Fonts.MEDIUM],
			[_date(r["date"]), HORIZONTAL_ALIGNMENT_RIGHT, Fonts.REGULAR],
		]
		for c in cells:
			var l := UI.label(c[0], 24 if c[2] != Fonts.REGULAR else 18, base, c[2], c[1])
			if c[1] == HORIZONTAL_ALIGNMENT_LEFT:
				l.custom_minimum_size = Vector2(210, 0)
			_grid.add_child(l)
			if hl:
				_rows_highlight.append(l)


func _process(delta: float) -> void:
	_t += delta
	for l in _rows_highlight:
		l.modulate.a = 0.6 + 0.4 * sin(_t * 6.0)


## «2026-12-05» → «05.12.26».
static func _date(iso: String) -> String:
	var p := iso.split("-")
	if p.size() != 3:
		return iso
	return "%s.%s.%s" % [p[2], p[1], p[0].right(2)]
