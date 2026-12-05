extends SceneTree
## Тесты таблицы лидеров (на временном файле, настоящая таблица не трогается).
## Запуск:  godot --headless --path . --script res://tools/leaderboard_test.gd

const LeaderboardScript := preload("res://scripts/core/leaderboard.gd")
const TMP := "user://leaderboard_test.json"

var _failures := 0
var _count := 0


func _initialize() -> void:
	DirAccess.remove_absolute(TMP)
	var lb: Node = LeaderboardScript.new()
	lb.path = TMP
	lb.load_data()
	_check(lb.best("CAMPAIGN") == 0 and lb.table("CAMPAIGN").is_empty(), "пустая таблица")
	_check(not lb.qualifies("CAMPAIGN", 0), "ноль очков не попадает")
	_check(not lb.qualifies("CUSTOM", 1000), "свои уровни не попадают")
	_check(lb.add("CAMPAIGN", "  Ася  ", 500, 2) == 0, "первая запись — первое место")
	_check(lb.add("CAMPAIGN", "Боб", 900, 3) == 0, "больший счёт встаёт выше")
	_check(lb.add("CAMPAIGN", "Вера", 500, 2) == 2, "равный счёт — после старого")
	_check(lb.table("CAMPAIGN")[2]["name"] == "Вера" and lb.table("CAMPAIGN")[1]["name"] == "Ася", "порядок при равных очках, имя обрезано")
	for i in 12:
		lb.add("CAMPAIGN", "П%d" % i, 1000 + i * 10, 5)
	var t: Array = lb.table("CAMPAIGN")
	_check(t.size() == 10, "не больше 10 строк")
	_check(t[0]["score"] == 1110 and t[-1]["score"] == 1020, "держатся лучшие 10")
	_check(not lb.qualifies("CAMPAIGN", 1020) and lb.qualifies("CAMPAIGN", 1021), "порог попадания — последнее место")
	_check(lb.add("CAMPAIGN", "Мало", 10, 1) == -1, "слабый результат не добавляется")
	_check(lb.table("ENDLESS").is_empty(), "режимы раздельные")
	_check(LeaderboardScript.clean_name("   ") == "ИГРОК", "пустое имя — «ИГРОК»")
	_check(LeaderboardScript.clean_name("ОченьДлинноеИмяИгрока") == "ОченьДлинное", "имя не длиннее 12 символов")
	_check(LeaderboardScript.clean_name("a\tb  c") == "ab c", "управляющие символы и двойные пробелы убраны")

	var lb2: Node = LeaderboardScript.new()
	lb2.path = TMP
	lb2.load_data()
	_check(lb2.best("CAMPAIGN") == 1110 and lb2.table("CAMPAIGN").size() == 10, "таблица сохраняется в файл и читается")
	var f := FileAccess.open(TMP, FileAccess.WRITE)
	f.store_string("{ это не json")
	f.close()
	lb2.load_data()
	_check(lb2.table("CAMPAIGN").is_empty(), "повреждённый файл не роняет игру")

	lb.free()
	lb2.free()
	DirAccess.remove_absolute(TMP)
	print("ИТОГ: %s (%d проверок)" % ["OK" if _failures == 0 else "ПРОВАЛОВ: %d" % _failures, _count])
	quit(0 if _failures == 0 else 1)


func _check(ok: bool, what: String) -> void:
	_count += 1
	if not ok:
		_failures += 1
		print("ПРОВАЛ: ", what)
