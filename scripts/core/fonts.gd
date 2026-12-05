class_name Fonts
extends RefCounted
## Шрифт игры — Exo 2 (SIL Open Font License, см. assets/fonts/Exo2-OFL.txt).
## Файл вариативный: одна гарнитура, любая толщина от 100 до 900.
## Шрифт по умолчанию для интерфейса задан в project.godot (gui/theme/custom_font).

const BASE := preload("res://assets/fonts/Exo2.ttf")

const REGULAR := 400
const MEDIUM := 500
const SEMIBOLD := 600
const BOLD := 700
const BLACK := 900

static var _cache := {}


## Шрифт заданной толщины (кэшируется).
static func weight(w: int) -> Font:
	if not _cache.has(w):
		var fv := FontVariation.new()
		fv.base_font = BASE
		var ts := TextServerManager.get_primary_interface()
		fv.variation_opentype = {ts.name_to_tag("wght"): w}
		_cache[w] = fv
	return _cache[w]


## Шрифт с разрядкой букв (для заголовков панелей).
static func spaced(w: int, spacing: int) -> Font:
	var key := "%d/%d" % [w, spacing]
	if not _cache.has(key):
		var fv := FontVariation.new()
		fv.base_font = BASE
		var ts := TextServerManager.get_primary_interface()
		fv.variation_opentype = {ts.name_to_tag("wght"): w}
		fv.spacing_glyph = spacing
		_cache[key] = fv
	return _cache[key]
