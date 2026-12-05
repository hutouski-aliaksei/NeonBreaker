extends Node2D
## Превью кампании: миниатюры всех уровней (номер, название, скорость) сеткой 5 × 5.
## Запуск: godot --path . res://tools/campaign_sheet.tscn [-- --endless=ЗЕРНО]
## С --endless — первые 25 уровней бесконечного режима для этого зерна.

const C := preload("res://scripts/core/game_config.gd")
const COLS := 5
const SCALE := 0.5


func _ready() -> void:
	queue_redraw()


func _draw() -> void:
	var vp := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vp), C.COLOR_BG)
	var errors: Array[String] = []
	var paths := LevelLoader.campaign_paths(errors)
	var endless_seed := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--endless="):
			endless_seed = arg.trim_prefix("--endless=").to_int()
	if endless_seed >= 0:
		paths = PackedStringArray()
		for i in 25:
			paths.append("")
	var cell := C.BRICK_SIZE * SCALE
	var tw := cell.x * C.GRID_COLS
	var th := cell.y * 14
	var gap := Vector2(40, 54)
	var total_w := COLS * tw + (COLS - 1) * gap.x
	var origin := Vector2((vp.x - total_w) * 0.5, 40)
	var font := Fonts.weight(Fonts.SEMIBOLD)
	for i in paths.size():
		var level: LevelData = LevelGenerator.generate(i + 1, endless_seed) if endless_seed >= 0 else LevelLoader.load_file(paths[i])["level"]
		var p := origin + Vector2((i % COLS) * (tw + gap.x), (i / COLS) * (th + gap.y))
		draw_rect(Rect2(p - Vector2(6, 6), Vector2(tw + 12, th + 12)), Color(C.COLOR_CYAN, 0.25), false, 1.5)
		if level == null:
			draw_string(font, p + Vector2(0, 30), "%d. ОШИБКА" % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.RED)
			continue
		var pal: Array = C.PALETTES.get(level.palette, C.PALETTES["neon"])
		for r in level.grid.size():
			for c in C.GRID_COLS:
				var ch := level.grid[r][c]
				if ch != ".":
					EditorGrid.draw_brick(self, ch, Rect2(p + Vector2(c, r) * cell, cell), pal, r)
		var title := "%d. %s  ·  ×%.2f" % [i + 1, level.name, level.speed]
		draw_string(font, p + Vector2(0, th + 30), title, HORIZONTAL_ALIGNMENT_LEFT, tw, 20, Color(1, 1, 1, 0.85))
