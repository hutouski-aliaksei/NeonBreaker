class_name NeonTheme
extends RefCounted
## Тема интерфейса в неоновом стиле: кнопки, ползунки, поле ввода, подписи.
## Собирается в коде (один раз, кэшируется) — так её легко менять вместе с палитрой GameConfig.

const C := preload("res://scripts/core/game_config.gd")

const FONT_SIZE := 30
const BUTTON_HEIGHT := 68.0

static var _theme: Theme


static func get_theme() -> Theme:
	if _theme == null:
		_theme = _build()
	return _theme


static func _box(bg: Color, border: Color, border_w := 2, glow := 0.0, glow_col := Color.TRANSPARENT) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	if glow > 0.0:
		sb.shadow_color = glow_col
		sb.shadow_size = int(glow)
	sb.anti_aliasing = true
	return sb


## Круглая текстура-«ручка» ползунка.
static func _knob(radius: int, col: Color) -> ImageTexture:
	var size := radius * 2 + 4
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			var a := clampf(radius - d + 0.5, 0.0, 1.0)
			var glow := clampf(1.0 - (d - radius) / 2.0, 0.0, 1.0) * 0.4
			var core := clampf(radius * 0.45 - d + 0.5, 0.0, 1.0)
			var px := col.lerp(Color.WHITE, core)
			img.set_pixel(x, y, Color(px, maxf(a, glow)))
	return ImageTexture.create_from_image(img)


static func _build() -> Theme:
	var th := Theme.new()
	th.default_font = Fonts.weight(Fonts.SEMIBOLD)
	th.default_font_size = FONT_SIZE
	var cyan := C.COLOR_CYAN
	var bg := Color(C.COLOR_BG, 0.78)

	# Кнопки.
	th.set_stylebox("normal", "Button", _box(bg, Color(cyan, 0.45)))
	th.set_stylebox("hover", "Button", _box(Color(cyan, 0.12), cyan, 2, 10, Color(cyan, 0.35)))
	th.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), Color.WHITE, 2, 12, Color(cyan, 0.45)))
	th.set_stylebox("pressed", "Button", _box(Color(cyan, 0.3), cyan, 2, 14, Color(cyan, 0.5)))
	th.set_stylebox("disabled", "Button", _box(Color(C.COLOR_BG, 0.5), Color(1, 1, 1, 0.12)))
	th.set_color("font_color", "Button", Color(1, 1, 1, 0.88))
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_focus_color", "Button", Color.WHITE)
	th.set_color("font_pressed_color", "Button", Color.WHITE)
	th.set_color("font_hover_pressed_color", "Button", Color.WHITE)
	th.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.3))
	th.set_color("font_outline_color", "Button", Color(C.COLOR_BG, 0.9))
	th.set_constant("outline_size", "Button", 4)

	# Подписи.
	th.set_color("font_color", "Label", Color(1, 1, 1, 0.9))
	th.set_color("font_outline_color", "Label", Color(C.COLOR_BG, 0.9))
	th.set_constant("outline_size", "Label", 5)

	# Ползунки громкости.
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.1)
	track.set_corner_radius_all(3)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = Color(cyan, 0.85)
	fill.shadow_color = Color(cyan, 0.35)
	fill.shadow_size = 6
	th.set_stylebox("slider", "HSlider", track)
	th.set_stylebox("grabber_area", "HSlider", fill)
	th.set_stylebox("grabber_area_highlight", "HSlider", fill)
	th.set_icon("grabber", "HSlider", _knob(12, cyan))
	th.set_icon("grabber_highlight", "HSlider", _knob(13, Color.WHITE.lerp(cyan, 0.3)))
	th.set_stylebox("focus", "HSlider", _box(Color(0, 0, 0, 0), Color(1, 1, 1, 0.6), 1))

	# Поле ввода имени.
	var le := _box(Color(C.COLOR_BG, 0.9), Color(cyan, 0.7), 2, 8, Color(cyan, 0.3))
	th.set_stylebox("normal", "LineEdit", le)
	th.set_stylebox("focus", "LineEdit", _box(Color(0, 0, 0, 0), Color.WHITE, 2))
	th.set_color("font_color", "LineEdit", Color.WHITE)
	th.set_color("caret_color", "LineEdit", cyan)
	th.set_color("selection_color", "LineEdit", Color(cyan, 0.35))
	th.set_font_size("font_size", "LineEdit", 34)

	# Панели (подложки экранов).
	var panel := _box(Color(C.COLOR_BG, 0.85), Color(cyan, 0.3), 2, 18, Color(cyan, 0.08))
	panel.content_margin_left = 36
	panel.content_margin_right = 36
	panel.content_margin_top = 28
	panel.content_margin_bottom = 28
	th.set_stylebox("panel", "PanelContainer", panel)
	return th
