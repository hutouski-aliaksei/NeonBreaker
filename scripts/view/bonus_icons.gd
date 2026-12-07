class_name BonusIcons
extends RefCounted
## Иконки бонусов и штрафов, рисуются линиями в коде (чёткие при любом масштабе).
## Координаты иконки — в квадрате [-1, 1] × [-1, 1], s — половина размера в пикселях.

const C := preload("res://scripts/core/game_config.gd")

const POSITIVE_COLOR := Color("39ff9a")
const NEGATIVE_COLOR := Color("ff2b6a")
## Штраф «Маскировка»: все капсулы выглядят одинаково — жёлтые со знаком вопроса.
const MYSTERY_COLOR := C.COLOR_YELLOW


static func color_of(kind: Bonus.Kind) -> Color:
	return POSITIVE_COLOR if Bonus.is_positive(kind) else NEGATIVE_COLOR


## Как выглядит падающая капсула: при «Маскировке» любая — жёлтая со знаком вопроса.
static func capsule_color(kind: Bonus.Kind, disguised: bool) -> Color:
	return MYSTERY_COLOR if disguised else color_of(kind)


static func capsule_icon(kind: Bonus.Kind, disguised: bool) -> Bonus.Kind:
	return Bonus.Kind.DISGUISE if disguised else kind


## Иконка с тёмной обводкой (читается на любом фоне).
static func draw(ci: CanvasItem, kind: Bonus.Kind, c: Vector2, s: float, col: Color, w: float, font: Font) -> void:
	_pass(ci, kind, c, s, Color(C.COLOR_BG, 0.85 * col.a), w + 2.4, 1.2, font)
	_pass(ci, kind, c, s, col, w, 0.0, font)


