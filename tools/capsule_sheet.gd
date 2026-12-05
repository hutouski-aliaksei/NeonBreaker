extends Node2D
## Превью-лист капсул бонусов и штрафов (иконки + подписи), увеличено в 2.5 раза.
## Запуск: godot --path . res://tools/capsule_sheet.tscn --write-movie <файл.png> --quit-after 3

const C := preload("res://scripts/core/game_config.gd")
const TEX_CAPSULE := preload("res://assets/sprites/capsule.png")
const TEX_CAPSULE_CORE := preload("res://assets/sprites/capsule_core.png")
const PAD := 10.0
const Z := 2.5


func _ready() -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), C.COLOR_BG)
	var font := Fonts.weight(Fonts.SEMIBOLD)
	var size := (Simulation.CAPSULE_SIZE + Vector2(PAD, PAD) * 2.0) * Z
	var kinds: Array = Bonus.POSITIVE + Bonus.NEGATIVE
	kinds.append(-1)  # последняя ячейка — любая капсула под «Маскировкой»
	for i in kinds.size():
		var disguised: bool = kinds[i] == -1
		var kind: Bonus.Kind = Bonus.Kind.EXPAND if disguised else kinds[i]
		var col := i % 5
		var row := i / 5
		var center := Vector2(150 + col * 280, 90 + row * 210)
		var tint := BonusIcons.capsule_color(kind, disguised)
		var icon := BonusIcons.capsule_icon(kind, disguised)
		draw_texture_rect(TEX_CAPSULE, Rect2(center - size * 0.5, size), false, tint)
		draw_texture_rect(TEX_CAPSULE_CORE, Rect2(center - size * 0.5, size), false, Color(1, 1, 1, 0.8))
		BonusIcons.draw(self, icon, center, 9.0 * Z, Color.WHITE, 2.2 * Z, font)
		var label: String = "Под маскировкой" if disguised else Bonus.NAMES[kind]
		draw_string(font, center + Vector2(-130, 85), label, HORIZONTAL_ALIGNMENT_CENTER, 260, 22, tint.lerp(Color.WHITE, 0.4))
		# Тот же вид в натуральном размере (как на поле).
		var small := Simulation.CAPSULE_SIZE + Vector2(PAD, PAD) * 2.0
		var sc := center + Vector2(0, 125)
		draw_texture_rect(TEX_CAPSULE, Rect2(sc - small * 0.5, small), false, tint)
		draw_texture_rect(TEX_CAPSULE_CORE, Rect2(sc - small * 0.5, small), false, Color(1, 1, 1, 0.8))
		BonusIcons.draw(self, icon, sc, 9.0, Color.WHITE, 2.2, font)
