extends Control
## Конструктор уровней (docs/GDD.md, раздел 13): рисование сетки, параметры уровня, проверки на лету,
## сохранение в user://levels, тест-игра с возвратом и проверка проходимости ботом в фоне.
##
## Раскладка одна для ПК и телефона: поле с сеткой в натуральном виде, под сеткой — палитра,
## инструменты и действия. На широком экране по бокам — подсказки и статистика.

const C := preload("res://scripts/core/game_config.gd")
const Background := preload("res://scripts/view/neon_background.gd")
const Scanlines := preload("res://scripts/view/scanlines.gd")
const FR := preload("res://scripts/view/field_renderer.gd")
const MENU_SCENE := "res://scenes/main_menu.tscn"
const GAME_SCENE := "res://scenes/game.tscn"
const TEST_PATH := "user://editor_test.json"
const UNDO_LIMIT := 100

## Палитра: символ, название, клавиша.
const TOOLS := [
	["1", "Обычный", "1"], ["2", "Крепкий-2", "2"], ["3", "Крепкий-3", "3"], ["4", "Крепкий-4", "4"],
	["G", "Золотой", "5"], ["M", "Металл", "6"], ["X", "Взрывной", "7"], ["E", "Электро", "8"],
	["I", "Невидимый", "9"], [".", "Ластик", "0"],
]
const PALETTE_NAMES := {"neon": "Неон", "ice": "Лёд", "sunset": "Закат", "toxic": "Токсик"}

## Параметры уровня (кроме сетки).
var level := LevelData.new()
var path := ""
var _dirty := false
var _undo: Array = []
var _redo: Array = []

var _field: Control
var _grid: EditorGrid
var _title: Label
var _status: Label
var _bot_label: Label
var _palette_buttons := {}
var _mirror_button: Button
var _exit_button: Button
var _exit_confirm := false
var _side_left: Label
var _side_right: Label
var _overlay: Control
var _notice: Label
var _notice_time := 0.0

var _bot_thread: Thread
var _bot_cancel := false
var _bot_progress := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = NeonTheme.get_theme()
	add_child(Background.new())

	_field = Control.new()
	_field.size = C.FIELD_SIZE
	add_child(_field)
	_build_field()

	_side_left = UI.label("", 19, Color(C.COLOR_CHROME, 0.85), Fonts.MEDIUM, HORIZONTAL_ALIGNMENT_LEFT)
	_side_right = UI.label("", 19, Color(1, 1, 1, 0.85), Fonts.MEDIUM, HORIZONTAL_ALIGNMENT_LEFT)
	for l in [_side_left, _side_right]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var panel := PanelContainer.new()
		panel.add_child(l)
		add_child(panel)
	_notice = UI.label("", 22, C.COLOR_ORANGE, Fonts.SEMIBOLD)
	add_child(_notice)
	add_child(Scanlines.new())

	_load_initial()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_refresh()
	Settings.notice_requested.connect(_show_notice)
	Audio.play_music("menu_theme")


func _exit_tree() -> void:
	_stop_bot()


# --- Сборка экрана ----------------------------------------------------------

