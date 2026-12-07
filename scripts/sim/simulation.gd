class_name Simulation
extends RefCounted
## Игровая логика уровня без отрисовки и без зависимостей от узлов сцены.
## Шаг фиксированный (вызывается из _physics_process или из бота-автотеста),
## случайность — только через собственный rng, поэтому прогон детерминирован по seed.
## Отображение узнаёт о происходящем через события (pop_events).

const C := preload("res://scripts/core/game_config.gd")

enum State { READY, PLAYING, LEVEL_CLEARED, GAME_OVER }
enum Ev {
	LAUNCH, WALL, PADDLE, BRICK_HIT, BRICK_DESTROYED, BRICK_REVEALED, METAL_HIT, EXPLOSION,
	DISCHARGE,
	CAPSULE_SPAWN, BONUS, BONUS_END, BALL_REMOVED, LASER_FIRE, LASER_HIT, NET_SAVE,
	BRICKS_DROPPED, WARP_EXIT, SECOND_CHANCE,
	BALL_LOST, LIFE_LOST, LEVEL_CLEARED, GAME_OVER,
}

## Шарик за один подшаг проходит не больше этого расстояния — не проскакивает сквозь кирпичи.
const SUBSTEP_MAX_DIST := 3.0
const MIN_ANGLE_FROM_HORIZONTAL := 0.349066  # 20°
const MIN_ANGLE_FROM_VERTICAL := 0.0523599   # 3°
const PADDLE_MAX_BOUNCE := 1.047198          # 60°
const STALL_TIME := 12.0
const STALL_NUDGE := 0.139626                # 8°
const AUTO_LAUNCH_TIME := 5.0
const SPEED_GAIN_PER_HIT := 0.005
const SPEED_GAIN_MAX := 0.25

const SCORE_NORMAL := 10
const SCORE_PER_HIT := 10
const SCORE_GOLD := 50
const SCORE_METAL := 100
const SCORE_EXPLOSIVE := 20
const SCORE_INVISIBLE := 30
const SCORE_ELECTRIC := 25
## Урон взрыва каждому из 8 соседних кирпичей (металл не повреждается).
const EXPLOSION_DAMAGE := 1
## Электрический разряд уничтожает столько случайных кирпичей (металл не трогает)…
const DISCHARGE_TARGETS := 6
## …в радиусе стольких клеток от разрядившегося кирпича (по прямой, в клетках сетки).
const DISCHARGE_RADIUS := 4.0
const SCORE_LEVEL_CLEAR := 500
const SCORE_PER_LIFE := 100
const COMBO_STEP := 0.1
const COMBO_MAX_MULT := 2.0
## Пойманная капсула (бонус или штраф).
const SCORE_CAPSULE := 25

# --- Бонусы и штрафы (docs/GDD.md, раздел 5) ---
const CAPSULE_SIZE := Vector2(52, 24)
const CAPSULE_SPEED := 220.0
## Одновременно падающих капсул не больше (капсула из золотого кирпича выпадает всегда).
const MAX_CAPSULES := 4
## Магнит: скорость, с которой капсулы смещаются по горизонтали к планке.
const MAGNET_PULL := 320.0
const PADDLE_RESIZE := 1.3
const SLOW_MULT := 0.7
const FAST_MULT := 1.3
const MULTI_MAX_BALLS := 12
## Угол, на который копии мультишара отклоняются от исходного шарика (~20°).
const MULTI_SPREAD := 0.35
## Липкая планка отпускает шарик сама через столько секунд.
const STICKY_HOLD := 3.0
const LASER_SPEED := 1100.0
## Лазер стреляет сам: залп двумя лучами каждые LASER_PERIOD секунд (без управления).
const LASER_PERIOD := 0.5
## Лазерные пушки — на таком расстоянии от краёв планки.
const LASER_INSET := 10.0
## Страховочная сетка: высота барьера под планкой.
const NET_Y := 1240.0
## «Обвал» не опускает кирпичи ниже этой линии.
const DROP_SAFE_Y := 900.0

var state: State = State.READY
var level: LevelData
var bricks: Array[SimBrick] = []
var balls: Array[SimBall] = []
var paddle_x := C.FIELD_SIZE.x * 0.5
var paddle_width := C.PADDLE_BASE_WIDTH
var lives := C.START_LIVES
var score := 0
## Кирпичей разбито подряд без касания планки.
var combo := 0
## Самое длинное комбо уровня (кирпичей подряд без касания планки).
var best_combo := 0
## Разрушаемых кирпичей на уровне при загрузке.
var total_bricks := 0
var paddle_hits := 0
var time := 0.0
var rng := RandomNumberGenerator.new()

