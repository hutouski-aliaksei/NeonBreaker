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
var paddle_hits := 0
var time := 0.0
var rng := RandomNumberGenerator.new()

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
			if ball.lost or state != State.PLAYING:
				break
		if state != State.PLAYING:
			return

	_update_stuck_balls()
	_remove_lost_balls()


func launch() -> void:
	if state != State.READY and state != State.PLAYING:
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
	return clampf(s, C.BALL_MIN_SPEED, C.BALL_MAX_SPEED)


func combo_multiplier() -> float:
	return minf(1.0 + combo * COMBO_STEP, COMBO_MAX_MULT)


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


func _reset_attempt() -> void:
	state = State.READY
	combo = 0
	paddle_hits = 0
	_ready_timer = 0.0
	_stall_timer = 0.0
	paddle_width = C.PADDLE_BASE_WIDTH
	balls.clear()
	var ball := SimBall.new()
	ball.radius = C.BALL_RADIUS_NORMAL
	ball.stuck = true
	balls.append(ball)
	_update_stuck_balls()


func _remove_lost_balls() -> void:
	for i in range(balls.size() - 1, -1, -1):
		if balls[i].lost:
			_emit(Ev.BALL_LOST, balls[i].pos)
			balls.remove_at(i)
	if balls.is_empty():
		lives -= 1
		_emit(Ev.LIFE_LOST, Vector2(paddle_x, C.PADDLE_Y))
		if lives <= 0:
			state = State.GAME_OVER
			_emit(Ev.GAME_OVER, Vector2.ZERO)
		else:
			_reset_attempt()


# --- Движение ------------------------------------------------------------

func _move_paddle(target_x: float) -> void:
	var half := paddle_width * 0.5
	paddle_x = clampf(target_x, C.PLAY_RECT.position.x + half, C.PLAY_RECT.end.x - half)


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
	_emit(Ev.PADDLE, ball.pos)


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
	var gained := _add_score(points)
	_emit(Ev.BRICK_DESTROYED, brick.rect.get_center(), {"brick": brick, "points": gained})
	if brick.is_destructible():
		_remaining -= 1
		if _remaining <= 0:
			state = State.LEVEL_CLEARED
			score += SCORE_LEVEL_CLEAR + SCORE_PER_LIFE * lives
			_emit(Ev.LEVEL_CLEARED, Vector2.ZERO)


## Начисляет очки с учётом комбо, возвращает начисленное.
func _add_score(points: int) -> int:
	var gained := roundi(points * combo_multiplier())
	score += gained
	return gained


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
