extends SceneTree
## Тест: «запуск» (клавиша / клик / тап) во время игры отпускает шарик с липкой планки.
## Нажатие проходит тем же путём, что и в игре: InputRouter.launch_requested → игра → симуляция.
## Запуск:  godot --headless --path . --script res://tools/sticky_input_test.gd

const C := preload("res://scripts/core/game_config.gd")

var _frame := 0
var _failures := 0
var _count := 0
var _game: Node
var _ball: SimBall


func _initialize() -> void:
	var gs: Node = root.get_node("GameState")
	gs.mode = gs.Mode.CAMPAIGN
	gs.start_level = 0
	gs.return_to_editor = false
	change_scene_to_file("res://scenes/game.tscn")


func _process(_delta: float) -> bool:
	_frame += 1
	var ir: Node = root.get_node("InputRouter")
	match _frame:
		5:
			_game = current_scene
			var sim: Simulation = _game._sim
			ir.launch_requested.emit()                     # первый запуск шарика
		8:
			var sim: Simulation = _game._sim
			_check(sim.state == Simulation.State.PLAYING, "шарик запущен")
			sim.apply_bonus(Bonus.Kind.STICKY)
			_ball = sim.balls[0]
			_ball.pos = Vector2(sim.paddle_x + 15, C.PADDLE_Y - 40)
			_ball.dir = Vector2(sin(0.1), cos(0.1))
		30:
			_check(_ball.stuck, "шарик прилип к липкой планке")
			ir.launch_requested.emit()                     # игрок жмёт «запуск»
		32:
			_check(not _ball.stuck and _ball.dir.y < 0.0, "«запуск» отпустил шарик сразу (не ждём 3 с)")
			print("ИТОГ: %s (%d проверок)" % ["OK" if _failures == 0 else "ПРОВАЛОВ: %d" % _failures, _count])
			quit(0 if _failures == 0 else 1)
	return false


func _check(ok: bool, what: String) -> void:
	_count += 1
	if not ok:
		_failures += 1
		print("ПРОВАЛ: ", what)