var capsules: Array[SimCapsule] = []
var shots: Array[SimShot] = []
## Активные временные эффекты: Bonus.Kind -> оставшиеся секунды.
var effects := {}
## Размер шариков: 0 — малый, 1 — обычный, 2 — большой (бьёт за 2).
var ball_size := 1
## Бронебойные шарики (ломают металл).
var pierce := false
## Страховочная сетка под планкой (одно спасение).
var net := false
## Номер уровня с 1 — от него зависит, может ли выпасть варп.
var level_number := 1
## false — капсулы не выпадают (бот-автотест проходимости без бонусов).
var bonuses_enabled := true
var _laser_cooldown := 0.0
## Улучшения партии бесконечного режима (по умолчанию нейтральные). Задавать через set_perks().
var perks := RunPerks.new()

var _grid: Array = []  # [row][col] -> SimBrick или null
var _remaining := 0
var _stall_timer := 0.0
var _ready_timer := 0.0
var _events: Array[Dictionary] = []


func _init(p_level: LevelData, p_seed := 0, p_lives := C.START_LIVES, p_score := 0) -> void:
	rng.seed = p_seed
	lives = p_lives
	score = p_score
	_load_level(p_level)
	_reset_attempt()


# --- Публичный интерфейс -------------------------------------------------

func step(dt: float, paddle_target_x: float) -> void:
	if state == State.LEVEL_CLEARED or state == State.GAME_OVER:
		return
	time += dt
	_move_paddle(paddle_target_x)

	if state == State.READY:
		_ready_timer += dt
		_update_stuck_balls()
		if _ready_timer >= AUTO_LAUNCH_TIME:
			launch()
		return

	_stall_timer += dt
	if _stall_timer >= STALL_TIME:
		_stall_timer = 0.0
		for ball in balls:
			if not ball.stuck:
				ball.dir = ball.dir.rotated(rng.randf_range(-STALL_NUDGE, STALL_NUDGE))
				_fix_angle(ball)

	var dist := current_speed() * dt
	var substeps := maxi(1, ceili(dist / SUBSTEP_MAX_DIST))
	var h := dist / substeps
	for ball in balls:
		if ball.stuck:
			continue
		for i in substeps:
			_advance(ball, h)
			if ball.lost or ball.stuck or state != State.PLAYING:
				break
		if state != State.PLAYING:
			return

	_update_effects(dt)
	_update_shots(dt)
	if state != State.PLAYING:
		return
	_update_capsules(dt)
	_update_sticky(dt)
	_update_stuck_balls()
	_remove_lost_balls()


## Команда игрока «запуск»: в начале попытки запускает шарик; во время игры отпускает
## шарики с липкой планки.
func launch() -> void:
	if state == State.PLAYING:
		for ball in balls:
			if ball.stuck:
				_release_ball(ball)
		return
	if state != State.READY:
		return
	var launched := false
	for ball in balls:
		if ball.stuck:
			var a := rng.randf_range(0.26, 0.61) * (1.0 if rng.randf() < 0.5 else -1.0)  # 15°…35°
			ball.dir = Vector2(sin(a), -cos(a))
			ball.stuck = false
			launched = true
	if launched:
		state = State.PLAYING
		_stall_timer = 0.0
		_emit(Ev.LAUNCH, Vector2(paddle_x, C.PADDLE_Y))


func current_speed() -> float:
	var gain := minf(paddle_hits * SPEED_GAIN_PER_HIT, SPEED_GAIN_MAX)
	var s := C.BALL_BASE_SPEED * level.speed * (1.0 + gain)
	if effects.has(Bonus.Kind.SLOW):
		s *= SLOW_MULT
	elif effects.has(Bonus.Kind.FAST):
		s *= FAST_MULT
	s *= perks.speed_mult
	return clampf(s, C.BALL_MIN_SPEED, C.BALL_MAX_SPEED)


func combo_multiplier() -> float:
	return minf(1.0 + combo * COMBO_STEP, COMBO_MAX_MULT)


func is_active(kind: Bonus.Kind) -> bool:
	return effects.has(kind)


func remaining_bricks() -> int:
	return _remaining


func paddle_rect() -> Rect2:
	return Rect2(paddle_x - paddle_width * 0.5, C.PADDLE_Y - C.PADDLE_HEIGHT * 0.5, paddle_width, C.PADDLE_HEIGHT)


## Забирает накопленные события: [{type: Ev, pos: Vector2, ...}].
func pop_events() -> Array[Dictionary]:
	var out := _events
	_events = []
	return out


# --- Уровень и попытки ---------------------------------------------------

