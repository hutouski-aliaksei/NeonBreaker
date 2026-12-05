extends Node2D
## Игровая сцена: связывает симуляцию, ввод, отрисовку поля и надписи.
## Логика — в Simulation, отрисовка поля и эффекты — в FieldRenderer;
## здесь ход игры (уровни, пауза, рестарт), ввод и тексты.
##
## Флаги запуска (после «--»):
##   --autoplay          планкой управляет бот (демо);
##   --level=<путь>      играть один уровень из файла (res://, user:// или путь на диске);
##   --bonus-rain        режим разработчика: капсулы всех бонусов и штрафов падают по очереди
##                       (варп — последним); с --autoplay падают прямо на планку.

const C := preload("res://scripts/core/game_config.gd")
const Background := preload("res://scripts/view/neon_background.gd")
const FieldRenderer := preload("res://scripts/view/field_renderer.gd")
const Scanlines := preload("res://scripts/view/scanlines.gd")
const HudScript := preload("res://scripts/view/hud.gd")

## Запасной уровень, если файл уровня не загрузился (чтобы игра не падала).
const FALLBACK_GRID := ["............", "111111111111", "111111111111"]

var _sim: Simulation
var _paused := false
## Демо-режим (флаг запуска --autoplay): планкой управляет бот.
var _autopilot: Autopilot = null
## Пути уровней текущего прохождения (кампания или один файл из --level).
var _level_paths := PackedStringArray()
var _campaign_done := false
## Режим разработчика --bonus-rain: номер следующей капсулы и таймер.
var _bonus_rain := false
var _rain_index := 0
var _rain_timer := 0.0
const RAIN_PERIOD := 1.2

var _field: FieldRenderer
var _field_origin := Vector2.ZERO
var _hud: Hud
var _combo_label: Label
var _notice: Label
## Счёт на начало уровня (для итогов уровня) и прохождение через варп.
var _level_start_score := 0
var _warped := false

var _shake := 0.0
var _time := 0.0
var _notice_time := 0.0
var _combo_pulse := 0.0


func _ready() -> void:
	add_child(Background.new())

	_field = FieldRenderer.new()
	_field.name = "Field"
	add_child(_field)

	_combo_label = _make_label(Vector2(0, 470), 32, C.COLOR_YELLOW, HORIZONTAL_ALIGNMENT_CENTER, Fonts.BLACK)
	_notice = _make_label(Vector2(C.WALL, 1200), 18, C.COLOR_ORANGE, HORIZONTAL_ALIGNMENT_CENTER, Fonts.MEDIUM)
	_notice.size = Vector2(C.PLAY_RECT.size.x, 0)
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_hud = HudScript.new()
	_hud.name = "Hud"
	add_child(_hud)

	add_child(Scanlines.new())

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
		elif arg == "--bonus-rain":
			_bonus_rain = true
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
	_hud.best_score = GameState.best_score(GameState.mode)
	_start_level(GameState.lives, 0)


func _start_level(lives: int, score: int) -> void:
	var level := _load_level(GameState.level_index)
	_sim = Simulation.new(level, randi(), lives, score)
	_sim.level_number = GameState.level_index + 1
	_field.sim = _sim
	_field.row_colors = C.PALETTES.get(level.palette, C.PALETTES["neon"])
	_field.reset()
	_level_start_score = score
	_warped = false
	_hud.sim = _sim
	_hud.level_number = GameState.level_index + 1
	_hud.level_count = _level_paths.size()
	_hud.level_name = level.name
	_hud.reset_level()
	_hud.set_card(Hud.Card.INTRO)
	Audio.set_music_pitch(1.0)
	Audio.play_level_music(GameState.level_index + 1)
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
	# Бот жмёт «запуск» каждый кадр: запуск шарика и отпускание с липкой планки.
	if _autopilot:
		_sim.launch()
	if _bonus_rain:
		_update_bonus_rain(delta)
	_sim.step(delta, _autopilot.target_x(_sim) if _autopilot else _paddle_target(delta))
	var events := _sim.pop_events()
	if _autopilot:
		_autopilot.observe(events)
	for e in events:
		_on_sim_event(e)
	# Шарик запущен — карточка начала уровня / потери жизни уходит.
	if _sim.state == Simulation.State.PLAYING and _hud.get_card() in [Hud.Card.INTRO, Hud.Card.RETRY]:
		_hud.set_card(Hud.Card.NONE)
	_sync_state()


func _update_bonus_rain(delta: float) -> void:
	if _sim.state != Simulation.State.PLAYING:
		return
	_rain_timer += delta
	if _rain_timer < RAIN_PERIOD:
		return
	_rain_timer = 0.0
	var kinds: Array = Bonus.POSITIVE + Bonus.NEGATIVE
	kinds.erase(Bonus.Kind.WARP)
	kinds.append(Bonus.Kind.WARP)
	var kind: Bonus.Kind = kinds[_rain_index % kinds.size()]
	_rain_index += 1
	var x := _sim.paddle_x if _autopilot else randf_range(C.PLAY_RECT.position.x + 40, C.PLAY_RECT.end.x - 40)
	var y := C.PADDLE_Y - 60.0 if _autopilot else 520.0
	_sim.spawn_capsule(kind, Vector2(x, y))


