extends Node
## Превью магазина бесконечного режима: сектор пройден, 15000 кредитов, пара покупок.
## Запуск: godot --path . res://tools/shop_preview.tscn

var _game: Node
var _t := 0.0
var _step := 0


func _ready() -> void:
	GameState.mode = GameState.Mode.ENDLESS
	GameState.start_level = 0
	GameState.return_to_editor = false
	_game = load("res://scenes/game.tscn").instantiate()
	add_child(_game)


func _process(delta: float) -> void:
	_t += delta
	if _step == 0 and _t > 0.5:
		_step = 1
		_game._sim.score = 15000
		_game._sim.launch()
		_game._sim._level_cleared()
		_game._show_shop()
		_game._on_shop_purchase("wide")
		_game._on_shop_purchase("luck")
		_game._on_shop_purchase("life")
