extends Node
## Пользовательские настройки. Хранятся в user://settings.cfg.

## Короткое сообщение для игрока (показывает текущая сцена).
signal notice_requested(text: String)

const PATH := "user://settings.cfg"

var music_volume: float = 0.8
var sfx_volume: float = 0.8
## Музыка включена (клавиша M).
var music_enabled: bool = true
## Тряска экрана при взрывах и потере жизни.
var screen_shake: bool = true
## Имя для таблицы лидеров (последнее введённое).
var player_name: String = ""
var fullscreen: bool = false
## Множитель относительного перемещения планки при управлении пальцем.
var touch_sensitivity: float = 1.2


func _ready() -> void:
	load_settings()
	apply()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	music_volume = cfg.get_value("audio", "music", music_volume)
	sfx_volume = cfg.get_value("audio", "sfx", sfx_volume)
	music_enabled = cfg.get_value("audio", "music_enabled", music_enabled)
	screen_shake = cfg.get_value("display", "screen_shake", screen_shake)
	player_name = cfg.get_value("player", "name", player_name)
	fullscreen = cfg.get_value("display", "fullscreen", fullscreen)
	touch_sensitivity = cfg.get_value("input", "touch_sensitivity", touch_sensitivity)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "music_enabled", music_enabled)
	cfg.set_value("display", "screen_shake", screen_shake)
	cfg.set_value("player", "name", player_name)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("input", "touch_sensitivity", touch_sensitivity)
	cfg.save(PATH)


## Можно ли переключать окно/полный экран. Нельзя на телефоне и когда игра
## встроена во вкладку «Game» редактора Godot (там режимом окна управляет редактор).
func can_change_window_mode() -> bool:
	return not OS.has_feature("mobile") and not Engine.is_embedded_in_editor()


func apply() -> void:
	if not can_change_window_mode():
		return
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	# F11 или Alt+Enter.
	if event.keycode == KEY_F11 or (event.keycode == KEY_ENTER and event.alt_pressed):
		toggle_fullscreen()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_M and not event.alt_pressed and not event.ctrl_pressed:
		music_enabled = not music_enabled
		Audio.apply_volumes()
		save_settings()
		notice_requested.emit("Музыка: %s" % ("вкл" if music_enabled else "выкл"))
		get_viewport().set_input_as_handled()


func toggle_fullscreen() -> void:
	if not can_change_window_mode():
		notice_requested.emit("Полный экран недоступен, пока игра встроена в редактор Godot")
		return
	fullscreen = not fullscreen
	apply()
	save_settings()
