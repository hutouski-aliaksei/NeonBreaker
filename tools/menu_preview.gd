extends Node
## Превью экранов интерфейса: главное меню, выбор уровня, рекорды, настройки,
## затем игра — пауза, ввод имени, таблица после партии. Каждые 2,5 с — следующий экран.
## Таблица лидеров на время превью — временная, с примерными записями (настоящая не трогается).
## Запуск: godot --path . res://tools/menu_preview.tscn

const STEP := 2.5
var _menu: Node
var _game: Node
var _t := 0.0
var _i := -1


func _ready() -> void:
	Leaderboard.path = "user://leaderboard_preview.json"
	Leaderboard.load_data()
	Leaderboard.clear()
	var names := ["НЕОН", "Аня", "Pixel", "Кот", "Вжух", "Сетка", "Лазер", "Max", "Ёжик", "Тень"]
	for i in names.size():
		Leaderboard.add("CAMPAIGN", names[i], 52000 - i * 4700, 9 - i / 2)
	_menu = load("res://scenes/main_menu.tscn").instantiate()
	add_child(_menu)


func _process(delta: float) -> void:
	_t += delta
	var i := int(_t / STEP)
	if i == _i:
		return
	_i = i
	match i:
		1:
			_menu._show("levels")
		2:
			_menu._show("records")
		3:
			_menu._show("settings")
		4:
			_menu.queue_free()
			_game = load("res://scenes/game.tscn").instantiate()
			add_child(_game)
		5:
			_game._set_paused(true)
		6:
			_game._set_paused(false)
			_game._sim.score = 31250
			_game._show_end_screen()
		7:
			_game._overlay.get_child(1).get_child(0)._submit()
		9:
			Leaderboard.clear()
			DirAccess.remove_absolute(ProjectSettings.globalize_path(Leaderboard.path))
