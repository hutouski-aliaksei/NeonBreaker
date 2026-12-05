extends Node2D
## Тестовая сцена этапа 1: проверка разрешения, растяжения окна, неоновой палитры и слоя ввода.
## Планку можно двигать мышью, клавиатурой, геймпадом или пальцем; запуск — вспышка шарика.
## Будет заменена главным меню на этапе 8.

const C := preload("res://scripts/core/game_config.gd")
const HINT := "Мышь / ← → / стик / палец — движение   ЛКМ / Пробел / тап — запуск   F11 / Alt+Enter — полный экран"

var _field: Node2D
var _hud_label: Label
var _hint_label: Label
var _paddle_x := C.FIELD_SIZE.x * 0.5
var _flash := 0.0
var _time := 0.0


func _ready() -> void:
	_field = Node2D.new()
	_field.name = "Field"
	add_child(_field)
	_field.draw.connect(_draw_field)

	_hud_label = _make_label(Vector2(C.WALL, 18), 26, C.COLOR_CYAN)
	_hint_label = _make_label(Vector2(C.WALL, 1206), 17, C.COLOR_CHROME)
	_hint_label.size = Vector2(C.PLAY_RECT.size.x, 0)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.text = HINT

	InputRouter.launch_requested.connect(func() -> void: _flash = 1.0)
	Settings.notice_requested.connect(_show_notice)
	get_viewport().size_changed.connect(_layout)
	_layout()


func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(0.0, _flash - delta * 2.0)

	if InputRouter.source == InputRouter.Source.MOUSE:
		_paddle_x = _field.to_local(InputRouter.pointer_position).x
	_paddle_x += InputRouter.get_axis() * C.PADDLE_KEY_SPEED * delta
	_paddle_x += InputRouter.consume_drag() * Settings.touch_sensitivity

	var half := C.PADDLE_BASE_WIDTH * 0.5
	_paddle_x = clampf(_paddle_x, C.PLAY_RECT.position.x + half, C.PLAY_RECT.end.x - half)

	var vp := get_viewport_rect().size
	_hud_label.text = "NEON BREAKER   ввод: %s   экран: %d×%d" % [
		InputRouter.Source.keys()[InputRouter.source], vp.x, vp.y]

	queue_redraw()
	_field.queue_redraw()


func _show_notice(text: String) -> void:
	_hint_label.text = text
	_hint_label.add_theme_color_override("font_color", C.COLOR_ORANGE)
	await get_tree().create_timer(3.0).timeout
	_hint_label.text = HINT
	_hint_label.add_theme_color_override("font_color", C.COLOR_CHROME)


func _layout() -> void:
	var vp := get_viewport_rect().size
	_field.position = ((vp - C.FIELD_SIZE) * 0.5).floor()


func _make_label(pos: Vector2, size: int, color: Color) -> Label:
	var label := Label.new()
	label.position = pos
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	_field.add_child(label)
	return label


## Фон на всё окно: перспективная неоновая сетка «уходящего» пола.
func _draw() -> void:
	var vp := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vp), C.COLOR_BG)

	var horizon := vp.y * 0.45
	var vanish := Vector2(vp.x * 0.5, horizon)
	var grid := Color(C.COLOR_MAGENTA, 0.18)

	# Горизонтальные линии сгущаются к горизонту и медленно «едут» к зрителю.
	var scroll := fmod(_time * 0.25, 1.0)
	for i in range(14):
		var t := (float(i) + scroll) / 14.0
		var y := horizon + (vp.y - horizon) * t * t
		draw_line(Vector2(0, y), Vector2(vp.x, y), Color(grid, grid.a * t), 2.0)

	# Лучи из точки схода.
	for i in range(-12, 13):
		var bottom := Vector2(vp.x * 0.5 + i * vp.x * 0.12, vp.y)
		draw_line(vanish, bottom, Color(grid, 0.10), 2.0, true)

	draw_line(Vector2(0, horizon), Vector2(vp.x, horizon), Color(C.COLOR_PURPLE, 0.5), 3.0)


func _draw_field() -> void:
	var f := _field
	f.draw_rect(Rect2(Vector2.ZERO, C.FIELD_SIZE), Color(C.COLOR_BG, 0.82))

	# Стены: слева, сверху, справа (снизу стены нет).
	var pr := C.PLAY_RECT
	var wall := C.COLOR_CYAN
	var w := C.WALL * 0.5
	NeonDraw.line(f, Vector2(pr.position.x - w, C.FIELD_SIZE.y), Vector2(pr.position.x - w, pr.position.y - w), wall, 4.0)
	NeonDraw.line(f, Vector2(pr.position.x - w, pr.position.y - w), Vector2(pr.end.x + w, pr.position.y - w), wall, 4.0)
	NeonDraw.line(f, Vector2(pr.end.x + w, pr.position.y - w), Vector2(pr.end.x + w, C.FIELD_SIZE.y), wall, 4.0)

	# Демонстрационные ряды кирпичей — превью палитры типов.
	var row_colors := [C.COLOR_MAGENTA, C.COLOR_ORANGE, C.COLOR_YELLOW, C.COLOR_LIME, C.COLOR_CYAN]
	for row in range(row_colors.size()):
		for col in range(C.GRID_COLS):
			_draw_brick(col, row, row_colors[row])
	for col in range(C.GRID_COLS):
		var special: Color = C.COLOR_PURPLE
		if col == 2 or col == 9:
			special = C.COLOR_GOLD
		elif col == 5 or col == 6:
			special = C.COLOR_CHROME
		_draw_brick(col, row_colors.size() + 1, special)

	# Планка и шарик на ней.
	var paddle := Rect2(
		_paddle_x - C.PADDLE_BASE_WIDTH * 0.5, C.PADDLE_Y - C.PADDLE_HEIGHT * 0.5,
		C.PADDLE_BASE_WIDTH, C.PADDLE_HEIGHT)
	NeonDraw.rect(f, paddle, C.COLOR_CYAN, 3.0, 0.35)
	var ball_pos := Vector2(_paddle_x, C.PADDLE_Y - C.PADDLE_HEIGHT * 0.5 - C.BALL_RADIUS_NORMAL - 2.0)
	NeonDraw.circle(f, ball_pos, C.BALL_RADIUS_NORMAL * (1.0 + _flash), Color.WHITE.lerp(C.COLOR_MAGENTA, _flash))


func _draw_brick(col: int, row: int, color: Color) -> void:
	var r := Rect2(C.GRID_ORIGIN + Vector2(col, row) * C.BRICK_SIZE, C.BRICK_SIZE).grow(-3.0)
	NeonDraw.rect(_field, r, color, 2.0, 0.28)
