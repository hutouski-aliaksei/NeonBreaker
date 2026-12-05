extends SceneTree
## Тесты генератора уровней бесконечного режима: уровни 1…60 на 10 зёрнах.
## Запуск:  godot --headless --path . --script res://tools/generator_test.gd  [-- --print=N]
##   --print=N — напечатать уровни 1…N для зерна 1 (посмотреть, как выглядят).

const C := preload("res://scripts/core/game_config.gd")

var _failures := 0
var _count := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--print="):
			for n in range(1, arg.trim_prefix("--print=").to_int() + 1):
				var l := LevelGenerator.generate(n, 1)
				print("\n%s  ×%.2f" % [l.name, l.speed])
				for row in l.grid:
					print("  ", row)
			quit()
			return
	var invalid := 0
	var first_error := ""
	var over_budget := 0
	var gold_ok := 0
	var total := 0
	var kinds_by_n := {}
	for n in range(1, 61):
		for s in 10:
			var l := LevelGenerator.generate(n, s)
			total += 1
			var errors := l.validate()
			if not errors.is_empty():
				invalid += 1
				if first_error == "":
					first_error = "n=%d seed=%d: %s" % [n, s, errors[0]]
			var work := 0
			for row in l.grid:
				for ch in row:
					work += LevelGenerator._hits(ch)
			if work > LevelGenerator.work_budget(n):
				over_budget += 1
			var gold := "".join(l.grid).count("G")
			if gold >= 2:
				gold_ok += 1
			for ch in "".join(l.grid):
				if ch != ".":
					kinds_by_n[n] = kinds_by_n.get(n, {})
					kinds_by_n[n][ch] = true
	_check(invalid == 0, "все уровни корректны (ошибок %d, первая: %s)" % [invalid, first_error])
	_check(over_budget == 0, "все уровни в бюджете ударов (превышений %d)" % over_budget)
	_check(gold_ok >= total * 0.95, "почти везде есть золото (%d из %d)" % [gold_ok, total])
	var a := LevelGenerator.generate(7, 42)
	var b := LevelGenerator.generate(7, 42)
	var c := LevelGenerator.generate(7, 43)
	_check(a.grid == b.grid and a.name == b.name, "одинаковое зерно — одинаковый уровень")
	_check(a.grid != c.grid, "другое зерно — другой уровень")
	var speeds_ok := true
	for n in range(2, 80):
		if LevelGenerator.difficulty(n)["speed"] < LevelGenerator.difficulty(n - 1)["speed"]:
			speeds_ok = false
	_check(speeds_ok and is_equal_approx(LevelGenerator.difficulty(200)["speed"], LevelGenerator.SPEED_MAX), "скорость растёт и упирается в ×1,6")
	_check(not kinds_by_n[1].has("M") and not kinds_by_n[1].has("E"), "на 1-м уровне нет металла и электрических")
	var late := {}
	for n in range(30, 61):
		late.merge(kinds_by_n[n])
	_check(late.has("M") and late.has("X") and late.has("E") and late.has("I") and late.has("4"), "на поздних уровнях есть все виды кирпичей")
	print("ИТОГ: %s (%d проверок, уровней %d)" % ["OK" if _failures == 0 else "ПРОВАЛОВ: %d" % _failures, _count, total])
	quit(0 if _failures == 0 else 1)


func _check(ok: bool, what: String) -> void:
	_count += 1
	if not ok:
		_failures += 1
		print("ПРОВАЛ: ", what)
