class_name SimBrick
extends RefCounted
## Кирпич в симуляции. Только данные, без отрисовки.

enum Type { NORMAL, STRONG, GOLD, METAL, EXPLOSIVE, INVISIBLE, ELECTRIC }

var type: Type = Type.NORMAL
var col := 0
var row := 0
## Ряд, в котором кирпич стоял при загрузке уровня (цвет палитры не меняется при «Обвале»).
var base_row := 0
var rect := Rect2()
var hp := 1
var max_hp := 1
var alive := true
## Невидимый кирпич скрыт до первого попадания (или задевшего его взрыва).
var revealed := true


static func from_char(ch: String, p_col: int, p_row: int, p_rect: Rect2) -> SimBrick:
	var b := SimBrick.new()
	b.col = p_col
	b.row = p_row
	b.base_row = p_row
	b.rect = p_rect
	match ch:
		"1":
			b.type = Type.NORMAL
		"2", "3", "4":
			b.type = Type.STRONG
			b.max_hp = int(ch)
		"G":
			b.type = Type.GOLD
		"M":
			b.type = Type.METAL
		"X":
			b.type = Type.EXPLOSIVE
		"E":
			b.type = Type.ELECTRIC
		"I":
			b.type = Type.INVISIBLE
			b.max_hp = 2
			b.revealed = false
		_:
			return null
	b.hp = b.max_hp
	return b


func is_destructible() -> bool:
	return type != Type.METAL
