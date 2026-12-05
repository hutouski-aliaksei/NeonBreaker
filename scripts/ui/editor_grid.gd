class_name EditorGrid
extends Control
## Сетка конструктора: рисует кирпичи как в игре и принимает рисование.
## Левая кнопка / касание — поставить выбранный кирпич, правая — стереть; протягивание рисует.
## Зеркало — каждый мазок повторяется симметрично по горизонтали.

signal stroke_started
signal changed

const C := preload("res://scripts/core/game_config.gd")
const FR := preload("res://scripts/view/field_renderer.gd")

## Ряды сетки (ровно C.GRID_MAX_ROWS строк по C.GRID_COLS символов).
var rows: Array[String] = []
var tool := "1"
var mirror := false
var palette: Array = C.PALETTES["neon"]
## Замурованные кирпичи — подсвечиваются.
var walled: Array[Vector2i] = []

var _hover := Vector2i(-1, -1)
var _painting := ""
var _time := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(C.GRID_COLS, C.GRID_MAX_ROWS) * C.BRICK_SIZE
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	if rows.is_empty():
		clear()


func clear() -> void:
	rows.clear()
	for r in C.GRID_MAX_ROWS:
		rows.append(".".repeat(C.GRID_COLS))
	queue_redraw()


func get_cell(c: int, r: int) -> String:
	return rows[r][c]


func set_cell(c: int, r: int, ch: String) -> void:
	if c < 0 or c >= C.GRID_COLS or r < 0 or r >= rows.size():
		return
	if rows[r][c] == ch:
		return
	var row := rows[r]
	rows[r] = row.left(c) + ch + row.substr(c + 1)
	changed.emit()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _cell_at(p: Vector2) -> Vector2i:
	var c := floori(p.x / C.BRICK_SIZE.x)
	var r := floori(p.y / C.BRICK_SIZE.y)
	if c < 0 or c >= C.GRID_COLS or r < 0 or r >= C.GRID_MAX_ROWS:
		return Vector2i(-1, -1)
	return Vector2i(c, r)


func _paint(cell: Vector2i) -> void:
	if cell.x < 0:
		return
	set_cell(cell.x, cell.y, _painting)
	if mirror:
		set_cell(C.GRID_COLS - 1 - cell.x, cell.y, _painting)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and (event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT):
			_painting = tool if event.button_index == MOUSE_BUTTON_LEFT else "."
			stroke_started.emit()
			_paint(_cell_at(event.position))
			accept_event()
		elif not event.pressed:
			_painting = ""
	elif event is InputEventMouseMotion:
		_hover = _cell_at(event.position)
		if _painting != "":
			_paint(_hover)
			accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_hover = Vector2i(-1, -1)
		_painting = ""


func _draw() -> void:
	var full := Rect2(Vector2.ZERO, size)
	draw_rect(full, Color(C.COLOR_BG, 0.6))
	# Линии сетки.
	var line := Color(C.COLOR_CYAN, 0.07)
	for c in C.GRID_COLS + 1:
		draw_line(Vector2(c * C.BRICK_SIZE.x, 0), Vector2(c * C.BRICK_SIZE.x, size.y), line, 1.0)
	for r in C.GRID_MAX_ROWS + 1:
		draw_line(Vector2(0, r * C.BRICK_SIZE.y), Vector2(size.x, r * C.BRICK_SIZE.y), line, 1.0)
	for r in rows.size():
		for c in C.GRID_COLS:
			var ch := rows[r][c]
			if ch != ".":
				draw_brick(self, ch, Rect2(Vector2(c, r) * C.BRICK_SIZE, C.BRICK_SIZE), palette, r)
	# Замурованные — красная пульсирующая рамка.
	var pulse := 0.5 + 0.5 * sin(_time * 6.0)
	for p in walled:
		draw_rect(Rect2(Vector2(p) * C.BRICK_SIZE, C.BRICK_SIZE).grow(-1), Color(1.0, 0.15, 0.3, 0.5 + 0.4 * pulse), false, 3.0)
	# Курсор (и его зеркальный двойник).
	if _hover.x >= 0:
		var hl := Color(1, 1, 1, 0.8)
		draw_rect(Rect2(Vector2(_hover) * C.BRICK_SIZE, C.BRICK_SIZE), hl, false, 2.0)
		if mirror:
			var m := Vector2i(C.GRID_COLS - 1 - _hover.x, _hover.y)
			draw_rect(Rect2(Vector2(m) * C.BRICK_SIZE, C.BRICK_SIZE), Color(hl, 0.4), false, 2.0)
	if mirror:
		var mx := size.x * 0.5
		draw_line(Vector2(mx, 0), Vector2(mx, size.y), Color(C.COLOR_MAGENTA, 0.35), 2.0)


## Кирпич в клетке rect так же, как в игре (с полем под свечение). Используется и палитрой.
static func draw_brick(ci: CanvasItem, ch: String, rect: Rect2, pal: Array, row: int) -> void:
	var r := rect.grow(FR.BRICK_PAD * rect.size.x / C.BRICK_SIZE.x)
	match ch:
		"1":
			ci.draw_texture_rect(FR.TEX_BRICK, r, false, pal[row % pal.size()])
			ci.draw_texture_rect(FR.TEX_BRICK_CORE, r, false, Color(1, 1, 1, 0.85))
		"2", "3", "4":
			ci.draw_texture_rect(FR.TEX_BRICK, r, false, FR.STRONG_COLOR)
			if int(ch) >= 3:
				ci.draw_texture_rect(FR.TEX_ARMOR[int(ch) - 3], r, false, FR.STRONG_COLOR.lerp(Color.WHITE, 0.45))
			ci.draw_texture_rect(FR.TEX_BRICK_CORE, r, false, Color(1, 1, 1, 0.85))
		"G":
			ci.draw_texture_rect(FR.TEX_GOLD, r, false)
		"M":
			ci.draw_texture_rect(FR.TEX_METAL, r, false)
		"X":
			ci.draw_texture_rect(FR.TEX_EXPLOSIVE, r, false)
		"E":
			ci.draw_texture_rect(FR.TEX_ELECTRIC, r, false)
		"I":
			# В конструкторе невидимый показан полупрозрачной голограммой.
			ci.draw_texture_rect(FR.TEX_HOLO, r, false, Color(1, 1, 1, 0.6))