func _build_field() -> void:
	var frame := Control.new()
	frame.size = C.FIELD_SIZE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.draw.connect(func() -> void:
		frame.draw_rect(Rect2(Vector2(C.WALL, 0), Vector2(C.FIELD_SIZE.x - C.WALL * 2, C.FIELD_SIZE.y)), Color(C.COLOR_BG, 0.86))
		frame.draw_texture_rect(FR.TEX_FRAME_TL, Rect2(-16, 64, 88, 88), false)
		frame.draw_texture_rect(FR.TEX_FRAME_TOP, Rect2(72, 64, C.FIELD_SIZE.x - 144, 88), false)
		frame.draw_texture_rect(FR.TEX_FRAME_TR, Rect2(C.FIELD_SIZE.x - 72, 64, 88, 88), false)
		frame.draw_texture_rect(FR.TEX_FRAME_LEFT, Rect2(-16, 152, 88, C.FIELD_SIZE.y - 152), false)
		frame.draw_texture_rect(FR.TEX_FRAME_RIGHT, Rect2(C.FIELD_SIZE.x - 72, 152, 88, C.FIELD_SIZE.y - 152), false))
	_field.add_child(frame)

	_title = UI.label("", 26, C.COLOR_CYAN, Fonts.BOLD)
	_title.position = Vector2(0, 14)
	_title.size = Vector2(C.FIELD_SIZE.x, 40)
	_field.add_child(_title)

	_grid = EditorGrid.new()
	_grid.position = C.GRID_ORIGIN
	_grid.stroke_started.connect(_push_undo)
	_grid.changed.connect(func() -> void:
		_dirty = true
		_refresh())
	_field.add_child(_grid)

	var x0 := C.PLAY_RECT.position.x
	var w := C.PLAY_RECT.size.x
	_status = UI.label("", 18, Color(1, 1, 1, 0.8), Fonts.MEDIUM)
	_status.position = Vector2(x0, C.GRID_ORIGIN.y + C.GRID_MAX_ROWS * C.BRICK_SIZE.y + 8)
	_status.size = Vector2(w, 50)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_field.add_child(_status)

	# Палитра: 2 ряда по 5.
	var pal := GridContainer.new()
	pal.columns = 5
	pal.add_theme_constant_override("h_separation", 10)
	pal.add_theme_constant_override("v_separation", 10)
	pal.position = Vector2(x0, 778)
	for t in TOOLS:
		var b := _palette_button(t[0], t[1])
		pal.add_child(b)
		_palette_buttons[t[0]] = b
	_field.add_child(pal)

	var tools := _button_row(Vector2(x0, 978), w, [
		["Отменить", _undo_step], ["Вернуть", _redo_step], ["Зеркало", _toggle_mirror], ["Очистить", _clear_all]])
	_mirror_button = tools[2]
	_button_row(Vector2(x0, 1052), w, [["Параметры", _show_properties], ["Сохранить", _save], ["Тест", _test_play]])
	var last := _button_row(Vector2(x0, 1126), w, [["Проверка ботом", _start_bot], ["Выход", _exit]])
	_exit_button = last[1]
	_bot_label = UI.label("", 18, Color(1, 1, 1, 0.75), Fonts.MEDIUM)
	_bot_label.position = Vector2(x0, 1200)
	_bot_label.size = Vector2(w, 60)
	_bot_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_field.add_child(_bot_label)
	_select_tool("1")


