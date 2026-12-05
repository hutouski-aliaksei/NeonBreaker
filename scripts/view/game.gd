extends Node2D
## Игровая сцена: связывает симуляцию, ввод и отрисовку.
## Вся логика — в Simulation; здесь только ввод, отображение состояния и простые эффекты.
##
## Флаги запуска (после «--»):
##   --autoplay          планкой управляет бот (демо);
##   --level=<путь>      играть один уровень из файла (res://, user:// или путь на диске).

const C := preload("res://scripts/core/game_config.gd")
const Background := preload("res://scripts/view/neon_background.gd")

## Запасной уровень, если файл уровня не загрузился (чтобы игра не падала).
const FALLBACK_GRID := ["............", "111111111111", "111111111111"]
const TRAIL_LENGTH := 8
const MAX_PARTICLES := 400

var _sim: Simulation
var _paused := false
## Демо-режим (флаг запуска --autoplay): планкой управляет бот.
var _autopilot: Autopilot = null
## Пути уровней текущего прохождения (кампания или один файл из --level).
var _level_paths := PackedStringArray()
var _campaign_done := false
var _row_colors: Array = C.PALETTES["neon"]

var _field: Node2D
var _field_origin := Vector2.ZERO
var _score_label: Label
var _combo_label: Label
var _level_label: Label
var _overlay: Label
var _notice: Label

# Эффекты (только отображение).
var _particles: Array[Dictionary] = []
var _flashes := {}  # SimBrick -> оставшееся время вспышки
var _trails := {}   # SimBall -> Array[Vector2]
var _paddle_flash := 0.0
var _shake := 0.0
var _time := 0.0
var _notice_time := 0.0


func _ready() -> void:
	add_child(Background.new())

	_field = Node2D.new()
	_field.name = "Field"
	add_child(_field)
	_field.draw.connect(_draw_field)

	_score_label = _make_label(Vector2(C.WALL, 16), 34, C.COLOR_YELLOW)
	_level_label = _make_label(Vector2(0, 26), 20, C.COLOR_CHROME, HORIZONTAL_ALIGNMENT_CENTER)
	_combo_label = _make_label(Vector2(0, 640), 30, C.COLOR_YELLOW, HORIZONTAL_ALIGNMENT_CENTER)
	_overlay = _make_label(Vector2(0, 760), 30, C.COLOR_CYAN, HORIZONTAL_ALIGNMENT_CENTER)
	_notice = _make_label(Vector2(C.WALL, 1200), 18, C.COLOR_ORANGE, HORIZONTAL_ALIGNMENT_CENTER)
	_notice.size = Vector2(C.PLAY_RECT.size.x, 0)
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_parse_args()

	InputRouter.launch_requested.connect(_on_launch)
	InputRouter.pause_requested.connect(_on_pause)
	Settings.notice_requested.connect(_on_notice)
	get_viewport().size_changed.connect(_layout)
	_layout()

	_start_game()


# --- Ход игры ------------------------------------------------------------

func _parse_args() -> void:
	var custom_level := ""
	for arg in OS.get_cmdline_user_args():
		if arg == "--autoplay":
			_autopilot = Autopilot.new(randi())
		elif arg.begins_with("--level="):
			custom_level = arg.trim_prefix("--level=")
	if custom_level != "":
		_level_paths = PackedStringArray([custom_level])
		GameState.mode = GameState.Mode.CUSTOM
	else:
		var errors: Array[String] = []
		_level_paths = LevelLoader.campaign_paths(errors)
		for e in errors:
			push_error(e)
		GameState.mode = GameState.Mode.CAMPAIGN


func _start_game() -> void:
	GameState.new_game(GameState.mode, 0)
	_campaign_done = false
	_start_level(GameState.lives, 0)