static func _pass(ci: CanvasItem, kind: Bonus.Kind, c: Vector2, s: float, col: Color, w: float, grow: float, font: Font) -> void:
	var line := func(pts: Array) -> void:
		var out := PackedVector2Array()
		for p in pts:
			out.append(c + Vector2(p[0], p[1]) * s)
		ci.draw_polyline(out, col, w, true)
	var dot := func(x: float, y: float, r: float) -> void:
		ci.draw_circle(c + Vector2(x, y) * s, r * s + grow, col, true, -1.0, true)
	var arc := func(x: float, y: float, r: float, a0: float, a1: float) -> void:
		ci.draw_arc(c + Vector2(x, y) * s, r * s, a0, a1, 24, col, w, true)
	var text := func(t: String, scale: float) -> void:
		var size := int(s * scale)
		var pos := c + Vector2(-s * 1.6, size * 0.34)
		if grow > 0.0:
			ci.draw_string_outline(font, pos, t, HORIZONTAL_ALIGNMENT_CENTER, s * 3.2, size, 4, col)
		else:
			ci.draw_string(font, pos, t, HORIZONTAL_ALIGNMENT_CENTER, s * 3.2, size, col)

	match kind:
		Bonus.Kind.EXPAND:
			line.call([[-0.95, 0], [0.95, 0]])
			line.call([[-0.55, -0.42], [-0.95, 0], [-0.55, 0.42]])
			line.call([[0.55, -0.42], [0.95, 0], [0.55, 0.42]])
		Bonus.Kind.SHRINK:
			line.call([[-1.0, 0], [-0.25, 0]])
			line.call([[-0.62, -0.4], [-0.22, 0], [-0.62, 0.4]])
			line.call([[1.0, 0], [0.25, 0]])
			line.call([[0.62, -0.4], [0.22, 0], [0.62, 0.4]])
		Bonus.Kind.BIG:
			dot.call(0, 0, 0.8)
		Bonus.Kind.SMALL:
			dot.call(0, 0, 0.3)
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					line.call([[sx * 0.95, sy * 0.9], [sx * 0.6, sy * 0.55]])
		Bonus.Kind.PIERCE:
			line.call([[0, -1.0], [0, 0.1]])
			line.call([[-0.42, -0.55], [0, -1.0], [0.42, -0.55]])
			dot.call(0, 0.55, 0.4)
		Bonus.Kind.MULTI:
			dot.call(0, -0.48, 0.3)
			dot.call(-0.55, 0.42, 0.3)
			dot.call(0.55, 0.42, 0.3)
		Bonus.Kind.CUT:
			dot.call(-0.45, 0, 0.4)
			line.call([[0.2, 0], [0.98, 0]])
		Bonus.Kind.SLOW, Bonus.Kind.FAST:
			arc.call(0, 0.5, 0.9, PI, TAU)
			var tip := Vector2(-0.6, -0.05) if kind == Bonus.Kind.SLOW else Vector2(0.6, -0.05)
			line.call([[0, 0.5], [tip.x, tip.y]])
			dot.call(0, 0.5, 0.17)
		Bonus.Kind.LIFE:
			text.call("UP", 1.75)
		Bonus.Kind.STICKY:
			line.call([[-0.95, 0.45], [0.95, 0.45]])
			dot.call(0, -0.12, 0.38)
			line.call([[-0.5, 0.45], [-0.5, 0.95]])
			line.call([[0.45, 0.45], [0.45, 0.78]])
		Bonus.Kind.LASER:
			# Знак лазерного излучения: «солнце» с лучами разной длины и выходящий вправо луч.
			var cx := -0.25
			dot.call(cx, 0, 0.3)
			for i in 12:
				var a := i * TAU / 12.0
				var r1 := 0.95 if i % 2 == 0 else 0.68
				var p0 := Vector2(cx, 0) + Vector2.from_angle(a) * 0.4
				var p1 := Vector2(cx, 0) + Vector2.from_angle(a) * r1
				ci.draw_line(c + p0 * s, c + p1 * s, col, w * 0.7, true)
			ci.draw_line(c + Vector2(cx, 0) * s, c + Vector2(1.25, 0) * s, col, w * 0.8, true)
		Bonus.Kind.NET:
			line.call([[-0.95, -0.35], [0.95, -0.35]])
			line.call([[-0.95, 0.45], [0.95, 0.45]])
			line.call([[-0.95, 0.45], [-0.6, -0.35], [-0.25, 0.45], [0.1, -0.35], [0.45, 0.45], [0.8, -0.35]])
		Bonus.Kind.MAGNET:
			arc.call(0, 0.05, 0.62, 0.0, PI)
			line.call([[-0.62, 0.05], [-0.62, -0.85]])
			line.call([[0.62, 0.05], [0.62, -0.85]])
		Bonus.Kind.SCORE2:
			text.call("×2", 1.9)
		Bonus.Kind.DISGUISE:
			text.call("?", 2.2)
		Bonus.Kind.WARP:
			line.call([[0.82, -0.95], [0.82, 0.95]])
			line.call([[-0.9, -0.5], [-0.45, 0], [-0.9, 0.5]])
			line.call([[-0.3, -0.5], [0.15, 0], [-0.3, 0.5]])
		Bonus.Kind.RESET:
			arc.call(0, 0, 0.7, -PI * 0.3, PI * 1.25)
			var e := Vector2.from_angle(PI * 1.25) * 0.7
			var t := Vector2.from_angle(PI * 1.25 + PI * 0.5)  # касательная по ходу дуги
			var n := e.normalized()
			var a := e - t * 0.42 + n * 0.3
			var b := e - t * 0.42 - n * 0.3
			line.call([[a.x, a.y], [e.x, e.y], [b.x, b.y]])
		Bonus.Kind.INVERT:
			line.call([[-0.88, -0.4], [0.88, -0.4]])
			line.call([[0.5, -0.75], [0.88, -0.4], [0.5, -0.05]])
			line.call([[0.88, 0.4], [-0.88, 0.4]])
			line.call([[-0.5, 0.05], [-0.88, 0.4], [-0.5, 0.75]])
		Bonus.Kind.FOG:
			for y in [-0.55, 0.0, 0.55]:
				var pts := []
				for i in 9:
					var x := lerpf(-0.95, 0.95, i / 8.0)
					pts.append([x, y + 0.16 * sin(x * PI * 1.6)])
				line.call(pts)
		Bonus.Kind.DROP:
			line.call([[0, -0.95], [0, 0.3]])
			line.call([[-0.42, -0.12], [0, 0.3], [0.42, -0.12]])
			line.call([[-0.92, 0.8], [0.92, 0.8]])