func _palette_button(ch: String, title: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(126, 76)
	b.clip_text = true
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_ALL
	b.text = title
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_constant_override("h_separation", 0)
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var base := NeonTheme.get_theme().get_stylebox(state if state != "hover_pressed" else "pressed", "Button").duplicate() as StyleBoxFlat
		base.content_margin_top = 44
		base.content_margin_bottom = 4
		base.content_margin_left = 4
		base.content_margin_right = 4
		b.add_theme_stylebox_override(state, base)
	var icon := Control.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.position = Vector2(35, 9)
	icon.size = Vector2(56, 28)
	icon.draw.connect(func() -> void:
		if ch == ".":
			icon.draw_rect(Rect2(Vector2.ZERO, icon.size), Color(1, 1, 1, 0.25), false, 2.0)
			icon.draw_line(Vector2(6, 4), Vector2(50, 24), Color(1.0, 0.3, 0.4), 3.0)
		else:
			EditorGrid.draw_brick(icon, ch, Rect2(Vector2.ZERO, icon.size), C.PALETTES.get(level.palette, C.PALETTES["neon"]), 0))
	b.add_child(icon)
	b.pressed.connect(func() -> void:
		Audio.play("ui_click", 1.0, -6.0, 0.0)
		_select_tool(ch))
	return b


func _button_row(pos: Vector2, width: float, items: Array) -> Array:
	var row := HBoxContainer.new()
	row.position = pos
	row.size = Vector2(width, NeonTheme.BUTTON_HEIGHT)
	row.add_theme_constant_override("separation", 10)
	var out := []
	for it in items:
		var b := UI.button(it[0], it[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true  # ширина ряда делится поровну, подпись не раздвигает кнопки
		b.add_theme_font_size_override("font_size", 22)
		row.add_child(b)
		out.append(b)
	_field.add_child(row)
	return out


func _layout() -> void:
	var vp := get_viewport_rect().size
	_field.position = ((vp - C.FIELD_SIZE) * 0.5).floor()
	var side := (vp.x - C.FIELD_SIZE.x) * 0.5
	var wide := side >= 300.0
	var lp: Control = _side_left.get_parent()
	var rp: Control = _side_right.get_parent()
	lp.visible = wide
	rp.visible = wide
	if wide:
		var w := minf(side - 60.0, 400.0)
		_side_left.custom_minimum_size = Vector2(w - 72.0, 0)
		_side_right.custom_minimum_size = Vector2(w - 72.0, 0)
		lp.position = Vector2(_field.position.x - 40.0 - w, _field.position.y + 100.0)
		rp.position = Vector2(_field.position.x + C.FIELD_SIZE.x + 40.0, _field.position.y + 100.0)
	_notice.position = Vector2(0, _field.position.y + 1240.0)
	_notice.size = Vector2(vp.x, 40)


# --- Состояние --------------------------------------------------------------

func _load_initial() -> void:
	var draft: Dictionary = GameState.editor_draft
	GameState.return_to_editor = false
	if not draft.is_empty():
		_apply_draft(draft)
		return
	if GameState.editor_path != "":
		var result := LevelLoader.load_file(GameState.editor_path)
		if result["level"] != null:
			path = GameState.editor_path
			_set_level(result["level"])
			return
		_show_notice("Не удалось открыть уровень: %s" % "; ".join(PackedStringArray(result["errors"])))
	level = LevelData.new()
	level.name = "Мой уровень"
	level.author = Settings.player_name


func _set_level(l: LevelData) -> void:
	level = l
	_grid.clear()
	for r in mini(l.grid.size(), C.GRID_MAX_ROWS):
		_grid.rows[r] = l.grid[r].rpad(C.GRID_COLS, ".").left(C.GRID_COLS)
	_grid.palette = C.PALETTES.get(level.palette, C.PALETTES["neon"])


## Уровень из текущей сетки: пустые ряды снизу отбрасываются.
func _build_level() -> LevelData:
	var out := LevelData.from_grid(PackedStringArray(), level.name, level.speed)
	out.author = level.author
	out.bonus_chance = level.bonus_chance
	out.negative_share = level.negative_share
	out.palette = level.palette
	var last := -1
	for r in _grid.rows.size():
		if _grid.rows[r] != ".".repeat(C.GRID_COLS):
			last = r
	var g := PackedStringArray()
	for r in last + 1:
		g.append(_grid.rows[r])
	out.grid = g
	return out


func _draft() -> Dictionary:
	return {
		"rows": _grid.rows.duplicate(), "level": _build_level().to_dict(), "path": path,
		"dirty": _dirty, "undo": _undo.duplicate(), "redo": _redo.duplicate(),
	}


func _apply_draft(d: Dictionary) -> void:
	var errs: Array[String] = []
	var dict: Dictionary = d["level"].duplicate()
	dict["grid"] = ["1".repeat(C.GRID_COLS)]  # параметры читаем без проверки сетки
	var l := LevelData.from_dict(dict, errs)
	if l == null:
		l = LevelData.new()
	_set_level(l)
	var saved_rows: Array = d["rows"]
	for r in saved_rows.size():
		_grid.rows[r] = saved_rows[r]
	path = d["path"]
	_dirty = d["dirty"]
	_undo = d["undo"]
	_redo = d["redo"]


func _push_undo() -> void:
	_undo.append(_grid.rows.duplicate())
	if _undo.size() > UNDO_LIMIT:
		_undo.pop_front()
	_redo.clear()


func _undo_step() -> void:
	if _undo.is_empty():
		return
	_redo.append(_grid.rows.duplicate())
	_restore_rows(_undo.pop_back())


func _redo_step() -> void:
	if _redo.is_empty():
		return
	_undo.append(_grid.rows.duplicate())
	_restore_rows(_redo.pop_back())


func _restore_rows(rows: Array) -> void:
	for r in rows.size():
		_grid.rows[r] = rows[r]
	_dirty = true
	_refresh()


func _clear_all() -> void:
	_push_undo()
	_grid.clear()
	_dirty = true
	_refresh()


func _toggle_mirror() -> void:
	_grid.mirror = not _grid.mirror
	_refresh()


func _select_tool(ch: String) -> void:
	_grid.tool = ch
	for k in _palette_buttons:
		_palette_buttons[k].set_pressed_no_signal(k == ch)


## Обновить подписи, проверки, статистику.
func _refresh() -> void:
	var l := _build_level()
	_grid.palette = C.PALETTES.get(level.palette, C.PALETTES["neon"])
	_grid.walled = l.walled_in_bricks()
	for b in _palette_buttons.values():
		b.get_child(0).queue_redraw()
	_title.text = "КОНСТРУКТОР · %s%s" % [level.name, " *" if _dirty else ""]
	# Включённое зеркало — пурпурная подпись и метка.
	_mirror_button.text = "● Зеркало" if _grid.mirror else "Зеркало"
	_mirror_button.add_theme_color_override("font_color", C.COLOR_MAGENTA if _grid.mirror else Color(1, 1, 1, 0.88))
	_mirror_button.add_theme_color_override("font_focus_color", C.COLOR_MAGENTA if _grid.mirror else Color.WHITE)
	_mirror_button.add_theme_color_override("font_hover_color", C.COLOR_MAGENTA if _grid.mirror else Color.WHITE)

	var stats := l.count_bricks()
	var errors: Array = ["поставь хотя бы один кирпич"]
	if not l.grid.is_empty():
		errors = l.validate()
	if errors.is_empty():
		_status.text = "Кирпичей %d · рядов %d · всё в порядке" % [stats["total"], l.grid.size()]
		_status.add_theme_color_override("font_color", Color(C.COLOR_LIME, 0.85))
	else:
		_status.text = errors[0] + ("  (и ещё %d)" % (errors.size() - 1) if errors.size() > 1 else "")
		_status.add_theme_color_override("font_color", Color(1.0, 0.45, 0.5))

	_side_left.text = "\n".join(PackedStringArray([
		"УПРАВЛЕНИЕ", "",
		"ЛКМ / касание — поставить", "ПКМ — стереть", "протягивание — рисовать", "",
		"1–9, 0 — выбор кирпича", "Ctrl+Z — отменить, Ctrl+Y — вернуть", "Ctrl+S — сохранить", "Esc — выход", "",
		"Невидимые показаны полупрозрачными,", "замурованные — в красной рамке.",
	]))
	var counts := {}
	for row in l.grid:
		for ch in row:
			if ch != ".":
				counts[ch] = counts.get(ch, 0) + 1
	var lines := PackedStringArray(["УРОВЕНЬ", "", level.name])
	lines.append("скорость ×%.2f · бонусы %d %% · штрафы %d %%" % [level.speed, roundi(level.bonus_chance * 100), roundi(level.negative_share * 100)])
	lines.append("палитра: %s" % PALETTE_NAMES.get(level.palette, level.palette))
	lines.append("")
	lines.append("КИРПИЧИ")
	lines.append("")
	for t in TOOLS:
		if counts.has(t[0]):
			lines.append("%s — %d" % [t[1], counts[t[0]]])
	lines.append("всего — %d (золотых можно %d)" % [stats["total"], LevelData.gold_limit(stats["total"])])
	if not errors.is_empty():
		lines.append("")
		lines.append("ОШИБКИ")
		lines.append("")
		for e in errors:
			lines.append("• " + e)
	_side_right.text = "\n".join(lines)


func _process(delta: float) -> void:
	_notice_time = maxf(0.0, _notice_time - delta)
	_notice.modulate.a = clampf(_notice_time, 0.0, 1.0)


func _show_notice(text: String) -> void:
	_notice.text = text
	_notice_time = 3.0


func _unhandled_input(event: InputEvent) -> void:
	if _overlay:
		if event.is_action_pressed(&"ui_cancel"):
			get_viewport().set_input_as_handled()
			_close_overlay()
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var k: Key = event.keycode
	if event.ctrl_pressed:
		if k == KEY_Z and not event.shift_pressed:
			_undo_step()
		elif k == KEY_Y or (k == KEY_Z and event.shift_pressed):
			_redo_step()
		elif k == KEY_S:
			_save()
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if k == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_exit()
		return
	for t in TOOLS:
		if OS.get_keycode_string(k) == t[2]:
			_select_tool(t[0])
			get_viewport().set_input_as_handled()
			return


# --- Параметры, сохранение, выход -------------------------------------------

func _show_properties() -> void:
	var panel := PanelContainer.new()
	var col := UI.column(620, 14)
	panel.add_child(col)
	col.add_child(UI.title("ПАРАМЕТРЫ", 44))
	col.add_child(UI.header("НАЗВАНИЕ"))
	var name_edit := LineEdit.new()
	name_edit.max_length = LevelData.NAME_MAX_LENGTH
	name_edit.text = level.name
	name_edit.custom_minimum_size = Vector2(0, 64)
	name_edit.text_changed.connect(func(t: String) -> void:
		level.name = t.strip_edges() if t.strip_edges() != "" else "Без названия"
		_dirty = true
		_refresh())
	col.add_child(name_edit)
	_prop_slider(col, "Скорость шарика", level.speed, LevelData.SPEED_MIN, LevelData.SPEED_MAX, 0.05, "×%.2f", 1.0,
		func(v: float) -> void: level.speed = v)
	_prop_slider(col, "Шанс бонуса из кирпича", level.bonus_chance, 0.0, 0.5, 0.01, "%d %%", 100.0,
		func(v: float) -> void: level.bonus_chance = v)
	_prop_slider(col, "Доля штрафов", level.negative_share, 0.0, 1.0, 0.05, "%d %%", 100.0,
		func(v: float) -> void: level.negative_share = v)
	col.add_child(UI.header("ПАЛИТРА ОБЫЧНЫХ КИРПИЧЕЙ"))
	var pals := HBoxContainer.new()
	pals.add_theme_constant_override("separation", 10)
	var pal_buttons := {}
	for key in C.PALETTES:
		var b := UI.button(PALETTE_NAMES[key], func() -> void: pass)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 22)
		var cols: Array = C.PALETTES[key]
		b.add_theme_color_override("font_color", cols[0])
		pals.add_child(b)
		pal_buttons[key] = b
	var mark := func() -> void:
		for k in pal_buttons:
			pal_buttons[k].text = ("● " if k == level.palette else "") + PALETTE_NAMES[k]
	for key in pal_buttons:
		pal_buttons[key].pressed.connect(func() -> void:
			level.palette = key
			_dirty = true
			mark.call()
			_refresh())
	mark.call()
	col.add_child(pals)
	col.add_child(UI.button("Готово", _close_overlay))
	_show_overlay(panel)


func _prop_slider(parent: Control, title: String, value: float, lo: float, hi: float, step: float,
		fmt: String, scale: float, setter: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var l := UI.label(title, 22, Color(1, 1, 1, 0.85), Fonts.MEDIUM, HORIZONTAL_ALIGNMENT_LEFT)
	l.custom_minimum_size = Vector2(280, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(220, 40)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var val := UI.label("", 22, C.COLOR_CYAN, Fonts.SEMIBOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	val.custom_minimum_size = Vector2(80, 0)
	var show := func(v: float) -> void:
		val.text = fmt % (roundi(v * scale) if fmt.contains("%d") else v * scale)
	show.call(value)
	s.value_changed.connect(func(v: float) -> void:
		show.call(v)
		setter.call(v)
		_dirty = true
		_refresh())
	row.add_child(s)
	row.add_child(val)
	parent.add_child(row)


func _show_overlay(panel: Control) -> void:
	_close_overlay()
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(C.COLOR_BG, 0.75)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	root.add_child(UI.centered(panel))
	add_child(root)
	_overlay = root
	await get_tree().process_frame
	var f := UI.first_focusable(panel)
	if f:
		f.grab_focus()


func _close_overlay() -> void:
	if _overlay:
		_overlay.queue_free()
		_overlay = null


## Проверить уровень; при ошибках — сообщение и null.
func _checked_level() -> LevelData:
	var l := _build_level()
	if l.grid.is_empty():
		_show_notice("Поставь хотя бы один кирпич")
		return null
	var errors := l.validate()
	if not errors.is_empty():
		_show_notice("Сначала исправь: " + errors[0])
		return null
	return l


func _save() -> void:
	var l := _checked_level()
	if l == null:
		return
	if path == "":
		var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
		path = LevelLoader.CUSTOM_DIR + "level_%s.json" % stamp
	var err := LevelLoader.save_file(l, path)
	if err != OK:
		_show_notice("Не удалось сохранить: %s" % error_string(err))
		return
	_dirty = false
	_refresh()
	_show_notice("Сохранено: %s" % path.get_file())


func _test_play() -> void:
	var l := _checked_level()
	if l == null:
		return
	if LevelLoader.save_file(l, TEST_PATH) != OK:
		_show_notice("Не удалось подготовить тест")
		return
	_stop_bot()
	GameState.editor_draft = _draft()
	GameState.return_to_editor = true
	GameState.mode = GameState.Mode.CUSTOM
	GameState.custom_level_path = TEST_PATH
	GameState.start_level = 0
	get_tree().change_scene_to_file(GAME_SCENE)


func _exit() -> void:
	if _dirty and not _exit_confirm:
		_exit_confirm = true
		_exit_button.text = "Не сохранено! Ещё раз — выйти"
		_exit_button.add_theme_color_override("font_color", C.COLOR_MAGENTA)
		return
	_stop_bot()
	GameState.editor_draft = {}
	GameState.editor_path = ""
	get_tree().change_scene_to_file(MENU_SCENE)


# --- Проверка ботом (в фоновом потоке) ----------------------------------------

const BOT_RUNS := 3
const BOT_MAX_TIME := 600.0
const BOT_DT := 1.0 / 120.0


func _start_bot() -> void:
	var l := _checked_level()
	if l == null:
		return
	_stop_bot()
	_bot_cancel = false
	_bot_label.text = "Бот играет…"
	_bot_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	_bot_thread = Thread.new()
	_bot_thread.start(_bot_worker.bind(l.to_dict()))


func _stop_bot() -> void:
	if _bot_thread:
		_bot_cancel = true
		_bot_thread.wait_to_finish()
		_bot_thread = null


## Работает в отдельном потоке: только чистая симуляция, никаких узлов сцены.
func _bot_worker(d: Dictionary) -> void:
	var errs: Array[String] = []
	var l := LevelData.from_dict(d, errs)
	var results := []
	var steps := int(BOT_MAX_TIME / BOT_DT)
	for run in BOT_RUNS:
		var sim := Simulation.new(l, run + 1, 99)
		sim.bonuses_enabled = false
		var bot := Autopilot.new(run + 1)
		var lost := 0
		for i in steps:
			if _bot_cancel:
				return
			if sim.state == Simulation.State.READY:
				sim.launch()
			sim.step(BOT_DT, bot.target_x(sim))
			var events := sim.pop_events()
			bot.observe(events)
			for e in events:
				if e["type"] == Simulation.Ev.LIFE_LOST:
					lost += 1
			if sim.state == Simulation.State.LEVEL_CLEARED:
				break
			if i % 3000 == 0:
				_bot_set_progress.call_deferred((run + float(i) / steps) / BOT_RUNS)
		results.append({"cleared": sim.state == Simulation.State.LEVEL_CLEARED, "time": sim.time, "lost": lost})
	_bot_done.call_deferred(results)


func _bot_set_progress(p: float) -> void:
	if _bot_thread:
		_bot_label.text = "Бот играет… %d %%" % roundi(p * 100.0)


func _bot_done(results: Array) -> void:
	if _bot_thread:
		_bot_thread.wait_to_finish()
		_bot_thread = null
	var passed := 0
	var times: Array[float] = []
	var lost := 0
	for r in results:
		if r["cleared"]:
			passed += 1
			times.append(r["time"])
		lost = maxi(lost, r["lost"])
	times.sort()
	if passed == results.size():
		_bot_label.text = "Бот прошёл %d из %d · время %s–%s · жизней терял до %d" % [
			passed, results.size(), Hud.format_time(times[0]), Hud.format_time(times[-1]), lost]
		_bot_label.add_theme_color_override("font_color", Color(C.COLOR_LIME, 0.9))
	elif passed > 0:
		_bot_label.text = "Бот прошёл %d из %d — уровень трудный или очень долгий (предел %d мин)" % [passed, results.size(), int(BOT_MAX_TIME / 60)]
		_bot_label.add_theme_color_override("font_color", C.COLOR_ORANGE)
	else:
		_bot_label.text = "Бот не прошёл уровень за %d мин — возможно, он непроходим без бонусов" % int(BOT_MAX_TIME / 60)
		_bot_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.5))