func _start_level(lives: int, score: int) -> void:
	var level := _load_level(GameState.level_index)
	_row_colors = C.PALETTES.get(level.palette, C.PALETTES["neon"])
	_sim = Simulation.new(level, randi(), lives, score)
	_particles.clear()
	_flashes.clear()
	_trails.clear()
	_level_label.text = "УРОВЕНЬ %d · %s" % [GameState.level_index + 1, level.name]
	_sync_state()


## Загружает уровень по номеру; при ошибке — запасной уровень и сообщение.
func _load_level(index: int) -> LevelData:
	var path := "(нет уровней)"
	var errors: Array = ["список уровней пуст"]
	if index < _level_paths.size():
		path = _level_paths[index]
		var result := LevelLoader.load_file(path)
		if result["level"] != null:
			return result["level"]
		errors = result["errors"]
	var msg := "Уровень %s не загрузился: %s" % [path.get_file(), "; ".join(PackedStringArray(errors))]
	push_error(msg)
	_on_notice(msg, 8.0)
	return LevelData.from_grid(PackedStringArray(FALLBACK_GRID), "Запасной уровень")


func _physics_process(delta: float) -> void:
	if _paused:
		return
	if _autopilot and _sim.state == Simulation.State.READY:
		_sim.launch()
	_sim.step(delta, _autopilot.target_x(_sim) if _autopilot else _paddle_target(delta))
	var events := _sim.pop_events()
	if _autopilot:
		_autopilot.observe(events)
	for e in events:
		_on_sim_event(e)
	_sync_state()


func _paddle_target(delta: float) -> float:
	var x := _sim.paddle_x
	if InputRouter.source == InputRouter.Source.MOUSE:
		x = InputRouter.pointer_position.x - _field_origin.x
	x += InputRouter.get_axis() * C.PADDLE_KEY_SPEED * delta
	x += InputRouter.consume_drag() * Settings.touch_sensitivity
	return x


func _on_launch() -> void:
	if _paused:
		return
	match _sim.state:
		Simulation.State.READY:
			_sim.launch()
		Simulation.State.LEVEL_CLEARED:
			if _campaign_done:
				_start_game()
			elif GameState.level_index + 1 >= _level_paths.size():
				_campaign_done = true
			else:
				GameState.level_index += 1
				_start_level(_sim.lives, _sim.score)
		Simulation.State.GAME_OVER:
			_start_game()


func _on_pause() -> void:
	if _sim.state == Simulation.State.READY or _sim.state == Simulation.State.PLAYING:
		_paused = not _paused


func _on_notice(text: String, duration := 3.0) -> void:
	_notice.text = text
	_notice_time = duration


func _sync_state() -> void:
	if GameState.score != _sim.score:
		GameState.score = _sim.score
	if GameState.lives != _sim.lives:
		GameState.lives = _sim.lives


func _on_sim_event(e: Dictionary) -> void:
	match e["type"]:
		Simulation.Ev.BRICK_HIT, Simulation.Ev.METAL_HIT:
			_flashes[e["brick"]] = 0.15
		Simulation.Ev.BRICK_DESTROYED:
			var brick: SimBrick = e["brick"]
			_flashes.erase(brick)
			_spawn_burst(e["pos"], _brick_color(brick), 14)
		Simulation.Ev.PADDLE:
			_paddle_flash = 0.2
		Simulation.Ev.LIFE_LOST:
			_shake = 14.0
			_trails.clear()
		Simulation.Ev.LEVEL_CLEARED:
			_shake = 6.0


# --- Кадр ----------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	_paddle_flash = maxf(0.0, _paddle_flash - delta)
	_shake = maxf(0.0, _shake - delta * 40.0)
	_notice_time = maxf(0.0, _notice_time - delta)
	_notice.visible = _notice_time > 0.0

	for brick in _flashes.keys():
		_flashes[brick] -= delta
		if _flashes[brick] <= 0.0:
			_flashes.erase(brick)

	if not _paused:
		_update_particles(delta)
		_update_trails()

	var shake := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake if _shake > 0.0 else Vector2.ZERO
	_field.position = _field_origin + shake

	_update_labels()
	_update_mouse_mode()
	_field.queue_redraw()