# --- Значки улучшений магазина (бесконечный режим) ------------------------------

## Значок улучшения по имени: «luck», «filter», «long», «short», «revive».
static func draw_named(ci: CanvasItem, icon: String, c: Vector2, s: float, col: Color, w: float) -> void:
	_named_pass(ci, icon, c, s, Color(C.COLOR_BG, 0.85 * col.a), w + 2.4, 1.2)
	_named_pass(ci, icon, c, s, col, w, 0.0)


static func _named_pass(ci: CanvasItem, icon: String, c: Vector2, s: float, col: Color, w: float, grow: float) -> void:
	var P := func(x: float, y: float) -> Vector2: return c + Vector2(x, y) * s
	var line := func(pts: Array) -> void:
		var out := PackedVector2Array()
		for p in pts:
			out.append(P.call(p[0], p[1]))
		ci.draw_polyline(out, col, w, true)
	var dot := func(x: float, y: float, r: float) -> void:
		ci.draw_circle(P.call(x, y), r * s + grow, col, true, -1.0, true)
	var poly := func(pts: Array) -> void:
		var out := PackedVector2Array()
		for p in pts:
			out.append(P.call(p[0], p[1]))
		ci.draw_colored_polygon(out, col)
	# Песочные часы (для «Долгих бонусов» и «Коротких штрафов») — левее центра, справа знак.
	var hourglass := func() -> void:
		line.call([[-0.78, -0.9], [0.12, -0.9], [-0.33, -0.02], [0.12, 0.9], [-0.78, 0.9], [-0.33, -0.02], [-0.78, -0.9]])
		poly.call([[-0.33, 0.28], [-0.02, 0.84], [-0.64, 0.84]])   # песок внизу
		poly.call([[-0.62, -0.78], [-0.04, -0.78], [-0.33, -0.34]])  # и вверху
	match icon:
		"luck":
			# Четырёхлистный клевер со стебельком.
			# Листья — раздельные кружки по диагоналям, чтобы читались четыре лепестка.
			line.call([[-0.05, -0.05], [0.4, 0.55], [0.85, 0.95]])
			for d in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				dot.call(-0.12 + d.x * 0.36, -0.12 + d.y * 0.36, 0.3)
		"filter":
			# Воронка: широкий верх, узкое горлышко.
			line.call([[-0.9, -0.75], [0.9, -0.75], [0.2, 0.05], [0.2, 0.9], [-0.2, 0.9], [-0.2, 0.05], [-0.9, -0.75]])
			line.call([[-0.55, -0.45], [0.55, -0.45]])
		"long":
			hourglass.call()
			line.call([[0.68, -0.8], [0.68, -0.1]])
			line.call([[0.33, -0.45], [1.03, -0.45]])
		"short":
			hourglass.call()
			line.call([[0.33, -0.45], [1.03, -0.45]])
		"revive":
			# Ромб жизни внутри круговой стрелки.
			line.call([[0, -0.42], [0.32, 0], [0, 0.42], [-0.32, 0], [0, -0.42]])
			ci.draw_arc(c, 0.85 * s, -PI * 0.35, PI * 1.25, 32, col, w, true)
			var e := Vector2.from_angle(PI * 1.25) * 0.85
			var t := Vector2.from_angle(PI * 1.25 + PI * 0.5)
			var n := e.normalized()
			var a := e - t * 0.42 + n * 0.3
			var b := e - t * 0.42 - n * 0.3
			line.call([[a.x, a.y], [e.x, e.y], [b.x, b.y]])

