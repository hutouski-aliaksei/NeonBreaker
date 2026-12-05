extends Node2D
## Лёгкие «сканлайны» поверх всего экрана — намёк на CRT/голографический экран.
## Перерисовывается только при изменении размера окна.

const STEP := 4.0
const ALPHA := 0.07


func _ready() -> void:
	get_viewport().size_changed.connect(queue_redraw)


func _draw() -> void:
	var vp := get_viewport_rect().size
	var col := Color(0, 0, 0, ALPHA)
	var y := 0.0
	while y < vp.y:
		draw_line(Vector2(0, y), Vector2(vp.x, y), col, 1.5)
		y += STEP
