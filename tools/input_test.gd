extends SceneTree
## Тест переключения устройства управления: «пустые» события мыши и мелкое дрожание
## Сдвиги задаются в логических пикселях игры и пересчитываются в пиксели окна по его масштабу
## (без экрана окно крошечное, и пиксель окна — это много логических).
## не отбирают управление у клавиатуры, реальный сдвиг мыши — отбирает.
## Запуск:  godot --headless --path . --script res://tools/input_test.gd

var _frame := 0
var _failures := 0
var _count := 0
var ir: Node


func _initialize() -> void:
	ir = root.get_node("InputRouter")


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	var up := e.duplicate()
	up.pressed = false
	Input.parse_input_event(up)


func _motion(pos: Vector2, rel_logical: Vector2) -> void:
	var k := root.get_final_transform().get_scale().x   # пикселей окна на логический пиксель
	var e := InputEventMouseMotion.new()
	e.position = pos * k
	e.global_position = pos * k
	e.relative = rel_logical * k
	Input.parse_input_event(e)


func _process(_delta: float) -> bool:
	_frame += 1
	var src: int = ir.source
	var KEYBOARD: int = ir.Source.KEYBOARD
	var MOUSE: int = ir.Source.MOUSE
	match _frame:
		2:
			_key(KEY_A)
		4:
			_check(src == KEYBOARD, "клавиша A — управляет клавиатура")
			_motion(Vector2(10, 500), Vector2.ZERO)
		6:
			_check(src == KEYBOARD, "«пустое» событие мыши без движения не отбирает управление")
			for i in 3:
				_motion(Vector2(13 + i * 4, 500), Vector2(4, 0))
		8:
			_check(src == KEYBOARD, "мелкое дрожание мыши не отбирает управление")
			_motion(Vector2(35, 500), Vector2(8, 0))
		10:
			_check(src == MOUSE, "реальный сдвиг мыши — управляет мышь")
			_key(KEY_D)
		12:
			_check(src == KEYBOARD, "клавиша D — снова клавиатура")
			_motion(Vector2(45, 500), Vector2(10, 0))
		14:
			_check(src == KEYBOARD, "после клавиши счёт сдвига мыши начат заново")
			print("ИТОГ: %s (%d проверок)" % ["OK" if _failures == 0 else "ПРОВАЛОВ: %d" % _failures, _count])
			quit(0 if _failures == 0 else 1)
	return false


func _check(ok: bool, what: String) -> void:
	_count += 1
	if not ok:
		_failures += 1
		print("ПРОВАЛ: ", what)
