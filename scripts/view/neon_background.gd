extends Node2D
## Фон на всё окно: силуэт неонового города на горизонте и перспективная сетка «пола».
## Занимает всю видимую область (включая боковые поля на широком экране).

const C := preload("res://scripts/core/game_config.gd")
const TEX_SKYLINE := preload("res://assets/sprites/skyline.png")

## Скорость медленного дрейфа города (логических px/с) — лёгкий параллакс.
const SKYLINE_DRIFT := 6.0

var _time := 0.0


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var vp := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vp), C.COLOR_BG)

	var horizon := vp.y * 0.45

	# Небо: слабый градиент к горизонту.
	var sky_steps := 12
	for i in sky_steps:
		var t := float(i) / sky_steps
		var y0 := horizon * t
		draw_rect(Rect2(0, y0, vp.x, horizon / sky_steps + 1), Color(C.COLOR_PURPLE, 0.10 * t * t))

	# Город, тайлится по горизонтали.
	var sky_size := Vector2(TEX_SKYLINE.get_size())
	var offset := fmod(_time * SKYLINE_DRIFT, sky_size.x)
	var x := -offset
	while x < vp.x:
		draw_texture(TEX_SKYLINE, Vector2(x, horizon - sky_size.y))
		x += sky_size.x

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

	draw_line(Vector2(0, horizon), Vector2(vp.x, horizon), Color(C.COLOR_MAGENTA, 0.6), 2.0)
