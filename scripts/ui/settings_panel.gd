class_name SettingsPanel
extends PanelContainer
## Панель настроек (главное меню и меню паузы): громкость музыки и эффектов, музыка вкл/выкл,
## полный экран, тряска экрана, чувствительность касания; в меню — ещё сброс прогресса.
## Всё применяется и сохраняется сразу.

signal closed

const C := preload("res://scripts/core/game_config.gd")
const WIDTH := 600.0

var _with_reset := false
var _reset_confirm := false
var _reset_button: Button


func _init(with_reset := false) -> void:
	_with_reset = with_reset


func _ready() -> void:
	var col := UI.column(WIDTH, 16)
	add_child(col)
	col.add_child(UI.title("НАСТРОЙКИ", 44))
	col.add_child(_spacer(6))

	_slider_row(col, "Музыка", Settings.music_volume, 0.0, 1.0, func(v: float) -> void:
		Settings.music_volume = v
		Audio.apply_volumes())
	_slider_row(col, "Эффекты", Settings.sfx_volume, 0.0, 1.0, func(v: float) -> void:
		Settings.sfx_volume = v
		Audio.apply_volumes()
		Audio.play("brick_break", 1.0, -2.0, 0.15))
	_toggle_row(col, "Музыка (M)", func() -> bool: return Settings.music_enabled, func(on: bool) -> void:
		Settings.music_enabled = on
		Audio.apply_volumes())
	var fs := _toggle_row(col, "Полный экран (F11)", func() -> bool: return Settings.fullscreen, func(on: bool) -> void:
		if on != Settings.fullscreen:
			Settings.toggle_fullscreen())
	if not Settings.can_change_window_mode():
		fs.disabled = true
		fs.text = "—"
	_toggle_row(col, "Тряска экрана", func() -> bool: return Settings.screen_shake, func(on: bool) -> void:
		Settings.screen_shake = on)
	if OS.has_feature("mobile") or DisplayServer.is_touchscreen_available():
		_slider_row(col, "Чувствительность касания", Settings.touch_sensitivity, 0.5, 2.5, func(v: float) -> void:
			Settings.touch_sensitivity = v, false)

	col.add_child(_spacer(8))
	if _with_reset:
		_reset_button = UI.button("Сбросить прогресс и рекорды", _on_reset)
		col.add_child(_reset_button)
	col.add_child(UI.button("Назад", _close))


func open_focus() -> void:
	var f := UI.first_focusable(self)
	if f:
		f.grab_focus()


func _close() -> void:
	Settings.save_settings()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _on_reset() -> void:
	if not _reset_confirm:
		_reset_confirm = true
		_reset_button.text = "Точно сбросить? Нажми ещё раз"
		_reset_button.add_theme_color_override("font_color", C.COLOR_MAGENTA)
		return
	GameState.reset_progress()
	Leaderboard.clear()
	_reset_confirm = false
	_reset_button.text = "Прогресс и рекорды сброшены"
	_reset_button.disabled = true
	Settings.notice_requested.emit("Прогресс и рекорды сброшены")


func _row(parent: Control, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var l := UI.label(title, 24, Color(1, 1, 1, 0.85), Fonts.MEDIUM, HORIZONTAL_ALIGNMENT_LEFT)
	l.custom_minimum_size = Vector2(250, 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	parent.add_child(row)
	return row


func _slider_row(parent: Control, title: String, value: float, lo: float, hi: float, on_change: Callable, percent := true) -> HSlider:
	var row := _row(parent, title)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = value
	s.custom_minimum_size = Vector2(220, 40)
	s.focus_mode = Control.FOCUS_ALL
	var val := UI.label("", 22, C.COLOR_CYAN, Fonts.SEMIBOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	val.custom_minimum_size = Vector2(76, 0)
	var show := func(v: float) -> void:
		val.text = ("%d %%" % roundi(v * 100.0)) if percent else ("×%.2f" % v)
	show.call(value)
	s.value_changed.connect(func(v: float) -> void:
		show.call(v)
		on_change.call(v))
	s.focus_entered.connect(func() -> void: Audio.play("ui_move", 1.0, -10.0, 0.04))
	row.add_child(s)
	row.add_child(val)
	return s


func _toggle_row(parent: Control, title: String, getter: Callable, setter: Callable) -> Button:
	var row := _row(parent, title)
	var b := Button.new()
	b.custom_minimum_size = Vector2(150, 52)
	b.focus_mode = Control.FOCUS_ALL
	var refresh := func() -> void:
		var on: bool = getter.call()
		b.text = "ВКЛ" if on else "ВЫКЛ"
		b.add_theme_color_override("font_color", C.COLOR_LIME if on else Color(1, 1, 1, 0.45))
	refresh.call()
	b.pressed.connect(func() -> void:
		Audio.play("ui_click", 1.0, -4.0, 0.0)
		setter.call(not getter.call())
		refresh.call())
	b.focus_entered.connect(func() -> void: Audio.play("ui_move", 1.0, -10.0, 0.04))
	row.add_child(b)
	return b


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c
