class_name Hud
extends Node2D
## Интерфейс поверх поля (docs/GDD.md, раздел 1 и 9):
##   широкий экран (ПК) — боковые панели: слева счёт, рекорд, уровень, прогресс, комбо, скорость, время;
##                        справа жизни, активные эффекты с таймерами, подсказка управления;
##   узкий экран (телефон) — полоса сверху поля (счёт, уровень, жизни) и значки эффектов под планкой.
## Плюс карточки поверх поля: начало уровня, потеря жизни, пауза, итоги уровня, конец игры.
## Всё рисуется в _draw (текст — draw_string), узел лежит в координатах окна.

const C := preload("res://scripts/core/game_config.gd")
const TEX_LIFE := preload("res://assets/sprites/life.png")

const PANEL_W_MIN := 300.0
const PANEL_W_MAX := 380.0
const PANEL_GAP := 36.0
const PAD := 26.0
## Значки эффектов под планкой (узкий экран), в координатах поля.
const CHIP_Y := 1257.0
const CHIP_SIZE := Vector2(46, 26)

enum Card { NONE, INTRO, RETRY, PAUSE, SUMMARY, GAME_OVER, CAMPAIGN_DONE }

var sim: Simulation
var level_number := 1
var level_count := 1
var level_name := ""
## Рекорд режима на начало партии (чтобы заметить новый рекорд).
var best_score := 0
## Топ-5 таблицы лидеров режима (широкая раскладка, низ левой панели).
var top_scores: Array = []
## Боковые панели (true) или полоса сверху поля (false).
var wide := false
var field_origin := Vector2.ZERO

var _left := Rect2()
var _right := Rect2()
var _time := 0.0
var _shown_score := 0.0
var _score_pulse := 0.0
var _life_lost_flash := 0.0
var _life_gain_flash := 0.0

var _card := Card.NONE
var _card_t := 0.0
var _card_data := {}
## Исчезающая карточка (плавный уход после запуска шарика).
var _fading_card := Card.NONE
var _fade := 0.0


func layout(vp: Vector2, origin: Vector2) -> void:
	field_origin = origin
	var side := (vp.x - C.FIELD_SIZE.x) * 0.5
	wide = side >= PANEL_W_MIN + PANEL_GAP * 1.5
	var w := clampf(side - PANEL_GAP * 1.5, PANEL_W_MIN, PANEL_W_MAX)
	var top := origin.y + 64.0
	var h := C.FIELD_SIZE.y - 64.0 - 40.0
	_left = Rect2(origin.x - PANEL_GAP - w, top, w, h)
	_right = Rect2(origin.x + C.FIELD_SIZE.x + PANEL_GAP, top, w, h)
	queue_redraw()


func reset_level() -> void:
	_shown_score = sim.score if sim else 0
	_life_lost_flash = 0.0
	_life_gain_flash = 0.0


## Показать карточку. NONE — убрать текущую (плавно).
func set_card(card: Card, data := {}) -> void:
	if card == _card:
		_card_data = data
		return
	if card == Card.NONE or _card != Card.NONE:
		_fading_card = _card
		_fade = 0.25
	_card = card
	_card_t = 0.0
	_card_data = data


func get_card() -> Card:
	return _card


## Сколько секунд показана текущая карточка.
func card_time() -> float:
	return _card_t


func handle_event(e: Dictionary) -> void:
	match e["type"]:
		Simulation.Ev.BRICK_DESTROYED:
			if e.get("points", 0) >= 50:
				_score_pulse = 1.0
		Simulation.Ev.BONUS:
			_score_pulse = 1.0
			if e["kind"] == Bonus.Kind.LIFE:
				_life_gain_flash = 1.0
		Simulation.Ev.LIFE_LOST:
			_life_lost_flash = 1.0
		Simulation.Ev.SECOND_CHANCE:
			_life_gain_flash = 1.0