func _update_labels() -> void:
	_score_label.text = "%07d" % _sim.score
	var mult := _sim.combo_multiplier()
	_combo_label.visible = _sim.combo >= 3 and not _paused
	_combo_label.text = "КОМБО ×%.1f" % mult

	var text := ""
	if _paused:
		text = "ПАУЗА\n\nEsc / P — продолжить"
	else:
		match _sim.state:
			Simulation.State.READY:
				text = "Клик / Пробел / тап — запуск"
			Simulation.State.LEVEL_CLEARED:
				if _campaign_done:
					text = "ВСЕ УРОВНИ ПРОЙДЕНЫ!\n\nСчёт: %d\n\nКлик — сыграть заново" % _sim.score
				else:
					text = "УРОВЕНЬ ПРОЙДЕН\n\nСчёт: %d\n\nКлик — дальше" % _sim.score
			Simulation.State.GAME_OVER:
				text = "ИГРА ОКОНЧЕНА\n\nСчёт: %d\n\nКлик — заново" % _sim.score
	_overlay.text = text
	_overlay.modulate.a = 0.6 + 0.4 * sin(_time * 4.0) if _sim.state == Simulation.State.READY else 1.0


func _update_mouse_mode() -> void:
	var playing := not _paused and (_sim.state == Simulation.State.PLAYING or _sim.state == Simulation.State.READY)
	var want := Input.MOUSE_MODE_HIDDEN if playing and InputRouter.source == InputRouter.Source.MOUSE else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != want:
		Input.mouse_mode = want


func _layout() -> void:
	var vp := get_viewport_rect().size
	_field_origin = ((vp - C.FIELD_SIZE) * 0.5).floor()
	_field.position = _field_origin


func _make_label(pos: Vector2, font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.position = pos
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(C.COLOR_BG, 0.9))
	label.add_theme_constant_override("outline_size", 6)
	label.horizontal_alignment = align
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		label.size = Vector2(C.FIELD_SIZE.x, 0)
	_field.add_child(label)
	return label


# --- Эффекты -------------------------------------------------------------

func _spawn_burst(pos: Vector2, color: Color, count: int) -> void:
	for i in count:
		if _particles.size() >= MAX_PARTICLES:
			_particles.pop_front()
		var v := Vector2.from_angle(randf() * TAU) * randf_range(60.0, 260.0)
		_particles.append({"p": pos, "v": v, "c": color, "t": 0.0, "life": randf_range(0.35, 0.7)})


func _update_particles(delta: float) -> void:
	for i in range(_particles.size() - 1, -1, -1):
		var p: Dictionary = _particles[i]
		p["t"] += delta
		if p["t"] >= p["life"]:
			_particles.remove_at(i)
			continue
		p["v"] = p["v"] * (1.0 - 2.5 * delta) + Vector2(0, 300) * delta
		p["p"] += p["v"] * delta


func _update_trails() -> void:
	var alive := {}
	for ball in _sim.balls:
		alive[ball] = true
		var trail: Array = _trails.get(ball, [])
		if ball.stuck:
			trail.clear()
		else:
			trail.push_front(ball.pos)
			if trail.size() > TRAIL_LENGTH:
				trail.pop_back()
		_trails[ball] = trail
	for ball in _trails.keys():
		if not alive.has(ball):
			_trails.erase(ball)


# --- Отрисовка поля ------------------------------------------------------

