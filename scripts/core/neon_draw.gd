class_name NeonDraw
extends RefCounted
## Процедурное рисование неоновых примитивов (ореол из нескольких полупрозрачных слоёв + яркая сердцевина).
## Используется прототипом и тестовой сценой; на этапе графики часть заменится спрайтами
## с «запечённым» свечением.

const LAYERS := 4
const LAYER_ALPHA := 0.10
const LAYER_STEP := 4.0


static func line(ci: CanvasItem, a: Vector2, b: Vector2, color: Color, width := 3.0) -> void:
	var halo := Color(color, LAYER_ALPHA)
	for i in range(LAYERS, 0, -1):
		ci.draw_line(a, b, halo, width + i * LAYER_STEP, true)
	ci.draw_line(a, b, color, width, true)
	ci.draw_line(a, b, _core(color), maxf(1.0, width * 0.35), true)


static func rect(ci: CanvasItem, r: Rect2, color: Color, width := 3.0, fill_alpha := 0.0) -> void:
	if fill_alpha > 0.0:
		ci.draw_rect(r, Color(color, fill_alpha), true)
	var halo := Color(color, LAYER_ALPHA)
	for i in range(LAYERS, 0, -1):
		ci.draw_rect(r, halo, false, width + i * LAYER_STEP)
	ci.draw_rect(r, color, false, width)
	ci.draw_rect(r, _core(color), false, maxf(1.0, width * 0.35))


static func circle(ci: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	var halo := Color(color, LAYER_ALPHA)
	for i in range(LAYERS, 0, -1):
		ci.draw_circle(center, radius + i * LAYER_STEP * 0.6, halo)
	ci.draw_circle(center, radius, color)
	ci.draw_circle(center, radius * 0.55, _core(color))


static func _core(color: Color) -> Color:
	return color.lerp(Color.WHITE, 0.65)
