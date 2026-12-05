extends Node
## Превью карточек HUD: игра запускается как обычно, а карточки показываются по очереди
## каждые 3 с (начало уровня, потеря жизни, пауза, итоги уровня, конец игры, вся кампания).
## Запуск: godot --path . res://tools/card_preview.tscn

const STEP := 3.0
var _game: Node
var _t := 0.0
var _i := -1


func _ready() -> void:
	_game = load("res://scenes/game.tscn").instantiate()
	add_child(_game)


func _process(delta: float) -> void:
	_t += delta
	var i := int(_t / STEP)
	if i == _i:
		return
	_i = i
	var hud: Hud = _game.get_node("Hud")
	match i % 6:
		0:
			hud.set_card(Hud.Card.INTRO)
		1:
			hud.set_card(Hud.Card.RETRY)
		2:
			hud.set_card(Hud.Card.PAUSE)
		3:
			hud.set_card(Hud.Card.SUMMARY, {"level_points": 2840, "clear_bonus": 500, "lives_bonus": 400,
				"lives": 4, "best_combo": 17, "time": 143.0, "warp": false})
		4:
			hud.set_card(Hud.Card.GAME_OVER, {"score": 48210, "level": 7, "best": 48210, "new_record": true})
		5:
			hud.set_card(Hud.Card.CAMPAIGN_DONE, {"score": 312400, "level": 25, "best": 350000, "new_record": false})
