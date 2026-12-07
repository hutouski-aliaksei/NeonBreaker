extends Node2D
## Лист значков улучшений магазина бесконечного режима (крупно и в натуральном размере).
## Запуск: godot --path . res://tools/upgrade_icons_sheet.tscn

const C := preload("res://scripts/core/game_config.gd")
const Z := 2.5


func _ready() -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), C.COLOR_BG)
	var font := Fonts.weight(Fonts.SEMIBOLD)
	var items: Array = Upgrades.CATALOG
	for i in items.size():
		var it: Dictionary = items[i]
		var center := Vector2(200 + (i % 5) * 380, 130 + (i / 5) * 300)
		var r := Rect2(center - Vector2(24, 18) * Z, Vector2(48, 36) * Z)
		draw_rect(r, Color(BonusIcons.POSITIVE_COLOR, 0.12))
		draw_rect(r, Color(BonusIcons.POSITIVE_COLOR, 0.8), false, 1.5 * Z)
		Upgrades.draw_icon(self, it["id"], center, 10.0 * Z, Color.WHITE, 2.0 * Z, Fonts.weight(Fonts.BOLD))
		draw_string(font, center + Vector2(-180, 85), it["name"], HORIZONTAL_ALIGNMENT_CENTER, 360, 26, BonusIcons.POSITIVE_COLOR.lerp(Color.WHITE, 0.4))
		# Как в магазине (натуральный размер).
		var sc := center + Vector2(0, 130)
		var rs := Rect2(sc - Vector2(24, 18), Vector2(48, 36))
		draw_rect(rs, Color(BonusIcons.POSITIVE_COLOR, 0.12))
		draw_rect(rs, Color(BonusIcons.POSITIVE_COLOR, 0.8), false, 1.5)
		Upgrades.draw_icon(self, it["id"], sc, 10.0, Color.WHITE, 2.0, Fonts.weight(Fonts.BOLD))