func _draw_field() -> void:
	var f := _field
	f.draw_rect(Rect2(Vector2.ZERO, C.FIELD_SIZE), Color(C.COLOR_BG, 0.85))

	# Стены: слева, сверху, справа (снизу стены нет).
	var pr := C.PLAY_RECT
	var w := C.WALL * 0.5
	var tl := Vector2(pr.position.x - w, pr.position.y - w)
	var tr := Vector2(pr.end.x + w, pr.position.y - w)
	NeonDraw.line(f, Vector2(tl.x, C.FIELD_SIZE.y), tl, C.COLOR_CYAN, 4.0)
	NeonDraw.line(f, tl, tr, C.COLOR_CYAN, 4.0)
	NeonDraw.line(f, tr, Vector2(tr.x, C.FIELD_SIZE.y), C.COLOR_CYAN, 4.0)

	for brick in _sim.bricks:
		if brick.alive:
			_draw_brick(brick)

	# Планка.
	var paddle_color: Color = C.COLOR_CYAN.lerp(Color.WHITE, _paddle_flash * 3.0)
	NeonDraw.rect(f, _sim.paddle_rect(), paddle_color, 3.0, 0.35)

	# Следы и шарики.
	for ball in _sim.balls:
		var trail: Array = _trails.get(ball, [])
		for i in trail.size():
			var k := 1.0 - float(i + 1) / (TRAIL_LENGTH + 1)
			f.draw_circle(trail[i], ball.radius * (0.4 + 0.6 * k), Color(C.COLOR_MAGENTA, 0.35 * k))
		NeonDraw.circle(f, ball.pos, ball.radius, Color.WHITE)

	for p in _particles:
		var k: float = 1.0 - p["t"] / p["life"]
		var s := 3.0 + 3.0 * k
		f.draw_rect(Rect2(p["p"] - Vector2(s, s) * 0.5, Vector2(s, s)), Color(p["c"], k))

	# Жизни — справа в полосе HUD.
	var lives_shown := mini(_sim.lives, C.MAX_LIVES)
	for i in lives_shown:
		var center := Vector2(C.FIELD_SIZE.x - C.WALL - 12 - i * 28, 40)
		NeonDraw.circle(f, center, 8.0, C.COLOR_LIME)

	if _paused:
		f.draw_rect(Rect2(Vector2.ZERO, C.FIELD_SIZE), Color(C.COLOR_BG, 0.6))


func _draw_brick(brick: SimBrick) -> void:
	var r := brick.rect.grow(-3.0)
	var color := _brick_color(brick)
	var fill := 0.28
	match brick.type:
		SimBrick.Type.STRONG:
			fill = 0.15 + 0.15 * brick.hp
		SimBrick.Type.GOLD:
			fill = 0.35 + 0.15 * sin(_time * 5.0 + brick.col)
	var flash: float = _flashes.get(brick, 0.0)
	if flash > 0.0:
		color = color.lerp(Color.WHITE, 0.7)
		fill = 0.8
	NeonDraw.rect(_field, r, color, 2.0, fill)

	match brick.type:
		SimBrick.Type.STRONG:
			# Точки — сколько ударов осталось.
			for i in brick.hp:
				var x := r.get_center().x + (i - (brick.hp - 1) * 0.5) * 9.0
				_field.draw_rect(Rect2(x - 2.5, r.get_center().y - 2.5, 5, 5), Color.WHITE)
		SimBrick.Type.METAL:
			_field.draw_line(r.position + Vector2(6, r.size.y - 4), r.position + Vector2(18, 4), Color(Color.WHITE, 0.6), 2.0)
			_field.draw_line(r.position + Vector2(16, r.size.y - 4), r.position + Vector2(28, 4), Color(Color.WHITE, 0.35), 2.0)


func _brick_color(brick: SimBrick) -> Color:
	match brick.type:
		SimBrick.Type.STRONG:
			return C.COLOR_PURPLE.lerp(C.COLOR_MAGENTA, 0.25)
		SimBrick.Type.GOLD:
			return C.COLOR_GOLD
		SimBrick.Type.METAL:
			return C.COLOR_CHROME
	return _row_colors[brick.row % _row_colors.size()]