func _load_level(p_level: LevelData) -> void:
	level = p_level
	bricks.clear()
	_grid.clear()
	_remaining = 0
	for r in level.grid.size():
		var line: Array = []
		line.resize(C.GRID_COLS)
		var row_str := level.grid[r]
		for c in mini(row_str.length(), C.GRID_COLS):
			var rect := Rect2(C.GRID_ORIGIN + Vector2(c, r) * C.BRICK_SIZE, C.BRICK_SIZE)
			var brick := SimBrick.from_char(row_str[c], c, r, rect)
			line[c] = brick
			if brick:
				bricks.append(brick)
				if brick.is_destructible():
					_remaining += 1
		_grid.append(line)
	total_bricks = _remaining


func _reset_attempt() -> void:
	state = State.READY
	combo = 0
	paddle_hits = 0
	_ready_timer = 0.0
	_stall_timer = 0.0
	# Потеря жизни сбрасывает эффекты «до потери жизни» и временные; капсулы исчезают.
	# Страховочная сетка остаётся до срабатывания.
	paddle_width = C.PADDLE_BASE_WIDTH
	effects.clear()
	capsules.clear()
	shots.clear()
	ball_size = 1
	pierce = false
	_laser_cooldown = 0.0
	_apply_life_perks()
	balls.clear()
	var ball := SimBall.new()
	_apply_ball_props(ball)
	ball.stuck = true
	balls.append(ball)
	_update_stuck_balls()


## Улучшения, которые действуют с начала каждой жизни: ширина планки, размер и бронебойность
## шарика, страховочная сетка.
func _apply_life_perks() -> void:
	paddle_width = clampf(C.PADDLE_BASE_WIDTH * perks.paddle_width_mult, C.PADDLE_MIN_WIDTH, C.PADDLE_MAX_WIDTH)
	ball_size = perks.start_ball_size
	pierce = perks.start_pierce
	if perks.start_net:
		net = true


## Задать улучшения партии (в начале сектора): применяются к текущей попытке сразу,
## лазерный старт включает лазер на заданное время.
func set_perks(p: RunPerks) -> void:
	perks = p
	_apply_life_perks()
	_apply_ball_props_all()
	_move_paddle(paddle_x)
	if perks.start_laser > 0.0:
		effects[Bonus.Kind.LASER] = perks.start_laser
		_laser_cooldown = 0.0


func _remove_lost_balls() -> void:
	for i in range(balls.size() - 1, -1, -1):
		if balls[i].lost:
			_emit(Ev.BALL_LOST, balls[i].pos)
			balls.remove_at(i)
	if balls.is_empty():
		lives -= 1
		_emit(Ev.LIFE_LOST, Vector2(paddle_x, C.PADDLE_Y))
		if lives <= 0 and perks.second_chance:
			# «Второй шанс»: одноразовое воскрешение с одной жизнью.
			perks.second_chance = false
			lives = 1
			_emit(Ev.SECOND_CHANCE, Vector2(paddle_x, C.PADDLE_Y))
		if lives <= 0:
			state = State.GAME_OVER
			_emit(Ev.GAME_OVER, Vector2.ZERO)
		else:
			_reset_attempt()


# --- Движение ------------------------------------------------------------

func _move_paddle(target_x: float) -> void:
	var half := paddle_width * 0.5
	paddle_x = clampf(target_x, C.PLAY_RECT.position.x + half, C.PLAY_RECT.end.x - half)
	# Варп: планка, упёршаяся в правую стену, уходит в открытый проход — уровень пройден.
	if state == State.PLAYING and effects.has(Bonus.Kind.WARP) and paddle_x + half >= C.PLAY_RECT.end.x - 0.01:
		_emit(Ev.WARP_EXIT, Vector2(C.PLAY_RECT.end.x, C.PADDLE_Y))
		_level_cleared()


func _update_stuck_balls() -> void:
	for ball in balls:
		if ball.stuck:
			ball.pos = Vector2(paddle_x + ball.stuck_offset, C.PADDLE_Y - C.PADDLE_HEIGHT * 0.5 - ball.radius - 1.0)


func _advance(ball: SimBall, h: float) -> void:
	var prev := ball.pos
	ball.pos += ball.dir * h
	_collide_walls(ball)
	_collide_paddle(ball)
	_collide_bricks(ball, prev)
	if net and ball.dir.y > 0.0 and ball.pos.y + ball.radius >= NET_Y:
		ball.pos.y = NET_Y - ball.radius
		ball.dir.y = -absf(ball.dir.y)
		_fix_angle(ball)
		net = false
		_emit(Ev.NET_SAVE, ball.pos)
	if ball.pos.y - ball.radius > C.FIELD_SIZE.y:
		ball.lost = true


