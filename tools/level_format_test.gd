extends SceneTree
## Тесты формата уровня и загрузчика.
## Запуск:  godot --headless --path . --script res://tools/level_format_test.gd

const GOOD_ROW := "111111111111"

var _failures := 0
var _count := 0


func _initialize() -> void:
	_test_valid_minimal()
	_test_defaults()
	_test_errors()
	_test_gold_limit()
	_test_round_trip()
	_test_walled_in()
	_test_campaign()
	print("ИТОГ: %s (%d проверок)" % ["OK" if _failures == 0 else "ПРОВАЛОВ: %d" % _failures, _count])
	quit(0 if _failures == 0 else 1)


func _test_valid_minimal() -> void:
	var errors: Array[String] = []
	var level := LevelLoader.parse_json('{"format": 1, "grid": ["%s"]}' % GOOD_ROW, errors)
	_check(level != null and errors.is_empty(), "минимальный уровень загружается", errors)


func _test_defaults() -> void:
	var errors: Array[String] = []
	var level := LevelLoader.parse_json('{"format": 1, "grid": ["%s"]}' % GOOD_ROW, errors)
	if level == null:
		_check(false, "значения по умолчанию", errors)
		return
	_check(level.speed == 1.0 and level.palette == "neon" and level.bonus_chance == 0.10,
		"значения по умолчанию", [])


## Каждый случай должен дать ошибку, в тексте которой есть подстрока.
func _test_errors() -> void:
	var cases := [
		["{не json", "ошибка JSON"],
		["[1, 2]", "JSON-объект"],
		['{"grid": ["%s"]}' % GOOD_ROW, "format"],
		['{"format": 2, "grid": ["%s"]}' % GOOD_ROW, "версия формата 2"],
		['{"format": 1}', "grid"],
		['{"format": 1, "grid": "111"}', "grid"],
		['{"format": 1, "grid": [5]}', "строка"],
		['{"format": 1, "grid": []}', "пустая сетка"],
		['{"format": 1, "grid": ["11111"]}', "длина 5"],
		['{"format": 1, "grid": ["11111111111Z"]}', "символ 'Z'"],
		['{"format": 1, "grid": ["MMMMMMMMMMMM"]}', "нет разрушаемых"],
		['{"format": 1, "speed": 9, "grid": ["%s"]}' % GOOD_ROW, "speed"],
		['{"format": 1, "speed": "fast", "grid": ["%s"]}' % GOOD_ROW, "speed"],
		['{"format": 1, "palette": "rainbow", "grid": ["%s"]}' % GOOD_ROW, "палитра"],
		['{"format": 1, "name": 42, "grid": ["%s"]}' % GOOD_ROW, "name"],
	]
	var too_many_rows := []
	for i in 21:
		too_many_rows.append('"%s"' % GOOD_ROW)
	cases.append(['{"format": 1, "grid": [%s]}' % ", ".join(PackedStringArray(too_many_rows)), "рядов 21"])

	for c in cases:
		var errors: Array[String] = []
		var level := LevelLoader.parse_json(c[0], errors)
		var found := false
		for e in errors:
			if e.contains(c[1]):
				found = true
		_check(level == null and found, "ошибка «%s» для %s" % [c[1], c[0].left(50)], errors)


func _test_gold_limit() -> void:
	# 12 кирпичей → лимит 1 (минимум), 2 золотых — ошибка.
	var errors: Array[String] = []
	LevelLoader.parse_json('{"format": 1, "grid": ["GG1111111111"]}', errors)
	_check(not errors.is_empty(), "2 золотых на 12 кирпичей — ошибка", errors)
	# 100 кирпичей → лимит 12.
	_check(LevelData.gold_limit(100) == 12 and LevelData.gold_limit(12) == 1 and LevelData.gold_limit(66) == 7,
		"лимит золотых: 12 % от всех, минимум 1", [])


func _test_round_trip() -> void:
	var level := LevelData.from_grid(PackedStringArray(["..1234GM....", GOOD_ROW]), "Тест «кавычки» \"x\"", 1.25)
	level.author = "Автор"
	level.palette = "ice"
	level.bonus_chance = 0.07
	level.negative_share = 0.4
	var path := "user://test_tmp/round_trip.json"
	var err := LevelLoader.save_file(level, path)
	_check(err == OK, "сохранение файла", [error_string(err)])
	var loaded := LevelLoader.load_file(path)
	var l2: LevelData = loaded["level"]
	_check(l2 != null, "загрузка сохранённого файла", loaded["errors"])
	if l2:
		_check(JSON.stringify(l2.to_dict()) == JSON.stringify(level.to_dict()), "сохранить → загрузить без потерь",
			[JSON.stringify(l2.to_dict())])
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute("user://test_tmp")


func _test_campaign() -> void:
	var errors: Array[String] = []
	var paths := LevelLoader.campaign_paths(errors)
	_check(errors.is_empty() and not paths.is_empty(), "индекс кампании читается", errors)
	for path in paths:
		var loaded := LevelLoader.load_file(path)
		_check(loaded["level"] != null, "уровень кампании %s корректен" % path.get_file(), loaded["errors"])


func _test_walled_in() -> void:
	var boxed := LevelData.from_grid(PackedStringArray(["MMM.........", "M1M.........", "MMM.........", "111........."]))
	_check(boxed.walled_in_bricks() == [Vector2i(1, 1)], "кирпич в металлической коробке — замурован", [])
	_check(not boxed.validate().is_empty(), "замурованный кирпич — ошибка уровня", [])
	var open := LevelData.from_grid(PackedStringArray(["MMM.........", "M1M.........", "M.M.........", "111........."]))
	_check(open.walled_in_bricks().is_empty(), "коробка с проходом снизу — не замурован", open.validate())
	var diag := LevelData.from_grid(PackedStringArray(["1...........", ".M..........", "M...........", "1..........."]))
	_check(diag.walled_in_bricks().is_empty(), "проход в обход металла — не замурован", diag.validate())
	var floor_ := LevelData.from_grid(PackedStringArray(["111111111111", "MMMMMMMMMMMM"]))
	_check(floor_.walled_in_bricks().size() == 12, "сплошной металлический пол замуровывает всё над ним", [])


func _check(ok: bool, what: String, details: Array) -> void:
	_count += 1
	if ok:
		return
	_failures += 1
	print("ПРОВАЛ: %s  %s" % [what, details])
