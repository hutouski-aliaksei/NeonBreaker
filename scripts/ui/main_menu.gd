extends Control
## Главное меню: продолжить, новая игра, выбор уровня, бесконечный режим (этап 11),
## свои уровни, рекорды, настройки, выход. Управление — мышь, клавиатура, геймпад, касание.
##
## Флаги разработчика (--autoplay, --level=…, --bonus-rain) сразу запускают игру, минуя меню.

const C := preload("res://scripts/core/game_config.gd")
const Background := preload("res://scripts/view/neon_background.gd")
const Scanlines := preload("res://scripts/view/scanlines.gd")
const GAME_SCENE := "res://scenes/game.tscn"
const EDITOR_SCENE := "res://scenes/editor.tscn"

var _screens := {}
var _current := ""
var _title: Label
var _subtitle: Label
var _level_info: Label
var _notice: Label
var _notice_time := 0.0
var _time := 0.0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--autoplay" or arg == "--bonus-rain" or arg.begins_with("--level=") or arg.begins_with("--endless"):
			get_tree().change_scene_to_file.call_deferred(GAME_SCENE)
			return

	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = NeonTheme.get_theme()
	add_child(Background.new())

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	var top_gap := Control.new()
	top_gap.custom_minimum_size = Vector2(0, 70)
	root.add_child(top_gap)
	_title = UI.title("NEON BREAKER", 104)
	root.add_child(_title)
	_subtitle = UI.label("неоновый арканоид", 26, Color(C.COLOR_MAGENTA, 0.85), Fonts.SEMIBOLD)
	_subtitle.add_theme_font_override("font", Fonts.spaced(Fonts.SEMIBOLD, 8))
	root.add_child(_subtitle)

	var body := Control.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	_screens["main"] = _build_main()
	_screens["levels"] = _build_levels()
	_screens["custom"] = _build_custom()
	for key in _screens:
		body.add_child(UI.centered(_screens[key]))

	_notice = UI.label("", 22, C.COLOR_ORANGE)
	_notice.custom_minimum_size = Vector2(0, 34)
	root.add_child(_notice)
	Settings.notice_requested.connect(func(t: String) -> void:
		_notice.text = t
		_notice_time = 3.0)
	var hints := "" if OS.has_feature("mobile") else "   ·   Esc — назад   ·   M — музыка   ·   F11 — полный экран"
	var footer := UI.label("v%s%s" % [ProjectSettings.get_setting("application/config/version", ""), hints], 18, Color(C.COLOR_CHROME, 0.5))
	footer.custom_minimum_size = Vector2(0, 50)
	root.add_child(footer)

	add_child(Scanlines.new())
	get_viewport().size_changed.connect(_fit_title)
	_fit_title()
	_show("main")
	Audio.play_music("menu_theme")
	Audio.set_music_pitch(1.0)
	Audio.set_paused(false)