# --- Столкновения --------------------------------------------------------

func _collide_walls(ball: SimBall) -> void:
	var pr := C.PLAY_RECT
	var r := ball.radius
	var hit := false
	if ball.pos.x - r < pr.position.x:
		ball.pos.x = pr.position.x + r
		ball.dir.x = absf(ball.dir.x)
		hit = true
	elif ball.pos.x + r > pr.end.x:
		ball.pos.x = pr.end.x - r
		ball.dir.x = -absf(ball.dir.x)
		hit = true
	if ball.pos.y - r < pr.position.y:
		ball.pos.y = pr.position.y + r
		ball.dir.y = absf(ball.dir.y)
		hit = true
	if hit:
		_fix_angle(ball)
		_emit(Ev.WALL, ball.pos)


func _collide_paddle(ball: SimBall) -> void:
	if ball.dir.y <= 0.0:
		return
	var pr := paddle_rect()
	var r := ball.radius
	# Ловим только сверху: низ шарика достал верх планки, а центр ещё не ниже середины планки.
	if ball.pos.y + r < pr.position.y or ball.pos.y > pr.get_center().y:
		return
	if ball.pos.x < pr.position.x - r * 0.5 or ball.pos.x > pr.end.x + r * 0.5:
		return
	var offset := clampf((ball.pos.x - paddle_x) / (paddle_width * 0.5), -1.0, 1.0)
	var a := offset * PADDLE_MAX_BOUNCE
	ball.dir = Vector2(sin(a), -cos(a))
	ball.pos.y = pr.position.y - r
	_fix_angle(ball)
	paddle_hits += 1
	combo = 0
	_stall_timer = 0.0
	if effects.has(Bonus.Kind.STICKY):
		ball.stuck = true
		ball.stuck_time = 0.0
		ball.stuck_offset = clampf(ball.pos.x - paddle_x, -paddle_width * 0.5, paddle_width * 0.5)
	_emit(Ev.PADDLE, ball.pos, {"sticky": ball.stuck})


func _collide_bricks(ball: SimBall, prev: Vector2) -> void:
	var r := ball.radius
	var c0 := floori((ball.pos.x - r - C.GRID_ORIGIN.x) / C.BRICK_SIZE.x)
	var c1 := floori((ball.pos.x + r - C.GRID_ORIGIN.x) / C.BRICK_SIZE.x)
	var r0 := floori((ball.pos.y - r - C.GRID_ORIGIN.y) / C.BRICK_SIZE.y)
	var r1 := floori((ball.pos.y + r - C.GRID_ORIGIN.y) / C.BRICK_SIZE.y)
	c0 = maxi(c0, 0)
	c1 = mini(c1, C.GRID_COLS - 1)
	r0 = maxi(r0, 0)
	r1 = mini(r1, _grid.size() - 1)

	var normal_sum := Vector2.ZERO
	var target: SimBrick = null
	var target_pen := -1.0
	for row in range(r0, r1 + 1):
		for col in range(c0, c1 + 1):
			var brick: SimBrick = _grid[row][col]
			if brick == null or not brick.alive:
				continue
			var rect := brick.rect
			var closest := Vector2(
				clampf(ball.pos.x, rect.position.x, rect.end.x),
				clampf(ball.pos.y, rect.position.y, rect.end.y))
			var d := ball.pos - closest
			var dist2 := d.length_squared()
			if dist2 >= r * r:
				continue
			var n: Vector2
			var pen: float
			if dist2 > 0.000001:
				var dist := sqrt(dist2)
				n = d / dist
				pen = r - dist
			else:
				n = _inside_normal(rect, prev)
				pen = r
			n = _snap_internal_corner(brick, n)
			ball.pos += n * pen
			if ball.dir.dot(n) < 0.0:
				normal_sum += n
				if pen > target_pen:
					target_pen = pen
					target = brick

	if target == null:
		return
	ball.dir = ball.dir.bounce(normal_sum.normalized())
	_fix_angle(ball)
	_hit_brick(target, ball)


## Нормаль, если центр шарика оказался внутри кирпича: по стороне, откуда он пришёл.
func _inside_normal(rect: Rect2, prev: Vector2) -> Vector2:
	if prev.y < rect.position.y:
		return Vector2.UP
	if prev.y > rect.end.y:
		return Vector2.DOWN
	if prev.x < rect.position.x:
		return Vector2.LEFT
	return Vector2.RIGHT


