class_name NameEntry
extends PanelContainer
## Ввод имени для таблицы лидеров после партии. На телефоне при фокусе появляется экранная клавиатура.

signal submitted(player_name: String)

const C := preload("res://scripts/core/game_config.gd")

var score := 0
var place := 1
var new_record := false

var _edit: LineEdit


func _ready() -> void:
	var col := UI.column(560, 16)
	add_child(col)
	col.add_child(UI.title("НОВЫЙ РЕКОРД!" if new_record else "ТЫ В ТАБЛИЦЕ!", 46, C.COLOR_GOLD if new_record else C.COLOR_CYAN))
	col.add_child(UI.label("%07d очков · %d место" % [score, place], 30, C.COLOR_YELLOW, Fonts.BOLD))
	col.add_child(UI.header("ВВЕДИ ИМЯ"))
	_edit = LineEdit.new()
	_edit.max_length = Leaderboard.NAME_MAX
	_edit.text = Settings.player_name
	_edit.placeholder_text = Leaderboard.DEFAULT_NAME
	_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_edit.custom_minimum_size = Vector2(0, 68)
	_edit.select_all_on_focus = true
	_edit.text_submitted.connect(func(_t: String) -> void: _submit())
	col.add_child(_edit)
	col.add_child(UI.button("Готово", _submit))


func open_focus() -> void:
	_edit.grab_focus()
	_edit.select_all()


func _submit() -> void:
	var player_name := Leaderboard.clean_name(_edit.text)
	Settings.player_name = player_name
	Settings.save_settings()
	submitted.emit(player_name)
