class_name LevelData
extends RefCounted
## Описание уровня и его формат в JSON (см. docs/GDD.md, раздел 8).
## Один формат для кампании, бесконечного режима и конструктора уровней.
## Чтение/запись файлов — в LevelLoader; здесь только словарь ⇄ объект и проверка.

const C := preload("res://scripts/core/game_config.gd")

const FORMAT_VERSION := 1
## Допустимые символы сетки: . — пусто, 1 — обычный, 2/3/4 — крепкий, G — золотой, M — металл,
## X — взрывной, I — невидимый, E — электрический.
const VALID_CHARS := ".1234GMXIE"
const SPEED_MIN := 0.5
const SPEED_MAX := 2.0
const NAME_MAX_LENGTH := 40
const GOLD_SHARE_MAX := 0.12

var name := "Без названия"
var author := ""
## Множитель базовой скорости шарика.
var speed := 1.0
## Шанс выпадения бонуса из обычного кирпича.
var bonus_chance := 0.10
## Доля штрафов среди выпадающих бонусов.
var negative_share := 0.35
## Цветовая схема обычных кирпичей (ключ GameConfig.PALETTES).
var palette := "neon"
var grid := PackedStringArray()


static func from_grid(rows: PackedStringArray, p_name := "Test", p_speed := 1.0) -> LevelData:
	var level := LevelData.new()
	level.name = p_name
	level.speed = p_speed
	level.grid = rows
	return level


## Разбирает словарь (из JSON). Ошибки дописываются в errors; при ошибках результат — null.
static func from_dict(d: Dictionary, errors: Array[String]) -> LevelData:
	var start_errors := errors.size()
	var level := LevelData.new()

	var fmt: Variant = d.get("format")
	if not (fmt is float or fmt is int):
		errors.append("нет поля format (номер версии формата)")
	elif int(fmt) != FORMAT_VERSION:
		errors.append("версия формата %d не поддерживается (ожидается %d)" % [int(fmt), FORMAT_VERSION])

	level.name = _read_string(d, "name", level.name, errors).strip_edges().left(NAME_MAX_LENGTH)
	level.author = _read_string(d, "author", level.author, errors).strip_edges().left(NAME_MAX_LENGTH)
	level.palette = _read_string(d, "palette", level.palette, errors)
	if not C.PALETTES.has(level.palette):
		errors.append("неизвестная палитра '%s' (есть: %s)" % [level.palette, ", ".join(PackedStringArray(C.PALETTES.keys()))])
	level.speed = _read_number(d, "speed", level.speed, SPEED_MIN, SPEED_MAX, errors)
	level.bonus_chance = _read_number(d, "bonus_chance", level.bonus_chance, 0.0, 1.0, errors)
	level.negative_share = _read_number(d, "negative_share", level.negative_share, 0.0, 1.0, errors)

	var g: Variant = d.get("grid")
	if not g is Array:
		errors.append("нет поля grid (массив строк)")
	else:
		for i in g.size():
			if g[i] is String:
				level.grid.append(g[i])
			else:
				errors.append("grid[%d]: должна быть строка" % i)

	if errors.size() == start_errors:
		errors.append_array(level.validate())
	return level if errors.size() == start_errors else null


func to_dict() -> Dictionary:
	return {
		"format": FORMAT_VERSION,
		"name": name,
		"author": author,
		"speed": speed,
		"bonus_chance": bonus_chance,
		"negative_share": negative_share,
		"palette": palette,
		"grid": Array(grid),
	}


## Проверка содержимого. Пустой список — уровень корректен.
func validate() -> Array[String]:
	var errors: Array[String] = []
	if grid.is_empty():
		errors.append("пустая сетка")
	if grid.size() > C.GRID_MAX_ROWS:
		errors.append("рядов %d, допустимо не более %d" % [grid.size(), C.GRID_MAX_ROWS])
	var stats := count_bricks()
	for r in grid.size():
		var row := grid[r]
		if row.length() != C.GRID_COLS:
			errors.append("ряд %d: длина %d вместо %d" % [r + 1, row.length(), C.GRID_COLS])
		for ch in row:
			if not VALID_CHARS.contains(ch):
				errors.append("ряд %d: неизвестный символ '%s'" % [r + 1, ch])
	if stats["destructible"] == 0:
		errors.append("нет разрушаемых кирпичей")
	var limit := gold_limit(stats["total"])
	if stats["gold"] > limit:
		errors.append("золотых кирпичей %d, допустимо не более %d (12 %% от %d)" % [stats["gold"], limit, stats["total"]])
	var walled := walled_in_bricks()
	if not walled.is_empty():
		errors.append("кирпичей замуровано металлом: %d — без бронебойного шарика до них не добраться" % walled.size())
	return errors


## Разрушаемые кирпичи, до которых шарик не доберётся без бронебойного бонуса:
## заливка от нижнего края сетки по всем клеткам, кроме металла (4 соседа — между
## металлическими кирпичами, стоящими углом к углу, шарик не проходит).
func walled_in_bricks() -> Array[Vector2i]:
	var rows := grid.size()
	var reached := {}
	var queue: Array[Vector2i] = []
	if rows > 0:
		for c in C.GRID_COLS:
			if _cell(c, rows - 1) != "M":
				queue.append(Vector2i(c, rows - 1))
				reached[Vector2i(c, rows - 1)] = true
	while not queue.is_empty():
		var p: Vector2i = queue.pop_back()
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var q: Vector2i = p + d
			if q.x < 0 or q.x >= C.GRID_COLS or q.y < 0 or q.y >= rows or reached.has(q):
				continue
			if _cell(q.x, q.y) == "M":
				continue
			reached[q] = true
			queue.append(q)
	var out: Array[Vector2i] = []
	for r in rows:
		for c in C.GRID_COLS:
			var ch := _cell(c, r)
			if ch != "." and ch != "M" and VALID_CHARS.contains(ch) and not reached.has(Vector2i(c, r)):
				out.append(Vector2i(c, r))
	return out


func _cell(c: int, r: int) -> String:
	var row := grid[r]
	return row[c] if c < row.length() else "."


## {total, destructible, gold, metal}
func count_bricks() -> Dictionary:
	var total := 0
	var destructible := 0
	var gold := 0
	var metal := 0
	for row in grid:
		for ch in row:
			if ch == "." or not VALID_CHARS.contains(ch):
				continue
			total += 1
			if ch == "G":
				gold += 1
			if ch == "M":
				metal += 1
			else:
				destructible += 1
	return {"total": total, "destructible": destructible, "gold": gold, "metal": metal}


## Сколько золотых кирпичей допустимо: 12 % от всех, но не меньше одного.
static func gold_limit(total: int) -> int:
	return maxi(1, int(total * GOLD_SHARE_MAX))


static func _read_string(d: Dictionary, key: String, default: String, errors: Array[String]) -> String:
	if not d.has(key):
		return default
	if d[key] is String:
		return d[key]
	errors.append("поле %s: должна быть строка" % key)
	return default


static func _read_number(d: Dictionary, key: String, default: float, lo: float, hi: float, errors: Array[String]) -> float:
	if not d.has(key):
		return default
	var v: Variant = d[key]
	if not (v is float or v is int):
		errors.append("поле %s: должно быть число" % key)
		return default
	if v < lo or v > hi:
		errors.append("поле %s: %s вне диапазона %s…%s" % [key, v, lo, hi])
		return default
	return float(v)