## Удар в угол, к которому вплотную прилегает соседний кирпич, — это удар в ровную
## поверхность стыка, а не в угол: нормаль выпрямляется.
func _snap_internal_corner(brick: SimBrick, n: Vector2) -> Vector2:
	if absf(n.x) < 0.0001 or absf(n.y) < 0.0001:
		return n
	var sx := 1 if n.x > 0.0 else -1
	var sy := 1 if n.y > 0.0 else -1
	if _alive_at(brick.col + sx, brick.row):
		return Vector2(0, sy)
	if _alive_at(brick.col, brick.row + sy):
		return Vector2(sx, 0)
	return n


func _alive_at(col: int, row: int) -> bool:
	if row < 0 or row >= _grid.size() or col < 0 or col >= C.GRID_COLS:
		return false
	var b: SimBrick = _grid[row][col]
	return b != null and b.alive


func _hit_brick(brick: SimBrick, ball: SimBall) -> void:
	if brick.type == SimBrick.Type.METAL:
		if ball.pierce:
			_destroy_brick(brick, SCORE_METAL)
		else:
			_emit(Ev.METAL_HIT, brick.rect.get_center(), {"brick": brick})
		return
	if _damage_brick(brick, ball.damage):
		_chain_reaction(brick)


## Наносит урон разрушаемому кирпичу. Возвращает true, если кирпич разрушен.
func _damage_brick(brick: SimBrick, damage: int) -> bool:
	if not brick.alive or not brick.is_destructible():
		return false
	_stall_timer = 0.0
	var center := brick.rect.get_center()
	var dmg := mini(damage, brick.hp)
	brick.hp -= dmg
	if not brick.revealed:
		brick.revealed = true
		_emit(Ev.BRICK_REVEALED, center, {"brick": brick})
	if brick.hp > 0:
		var gained := _add_score(SCORE_PER_HIT * dmg)
		_emit(Ev.BRICK_HIT, center, {"brick": brick, "points": gained})
		return false

	var points := SCORE_NORMAL
	match brick.type:
		SimBrick.Type.STRONG:
			points = SCORE_PER_HIT * dmg + SCORE_PER_HIT * brick.max_hp
		SimBrick.Type.GOLD:
			points = SCORE_GOLD
		SimBrick.Type.EXPLOSIVE:
			points = SCORE_EXPLOSIVE
		SimBrick.Type.INVISIBLE:
			points = SCORE_INVISIBLE
		SimBrick.Type.ELECTRIC:
			points = SCORE_ELECTRIC
	_destroy_brick(brick, points)
	return true


## Срабатывание особых кирпичей после разрушения (очередь — без рекурсии):
## взрывной — каждый из 8 соседей получает EXPLOSION_DAMAGE;
## электрический — разряд уничтожает до DISCHARGE_TARGETS случайных кирпичей в радиусе.
## Разрушенные при этом взрывные и электрические срабатывают следом (цепная реакция).
func _chain_reaction(first: SimBrick) -> void:
	var queue: Array[SimBrick] = [first]
	while not queue.is_empty():
		var b: SimBrick = queue.pop_front()
		match b.type:
			SimBrick.Type.EXPLOSIVE:
				_emit(Ev.EXPLOSION, b.rect.get_center(), {"brick": b})
				for dr in range(-1, 2):
					for dc in range(-1, 2):
						if dr == 0 and dc == 0:
							continue
						var n := brick_at(b.col + dc, b.row + dr)
						if n and _damage_brick(n, EXPLOSION_DAMAGE):
							queue.append(n)
			SimBrick.Type.ELECTRIC:
				var targets := _discharge_targets(b)
				var points: Array[Vector2] = []
				for t in targets:
					points.append(t.rect.get_center())
				_emit(Ev.DISCHARGE, b.rect.get_center(), {"brick": b, "targets": points})
				for t in targets:
					if _damage_brick(t, t.hp):
						queue.append(t)


## Случайные живые разрушаемые кирпичи в радиусе разряда (не больше DISCHARGE_TARGETS).
func _discharge_targets(source: SimBrick) -> Array[SimBrick]:
	var pool: Array[SimBrick] = []
	var reach := int(DISCHARGE_RADIUS)
	for dr in range(-reach, reach + 1):
		for dc in range(-reach, reach + 1):
			if (dr == 0 and dc == 0) or Vector2(dc, dr).length() > DISCHARGE_RADIUS:
				continue
			var n := brick_at(source.col + dc, source.row + dr)
			if n and n.alive and n.is_destructible():
				pool.append(n)
	# Частичное перемешивание Фишера — Йетса через собственный rng (детерминированно по seed).
	var count := mini(DISCHARGE_TARGETS, pool.size())
	for i in count:
		var j := rng.randi_range(i, pool.size() - 1)
		var tmp := pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	return pool.slice(0, count)