func _process(delta: float) -> void:
	_time += delta
	_card_t += delta
	_fade = maxf(0.0, _fade - delta)
	_score_pulse = maxf(0.0, _score_pulse - delta * 3.0)
	_life_lost_flash = maxf(0.0, _life_lost_flash - delta * 1.2)
	_life_gain_flash = maxf(0.0, _life_gain_flash - delta * 1.5)
	if sim:
		var diff := sim.score - _shown_score
		var step := maxf(absf(diff) * 8.0, 300.0) * delta
		_shown_score = move_toward(_shown_score, sim.score, step)
	queue_redraw()


func _draw() -> void:
	if sim == null:
		return
	if wide:
		_draw_left_panel()
		_draw_right_panel()
	else:
		_draw_strip()
		_draw_chips()
	if _fade > 0.0 and _fading_card != Card.NONE:
		_draw_card(_fading_card, _fade / 0.25, 10.0)
	if _card != Card.NONE:
		_draw_card(_card, clampf(_card_t / 0.2, 0.0, 1.0), _card_t)


# --- Текст и рамки --------------------------------------------------------

func _text(pos: Vector2, s: String, size: int, col: Color, weight := Fonts.MEDIUM,
		align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, spacing := 0) -> void:
	var f := Fonts.spaced(weight, spacing) if spacing > 0 else Fonts.weight(weight)
	draw_string_outline(f, pos, s, align, width, size, 5, Color(C.COLOR_BG, 0.9 * col.a))
	draw_string(f, pos, s, align, width, size, col)


## Заголовок раздела панели: мелкие буквы вразрядку.
func _header(pos: Vector2, s: String, alpha := 1.0) -> void:
	_text(pos, s, 17, Color(C.COLOR_CHROME, 0.85 * alpha), Fonts.SEMIBOLD, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 3)


## Размер шрифта, при котором строка влезает в ширину.
func _fit_size(s: String, size: int, width: float, weight := Fonts.MEDIUM) -> int:
	var f := Fonts.weight(weight)
	while size > 12 and f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
		size -= 1
	return size


## Неоновая рамка панели: тёмная подложка, тонкий контур, яркие уголки.
func _frame(r: Rect2, accent: Color, alpha := 1.0) -> void:
	draw_rect(r, Color(C.COLOR_BG, 0.82 * alpha))
	draw_rect(r.grow(3.0), Color(accent, 0.05 * alpha), false, 6.0)
	draw_rect(r, Color(accent, 0.28 * alpha), false, 1.5)
	draw_rect(Rect2(r.position + Vector2(18, 0), Vector2(r.size.x - 36, 2)), Color(accent, 0.55 * alpha))
	var L := 22.0
	var col := Color(accent, 0.95 * alpha)
	for corner in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
		var sx := 1.0 if corner.x == r.position.x else -1.0
		var sy := 1.0 if corner.y == r.position.y else -1.0
		draw_line(corner, corner + Vector2(L * sx, 0), col, 3.0)
		draw_line(corner, corner + Vector2(0, L * sy), col, 3.0)


func _divider(x: float, y: float, w: float) -> void:
	draw_line(Vector2(x, y), Vector2(x + w, y), Color(C.COLOR_CYAN, 0.15), 1.0)


func _bar(r: Rect2, frac: float, col: Color) -> void:
	draw_rect(r, Color(1, 1, 1, 0.07))
	if frac > 0.0:
		var fill := Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), r.size.y))
		draw_rect(fill.grow(2.0), Color(col, 0.15))
		draw_rect(fill, col)


static func format_time(t: float) -> String:
	var s := int(t)
	return "%d:%02d" % [s / 60, s % 60]


# --- Широкий экран: левая панель -----------------------------------------

