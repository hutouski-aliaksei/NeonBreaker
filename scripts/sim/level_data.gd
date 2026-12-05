class_name LevelData
extends RefCounted
## Описание уровня (см. docs/GDD.md, раздел 8). Загрузка из JSON появится на этапе 3,
## пока уровни задаются прямо строками сетки.

const C := preload("res://scripts/core/game_config.gd")
## Допустимые символы сетки.
const VALID_CHARS := ".1234GM"

var name := "Untitled"
var author := ""
## Множитель базовой скорости шарика.
var speed := 1.0
var bonus_chance := 0.10
var negative_share := 0.35
var grid := PackedStringArray()


static func from_grid(rows: PackedStringArray, p_name := "Test", p_speed := 1.0) -> LevelData:
	var level := LevelData.new()
	level.name = p_name
	level.speed = p_speed
	level.grid = rows
	return level


## Список ошибок; пустой — уровень корректен.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if grid.is_empty():
		errors.append("пустая сетка")
	if grid.size() > C.GRID_MAX_ROWS:
		errors.append("рядов больше %d" % C.GRID_MAX_ROWS)
	var total := 0
	var gold := 0
	var destructible := 0
	for r in grid.size():
		var row := grid[r]
		if row.length() != C.GRID_COLS:
			errors.append("ряд %d: длина %d вместо %d" % [r, row.length(), C.GRID_COLS])
		for ch in row:
			if not VALID_CHARS.contains(ch):
				errors.append("ряд %d: неизвестный символ '%s'" % [r, ch])
			elif ch != ".":
				total += 1
				if ch == "G":
					gold += 1
				if ch != "M":
					destructible += 1
	if destructible == 0:
		errors.append("нет разрушаемых кирпичей")
	var gold_limit := maxi(1, int(total * 0.03))
	if gold > gold_limit:
		errors.append("золотых кирпичей %d, допустимо не более %d" % [gold, gold_limit])
	return errors
