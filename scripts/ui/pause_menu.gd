class_name PauseMenu
extends PanelContainer
## Меню паузы: продолжить, начать уровень заново, настройки, выйти в меню (с подтверждением).

signal resume_pressed
signal restart_pressed
signal settings_pressed
signal menu_pressed

const C := preload("res://scripts/core/game_config.gd")

var _menu_button: Button
var _confirm := false
var _exit_label := ""


func _ready() -> void:
	var col := UI.column(460, 14)
	add_child(col)
	col.add_child(UI.title("ПАУЗА", 52))
	col.add_child(UI.label("Esc / P — продолжить", 20, Color(1, 1, 1, 0.55)))
	col.add_child(UI.button("Продолжить", func() -> void: resume_pressed.emit()))
	col.add_child(UI.button("Начать уровень заново", func() -> void: restart_pressed.emit()))
	col.add_child(UI.button("Настройки", func() -> void: settings_pressed.emit()))
	# Музыка выключена в настройках (или громкость на нуле) — сразу видно и можно включить.
	if not Settings.music_enabled or Settings.music_volume < 0.05:
		var on := UI.button("Включить музыку", func() -> void: pass)
		on.add_theme_color_override("font_color", C.COLOR_LIME)
		on.pressed.connect(func() -> void:
			Settings.music_enabled = true
			if Settings.music_volume < 0.05:
				Settings.music_volume = 0.8
			Audio.apply_volumes()
			Settings.save_settings()
			on.text = "Музыка включена"
			on.disabled = true)
		col.add_child(on)
	_menu_button = UI.button(_exit_label if _exit_label != "" else "Выйти в меню", _on_menu)
	col.add_child(_menu_button)
	if _exit_label != "":
		_confirm = true  # из тест-игры выходим сразу


## Подпись кнопки выхода (из тест-игры — «В конструктор», без подтверждения).
func set_exit_label(text: String) -> void:
	_exit_label = text


func open_focus() -> void:
	var f := UI.first_focusable(self)
	if f:
		f.grab_focus()


func _on_menu() -> void:
	if not _confirm:
		_confirm = true
		_menu_button.text = "Выйти? Игра не сохранится"
		_menu_button.add_theme_color_override("font_color", C.COLOR_MAGENTA)
		return
	menu_pressed.emit()