func _draw_left_panel() -> void:
	var r := _left
	_frame(r, C.COLOR_CYAN)
	var x := r.position.x + PAD
	var w := r.size.x - PAD * 2.0
	var y := r.position.y + 48.0

	_header(Vector2(x, y), "СЧЁТ")
	y += 58.0
	var score_col := C.COLOR_YELLOW.lerp(Color.WHITE, 0.6 * _score_pulse)
	_text(Vector2(x, y), "%07d" % int(_shown_score), 54, score_col, Fonts.BOLD)

	y += 44.0
	_header(Vector2(x, y), "РЕКОРД")
	var new_record := best_score > 0 and sim.score > best_score
	if new_record:
		var a := 0.6 + 0.4 * sin(_time * 6.0)
		_text(Vector2(x, y), "НОВЫЙ!", 17, Color(C.COLOR_MAGENTA, a), Fonts.BOLD, HORIZONTAL_ALIGNMENT_RIGHT, w, 2)
	y += 36.0
	_text(Vector2(x, y), "%07d" % maxi(best_score, sim.score), 30, Color(C.COLOR_GOLD, 0.85), Fonts.SEMIBOLD)

	y += 30.0
	_divider(x, y, w)
	y += 42.0
	_header(Vector2(x, y), "УРОВЕНЬ")
	y += 48.0
	_text(Vector2(x, y), "%d" % level_number, 44, C.COLOR_CYAN, Fonts.BOLD)
	var num_w := Fonts.weight(Fonts.BOLD).get_string_size("%d" % level_number, HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
	_text(Vector2(x + num_w + 8, y), "/ %s" % ("∞" if level_count <= 0 else str(level_count)), 24, Color(C.COLOR_CYAN, 0.6), Fonts.MEDIUM)
	y += 34.0
	_text(Vector2(x, y), level_name, _fit_size(level_name, 22, w), Color(1, 1, 1, 0.9), Fonts.MEDIUM)

	y += 44.0
	var total := maxi(sim.total_bricks, 1)
	var left := sim.remaining_bricks()
	_header(Vector2(x, y), "КИРПИЧИ")
	_text(Vector2(x, y), "%d / %d" % [total - left, total], 18, Color(1, 1, 1, 0.8), Fonts.MEDIUM, HORIZONTAL_ALIGNMENT_RIGHT, w)
	y += 14.0
	_bar(Rect2(x, y, w, 8), float(total - left) / total, C.COLOR_CYAN)

	y += 34.0
	_divider(x, y, w)
	y += 42.0
	var mult := sim.combo_multiplier()
	_header(Vector2(x, y), "КОМБО")
	var combo_col := C.COLOR_YELLOW if mult >= 1.3 else Color(1, 1, 1, 0.55)
	_text(Vector2(x, y), "×%.1f" % mult, 22, combo_col, Fonts.BOLD, HORIZONTAL_ALIGNMENT_RIGHT, w)
	y += 14.0
	_bar(Rect2(x, y, w, 6), (mult - 1.0) / (Simulation.COMBO_MAX_MULT - 1.0), C.COLOR_YELLOW)

	y += 42.0
	var speed := sim.current_speed() / C.BALL_BASE_SPEED * 100.0
	var speed_col := Color(1, 1, 1, 0.8)
	if sim.is_active(Bonus.Kind.SLOW):
		speed_col = Color(0.45, 0.75, 1.0)
	elif sim.is_active(Bonus.Kind.FAST):
		speed_col = Color(1.0, 0.4, 0.3)
	_header(Vector2(x, y), "СКОРОСТЬ")
	_text(Vector2(x, y), "%d %%" % roundi(speed), 20, speed_col, Fonts.SEMIBOLD, HORIZONTAL_ALIGNMENT_RIGHT, w)

	y += 42.0
	_header(Vector2(x, y), "ВРЕМЯ")
	_text(Vector2(x, y), format_time(sim.time), 20, Color(1, 1, 1, 0.8), Fonts.SEMIBOLD, HORIZONTAL_ALIGNMENT_RIGHT, w)

	# Бесконечный режим: кредиты для магазина (заработанные очки минус траты).
	if GameState.mode == GameState.Mode.ENDLESS:
		y += 42.0
		_header(Vector2(x, y), "КРЕДИТЫ")
		_text(Vector2(x, y), "%d" % GameState.endless_credits(int(_shown_score)), 20, C.COLOR_YELLOW, Fonts.BOLD, HORIZONTAL_ALIGNMENT_RIGHT, w)

	# Лучшие результаты режима — внизу панели.
	if top_scores.is_empty():
		return
	var ty := r.end.y - top_scores.size() * 30.0 - 30.0
	_divider(x, ty - 34.0, w)
	_header(Vector2(x, ty), "ЛУЧШИЕ")
	for i in top_scores.size():
		var row: Dictionary = top_scores[i]
		var beaten := sim.score > int(row["score"])
		var col := Color(1, 1, 1, 0.35) if beaten else (Color(C.COLOR_GOLD, 0.9) if i == 0 else Color(1, 1, 1, 0.75))
		var ry := ty + 30.0 + i * 30.0
		_text(Vector2(x, ry), "%d. %s" % [i + 1, row["name"]], 18, col, Fonts.MEDIUM)
		_text(Vector2(x, ry), "%07d" % int(row["score"]), 18, col, Fonts.SEMIBOLD, HORIZONTAL_ALIGNMENT_RIGHT, w)


# --- Широкий экран: правая панель ----------------------------------------

func _draw_right_panel() -> void:
	var r := _right
	_frame(r, C.COLOR_MAGENTA)
	var x := r.position.x + PAD
	var w := r.size.x - PAD * 2.0
	var y := r.position.y + 48.0

	_header(Vector2(x, y), "ЖИЗНИ")
	_text(Vector2(x, y), "%d" % sim.lives, 20, C.COLOR_LIME, Fonts.BOLD, HORIZONTAL_ALIGNMENT_RIGHT, w)
	y += 18.0
	var size := 34.0
	var per_row := maxi(1, int((w + 6.0) / (size + 6.0)))
	var count := mini(sim.lives, C.MAX_LIVES)
	for i in count:
		var p := Vector2(x + (i % per_row) * (size + 6.0), y + (i / per_row) * (size + 6.0))
		var s := size
		if i == count - 1 and _life_gain_flash > 0.0:
			s *= 1.0 + 0.5 * _life_gain_flash
		draw_texture_rect(TEX_LIFE, Rect2(p + Vector2(size, size) * 0.5 - Vector2(s, s) * 0.5, Vector2(s, s)), false)
	if _life_lost_flash > 0.0 and count < C.MAX_LIVES:
		# Только что потерянная жизнь: красный «призрак» значка разлетается и гаснет.
		var i := count
		var p := Vector2(x + (i % per_row) * (size + 6.0), y + (i / per_row) * (size + 6.0)) + Vector2(size, size) * 0.5
		var s := size * (1.0 + 0.8 * (1.0 - _life_lost_flash))
		draw_texture_rect(TEX_LIFE, Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(1.0, 0.2, 0.35, _life_lost_flash))
	var rows := ceili(maxf(count, 1) / float(per_row))
	y += rows * (size + 6.0) + 16.0

	_divider(x, y, w)
	y += 42.0
	_header(Vector2(x, y), "ЭФФЕКТЫ")
	y += 16.0
	var shown := 0
	# Временные эффекты — с полоской и секундами.
	for kind in Bonus.POSITIVE + Bonus.NEGATIVE:
		if sim.effects.has(kind):
			var left: float = sim.effects[kind]
			_effect_row(Vector2(x, y), w, kind, Bonus.NAMES[kind], left, Bonus.DURATION[kind])
			y += 54.0
			shown += 1
	# Постоянные (до потери жизни или до срабатывания) — без таймера.
	var ratio := sim.paddle_width / C.PADDLE_BASE_WIDTH
	if absf(ratio - 1.0) > 0.01:
		var k := Bonus.Kind.EXPAND if ratio > 1.0 else Bonus.Kind.SHRINK
		_effect_row(Vector2(x, y), w, k, "Планка ×%.2f" % ratio, -1.0, 1.0)
		y += 54.0
		shown += 1
	if sim.ball_size != 1:
		var k := Bonus.Kind.BIG if sim.ball_size == 2 else Bonus.Kind.SMALL
		_effect_row(Vector2(x, y), w, k, Bonus.NAMES[k], -1.0, 1.0)
		y += 54.0
		shown += 1
	if sim.pierce:
		_effect_row(Vector2(x, y), w, Bonus.Kind.PIERCE, Bonus.NAMES[Bonus.Kind.PIERCE], -1.0, 1.0)
		y += 54.0
		shown += 1
	if sim.net:
		_effect_row(Vector2(x, y), w, Bonus.Kind.NET, Bonus.NAMES[Bonus.Kind.NET], -1.0, 1.0)
		y += 54.0
		shown += 1
	if sim.balls.size() > 1:
		_effect_row(Vector2(x, y), w, Bonus.Kind.MULTI, "Шариков: %d" % sim.balls.size(), -1.0, 1.0)
		y += 54.0
		shown += 1
	if shown == 0:
		_text(Vector2(x, y + 22.0), "нет", 18, Color(1, 1, 1, 0.3), Fonts.MEDIUM)

	# Подсказка управления — внизу панели.
	var hints := ["Мышь, ← →  — планка", "ЛКМ, Пробел  — запуск", "Esc, P  — пауза", "M  — музыка", "F11  — полный экран"]
	var hy := r.end.y - hints.size() * 26.0 - 30.0

	# Бесконечный режим: купленные улучшения — над подсказкой управления.
	if GameState.mode == GameState.Mode.ENDLESS:
		var owned: Array = []
		for it in Upgrades.CATALOG:
			var lv := Upgrades.level_of(GameState.endless_upgrades, it["id"])
			if lv > 0 and not it.get("repeat", false):
				owned.append([it["name"], lv, Upgrades.max_level(it["id"])])
		if not owned.is_empty():
			var uy := hy - 60.0 - owned.size() * 24.0
			_divider(x, uy - 34.0, w)
			_header(Vector2(x, uy), "УЛУЧШЕНИЯ")
			for i in owned.size():
				var o: Array = owned[i]
				var ry := uy + 26.0 + i * 24.0
				_text(Vector2(x, ry), o[0], 16, Color(BonusIcons.POSITIVE_COLOR.lerp(Color.WHITE, 0.4), 0.9), Fonts.MEDIUM)
				if o[2] > 1:
					_text(Vector2(x, ry), "●".repeat(o[1]) + "○".repeat(o[2] - o[1]), 14, Color(BonusIcons.POSITIVE_COLOR, 0.9), Fonts.MEDIUM, HORIZONTAL_ALIGNMENT_RIGHT, w)
	_divider(x, hy - 34.0, w)
	_header(Vector2(x, hy), "УПРАВЛЕНИЕ", 0.8)
	for i in hints.size():
		_text(Vector2(x, hy + 28.0 + i * 26.0), hints[i], 16, Color(C.COLOR_CHROME, 0.65), Fonts.REGULAR)


## Строка эффекта: значок-капсула, название, полоска и секунды (left < 0 — без таймера).
func _effect_row(p: Vector2, w: float, kind: Bonus.Kind, title: String, left: float, duration: float) -> void:
	var col := BonusIcons.color_of(kind)
	var alpha := 1.0
	if left >= 0.0 and left < 2.0:
		alpha = 0.45 + 0.55 * absf(sin(_time * 10.0))
	var chip := Rect2(p + Vector2(0, 4), Vector2(48, 32))
	draw_rect(chip, Color(col, 0.12 * alpha))
	draw_rect(chip, Color(col, 0.8 * alpha), false, 1.5)
	BonusIcons.draw(self, kind, chip.get_center(), 9.0, Color(1, 1, 1, alpha), 2.0, Fonts.weight(Fonts.BOLD))
	var tx := p.x + 62.0
	var tw := w - 62.0
	_text(Vector2(tx, p.y + 18.0), title, _fit_size(title, 19, tw - 44.0), Color(col.lerp(Color.WHITE, 0.5), alpha), Fonts.SEMIBOLD)
	if left >= 0.0:
		_text(Vector2(tx, p.y + 18.0), "%d с" % ceili(left), 16, Color(1, 1, 1, 0.7 * alpha), Fonts.MEDIUM, HORIZONTAL_ALIGNMENT_RIGHT, tw)
		_bar(Rect2(tx, p.y + 28.0, tw, 4), left / duration, Color(col, alpha))


# --- Узкий экран ----------------------------------------------------------

func _draw_strip() -> void:
	var o := field_origin
	var score_col := C.COLOR_YELLOW.lerp(Color.WHITE, 0.6 * _score_pulse)
	_text(o + Vector2(C.WALL, 50), "%07d" % int(_shown_score), 36, score_col, Fonts.BOLD)
	var title := "УР. %d · %s" % [level_number, level_name]
	_text(o + Vector2(250, 44), title, _fit_size(title, 20, 250.0), C.COLOR_CHROME, Fonts.MEDIUM, HORIZONTAL_ALIGNMENT_CENTER, 250.0)
	var count := mini(sim.lives, C.MAX_LIVES)
	for i in count:
		var center := o + Vector2(C.FIELD_SIZE.x - C.WALL - 14 - i * 26, 40)
		var s := 24.0
		if i == count - 1 and _life_gain_flash > 0.0:
			s *= 1.0 + 0.5 * _life_gain_flash
		draw_texture_rect(TEX_LIFE, Rect2(center - Vector2(s, s) * 0.5, Vector2(s, s)), false)
	if _life_lost_flash > 0.0 and count < C.MAX_LIVES:
		var center := o + Vector2(C.FIELD_SIZE.x - C.WALL - 14 - count * 26, 40)
		var s := 24.0 * (1.0 + 0.8 * (1.0 - _life_lost_flash))
		draw_texture_rect(TEX_LIFE, Rect2(center - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(1.0, 0.2, 0.35, _life_lost_flash))


## Значки активных временных эффектов под планкой (узкий экран).
func _draw_chips() -> void:
	var kinds: Array = []
	for k in Bonus.POSITIVE + Bonus.NEGATIVE:
		if sim.effects.has(k):
			kinds.append(k)
	if kinds.is_empty():
		return
	var gap := 6.0
	var total := kinds.size() * CHIP_SIZE.x + (kinds.size() - 1) * gap
	var x := field_origin.x + C.FIELD_SIZE.x * 0.5 - total * 0.5
	var font := Fonts.weight(Fonts.BOLD)
	for kind in kinds:
		var col := BonusIcons.color_of(kind)
		var left: float = sim.effects[kind]
		var frac := clampf(left / Bonus.DURATION[kind], 0.0, 1.0)
		var r := Rect2(Vector2(x, field_origin.y + CHIP_Y - CHIP_SIZE.y * 0.5), CHIP_SIZE)
		var alpha := 1.0 if left > 2.0 else 0.45 + 0.55 * absf(sin(_time * 10.0))
		draw_rect(r, Color(C.COLOR_BG, 0.85 * alpha))
		draw_rect(r, Color(col, 0.8 * alpha), false, 1.5)
		BonusIcons.draw(self, kind, r.get_center() - Vector2(0, 2), 7.0, Color(1, 1, 1, alpha), 1.8, font)
		draw_rect(Rect2(r.position + Vector2(3, r.size.y - 4), Vector2((r.size.x - 6) * frac, 2)), Color(col, alpha))
		x += CHIP_SIZE.x + gap


# --- Карточки поверх поля --------------------------------------------------

func _draw_card(card: Card, alpha: float, t: float) -> void:
	var o := field_origin
	var cx := o.x + C.FIELD_SIZE.x * 0.5
	var full_w := C.FIELD_SIZE.x
	match card:
		Card.INTRO, Card.RETRY:
			var a := alpha * clampf(t / 0.35, 0.0, 1.0)
			var y := o.y + 600.0
			if card == Card.INTRO:
				# Заголовок «влетает» с глитчем: цветные двойники сходятся к центру.
				var g := (1.0 - clampf(t / 0.35, 0.0, 1.0)) * 16.0
				var title := "УРОВЕНЬ %d" % level_number
				if g > 0.5:
					_text(Vector2(o.x - g, y), title, 60, Color(C.COLOR_MAGENTA, 0.6 * a), Fonts.BLACK, HORIZONTAL_ALIGNMENT_CENTER, full_w)
					_text(Vector2(o.x + g, y), title, 60, Color(C.COLOR_CYAN, 0.6 * a), Fonts.BLACK, HORIZONTAL_ALIGNMENT_CENTER, full_w)
				_text(Vector2(o.x, y), title, 60, Color(C.COLOR_CYAN, a), Fonts.BLACK, HORIZONTAL_ALIGNMENT_CENTER, full_w)
				_text(Vector2(o.x, y + 48.0), level_name, _fit_size(level_name, 30, full_w - 80.0), Color(1, 1, 1, 0.9 * a), Fonts.MEDIUM, HORIZONTAL_ALIGNMENT_CENTER, full_w)
				var lw := 260.0 * clampf(t / 0.5, 0.0, 1.0)
				draw_line(Vector2(cx - lw, y + 70.0), Vector2(cx + lw, y + 70.0), Color(C.COLOR_CYAN, 0.5 * a), 2.0)
			else:
				_text(Vector2(o.x, y), "ЖИЗНЬ ПОТЕРЯНА", 44, Color(C.COLOR_MAGENTA, a), Fonts.BLACK, HORIZONTAL_ALIGNMENT_CENTER, full_w)
				_text(Vector2(o.x, y + 46.0), "Осталось жизней: %d" % sim.lives, 26, Color(1, 1, 1, 0.85 * a), Fonts.MEDIUM, HORIZONTAL_ALIGNMENT_CENTER, full_w)
			if t > 0.5:
				var pa := alpha * (0.55 + 0.45 * sin(_time * 4.0))
				_text(Vector2(o.x, y + 150.0), "Клик / Пробел / тап — запуск", 26, Color(C.COLOR_CYAN, pa), Fonts.SEMIBOLD, HORIZONTAL_ALIGNMENT_CENTER, full_w)
		Card.PAUSE:
			draw_rect(Rect2(o + Vector2(C.WALL, 104), C.PLAY_RECT.size), Color(C.COLOR_BG, 0.6 * alpha))
			var r := Rect2(o + Vector2(160, 540), Vector2(400, 190))
			_frame(r, C.COLOR_CYAN, alpha)
			_text(Vector2(r.position.x, r.position.y + 90.0), "ПАУЗА", 54, Color(C.COLOR_CYAN, alpha), Fonts.BLACK, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
			_text(Vector2(r.position.x, r.position.y + 145.0), "Esc / P — продолжить", 24, Color(1, 1, 1, 0.8 * alpha), Fonts.MEDIUM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		Card.SUMMARY:
			_draw_summary(alpha, t)
		Card.GAME_OVER, Card.CAMPAIGN_DONE:
			_draw_final(card, alpha, t)


## Итоги уровня: строки появляются по очереди, числа «досчитываются».
func _draw_summary(alpha: float, t: float) -> void:
	var o := field_origin
	draw_rect(Rect2(o + Vector2(C.WALL, 104), C.PLAY_RECT.size), Color(C.COLOR_BG, 0.55 * alpha))
	var r := Rect2(o + Vector2(100, 400), Vector2(520, 470))
	_frame(r, C.COLOR_LIME, alpha)
	var x := r.position.x + 40.0
	var w := r.size.x - 80.0
	var title := "ВАРП!" if _card_data.get("warp", false) else "УРОВЕНЬ ПРОЙДЕН"
	_text(Vector2(r.position.x, r.position.y + 66.0), title, 40, Color(C.COLOR_LIME, alpha), Fonts.BLACK, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	var rows := [
		["Очки за уровень", "+%d", _card_data.get("level_points", 0)],
		["Бонус за прохождение", "+%d", _card_data.get("clear_bonus", 0)],
		["Жизни × %d" % _card_data.get("lives", 0), "+%d", _card_data.get("lives_bonus", 0)],
		["Лучшее комбо", "%d подряд", _card_data.get("best_combo", 0)],
		["Время", "", _card_data.get("time", 0.0)],
	]
	var y := r.position.y + 130.0
	for i in rows.size():
		var t0 := 0.35 + i * 0.22
		if t < t0:
			break
		var k := clampf((t - t0) / 0.35, 0.0, 1.0)
		var row: Array = rows[i]
		var value := ""
		if row[0] == "Время":
			value = format_time(row[2])
		else:
			value = row[1] % roundi(row[2] * k)
		_text(Vector2(x, y), row[0], 22, Color(C.COLOR_CHROME, alpha), Fonts.MEDIUM)
		_text(Vector2(x, y), value, 24, Color(1, 1, 1, alpha), Fonts.SEMIBOLD, HORIZONTAL_ALIGNMENT_RIGHT, w)
		y += 44.0
	var t_total := 0.35 + rows.size() * 0.22
	if t >= t_total:
		_divider(x, y - 14.0, w)
		_text(Vector2(x, y + 34.0), "СЧЁТ", 22, Color(C.COLOR_CHROME, alpha), Fonts.SEMIBOLD, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 3)
		_text(Vector2(x, y + 38.0), "%07d" % int(_shown_score), 42, Color(C.COLOR_YELLOW, alpha), Fonts.BOLD, HORIZONTAL_ALIGNMENT_RIGHT, w)
	if t >= t_total + 0.4:
		var pa := alpha * (0.55 + 0.45 * sin(_time * 4.0))
		_text(Vector2(r.position.x, r.end.y - 26.0), "Клик — дальше", 24, Color(C.COLOR_CYAN, pa), Fonts.SEMIBOLD, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


## Конец игры или прохождение кампании: счёт, уровень, рекорд.
func _draw_final(card: Card, alpha: float, t: float) -> void:
	var o := field_origin
	draw_rect(Rect2(o + Vector2(C.WALL, 104), C.PLAY_RECT.size), Color(C.COLOR_BG, 0.6 * alpha))
	var done := card == Card.CAMPAIGN_DONE
	var accent := C.COLOR_GOLD if done else C.COLOR_MAGENTA
	var r := Rect2(o + Vector2(100, 430), Vector2(520, 400))
	_frame(r, accent, alpha)
	var x := r.position.x + 40.0
	var w := r.size.x - 80.0
	var title := "ВСЕ УРОВНИ ПРОЙДЕНЫ!" if done else "ИГРА ОКОНЧЕНА"
	_text(Vector2(r.position.x, r.position.y + 66.0), title, _fit_size(title, 40, r.size.x - 40.0, Fonts.BLACK), Color(accent, alpha), Fonts.BLACK, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	var score: int = _card_data.get("score", 0)
	var k := clampf((t - 0.3) / 0.8, 0.0, 1.0)
	var y := r.position.y + 140.0
	_text(Vector2(x, y), "Счёт", 24, Color(C.COLOR_CHROME, alpha), Fonts.MEDIUM)
	_text(Vector2(x, y + 4.0), "%07d" % roundi(score * k), 40, Color(C.COLOR_YELLOW, alpha), Fonts.BOLD, HORIZONTAL_ALIGNMENT_RIGHT, w)
	y += 56.0
	_text(Vector2(x, y), "Уровень", 22, Color(C.COLOR_CHROME, alpha), Fonts.MEDIUM)
	_text(Vector2(x, y), "%d" % _card_data.get("level", 1), 24, Color(1, 1, 1, alpha), Fonts.SEMIBOLD, HORIZONTAL_ALIGNMENT_RIGHT, w)
	y += 44.0
	_text(Vector2(x, y), "Рекорд", 22, Color(C.COLOR_CHROME, alpha), Fonts.MEDIUM)
	_text(Vector2(x, y), "%07d" % _card_data.get("best", 0), 24, Color(C.COLOR_GOLD, alpha), Fonts.SEMIBOLD, HORIZONTAL_ALIGNMENT_RIGHT, w)
	if _card_data.get("new_record", false) and t > 1.1:
		y += 58.0
		var s := 1.0 + 0.06 * sin(_time * 6.0)
		_text(Vector2(r.position.x, y), "НОВЫЙ РЕКОРД!", int(34 * s), Color(C.COLOR_GOLD, alpha), Fonts.BLACK, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	if t > 1.4:
		var pa := alpha * (0.55 + 0.45 * sin(_time * 4.0))
		var prompt := "Клик — сыграть заново" if done else "Клик — заново"
		_text(Vector2(r.position.x, r.end.y - 26.0), prompt, 24, Color(C.COLOR_CYAN, pa), Fonts.SEMIBOLD, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