## Кирпич в клетке сетки (живой или нет) или null.
func brick_at(col: int, row: int) -> SimBrick:
	if row < 0 or row >= _grid.size() or col < 0 or col >= C.GRID_COLS:
		return null
	return _grid[row][col]


func _destroy_brick(brick: SimBrick, points: int) -> void:
	brick.alive = false
	combo += 1
	best_combo = maxi(best_combo, combo)
	var gained := _add_score(points)
	_emit(Ev.BRICK_DESTROYED, brick.rect.get_center(), {"brick": brick, "points": gained})
	if brick.is_destructible():
		_remaining -= 1
		if _remaining <= 0:
			_level_cleared()
		elif state == State.PLAYING:
			_maybe_drop_capsule(brick)


func _level_cleared() -> void:
	state = State.LEVEL_CLEARED
	score += SCORE_LEVEL_CLEAR + SCORE_PER_LIFE * lives
	_emit(Ev.LEVEL_CLEARED, Vector2.ZERO, {"clear_bonus": SCORE_LEVEL_CLEAR, "lives_bonus": SCORE_PER_LIFE * lives})


## Начисляет очки с учётом комбо (если with_combo) и «Очков ×2», возвращает начисленное.
func _add_score(points: int, with_combo := true) -> int:
	var mult := combo_multiplier() if with_combo else 1.0
	if effects.has(Bonus.Kind.SCORE2):
		mult *= 2.0
	mult *= perks.score_mult
	var gained := roundi(points * mult)
	score += gained
	return gained


# --- Бонусы и штрафы -----------------------------------------------------

## Золотой кирпич всегда роняет положительный бонус; остальные разрушаемые — с шансом
## level.bonus_chance, из них штрафов — доля level.negative_share.
func _maybe_drop_capsule(brick: SimBrick) -> void:
	if not bonuses_enabled:
		return
	var center := brick.rect.get_center()
	if brick.type == SimBrick.Type.GOLD:
		_spawn_capsule(Bonus.pick(rng, true, level_number), center, true)
	elif rng.randf() < minf(level.bonus_chance * perks.bonus_chance_mult, 0.6):
		var positive := rng.randf() >= level.negative_share * perks.negative_share_mult
		_spawn_capsule(Bonus.pick(rng, positive, level_number), center, false)


## Выпустить капсулу (для режима разработчика --bonus-rain и тестов).
func spawn_capsule(kind: Bonus.Kind, pos: Vector2) -> void:
	_spawn_capsule(kind, pos, true)


func _spawn_capsule(kind: Bonus.Kind, pos: Vector2, force: bool) -> void:
	if not force and capsules.size() >= MAX_CAPSULES:
		return
	var c := SimCapsule.new()
	c.kind = kind
	c.pos = pos
	capsules.append(c)
	_emit(Ev.CAPSULE_SPAWN, pos, {"capsule": c})


func _update_capsules(dt: float) -> void:
	var pr := paddle_rect()
	var magnet := effects.has(Bonus.Kind.MAGNET) or perks.always_magnet
	for i in range(capsules.size() - 1, -1, -1):
		var c := capsules[i]
		c.pos.y += CAPSULE_SPEED * dt
		if magnet and c.pos.y < pr.position.y:
			c.pos.x = move_toward(c.pos.x, paddle_x, MAGNET_PULL * dt)
		var rect := Rect2(c.pos - CAPSULE_SIZE * 0.5, CAPSULE_SIZE)
		if rect.intersects(pr):
			c.alive = false
			capsules.remove_at(i)
			_catch_capsule(c)
		elif rect.position.y > C.FIELD_SIZE.y:
			c.alive = false
			capsules.remove_at(i)


func _catch_capsule(c: SimCapsule) -> void:
	apply_bonus(c.kind)
	var gained := _add_score(SCORE_CAPSULE, false)
	_emit(Ev.BONUS, c.pos, {"kind": c.kind, "points": gained, "positive": Bonus.is_positive(c.kind)})


