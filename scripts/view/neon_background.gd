extends Node2D
## Фон на всё окно: перспективная неоновая сетка «уходящего» пола.
## Занимает всю видимую область (включая боковые поля на широком экране).

const C := preload("res://scripts/core/game_config.gd")

var _time := 0.0


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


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
