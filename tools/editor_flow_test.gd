extends SceneTree
## Тест пути «конструктор → тест-игра → обратно»: черновик (сетка, параметры, история) не теряется,
## игра запускает именно тестовый файл, выход из неё ведёт в конструктор.
## Запуск:  godot --headless --path . --script res://tools/editor_flow_test.gd

var _frame := 0
## Автозагрузки недоступны скрипту --script при компиляции — берём из дерева во время работы.
var gs: Node
var _failures := 0
var _count := 0


func _initialize() -> void:
	gs = root.get_node("GameState")
	gs.editor_path = ""
	gs.editor_draft = {}
	change_scene_to_file("res://scenes/editor.tscn")


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		10:
			var ed: Node = current_scene
			_check(ed.name == "LevelEditor", "открыт конструктор")
			var g: EditorGrid = ed._grid
			g.stroke_started.emit()
			for c in 12:
				g.set_cell(c, 2, "2")
			g.set_cell(5, 3, "G")
			ed.level.name = "Тест пути"
			ed.level.speed = 1.25
			ed._test_play()
		40:
			_check(current_scene.name == "Game", "тест-игра запущена")
			_check(gs.return_to_editor and gs.mode == gs.Mode.CUSTOM, "режим тест-игры")
			_check(current_scene._level_paths == PackedStringArray(["user://editor_test.json"]), "играется тестовый файл")
			_check(current_scene._sim.level.speed == 1.25 and current_scene._sim.level.name == "Тест пути", "параметры уровня дошли до игры")
			current_scene._to_menu()
		70:
			var ed: Node = current_scene
			_check(ed.name == "LevelEditor", "выход из тест-игры — в конструктор")
			_check(ed._grid.rows[2] == "222222222222" and ed._grid.rows[3][5] == "G", "сетка восстановлена")
			_check(ed.level.name == "Тест пути" and is_equal_approx(ed.level.speed, 1.25), "параметры восстановлены")
			_check(ed._undo.size() == 1, "история правок восстановлена")
			_check(not gs.return_to_editor, "флаг тест-игры сброшен")
			gs.editor_draft = {}
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://editor_test.json"))
			print("ИТОГ: %s (%d проверок)" % ["OK" if _failures == 0 else "ПРОВАЛОВ: %d" % _failures, _count])
			quit(0 if _failures == 0 else 1)
	return false


func _check(ok: bool, what: String) -> void:
	_count += 1
	if not ok:
		_failures += 1
		print("ПРОВАЛ: ", what)