## Применяет эффект бонуса или штрафа (публично — для тестов).
func apply_bonus(kind: Bonus.Kind) -> void:
	match kind:
		Bonus.Kind.EXPAND:
			_set_paddle_width(paddle_width * PADDLE_RESIZE)
		Bonus.Kind.SHRINK:
			_set_paddle_width(paddle_width / PADDLE_RESIZE)
		Bonus.Kind.BIG:
			ball_size = mini(ball_size + 1, 2)
			_apply_ball_props_all()
		Bonus.Kind.SMALL:
			ball_size = maxi(ball_size - 1, 0)
			_apply_ball_props_all()
		Bonus.Kind.PIERCE:
			pierce = true
			_apply_ball_props_all()
		Bonus.Kind.RESET:
			if ball_size == 2:
				ball_size = 1
			pierce = false
			_apply_ball_props_all()
		Bonus.Kind.MULTI:
			_split_balls()
		Bonus.Kind.CUT:
			_cut_balls()
		Bonus.Kind.LIFE:
			lives = mini(lives + 1, C.MAX_LIVES)
		Bonus.Kind.NET:
			net = true
		Bonus.Kind.DROP:
			_drop_bricks()
	if Bonus.is_timed(kind):
		# Замедление и ускорение взаимно отменяют друг друга; повторный подбор продлевает.
		if kind == Bonus.Kind.SLOW:
			_end_effect(Bonus.Kind.FAST)
		elif kind == Bonus.Kind.FAST:
			_end_effect(Bonus.Kind.SLOW)
		# Только что включённый лазер даёт первый залп сразу; повторный подбор не сбивает ритм.
		if kind == Bonus.Kind.LASER and not effects.has(kind):
			_laser_cooldown = 0.0
		var dur: float = Bonus.DURATION[kind]
		dur *= perks.positive_duration_mult if Bonus.is_positive(kind) else perks.negative_duration_mult
		effects[kind] = dur


func _end_effect(kind: Bonus.Kind) -> void:
	if effects.erase(kind):
		_emit(Ev.BONUS_END, Vector2.ZERO, {"kind": kind})


func _update_effects(dt: float) -> void:
	for kind in effects.keys():
		effects[kind] -= dt
		if effects[kind] <= 0.0:
			_end_effect(kind)


func _set_paddle_width(w: float) -> void:
	paddle_width = clampf(w, C.PADDLE_MIN_WIDTH, C.PADDLE_MAX_WIDTH)
	var half := paddle_width * 0.5
	paddle_x = clampf(paddle_x, C.PLAY_RECT.position.x + half, C.PLAY_RECT.end.x - half)
	for ball in balls:
		ball.stuck_offset = clampf(ball.stuck_offset, -half, half)


func _apply_ball_props(ball: SimBall) -> void:
	ball.radius = [C.BALL_RADIUS_SMALL, C.BALL_RADIUS_NORMAL, C.BALL_RADIUS_BIG][ball_size]
	ball.damage = 2 if ball_size == 2 else 1
	ball.pierce = pierce


func _apply_ball_props_all() -> void:
	var pr := C.PLAY_RECT
	for ball in balls:
		_apply_ball_props(ball)
		# Выросший у стены шарик сразу выталкивается из неё.
		ball.pos.x = clampf(ball.pos.x, pr.position.x + ball.radius, pr.end.x - ball.radius)
		ball.pos.y = maxf(ball.pos.y, pr.position.y + ball.radius)
	_update_stuck_balls()


## Мультишар: каждый шарик делится на три (исходный и две копии под углом ±20°).
func _split_balls() -> void:
	var current := balls.duplicate()
	for ball: SimBall in current:
		var base_dir := Vector2.UP if ball.stuck else ball.dir
		for side in [-1.0, 1.0]:
			if balls.size() >= MULTI_MAX_BALLS:
				return
			var nb := SimBall.new()
			_apply_ball_props(nb)
			nb.pos = ball.pos
			nb.stuck = false
			nb.dir = base_dir.rotated(side * MULTI_SPREAD)
			_fix_angle(nb)
			balls.append(nb)


## Минус шарики: остаётся ⌈n/3⌉ — ближайшие к планке.
func _cut_balls() -> void:
	var keep := ceili(balls.size() / 3.0)
	if keep >= balls.size():
		return
	var order := balls.duplicate()
	order.sort_custom(func(a: SimBall, b: SimBall) -> bool: return a.pos.y > b.pos.y)
	for i in range(keep, order.size()):
		var ball: SimBall = order[i]
		_emit(Ev.BALL_REMOVED, ball.pos)
		balls.erase(ball)


