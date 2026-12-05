extends Node
## Таблица лидеров: топ-10 отдельно для кампании и бесконечного режима
## (имя, очки, достигнутый уровень, дата). Хранится в user://leaderboard.json.
## Свои уровни (режим CUSTOM) в таблицу не попадают.

const PATH := "user://leaderboard.json"
const SIZE := 10
const NAME_MAX := 12
const DEFAULT_NAME := "ИГРОК"
## Режимы с таблицей (ключи GameState.Mode).
const MODES := ["CAMPAIGN", "ENDLESS"]

## Путь файла (тесты подменяют его на временный).
var path := PATH
var _tables := {}


func _ready() -> void:
	load_data()


func load_data() -> void:
	_tables = {}
	for m in MODES:
		_tables[m] = []
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		push_warning("Таблица лидеров повреждена — начата заново")
		return
	for m in MODES:
		var rows: Variant = data.get(m, [])
		if not rows is Array:
			continue
		for r in rows:
			if r is Dictionary and r.get("score") is float and r.get("name") is String:
				_tables[m].append({
					"name": clean_name(r["name"]),
					"score": int(r["score"]),
					"level": int(r.get("level", 1)),
					"date": str(r.get("date", "")),
				})
		_sort(_tables[m])
		_tables[m] = _tables[m].slice(0, SIZE)


func save_data() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("Не удалось сохранить таблицу лидеров: %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify(_tables, "  "))


## Копия таблицы режима: [{name, score, level, date}], по убыванию очков.
func table(mode_key: String) -> Array:
	return _tables.get(mode_key, []).duplicate(true)


func best(mode_key: String) -> int:
	var t: Array = _tables.get(mode_key, [])
	return t[0]["score"] if not t.is_empty() else 0


## Попадает ли счёт в таблицу.
func qualifies(mode_key: String, score: int) -> bool:
	if not _tables.has(mode_key) or score <= 0:
		return false
	var t: Array = _tables[mode_key]
	return t.size() < SIZE or score > t[-1]["score"]


## Добавить результат. Возвращает место (0 — первое) или −1, если не попал.
## При равных очках новый результат встаёт после старых.
func add(mode_key: String, player_name: String, score: int, level: int) -> int:
	if not qualifies(mode_key, score):
		return -1
	var entry := {
		"name": clean_name(player_name),
		"score": score,
		"level": level,
		"date": Time.get_date_string_from_system(),
	}
	var t: Array = _tables[mode_key]
	var pos := t.size()
	for i in t.size():
		if score > t[i]["score"]:
			pos = i
			break
	t.insert(pos, entry)
	_tables[mode_key] = t.slice(0, SIZE)
	save_data()
	return pos


func clear() -> void:
	for m in MODES:
		_tables[m] = []
	save_data()


## Имя для таблицы: без лишних пробелов и управляющих символов, до NAME_MAX символов.
static func clean_name(s: String) -> String:
	var out := ""
	for ch in s.strip_edges():
		if ch.unicode_at(0) >= 32:
			out += ch
	while out.contains("  "):
		out = out.replace("  ", " ")
	out = out.left(NAME_MAX).strip_edges()
	return out if out != "" else DEFAULT_NAME


static func _sort(t: Array) -> void:
	t.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] > b["score"])