## Заголовок не шире экрана (на узком телефоне — меньше).
func _fit_title() -> void:
	var w := get_viewport_rect().size.x - 60.0
	var size := 104
	var f := Fonts.weight(Fonts.BLACK)
	while size > 40 and f.get_string_size(_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > w:
		size -= 2
	_title.add_theme_font_size_override("font_size", size)


func _process(delta: float) -> void:
	_time += delta
	# Неоновая вывеска «моргает» — редкие короткие провалы яркости.
	var flicker := 1.0
	var ph := fmod(_time, 7.0)
	if ph > 6.6 and ph < 6.75:
		flicker = 0.35 + 0.3 * sin(_time * 90.0)
	_title.modulate = Color(1, 1, 1, flicker)
	_notice_time = maxf(0.0, _notice_time - delta)
	_notice.modulate.a = clampf(_notice_time, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and _current in ["levels", "custom"]:
		get_viewport().set_input_as_handled()
		_show("main")


func _show(key: String) -> void:
	# Экраны рекордов и настроек пересобираются каждый раз (свежие данные).
	if key == "records" or key == "settings":
		if _screens.has(key):
			_screens[key].get_parent().queue_free()
		var panel: Control = LeaderboardView.new() if key == "records" else SettingsPanel.new(true)
		panel.closed.connect(func() -> void: _show("main"))
		_screens[key] = panel
		_screens["main"].get_parent().get_parent().add_child(UI.centered(panel))
	if key == "main":
		_screens["main"].get_parent().queue_free()
		_screens["main"] = _build_main()
		_screens["levels"].get_parent().get_parent().add_child(UI.centered(_screens["main"]))
	_current = key
	for k in _screens:
		_screens[k].get_parent().visible = k == key
	await get_tree().process_frame
	var screen: Control = _screens[key]
	if screen.has_method("open_focus"):
		screen.open_focus()
	else:
		var f := UI.first_focusable(screen)
		if f:
			f.grab_focus()


# --- Экраны ---------------------------------------------------------------

func _build_main() -> Control:
	var col := UI.column(560, 14)
	var paths := _campaign_paths()
	var unlocked := mini(GameState.unlocked_levels, maxi(paths.size(), 1))
	if unlocked > 1:
		col.add_child(UI.button("Продолжить · уровень %d" % unlocked, func() -> void: _start_campaign(unlocked - 1)))
	col.add_child(UI.button("Новая игра", func() -> void: _start_campaign(0)))
	col.add_child(UI.button("Выбор уровня", func() -> void: _show("levels")))
	col.add_child(UI.button("Бесконечный режим", _start_endless))
	col.add_child(UI.button("Свои уровни и конструктор", func() -> void: _show("custom")))
	col.add_child(UI.button("Рекорды", func() -> void: _show("records")))
	col.add_child(UI.button("Настройки", func() -> void: _show("settings")))
	if not OS.has_feature("mobile") and not OS.has_feature("web"):
		col.add_child(UI.button("Выход", func() -> void: get_tree().quit()))
	return col


func _build_levels() -> Control:
	var col := UI.column(640, 18)
	col.add_child(UI.title("ВЫБОР УРОВНЯ", 44))
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	var paths := _campaign_paths()
	_level_info = UI.label("", 24, Color(1, 1, 1, 0.85))
	for i in paths.size():
		var level: LevelData = LevelLoader.load_file(paths[i])["level"]
		var name := level.name if level else "(ошибка в файле)"
		var open := i < GameState.unlocked_levels and level != null
		var b := UI.button("%d" % (i + 1), func() -> void: _start_campaign(i), 108.0)
		b.custom_minimum_size.y = 84
		b.add_theme_font_size_override("font_size", 34)
		b.disabled = not open
		var info := ("%d. %s" % [i + 1, name]) if open else "%d. закрыт — пройди предыдущий" % (i + 1)
		b.focus_entered.connect(func() -> void: _level_info.text = info)
		b.mouse_entered.connect(func() -> void: _level_info.text = info)
		grid.add_child(b)
	col.add_child(UI.centered(grid))
	grid.get_parent().custom_minimum_size = Vector2(640, ceili(paths.size() / 5.0) * 98)
	col.add_child(_level_info)
	col.add_child(UI.button("Назад", func() -> void: _show("main")))
	return col


func _build_custom() -> Control:
	var col := UI.column(700, 12)
	col.add_child(UI.title("СВОИ УРОВНИ", 44))
	col.add_child(UI.button("+ Новый уровень", func() -> void: _open_editor("")))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(700, 420)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := UI.column(680, 10)
	scroll.add_child(list)
	var paths := LevelLoader.custom_paths()
	if paths.is_empty():
		list.add_child(UI.label("Пока нет своих уровней — создай первый в конструкторе.", 22, Color(1, 1, 1, 0.5)))
	for path in paths:
		var result := LevelLoader.load_file(path)
		var level: LevelData = result["level"]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var play := UI.button(level.name if level else "%s (ошибка в файле)" % path.get_file(), func() -> void: _start_custom(path))
		play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		play.disabled = level == null
		row.add_child(play)
		var edit := UI.button("Изменить", func() -> void: _open_editor(path), 150.0)
		edit.add_theme_font_size_override("font_size", 22)
		row.add_child(edit)
		var del := UI.button("Удалить", func() -> void: pass, 140.0)
		del.add_theme_font_size_override("font_size", 22)
		del.pressed.connect(func() -> void:
			if del.text != "Точно?":
				del.text = "Точно?"
				del.add_theme_color_override("font_color", C.COLOR_MAGENTA)
				return
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			_rebuild_custom())
		row.add_child(del)
		list.add_child(row)
	col.add_child(scroll)
	col.add_child(UI.button("Назад", func() -> void: _show("main")))
	return col


func _rebuild_custom() -> void:
	var holder: Control = _screens["custom"].get_parent()
	var body := holder.get_parent()
	holder.queue_free()
	_screens["custom"] = _build_custom()
	body.add_child(UI.centered(_screens["custom"]))
	_show("custom")


func _open_editor(path: String) -> void:
	GameState.editor_path = path
	GameState.editor_draft = {}
	get_tree().change_scene_to_file(EDITOR_SCENE)


# --- Запуск игры ------------------------------------------------------------

func _campaign_paths() -> PackedStringArray:
	var errors: Array[String] = []
	return LevelLoader.campaign_paths(errors)


func _start_campaign(index: int) -> void:
	GameState.mode = GameState.Mode.CAMPAIGN
	GameState.start_level = index
	GameState.return_to_editor = false
	GameState.custom_level_path = ""
	get_tree().change_scene_to_file(GAME_SCENE)


func _start_endless() -> void:
	GameState.mode = GameState.Mode.ENDLESS
	GameState.start_level = 0
	GameState.custom_level_path = ""
	GameState.return_to_editor = false
	get_tree().change_scene_to_file(GAME_SCENE)


func _start_custom(path: String) -> void:
	GameState.mode = GameState.Mode.CUSTOM
	GameState.start_level = 0
	GameState.custom_level_path = path
	GameState.return_to_editor = false
	get_tree().change_scene_to_file(GAME_SCENE)