## Обвал: сетка кирпичей опускается на один ряд, если нижний кирпич не пересечёт безопасную линию.
func _drop_bricks() -> void:
	var lowest := 0.0
	for b in bricks:
		if b.alive:
			lowest = maxf(lowest, b.rect.end.y)
	if lowest + C.BRICK_SIZE.y > DROP_SAFE_Y:
		_emit(Ev.BRICKS_DROPPED, Vector2.ZERO, {"blocked": true})
		return
	var empty_row: Array = []
	empty_row.resize(C.GRID_COLS)
	_grid.insert(0, empty_row)
	for b in bricks:
		b.row += 1
		b.rect.position.y += C.BRICK_SIZE.y
	# Шарик, в который «наехал» опустившийся кирпич, выталкивается под него.
	for ball in balls:
		if ball.stuck:
			continue
		for b in bricks:
			if b.alive and _circle_overlaps(ball.pos, ball.radius, b.rect):
				ball.pos.y = b.rect.end.y + ball.radius + 0.5
				ball.dir.y = absf(ball.dir.y)
	_emit(Ev.BRICKS_DROPPED, Vector2.ZERO, {"blocked": false})


func _circle_overlaps(p: Vector2, r: float, rect: Rect2) -> bool:
	var closest := Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y))
	return p.distance_squared_to(closest) < r * r


## Отпускает шарик с липкой планки: угол — по точке, где он лежит (как при отскоке).
func _release_ball(ball: SimBall) -> void:
	var offset := clampf(ball.stuck_offset / (paddle_width * 0.5), -1.0, 1.0)
	var a := offset * PADDLE_MAX_BOUNCE
	ball.dir = Vector2(sin(a), -cos(a))
	ball.stuck = false
	_fix_angle(ball)
	_emit(Ev.LAUNCH, ball.pos)


func _update_sticky(dt: float) -> void:
	for ball in balls:
		if ball.stuck:
			ball.stuck_time += dt
			if ball.stuck_time >= STICKY_HOLD:
				_release_ball(ball)


func _fire_laser() -> void:
	_laser_cooldown = LASER_PERIOD
	var pr := paddle_rect()
	for x in [pr.position.x + LASER_INSET, pr.end.x - LASER_INSET]:
		var s := SimShot.new()
		s.pos = Vector2(x, pr.position.y)
		shots.append(s)
	_emit(Ev.LASER_FIRE, Vector2(paddle_x, pr.position.y), {"left": pr.position.x + LASER_INSET, "right": pr.end.x - LASER_INSET})


func _update_shots(dt: float) -> void:
	_laser_cooldown = maxf(0.0, _laser_cooldown - dt)
	if effects.has(Bonus.Kind.LASER) and _laser_cooldown <= 0.0:
		_fire_laser()
	var dist := LASER_SPEED * dt
	var steps := maxi(1, ceili(dist / 6.0))
	var h := dist / steps
	for i in range(shots.size() - 1, -1, -1):
		var s := shots[i]
		for k in steps:
			s.pos.y -= h
			if s.pos.y <= C.PLAY_RECT.position.y:
				s.alive = false
				_emit(Ev.LASER_HIT, Vector2(s.pos.x, C.PLAY_RECT.position.y), {"brick": null})
				break
			var col := floori((s.pos.x - C.GRID_ORIGIN.x) / C.BRICK_SIZE.x)
			var row := floori((s.pos.y - C.GRID_ORIGIN.y) / C.BRICK_SIZE.y)
			var b := brick_at(col, row)
			if b and b.alive:
				s.alive = false
				_emit(Ev.LASER_HIT, Vector2(s.pos.x, b.rect.end.y), {"brick": b})
				if b.type == SimBrick.Type.METAL:
					_emit(Ev.METAL_HIT, b.rect.get_center(), {"brick": b})
				elif _damage_brick(b, 1):
					_chain_reaction(b)
				break
		if not s.alive:
			shots.remove_at(i)
		if state != State.PLAYING:
			return


## Не даёт шарику лететь слишком полого или почти вертикально (защита от зацикливания).
func _fix_angle(ball: SimBall) -> void:
	var d := ball.dir.normalized()
	var min_y := sin(MIN_ANGLE_FROM_HORIZONTAL)
	if absf(d.y) < min_y:
		var sy := -1.0 if d.y <= 0.0 else 1.0
		var sx := 1.0 if d.x >= 0.0 else -1.0
		d = Vector2(sx * sqrt(1.0 - min_y * min_y), sy * min_y)
	var min_x := sin(MIN_ANGLE_FROM_VERTICAL)
	if absf(d.x) < min_x:
		var sx2 := signf(d.x)
		if sx2 == 0.0:
			sx2 = 1.0 if rng.randf() < 0.5 else -1.0
		var sy2 := -1.0 if d.y <= 0.0 else 1.0
		d = Vector2(sx2 * min_x, sy2 * sqrt(1.0 - min_x * min_x))
	ball.dir = d


func _emit(type: Ev, pos: Vector2, extra := {}) -> void:
	var e := {"type": type, "pos": pos}
	e.merge(extra)
	_events.append(e)