func _paddle_target(delta: float) -> float:
	# Штраф «Инверсия»: курсор отражается относительно центра поля, сдвиги — меняют знак.
	var dir_sign := -1.0 if _sim.is_active(Bonus.Kind.INVERT) else 1.0
	var x := _sim.paddle_x
	if InputRouter.source == InputRouter.Source.MOUSE:
		x = InputRouter.pointer_position.x - _field_origin.x
		if dir_sign < 0.0:
			x = C.FIELD_SIZE.x - x
	x += dir_sign * InputRouter.get_axis() * C.PADDLE_KEY_SPEED * delta
	x += dir_sign * InputRouter.consume_drag() * Settings.touch_sensitivity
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
			elif _hud.get_card() == Hud.Card.SUMMARY and _hud.card_time() < 1.2:
				pass  # итоги ещё «досчитываются» — случайный клик их не пропускает
			elif GameState.level_index + 1 >= _level_paths.size():
				_campaign_done = true
				_hud.set_card(Hud.Card.CAMPAIGN_DONE, _final_data())
			else:
				GameState.level_index += 1
				_start_level(_sim.lives, _sim.score)
		Simulation.State.GAME_OVER:
			if _hud.card_time() > 1.0:
				_start_game()


func _on_pause() -> void:
	if _sim.state == Simulation.State.READY or _sim.state == Simulation.State.PLAYING:
		_paused = not _paused
		_field.paused = _paused
		Audio.set_paused(_paused)
		if _paused:
			_hud.set_card(Hud.Card.PAUSE)
		elif _sim.state == Simulation.State.READY:
			_hud.set_card(Hud.Card.INTRO)
		else:
			_hud.set_card(Hud.Card.NONE)


func _on_notice(text: String, duration := 3.0) -> void:
	_notice.text = text
	_notice_time = duration


func _sync_state() -> void:
	if GameState.score != _sim.score:
		GameState.score = _sim.score
	if GameState.lives != _sim.lives:
		GameState.lives = _sim.lives


func _on_sim_event(e: Dictionary) -> void:
	_field.handle_event(e)
	_hud.handle_event(e)
	_play_sound(e)
	match e["type"]:
		Simulation.Ev.BRICK_DESTROYED:
			_shake = maxf(_shake, 2.5)
			if _sim.combo >= 3:
				_combo_pulse = 1.0
		Simulation.Ev.EXPLOSION:
			_shake = maxf(_shake, 9.0)
		Simulation.Ev.DISCHARGE:
			_shake = maxf(_shake, 6.0)
		Simulation.Ev.BRICKS_DROPPED:
			if not e["blocked"]:
				_shake = maxf(_shake, 10.0)
		Simulation.Ev.WARP_EXIT:
			_shake = maxf(_shake, 6.0)
			_warped = true
		Simulation.Ev.LIFE_LOST:
			_shake = 16.0
			if _sim.state == Simulation.State.READY:
				_hud.set_card(Hud.Card.RETRY)
		Simulation.Ev.GAME_OVER:
			_hud.set_card(Hud.Card.GAME_OVER, _final_data())
		Simulation.Ev.LEVEL_CLEARED:
			_shake = 8.0
			var clear_bonus: int = e["clear_bonus"]
			var lives_bonus: int = e["lives_bonus"]
			_hud.set_card(Hud.Card.SUMMARY, {
				"level_points": _sim.score - _level_start_score - clear_bonus - lives_bonus,
				"clear_bonus": clear_bonus,
				"lives_bonus": lives_bonus,
				"lives": _sim.lives,
				"best_combo": _sim.best_combo,
				"time": _sim.time,
				"warp": _warped,
			})


