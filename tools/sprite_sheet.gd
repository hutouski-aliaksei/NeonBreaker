extends Node2D
## Превью-лист спрайтов (для проверки генератора tools/gen_sprites.py).
## Запуск: godot --path . res://tools/sprite_sheet.tscn --write-movie <файл.png> --quit-after 3

const C := preload("res://scripts/core/game_config.gd")

var _cache := {}


func _ready() -> void:
	for f in DirAccess.get_files_at("res://assets/sprites"):
		if f.ends_with(".png"):
			_cache[f.get_basename()] = load("res://assets/sprites/" + f)
	queue_redraw()


func _tex(name: String) -> Texture2D:
	return _cache[name]

func _draw() -> void:
	var vp := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vp), Color("07060f"))
	var z := 1.6  # увеличение превью
	var base := _tex("brick_base")
	var core := _tex("brick_core")
	var cell := Vector2(76, 48) * z
	var colors: Array = C.PALETTES["neon"] + C.PALETTES["ice"]
	for i in colors.size():
		var r := Rect2(Vector2(20 + i % 5 * cell.x, 20 + i / 5 * cell.y), cell)
		draw_texture_rect(base, r, false, colors[i])
		draw_texture_rect(core, r, false)

	# Крепкие: прочность 2/3/4 и трещины 0..3.
	var purple := Color("9b3bff")
	for hp in [2, 3, 4]:
		for crack in 4:
			var r := Rect2(Vector2(20 + crack * cell.x, 20 + (hp) * cell.y), cell)
			draw_texture_rect(base, r, false, purple)
			if hp >= 3:
				draw_texture_rect(_tex("brick_armor_%d" % (hp - 2)), r, false, purple.lerp(Color.WHITE, 0.5))
			draw_texture_rect(core, r, false)
			if crack > 0:
				draw_texture_rect(_tex("crack_%d" % crack), r, false)

	var y := 20 + 5 * cell.y
	draw_texture_rect(_tex("brick_gold"), Rect2(Vector2(20, y), cell), false)
	draw_texture_rect(_tex("brick_metal"), Rect2(Vector2(20 + cell.x, y), cell), false)
	draw_texture_rect(_tex("life"), Rect2(Vector2(20 + cell.x * 2 + 20, y + 10), Vector2(28, 28) * z), false)
	draw_texture_rect(_tex("spark"), Rect2(Vector2(20 + cell.x * 3, y + 10), Vector2(16, 16) * z * 2), false, C.COLOR_MAGENTA)

	# Планка: базовая ширина, широкая, узкая (3 фрагмента).
	var py := y + cell.y + 20
	var widths := [112.0, 336.0, 37.0]
	var px := 20.0
	for w in widths:
		_draw_paddle(Vector2(px, py), w * z * 0.6, z * 0.6)
		px += w * z * 0.6 + 60
	# Шарики.
	var by := py + 70
	draw_texture_rect(_tex("ball"), Rect2(Vector2(20, by), Vector2(58, 58) * z), false)
	draw_texture_rect(_tex("ball_pierce"), Rect2(Vector2(140, by), Vector2(58, 58) * z), false)
	draw_texture_rect(_tex("ball"), Rect2(Vector2(260, by + 20), Vector2(58, 58) * z * 0.6), false)

	# Рамка поля в уменьшенном виде справа.
	var fz := 0.55
	var fo := Vector2(620, 20) - Vector2(-16, 64) * fz
	draw_texture_rect(_tex("frame_corner_tl"), Rect2(fo + Vector2(-16, 64) * fz, Vector2(88, 88) * fz), false)
	draw_texture_rect(_tex("frame_top"), Rect2(fo + Vector2(72, 64) * fz, Vector2(576, 88) * fz), false)
	draw_texture_rect(_tex("frame_corner_tr"), Rect2(fo + Vector2(648, 64) * fz, Vector2(88, 88) * fz), false)
	draw_texture_rect(_tex("frame_left"), Rect2(fo + Vector2(-16, 152) * fz, Vector2(88, 1128) * fz), false)
	draw_texture_rect(_tex("frame_right"), Rect2(fo + Vector2(648, 152) * fz, Vector2(88, 1128) * fz), false)
	draw_texture_rect(_tex("skyline"), Rect2(fo + Vector2(0, 300) * fz, Vector2(2048, 420) * fz * 0.35), false)

func _draw_paddle(pos: Vector2, width: float, scale: float) -> void:
	var tex := _tex("paddle")
	var ts := Vector2(tex.get_size())
	var s := ts.x / 88.0  # пикселей текстуры на логический пиксель
	var cap := 34.0
	var cap_w := minf(cap * scale, width * 0.5 + 12 * scale)
	var h := 44.0 * scale
	var mid_w := maxf(0.0, width + 24 * scale - cap_w * 2)
	draw_texture_rect_region(tex, Rect2(pos, Vector2(cap_w, h)), Rect2(0, 0, cap * s, ts.y))
	draw_texture_rect_region(tex, Rect2(pos + Vector2(cap_w, 0), Vector2(mid_w, h)), Rect2(cap * s, 0, 20 * s, ts.y))
	draw_texture_rect_region(tex, Rect2(pos + Vector2(cap_w + mid_w, 0), Vector2(cap_w, h)), Rect2(54 * s, 0, cap * s, ts.y))


