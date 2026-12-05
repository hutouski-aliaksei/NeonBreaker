class_name UI
extends RefCounted
## Сборка элементов интерфейса в неоновой теме (кнопки со звуком, заголовки, колонки).

const C := preload("res://scripts/core/game_config.gd")


static func button(text: String, on_press: Callable, min_width := 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_width, NeonTheme.BUTTON_HEIGHT)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(func() -> void:
		Audio.play("ui_click", 1.0, -4.0, 0.0)
		on_press.call())
	b.focus_entered.connect(func() -> void: Audio.play("ui_move", 1.0, -10.0, 0.04))
	b.mouse_entered.connect(func() -> void:
		if not b.disabled:
			b.grab_focus())
	return b


static func label(text: String, size := 24, color := Color(1, 1, 1, 0.9), weight := Fonts.MEDIUM,
		align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_override("font", Fonts.weight(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## Крупный неоновый заголовок: циан с пурпурной «тенью-двойником».
static func title(text: String, size := 64, color := C.COLOR_CYAN) -> Label:
	var l := label(text, size, color, Fonts.BLACK)
	l.add_theme_color_override("font_shadow_color", Color(C.COLOR_MAGENTA, 0.55))
	l.add_theme_constant_override("shadow_offset_x", 4)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.add_theme_constant_override("shadow_outline_size", 6)
	return l


## Заголовок раздела: мелкие буквы вразрядку.
static func header(text: String) -> Label:
	var l := label(text, 18, Color(C.COLOR_CHROME, 0.85), Fonts.SEMIBOLD)
	l.add_theme_font_override("font", Fonts.spaced(Fonts.SEMIBOLD, 3))
	return l


static func column(width: float, gap := 14) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(width, 0)
	v.add_theme_constant_override("separation", gap)
	return v


## Полноэкранный слой с содержимым по центру.
static func centered(child: Control) -> CenterContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.add_child(child)
	return cc


## Первая доступная кнопка внутри узла (для фокуса с клавиатуры/геймпада).
static func first_focusable(node: Node) -> Control:
	for ch in node.get_children():
		if ch is BaseButton and not ch.disabled and ch.visible:
			return ch
		if ch is HSlider and ch.visible:
			return ch
		var inner := first_focusable(ch)
		if inner:
			return inner
	return null