## Звук события симуляции (docs/GDD.md, раздел 11).
func _play_sound(e: Dictionary) -> void:
	match e["type"]:
		Simulation.Ev.LAUNCH:
			Audio.play("launch", 1.0, -3.0)
		Simulation.Ev.WALL:
			Audio.play("wall", 1.0, -8.0, 0.05)
		Simulation.Ev.PADDLE:
			Audio.play("paddle", 1.0, -9.0, 0.04)
		Simulation.Ev.BRICK_HIT:
			Audio.play("brick_hit", 1.0, -3.0)
		Simulation.Ev.BRICK_DESTROYED:
			var brick: SimBrick = e["brick"]
			if brick.type == SimBrick.Type.GOLD:
				Audio.play("gold", 1.0, -2.0)
			elif brick.type == SimBrick.Type.METAL:
				Audio.play("metal", 0.8, 0.0)
			else:
				# Комбо поднимает высоту «чпока» — серия разбитых подряд кирпичей звучит как гамма.
				Audio.play("brick_break", 1.0 + minf(_sim.combo, 14) * 0.045, -2.0, 0.025)
		Simulation.Ev.BRICK_REVEALED:
			Audio.play("reveal", 1.0, -4.0)
		Simulation.Ev.METAL_HIT:
			Audio.play("metal", 1.0, -4.0, 0.05)
		Simulation.Ev.EXPLOSION:
			Audio.play("explosion", randf_range(0.9, 1.05), 0.0, 0.09)
		Simulation.Ev.DISCHARGE:
			Audio.play("discharge", 1.0, -1.0, 0.08)
		Simulation.Ev.BALL_LOST:
			if not _sim.balls.is_empty():
				Audio.play("ball_lost", 1.0, -6.0)
		Simulation.Ev.LIFE_LOST:
			Audio.play("life_lost", 1.0, 0.0)
		Simulation.Ev.GAME_OVER:
			Audio.play_jingle("game_over", true)
		Simulation.Ev.LEVEL_CLEARED:
			Audio.play_jingle("level_clear", true)
		Simulation.Ev.CAPSULE_SPAWN:
			Audio.play("capsule", 1.0, -8.0, 0.08)
		Simulation.Ev.BONUS:
			var kind: Bonus.Kind = e["kind"]
			if kind == Bonus.Kind.LIFE:
				Audio.play("extra_life", 1.0, 0.0)
			elif e["positive"]:
				Audio.play("bonus_good", 1.0, -2.0)
			else:
				Audio.play("bonus_bad", 1.0, -2.0)
			if kind == Bonus.Kind.MULTI:
				Audio.play("multi", 1.0, -4.0)
		Simulation.Ev.BONUS_END:
			Audio.play("bonus_end", 1.0, -6.0, 0.1)
		Simulation.Ev.BALL_REMOVED:
			Audio.play("ball_lost", 1.3, -8.0, 0.05)
		Simulation.Ev.LASER_FIRE:
			Audio.play("laser", 1.0, -7.0)
		Simulation.Ev.LASER_HIT:
			Audio.play("laser_hit", 1.0, -8.0, 0.04)
		Simulation.Ev.NET_SAVE:
			Audio.play("net", 1.0, 0.0)
		Simulation.Ev.BRICKS_DROPPED:
			if not e["blocked"]:
				Audio.play("drop", 1.0, 0.0)
		Simulation.Ev.WARP_EXIT:
			Audio.play("warp", 1.0, 0.0)


## Данные для карточки конца игры / прохождения кампании; заодно записывает рекорд.
func _final_data() -> Dictionary:
	var before := GameState.best_score(GameState.mode)
	var new_record := GameState.submit_score(GameState.mode, _sim.score)
	return {
		"score": _sim.score,
		"level": GameState.level_index + 1,
		"best": maxi(before, _sim.score),
		"new_record": new_record,
	}


# --- Кадр ----------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	_shake = maxf(0.0, _shake - delta * 40.0)
	_combo_pulse = maxf(0.0, _combo_pulse - delta * 4.0)
	_notice_time = maxf(0.0, _notice_time - delta)
	_notice.visible = _notice_time > 0.0

	var shake := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake if _shake > 0.0 else Vector2.ZERO
	_field.position = _field_origin + shake

	_update_labels()
	_update_mouse_mode()
	# Замедление шарика — музыка ниже и медленнее, ускорение — выше и быстрее.
	var pitch := 1.0
	if _sim.is_active(Bonus.Kind.SLOW):
		pitch = 0.92
	elif _sim.is_active(Bonus.Kind.FAST):
		pitch = 1.07
	Audio.set_music_pitch(pitch)


func _update_labels() -> void:
	_combo_label.visible = _sim.combo >= 3 and not _paused and _sim.state == Simulation.State.PLAYING
	_combo_label.text = "КОМБО ×%.1f" % _sim.combo_multiplier()
	var pulse := 1.0 + 0.25 * _combo_pulse
	_combo_label.pivot_offset = _combo_label.size * 0.5
	_combo_label.scale = Vector2(pulse, pulse)


func _update_mouse_mode() -> void:
	var playing := not _paused and (_sim.state == Simulation.State.PLAYING or _sim.state == Simulation.State.READY)
	var want := Input.MOUSE_MODE_HIDDEN if playing and InputRouter.source == InputRouter.Source.MOUSE else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != want:
		Input.mouse_mode = want


func _layout() -> void:
	var vp := get_viewport_rect().size
	_field_origin = ((vp - C.FIELD_SIZE) * 0.5).floor()
	_field.position = _field_origin
	_hud.layout(vp, _field_origin)


func _make_label(pos: Vector2, font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, font_weight := Fonts.REGULAR) -> Label:
	var label := Label.new()
	label.position = pos
	label.add_theme_font_override("font", Fonts.weight(font_weight))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(C.COLOR_BG, 0.9))
	label.add_theme_constant_override("outline_size", 6)
	label.horizontal_alignment = align
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		label.size = Vector2(C.FIELD_SIZE.x, 0)
	_field.add_child(label)
	return label
