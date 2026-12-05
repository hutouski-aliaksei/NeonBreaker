extends Node2D
## Отрисовка игрового поля по состоянию Simulation и визуальные эффекты.
## Обычный слой — рамка, кирпичи, планка, шарики, осколки; дочерний слой _fx рисуется
## с аддитивным смешиванием — искры, следы, вспышки, кольца (так неон «светится»).
## Логики игры здесь нет: только чтение состояния и реакция на события симуляции.

const C := preload("res://scripts/core/game_config.gd")

const TEX_BRICK := preload("res://assets/sprites/brick_base.png")
const TEX_BRICK_CORE := preload("res://assets/sprites/brick_core.png")
const TEX_ARMOR := [preload("res://assets/sprites/brick_armor_1.png"), preload("res://assets/sprites/brick_armor_2.png")]
const TEX_CRACKS := [
	preload("res://assets/sprites/crack_1.png"),
	preload("res://assets/sprites/crack_2.png"),
	preload("res://assets/sprites/crack_3.png"),
]
const TEX_GOLD := preload("res://assets/sprites/brick_gold.png")
const TEX_METAL := preload("res://assets/sprites/brick_metal.png")
const TEX_EXPLOSIVE := preload("res://assets/sprites/brick_explosive.png")
const TEX_ELECTRIC := preload("res://assets/sprites/brick_electric.png")
const TEX_HOLO := preload("res://assets/sprites/brick_holo.png")
const TEX_CAPSULE := preload("res://assets/sprites/capsule.png")
const TEX_CAPSULE_CORE := preload("res://assets/sprites/capsule_core.png")
const TEX_RING := preload("res://assets/sprites/ring.png")
const TEX_PADDLE := preload("res://assets/sprites/paddle.png")
const TEX_BALL := preload("res://assets/sprites/ball.png")
const TEX_BALL_PIERCE := preload("res://assets/sprites/ball_pierce.png")
const TEX_SPARK := preload("res://assets/sprites/spark.png")
const TEX_LIFE := preload("res://assets/sprites/life.png")
const TEX_FRAME_TL := preload("res://assets/sprites/frame_corner_tl.png")
const TEX_FRAME_TR := preload("res://assets/sprites/frame_corner_tr.png")
const TEX_FRAME_TOP := preload("res://assets/sprites/frame_top.png")
const TEX_FRAME_LEFT := preload("res://assets/sprites/frame_left.png")
const TEX_FRAME_RIGHT := preload("res://assets/sprites/frame_right.png")

# Геометрия спрайтов (в логических пикселях), см. tools/gen_sprites.py.
const BRICK_PAD := 10.0
const PADDLE_PAD := 12.0
const PADDLE_TEX_W := 88.0
const PADDLE_TEX_H := 44.0
const PADDLE_CAP := 34.0   # поле + торец
const PADDLE_MID := 20.0   # растягиваемая середина
const BALL_TEX_SIZE := 58.0
const BALL_TEX_RADIUS := 15.0
const CAPSULE_PAD := 10.0
## Половина размера иконки на капсуле.
const CAPSULE_ICON := 9.0

const LASER_COLOR := Color(1.0, 0.25, 0.45)
const STICKY_COLOR := Color("7dff3a")
const MAGNET_COLOR := Color(0.45, 0.8, 1.0)
const SLOW_TRAIL := Color(0.35, 0.65, 1.0)
const FAST_TRAIL := Color(1.0, 0.3, 0.15)
## Туман: сплошной до FOG_SOLID_Y, к FOG_FADE_Y сходит на нет.
const FOG_SOLID_Y := 560.0
const FOG_FADE_Y := 780.0
## Панель активных эффектов под планкой.
const CHIP_Y := 1257.0
const CHIP_SIZE := Vector2(46, 26)

const STRONG_COLOR := Color("9b3bff")
const EXPLOSIVE_COLOR := Color(1.0, 0.48, 0.06)
const HOLO_COLOR := Color(0.3, 1.0, 0.82)
const ELECTRIC_COLOR := Color(0.42, 0.55, 1.0)
## Молния разряда: время жизни, задержка между молниями к разным целям, частота «перещёлкивания».
const BOLT_LIFE := 0.42
const BOLT_STAGGER := 0.035
const BOLT_REGEN := 0.045
## Кольцо в ring.png: радиус 24 в текстуре 64 (логических px).
const RING_TEX_RADIUS := 24.0
const RING_TEX_SIZE := 64.0
## Луч сканера, проявляющий невидимые кирпичи: период и длительность прохода.
const SCAN_PERIOD := 6.0
const SCAN_DURATION := 1.4
const TRAIL_LENGTH := 10
const MAX_SPARKS := 500
const MAX_SHARDS := 300

var sim: Simulation
## Цвета обычных кирпичей по рядам (палитра уровня).
var row_colors: Array = C.PALETTES["neon"]
var paused := false

var _fx: Node2D
## Надписи очков — поверх аддитивных эффектов, чтобы вспышки их не засвечивали.
var _overlay: Node2D
var _time := 0.0
var _sparks: Array[Dictionary] = []
var _shards: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _popups: Array[Dictionary] = []
var _flashes := {}  # SimBrick -> оставшееся время вспышки
var _glitches := {} # SimBrick -> оставшееся время «глитча» проявления
var _blasts: Array[Dictionary] = []
var _bolts: Array[Dictionary] = []
## Общая надпись очков для цепочки взрывов текущего кадра (null — цепочки нет).
var _chain_popup = null
var _trails := {}   # SimBall -> Array[Vector2]
var _paddle_flash := 0.0
var _damage_flash := 0.0
## Отображаемая ширина планки (плавно догоняет настоящую при удлинении/укорочении).
var _paddle_w := C.PADDLE_BASE_WIDTH
var _paddle_flash_color := Color.WHITE
## «Обвал»: кирпичи рисуются выше на это смещение и плавно съезжают на место.
var _drop_offset := 0.0
## Плотность тумана 0…1 (плавно появляется и рассеивается).
var _fog := 0.0
var _net_flash := 0.0
var _warp_flash := 0.0
var _font: Font


func _ready() -> void:
	_fx = Node2D.new()
	_fx.name = "FX"
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_fx.material = mat
	add_child(_fx)
	_fx.draw.connect(_draw_fx)
	_overlay = Node2D.new()
	_overlay.name = "Popups"
	add_child(_overlay)
	_overlay.draw.connect(_draw_popups)
	_font = Fonts.weight(Fonts.BOLD)


## Сбросить эффекты (новый уровень).
func reset() -> void:
	_sparks.clear()
	_shards.clear()
	_rings.clear()
	_popups.clear()
	_flashes.clear()
	_glitches.clear()
	_blasts.clear()
	_bolts.clear()
	_trails.clear()
	_paddle_flash = 0.0
	_damage_flash = 0.0
	_paddle_w = C.PADDLE_BASE_WIDTH
	_drop_offset = 0.0
	_fog = 0.0
	_net_flash = 0.0
	_warp_flash = 0.0


func handle_event(e: Dictionary) -> void:
	var pos: Vector2 = e["pos"]
	match e["type"]:
		Simulation.Ev.BRICK_HIT:
			var brick: SimBrick = e["brick"]
			_flashes[brick] = 0.18
			_spawn_sparks(pos, brick_color(brick), 6, 160.0)
			_popup(pos, e.get("points", 0), brick_color(brick))
		Simulation.Ev.BRICK_REVEALED:
			_glitches[e["brick"]] = 0.4
			_spawn_sparks(pos, HOLO_COLOR, 8, 140.0)
		Simulation.Ev.EXPLOSION:
			if _chain_popup == null:
				_chain_popup = {"p": pos, "text": "", "points": 0, "t": 0.0, "life": 1.2, "c": C.COLOR_YELLOW, "size": 30}
				_popups.append(_chain_popup)
			_blasts.append({"p": pos, "t": 0.0, "life": 0.45})
			_rings.append({"p": pos, "t": 0.0, "life": 0.5, "c": EXPLOSIVE_COLOR, "r0": 10.0, "r1": 95.0})
			_rings.append({"p": pos, "t": -0.08, "life": 0.4, "c": C.COLOR_YELLOW, "r0": 6.0, "r1": 60.0})
			_spawn_sparks(pos, EXPLOSIVE_COLOR, 22, 380.0)
			_spawn_sparks(pos, C.COLOR_YELLOW, 10, 250.0)
		Simulation.Ev.DISCHARGE:
			if _chain_popup == null:
				_chain_popup = {"p": pos, "text": "", "points": 0, "t": 0.0, "life": 1.2, "c": Color(0.75, 0.85, 1.0), "size": 30}
				_popups.append(_chain_popup)
			_rings.append({"p": pos, "t": 0.0, "life": 0.4, "c": ELECTRIC_COLOR, "r0": 8.0, "r1": 70.0})
			_spawn_sparks(pos, ELECTRIC_COLOR, 16, 300.0)
			_spawn_sparks(pos, Color.WHITE, 6, 200.0)
			var targets: Array = e["targets"]
			for i in targets.size():
				_bolts.append({"a": pos, "b": targets[i], "t": -i * BOLT_STAGGER, "life": BOLT_LIFE, "re": 0.0, "pts": PackedVector2Array()})
		Simulation.Ev.CAPSULE_SPAWN:
			var cap: SimCapsule = e["capsule"]
			var ring_col := BonusIcons.capsule_color(cap.kind, sim.is_active(Bonus.Kind.DISGUISE))
			_rings.append({"p": pos, "t": 0.0, "life": 0.3, "c": ring_col, "r0": 4.0, "r1": 30.0})
		Simulation.Ev.BONUS:
			var kind: Bonus.Kind = e["kind"]
			var col := BonusIcons.color_of(kind)
			var at := Vector2(sim.paddle_x, C.PADDLE_Y - 12)
			# Названия пойманных подряд бонусов складываются стопкой, а не друг на друга.
			var stacked := 0
			for p in _popups:
				if p.get("name", false) and p["t"] < 0.7:
					stacked += 1
			_popups.append({"p": Vector2(sim.paddle_x, C.PADDLE_Y - 58 - stacked * 30), "text": Bonus.NAMES[kind].to_upper(),
				"t": 0.0, "life": 1.5, "c": col.lerp(Color.WHITE, 0.25), "size": 24, "w": 420.0, "name": true})
			_rings.append({"p": at, "t": 0.0, "life": 0.45, "c": col, "r0": 10.0, "r1": 110.0})
			_spawn_sparks(at, col, 20, 300.0)
			_paddle_flash = 0.3
			_paddle_flash_color = col
			match kind:
				Bonus.Kind.MULTI:
					for ball in sim.balls:
						_rings.append({"p": ball.pos, "t": 0.0, "life": 0.35, "c": C.COLOR_MAGENTA, "r0": 4.0, "r1": 40.0})
				Bonus.Kind.LIFE:
					var lp := Vector2(C.FIELD_SIZE.x - C.WALL - 14 - (mini(sim.lives, C.MAX_LIVES) - 1) * 30, 40)
					_rings.append({"p": lp, "t": 0.0, "life": 0.6, "c": C.COLOR_LIME, "r0": 6.0, "r1": 60.0})
					_spawn_sparks(lp, C.COLOR_LIME, 14, 200.0)
				Bonus.Kind.BIG, Bonus.Kind.SMALL, Bonus.Kind.PIERCE, Bonus.Kind.RESET:
					for ball in sim.balls:
						_rings.append({"p": ball.pos, "t": 0.0, "life": 0.35, "c": col, "r0": 4.0, "r1": 36.0})
				Bonus.Kind.WARP:
					_warp_flash = 1.0
		Simulation.Ev.BALL_REMOVED:
			_rings.append({"p": pos, "t": 0.0, "life": 0.4, "c": BonusIcons.NEGATIVE_COLOR, "r0": 4.0, "r1": 46.0})
			_spawn_sparks(pos, BonusIcons.NEGATIVE_COLOR, 16, 260.0)
		Simulation.Ev.LASER_FIRE:
			for x in [e["left"], e["right"]]:
				_spawn_sparks(Vector2(x, pos.y - 6), LASER_COLOR, 4, 120.0)
		Simulation.Ev.LASER_HIT:
			_spawn_sparks(pos, LASER_COLOR, 6, 180.0)
		Simulation.Ev.NET_SAVE:
			_net_flash = 1.0
			_rings.append({"p": pos, "t": 0.0, "life": 0.4, "c": C.COLOR_CYAN, "r0": 6.0, "r1": 70.0})
			_spawn_sparks(pos, C.COLOR_CYAN, 24, 320.0)
		Simulation.Ev.BRICKS_DROPPED:
			if not e["blocked"]:
				_drop_offset = C.BRICK_SIZE.y
		Simulation.Ev.WARP_EXIT:
			_warp_flash = 1.5
			for i in 4:
				_rings.append({"p": pos, "t": -i * 0.08, "life": 0.6, "c": Color.WHITE if i % 2 == 0 else BonusIcons.POSITIVE_COLOR, "r0": 10.0, "r1": 160.0})
			_spawn_sparks(pos, Color.WHITE, 30, 380.0)
		Simulation.Ev.METAL_HIT:
			_flashes[e["brick"]] = 0.12
			_spawn_sparks(pos, Color.WHITE, 5, 200.0)
		Simulation.Ev.BRICK_DESTROYED:
			var brick: SimBrick = e["brick"]
			var color := brick_color(brick)
			_flashes.erase(brick)
			_spawn_shards(brick.rect, color)
			_spawn_sparks(pos, color, 12, 260.0)
			_rings.append({"p": pos, "t": 0.0, "life": 0.35, "c": color, "r0": 6.0, "r1": 46.0})
			_popup(pos, e.get("points", 0), color)
		Simulation.Ev.PADDLE:
			_paddle_flash = 0.25
			_paddle_flash_color = Color.WHITE
			_rings.append({"p": pos + Vector2(0, 6), "t": 0.0, "life": 0.3, "c": C.COLOR_CYAN, "r0": 4.0, "r1": 30.0})
		Simulation.Ev.WALL:
			_spawn_sparks(pos, C.COLOR_CYAN, 3, 120.0)
		Simulation.Ev.LAUNCH:
			_rings.append({"p": pos, "t": 0.0, "life": 0.4, "c": C.COLOR_MAGENTA, "r0": 8.0, "r1": 60.0})
		Simulation.Ev.LIFE_LOST:
			_damage_flash = 1.0
			_trails.clear()
			_spawn_sparks(pos, C.COLOR_MAGENTA, 24, 320.0)
		Simulation.Ev.LEVEL_CLEARED:
			for i in 6:
				var p := Vector2(randf_range(120, 600), randf_range(250, 700))
				var col: Color = row_colors[i % row_colors.size()]
				_rings.append({"p": p, "t": -i * 0.12, "life": 0.6, "c": col, "r0": 10.0, "r1": 120.0})
				_spawn_sparks(p, col, 20, 300.0)


func brick_color(brick: SimBrick) -> Color:
	match brick.type:
		SimBrick.Type.STRONG:
			return STRONG_COLOR
		SimBrick.Type.GOLD:
			return C.COLOR_GOLD
		SimBrick.Type.METAL:
			return C.COLOR_CHROME
		SimBrick.Type.EXPLOSIVE:
			return EXPLOSIVE_COLOR
		SimBrick.Type.INVISIBLE:
			return HOLO_COLOR
		SimBrick.Type.ELECTRIC:
			return ELECTRIC_COLOR
	return row_colors[brick.base_row % row_colors.size()]


func _process(delta: float) -> void:
	_time += delta
	_chain_popup = null
	_paddle_flash = maxf(0.0, _paddle_flash - delta)
	_damage_flash = maxf(0.0, _damage_flash - delta * 2.5)
	_net_flash = maxf(0.0, _net_flash - delta * 2.0)
	_warp_flash = maxf(0.0, _warp_flash - delta * 2.0)
	if sim:
		_paddle_w = move_toward(_paddle_w, sim.paddle_width, delta * 500.0)
		_fog = move_toward(_fog, 1.0 if sim.is_active(Bonus.Kind.FOG) else 0.0, delta * 2.0)
	_drop_offset = move_toward(_drop_offset, 0.0, delta * C.BRICK_SIZE.y * 4.0)
	for timers in [_flashes, _glitches]:
		for brick in timers.keys():
			timers[brick] -= delta
			if timers[brick] <= 0.0:
				timers.erase(brick)
	if not paused:
		_update_particles(delta)
		_update_trails()
	queue_redraw()
	_fx.queue_redraw()
	_overlay.queue_redraw()


# --- Эффекты -------------------------------------------------------------

func _spawn_sparks(pos: Vector2, color: Color, count: int, speed: float) -> void:
	for i in count:
		if _sparks.size() >= MAX_SPARKS:
			_sparks.pop_front()
		var v := Vector2.from_angle(randf() * TAU) * randf_range(speed * 0.3, speed)
		_sparks.append({"p": pos, "v": v, "c": color, "t": 0.0, "life": randf_range(0.3, 0.65), "s": randf_range(8.0, 16.0)})


func _spawn_shards(rect: Rect2, color: Color) -> void:
	for i in 7:
		if _shards.size() >= MAX_SHARDS:
			_shards.pop_front()
		var p := rect.position + Vector2(randf() * rect.size.x, randf() * rect.size.y)
		var v := (p - rect.get_center()).normalized() * randf_range(60.0, 200.0) + Vector2(0, -60)
		_shards.append({
			"p": p, "v": v, "c": color, "t": 0.0, "life": randf_range(0.5, 0.9),
			"rot": randf() * TAU, "spin": randf_range(-12.0, 12.0), "s": randf_range(3.0, 7.0),
		})


func _popup(pos: Vector2, points: int, color: Color) -> void:
	if points <= 0:
		return
	# Очки за кирпичи, разрушенные взрывом, складываются в одну крупную надпись.
	if _chain_popup != null:
		_chain_popup["points"] += points
		_chain_popup["text"] = "+%d" % _chain_popup["points"]
		_chain_popup["t"] = 0.0
		return
	_popups.append({"p": pos, "text": "+%d" % points, "t": 0.0, "life": 0.8, "c": color.lerp(Color.WHITE, 0.4), "size": 18})


func _update_particles(delta: float) -> void:
	for list in [_sparks, _shards]:
		for i in range(list.size() - 1, -1, -1):
			var p: Dictionary = list[i]
			p["t"] += delta
			if p["t"] >= p["life"]:
				list.remove_at(i)
				continue
			p["v"] = p["v"] * (1.0 - 2.0 * delta) + Vector2(0, 420) * delta
			p["p"] += p["v"] * delta
			if p.has("rot"):
				p["rot"] += p["spin"] * delta
	for b in _bolts:
		b["re"] -= delta
		if b["re"] <= 0.0:
			b["re"] = BOLT_REGEN
			b["pts"] = _make_bolt(b["a"], b["b"])
	for list in [_rings, _popups, _blasts, _bolts]:
		for i in range(list.size() - 1, -1, -1):
			list[i]["t"] += delta
			if list[i]["t"] >= list[i]["life"]:
				list.remove_at(i)


## Ломаная молнии от a к b: смещение средних точек, 5 уровней деления.
func _make_bolt(a: Vector2, b: Vector2, rough := 0.22) -> PackedVector2Array:
	var pts: Array[Vector2] = [a, b]
	var amp := a.distance_to(b) * rough
	for level in 5:
		var next: Array[Vector2] = [pts[0]]
		for i in pts.size() - 1:
			var p: Vector2 = pts[i]
			var q: Vector2 = pts[i + 1]
			var n := (q - p).orthogonal().normalized()
			next.append((p + q) * 0.5 + n * randf_range(-amp, amp))
			next.append(q)
		pts = next
		amp *= 0.5
	return PackedVector2Array(pts)


## Рисует молнию: широкий цветной ореол, яркая середина, белая сердцевина.
func _draw_bolt(f: CanvasItem, pts: PackedVector2Array, color: Color, alpha: float, width := 1.0) -> void:
	if pts.size() < 2:
		return
	f.draw_polyline(pts, Color(color, 0.22 * alpha), 9.0 * width, true)
	f.draw_polyline(pts, Color(color, 0.7 * alpha), 3.5 * width, true)
	f.draw_polyline(pts, Color(1, 1, 1, 0.95 * alpha), 1.4 * width, true)


## Молния, сужающаяся от начала (ядро) к концу (край): толщина каждого отрезка убывает.
func _draw_tapered_bolt(f: CanvasItem, pts: PackedVector2Array, color: Color, alpha: float, width := 1.0) -> void:
	var n := pts.size() - 1
	for i in n:
		var w := width * lerpf(1.0, 0.15, float(i) / n)
		f.draw_line(pts[i], pts[i + 1], Color(color, 0.25 * alpha), 8.0 * w, true)
		f.draw_line(pts[i], pts[i + 1], Color(color, 0.7 * alpha), 3.2 * w, true)
		f.draw_line(pts[i], pts[i + 1], Color(1, 1, 1, 0.95 * alpha), 1.3 * w, true)

func _update_trails() -> void:
	var alive := {}
	for ball in sim.balls:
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


func _draw_popups() -> void:
	var o := _overlay
	for p in _popups:
		if p["text"] == "":
			continue
		var k: float = p["t"] / p["life"]
		var size: int = p["size"]
		var w: float = p.get("w", 120.0)
		var center_x: float = p["p"].x
		if w > 200.0:
			# Длинные надписи (названия бонусов) не вылезают за стены.
			center_x = clampf(center_x, C.WALL + 150.0, C.FIELD_SIZE.x - C.WALL - 150.0)
		var pos := Vector2(center_x - w * 0.5, p["p"].y + size * 0.35 - 36.0 * k)
		var col := Color(p["c"], (1.0 - k * k) * (0.35 if paused else 1.0))
		o.draw_string_outline(_font, pos, p["text"], HORIZONTAL_ALIGNMENT_CENTER, w, size, 6, Color(C.COLOR_BG, col.a))
		o.draw_string(_font, pos, p["text"], HORIZONTAL_ALIGNMENT_CENTER, w, size, col)


# --- Обычный слой --------------------------------------------------------

func _draw() -> void:
	if sim == null:
		return
	# Затемнение под игровой областью и полосой HUD (фон города просвечивает чуть-чуть).
	draw_rect(Rect2(Vector2(C.WALL, 0), Vector2(C.FIELD_SIZE.x - C.WALL * 2, C.FIELD_SIZE.y)), Color(C.COLOR_BG, 0.86))
	_draw_frame()

	draw_set_transform(Vector2(0, -_drop_offset))
	for brick in sim.bricks:
		if brick.alive:
			_draw_brick(brick)
	draw_set_transform(Vector2.ZERO)

	for s in _shards:
		var k: float = 1.0 - s["t"] / s["life"]
		var size: float = s["s"]
		var xf := Transform2D(s["rot"], s["p"])
		var pts := PackedVector2Array([
			xf * Vector2(-size, -size * 0.4), xf * Vector2(size, -size * 0.2),
			xf * Vector2(size * 0.3, size * 0.5), xf * Vector2(-size * 0.7, size * 0.3)])
		draw_colored_polygon(pts, Color(s["c"], 0.85 * k))

	_draw_fog()

	for cap in sim.capsules:
		_draw_capsule(cap)

	var pr := _paddle_draw_rect()
	if sim.is_active(Bonus.Kind.INVERT):
		# Инверсия: планка «сбоит» — пурпурный тон и дрожание.
		var jitter := Vector2(randf_range(-2.0, 2.0), 0)
		_draw_paddle(Rect2(pr.position + jitter, pr.size), Color(1.0, 0.55, 0.85))
	else:
		_draw_paddle(pr, Color.WHITE)
	if sim.is_active(Bonus.Kind.LASER):
		for x in [pr.position.x + Simulation.LASER_INSET, pr.end.x - Simulation.LASER_INSET]:
			draw_rect(Rect2(x - 3.0, pr.position.y - 9.0, 6.0, 11.0), Color(0.25, 0.05, 0.12))
			draw_rect(Rect2(x - 2.0, pr.position.y - 9.0, 4.0, 4.0), LASER_COLOR)

	for ball in sim.balls:
		var size := BALL_TEX_SIZE * ball.radius / BALL_TEX_RADIUS
		var tex := TEX_BALL_PIERCE if ball.pierce else TEX_BALL
		draw_texture_rect(tex, Rect2(ball.pos - Vector2(size, size) * 0.5, Vector2(size, size)), false)

	_draw_effect_chips()

	# Жизни — справа в полосе HUD.
	for i in mini(sim.lives, C.MAX_LIVES):
		var center := Vector2(C.FIELD_SIZE.x - C.WALL - 14 - i * 30, 40)
		draw_texture_rect(TEX_LIFE, Rect2(center - Vector2(14, 14), Vector2(28, 28)), false)

	if paused:
		draw_rect(Rect2(Vector2.ZERO, C.FIELD_SIZE), Color(C.COLOR_BG, 0.65))


func _paddle_draw_rect() -> Rect2:
	return Rect2(sim.paddle_x - _paddle_w * 0.5, C.PADDLE_Y - C.PADDLE_HEIGHT * 0.5, _paddle_w, C.PADDLE_HEIGHT)


func _draw_capsule(cap: SimCapsule) -> void:
	var disguised := sim.is_active(Bonus.Kind.DISGUISE)
	var col := BonusIcons.capsule_color(cap.kind, disguised)
	var size := Simulation.CAPSULE_SIZE + Vector2(CAPSULE_PAD, CAPSULE_PAD) * 2.0
	var tilt := 0.1 * sin(_time * 5.0 + cap.pos.x * 0.05)
	draw_set_transform(cap.pos, tilt)
	draw_texture_rect(TEX_CAPSULE, Rect2(-size * 0.5, size), false, col)
	draw_texture_rect(TEX_CAPSULE_CORE, Rect2(-size * 0.5, size), false, Color(1, 1, 1, 0.8))
	BonusIcons.draw(self, BonusIcons.capsule_icon(cap.kind, disguised), Vector2.ZERO, CAPSULE_ICON, Color.WHITE, 2.2, _font)
	draw_set_transform(Vector2.ZERO)


## Туман: верхняя часть поля затянута, кирпичи едва видны; по нему плывут тёмные клубы.
func _draw_fog() -> void:
	if _fog <= 0.0:
		return
	var pr := C.PLAY_RECT
	var a := 0.9 * _fog
	var bg := C.COLOR_BG
	draw_rect(Rect2(pr.position, Vector2(pr.size.x, FOG_SOLID_Y - pr.position.y)), Color(bg, a))
	var pts := PackedVector2Array([
		Vector2(pr.position.x, FOG_SOLID_Y), Vector2(pr.end.x, FOG_SOLID_Y),
		Vector2(pr.end.x, FOG_FADE_Y), Vector2(pr.position.x, FOG_FADE_Y)])
	var cols := PackedColorArray([Color(bg, a), Color(bg, a), Color(bg, 0.0), Color(bg, 0.0)])
	draw_polygon(pts, cols)
	for i in 8:
		var speed := 14.0 + (i % 3) * 9.0
		var x := pr.position.x + fmod(i * 157.0 + _time * speed, pr.size.x + 240.0) - 120.0
		var y := 240.0 + (i * 71) % 420 + 18.0 * sin(_time * 0.6 + i)
		var sz := 240.0 + (i % 4) * 50.0
		draw_texture_rect(TEX_SPARK, Rect2(Vector2(x, y) - Vector2(sz, sz * 0.6) * 0.5, Vector2(sz, sz * 0.6)), false, Color(0.16, 0.1, 0.26, 0.55 * _fog))


## Активные временные эффекты: значок и полоска оставшегося времени под планкой.
func _draw_effect_chips() -> void:
	var kinds: Array = []
	for k in Bonus.POSITIVE + Bonus.NEGATIVE:
		if sim.effects.has(k):
			kinds.append(k)
	if kinds.is_empty():
		return
	var gap := 6.0
	var total := kinds.size() * CHIP_SIZE.x + (kinds.size() - 1) * gap
	var x := C.FIELD_SIZE.x * 0.5 - total * 0.5
	for kind in kinds:
		var col := BonusIcons.color_of(kind)
		var left: float = sim.effects[kind]
		var frac := clampf(left / Bonus.DURATION[kind], 0.0, 1.0)
		var r := Rect2(Vector2(x, CHIP_Y - CHIP_SIZE.y * 0.5), CHIP_SIZE)
		# Последние 2 с значок мигает — эффект вот-вот кончится.
		var alpha := 1.0 if left > 2.0 else 0.45 + 0.55 * absf(sin(_time * 10.0))
		draw_rect(r, Color(C.COLOR_BG, 0.85 * alpha))
		draw_rect(r, Color(col, 0.8 * alpha), false, 1.5)
		BonusIcons.draw(self, kind, r.get_center() - Vector2(0, 2), 7.0, Color(1, 1, 1, alpha), 1.8, _font)
		draw_rect(Rect2(r.position + Vector2(3, r.size.y - 4), Vector2((r.size.x - 6) * frac, 2)), Color(col, alpha))
		x += CHIP_SIZE.x + gap


func _draw_frame() -> void:
	draw_texture_rect(TEX_FRAME_TL, Rect2(-16, 64, 88, 88), false)
	draw_texture_rect(TEX_FRAME_TOP, Rect2(72, 64, C.FIELD_SIZE.x - 144, 88), false)
	draw_texture_rect(TEX_FRAME_TR, Rect2(C.FIELD_SIZE.x - 72, 64, 88, 88), false)
	draw_texture_rect(TEX_FRAME_LEFT, Rect2(-16, 152, 88, C.FIELD_SIZE.y - 152), false)
	draw_texture_rect(TEX_FRAME_RIGHT, Rect2(C.FIELD_SIZE.x - 72, 152, 88, C.FIELD_SIZE.y - 152), false)


func _draw_brick(brick: SimBrick) -> void:
	var r := brick.rect.grow(BRICK_PAD)
	match brick.type:
		SimBrick.Type.GOLD:
			draw_texture_rect(TEX_GOLD, r, false)
		SimBrick.Type.METAL:
			draw_texture_rect(TEX_METAL, r, false)
		SimBrick.Type.EXPLOSIVE:
			draw_texture_rect(TEX_EXPLOSIVE, r, false)
		SimBrick.Type.ELECTRIC:
			draw_texture_rect(TEX_ELECTRIC, r, false)
		SimBrick.Type.INVISIBLE:
			# Скрытый не рисуется (проступает только под лучом сканера, см. _draw_fx);
			# проявленный — мерцающая голограмма.
			if brick.revealed:
				var flicker := 0.78 + 0.12 * sin(_time * 23.0 + brick.col * 1.7) + 0.1 * sin(_time * 7.0 + brick.row)
				draw_texture_rect(TEX_HOLO, r, false, Color(1, 1, 1, flicker))
		SimBrick.Type.STRONG:
			draw_texture_rect(TEX_BRICK, r, false, STRONG_COLOR)
			if brick.max_hp >= 3:
				draw_texture_rect(TEX_ARMOR[brick.max_hp - 3], r, false, STRONG_COLOR.lerp(Color.WHITE, 0.45))
			draw_texture_rect(TEX_BRICK_CORE, r, false, Color(1, 1, 1, 0.85))
			var crack := crack_level(brick.hp, brick.max_hp)
			if crack > 0:
				draw_texture_rect(TEX_CRACKS[crack - 1], r, false)
		_:
			draw_texture_rect(TEX_BRICK, r, false, brick_color(brick))
			draw_texture_rect(TEX_BRICK_CORE, r, false, Color(1, 1, 1, 0.85))


## Стадия трещин 0…3 по доле потерянной прочности.
static func crack_level(hp: int, max_hp: int) -> int:
	if hp >= max_hp:
		return 0
	var lost := float(max_hp - hp) / max_hp
	return clampi(roundi(lost * 4.0), 1, 3)


## Планка из трёх фрагментов текстуры: торцы не растягиваются, середина — растягивается.
func _draw_paddle(rect: Rect2, modulate_color: Color, target: CanvasItem = self) -> void:
	var s := TEX_PADDLE.get_width() / PADDLE_TEX_W
	var full_w := rect.size.x + PADDLE_PAD * 2.0
	var cap_w := minf(PADDLE_CAP, full_w * 0.5)
	var mid_w := full_w - cap_w * 2.0
	var pos := rect.position - Vector2(PADDLE_PAD, PADDLE_PAD)
	var h := PADDLE_TEX_H
	target.draw_texture_rect_region(TEX_PADDLE, Rect2(pos, Vector2(cap_w, h)),
		Rect2(0, 0, cap_w * s, h * s), modulate_color)
	if mid_w > 0.0:
		target.draw_texture_rect_region(TEX_PADDLE, Rect2(pos + Vector2(cap_w, 0), Vector2(mid_w, h)),
			Rect2(PADDLE_CAP * s, 0, PADDLE_MID * s, h * s), modulate_color)
	target.draw_texture_rect_region(TEX_PADDLE, Rect2(pos + Vector2(cap_w + mid_w, 0), Vector2(cap_w, h)),
		Rect2((PADDLE_TEX_W - cap_w) * s, 0, cap_w * s, h * s), modulate_color)


# --- Аддитивный слой ------------------------------------------------------

func _draw_fx() -> void:
	if sim == null:
		return
	var f := _fx

	# Всё, что привязано к кирпичам, съезжает вместе с ними при «Обвале».
	f.draw_set_transform(Vector2(0, -_drop_offset))

	# Блики на золотых кирпичах.
	for brick in sim.bricks:
		if brick.alive and brick.type == SimBrick.Type.GOLD:
			var phase := fmod(_time * 0.55 + brick.col * 0.37 + brick.row * 0.23, 1.6)
			if phase < 1.0:
				var p := brick.rect.position + Vector2(lerpf(8.0, 48.0, phase), lerpf(22.0, 6.0, phase))
				var sz := 14.0 * sin(phase * PI)
				f.draw_texture_rect(TEX_SPARK, Rect2(p - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, Color(1, 0.95, 0.7, 0.9))

	# «Дыхание» взрывных кирпичей: весь кирпич плавно разгорается ярче (аддитивная копия спрайта).
	for brick in sim.bricks:
		if brick.alive and brick.type == SimBrick.Type.EXPLOSIVE:
			var pulse := 0.5 + 0.5 * sin(_time * 4.0 + brick.col * 0.9 + brick.row * 1.3)
			f.draw_texture_rect(TEX_EXPLOSIVE, brick.rect.grow(BRICK_PAD), false, Color(1, 1, 1, 0.08 + 0.3 * pulse))

	# Электрические кирпичи: мерцание колбы и короткие дуги, пробегающие по кирпичу.
	var arc_rng := RandomNumberGenerator.new()
	var tick := floori(_time * 14.0)
	for brick in sim.bricks:
		if brick.alive and brick.type == SimBrick.Type.ELECTRIC:
			arc_rng.seed = hash(Vector3i(tick, brick.col, brick.row))
			var hum := 0.12 + 0.1 * arc_rng.randf()
			f.draw_texture_rect(TEX_ELECTRIC, brick.rect.grow(BRICK_PAD), false, Color(1, 1, 1, hum))
			if arc_rng.randf() < 0.45:
				var rc := brick.rect.grow(-4.0)
				var a := rc.get_center() + Vector2(arc_rng.randf_range(-6, 6), arc_rng.randf_range(-3, 3))
				var b := rc.position + Vector2(arc_rng.randf() * rc.size.x, arc_rng.randf() * rc.size.y)
				if arc_rng.randf() < 0.5:
					b.x = rc.position.x if b.x < a.x else rc.end.x
				var pts := PackedVector2Array([a])
				for i in range(1, 5):
					var p := a.lerp(b, i / 5.0) + Vector2(arc_rng.randf_range(-3, 3), arc_rng.randf_range(-3, 3))
					pts.append(p)
				pts.append(b)
				_draw_tapered_bolt(f, pts, ELECTRIC_COLOR, 0.8, 0.6)

	_draw_scanner(f)

	# «Глитч» проявившегося невидимого кирпича: смещённые цветные копии.
	for key in _glitches.keys():
		var brick: SimBrick = key
		if brick.alive:
			var k: float = _glitches[brick] / 0.4
			var r := brick.rect.grow(BRICK_PAD)
			var off := Vector2(randf_range(3.0, 7.0) * k, 0)
			f.draw_texture_rect(TEX_HOLO, Rect2(r.position + off, r.size), false, Color(C.COLOR_MAGENTA, 0.8 * k))
			f.draw_texture_rect(TEX_HOLO, Rect2(r.position - off, r.size), false, Color(C.COLOR_CYAN, 0.8 * k))

	# Вспышки кирпичей от удара.
	for brick in _flashes.keys():
		if brick.alive:
			var k: float = clampf(_flashes[brick] / 0.18, 0.0, 1.0)
			f.draw_texture_rect(TEX_BRICK, brick.rect.grow(BRICK_PAD), false, Color(1, 1, 1, 0.9 * k))

	f.draw_set_transform(Vector2.ZERO)

	_draw_bonus_fx(f)

	# Вспышка планки.
	if _paddle_flash > 0.0:
		_draw_paddle(_paddle_draw_rect(), Color(_paddle_flash_color, _paddle_flash * 2.5), f)

	# Следы шариков (замедление — голубые, ускорение — красные).
	var trail_col := C.COLOR_MAGENTA
	if sim.is_active(Bonus.Kind.SLOW):
		trail_col = SLOW_TRAIL
	elif sim.is_active(Bonus.Kind.FAST):
		trail_col = FAST_TRAIL
	for ball in sim.balls:
		var trail: Array = _trails.get(ball, [])
		var col := Color(1.0, 0.45, 0.1) if ball.pierce else trail_col
		for i in trail.size():
			var k := 1.0 - float(i + 1) / (TRAIL_LENGTH + 1)
			var sz := ball.radius * 2.6 * (0.35 + 0.65 * k)
			f.draw_texture_rect(TEX_SPARK, Rect2(trail[i] - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, Color(col, 0.55 * k))

	for s in _sparks:
		var k: float = 1.0 - s["t"] / s["life"]
		var sz: float = s["s"] * (0.4 + 0.6 * k)
		f.draw_texture_rect(TEX_SPARK, Rect2(s["p"] - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, Color(s["c"], k))

	for r in _rings:
		if r["t"] < 0.0:
			continue
		var k: float = r["t"] / r["life"]
		var radius: float = lerpf(r["r0"], r["r1"], 1.0 - (1.0 - k) * (1.0 - k))
		var sz := RING_TEX_SIZE * radius / RING_TEX_RADIUS
		f.draw_texture_rect(TEX_RING, Rect2(r["p"] - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, Color(r["c"], 0.9 * (1.0 - k)))

	# Вспышки взрывов.
	for b in _blasts:
		var k: float = b["t"] / b["life"]
		var sz := 150.0 * (0.4 + 0.6 * k)
		f.draw_texture_rect(TEX_SPARK, Rect2(b["p"] - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, Color(EXPLOSIVE_COLOR, 0.9 * (1.0 - k)))
		var core := 70.0 * (1.0 - k)
		f.draw_texture_rect(TEX_SPARK, Rect2(b["p"] - Vector2(core, core) * 0.5, Vector2(core, core)), false, Color(1, 0.95, 0.7, 1.0 - k))

	# Молнии электрического разряда.
	for b in _bolts:
		if b["t"] < 0.0:
			continue
		var k: float = b["t"] / b["life"]
		var alpha := 1.0 - k * k
		_draw_bolt(f, b["pts"], ELECTRIC_COLOR, alpha)
		var end_sz := 34.0 * (1.0 - k)
		f.draw_texture_rect(TEX_SPARK, Rect2(b["b"] - Vector2(end_sz, end_sz) * 0.5, Vector2(end_sz, end_sz)), false, Color(ELECTRIC_COLOR, alpha))
	if not _bolts.is_empty():
		var src: Vector2 = _bolts[0]["a"]
		var k0: float = clampf(_bolts[0]["t"] / BOLT_LIFE, 0.0, 1.0)
		var sz := 90.0 * (1.0 - k0 * 0.5)
		f.draw_texture_rect(TEX_SPARK, Rect2(src - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, Color(ELECTRIC_COLOR, 0.8 * (1.0 - k0)))

	if _damage_flash > 0.0:
		f.draw_rect(Rect2(Vector2.ZERO, C.FIELD_SIZE), Color(0.6, 0.0, 0.25, 0.35 * _damage_flash))


## Эффекты бонусов в аддитивном слое: лучи лазера, липкая планка, магнит, сетка, варп, свечение капсул.
func _draw_bonus_fx(f: CanvasItem) -> void:
	var pr := _paddle_draw_rect()

	var disguised := sim.is_active(Bonus.Kind.DISGUISE)
	for cap in sim.capsules:
		var sz := 64.0 + 8.0 * sin(_time * 6.0 + cap.pos.y * 0.02)
		f.draw_texture_rect(TEX_SPARK, Rect2(cap.pos - Vector2(sz, sz * 0.6) * 0.5, Vector2(sz, sz * 0.6)), false,
			Color(BonusIcons.capsule_color(cap.kind, disguised), 0.35))

	for s in sim.shots:
		var top := s.pos
		var beam := Rect2(top.x - 1.0, top.y, 2.0, 22.0)
		f.draw_rect(beam.grow_individual(4.0, 3.0, 4.0, 0.0), Color(LASER_COLOR, 0.25))
		f.draw_rect(beam.grow_individual(1.0, 1.0, 1.0, 0.0), Color(LASER_COLOR, 0.8))
		f.draw_rect(beam, Color(1, 0.9, 0.95))
	if sim.is_active(Bonus.Kind.LASER):
		for x in [pr.position.x + Simulation.LASER_INSET, pr.end.x - Simulation.LASER_INSET]:
			var g := 14.0 + 4.0 * sin(_time * 12.0)
			f.draw_texture_rect(TEX_SPARK, Rect2(Vector2(x, pr.position.y - 8.0) - Vector2(g, g) * 0.5, Vector2(g, g)), false, Color(LASER_COLOR, 0.7))

	if sim.is_active(Bonus.Kind.STICKY):
		var glue := 0.55 + 0.25 * sin(_time * 5.0)
		f.draw_line(pr.position + Vector2(6, 0), Vector2(pr.end.x - 6, pr.position.y), Color(STICKY_COLOR, glue), 3.0, true)
		f.draw_line(pr.position + Vector2(6, 0), Vector2(pr.end.x - 6, pr.position.y), Color(STICKY_COLOR, glue * 0.3), 9.0, true)

	if sim.is_active(Bonus.Kind.MAGNET):
		# Силовые дуги стягиваются к планке.
		var c := Vector2(sim.paddle_x, pr.position.y + 6.0)
		for i in 3:
			var k := fmod(_time * 0.9 + i / 3.0, 1.0)
			var radius := lerpf(110.0, 24.0, k)
			f.draw_arc(c, radius, PI + 0.45, TAU - 0.45, 28, Color(MAGNET_COLOR, 0.45 * sin(k * PI)), 2.5, true)

	if sim.net or _net_flash > 0.0:
		var a := 0.55 + 0.15 * sin(_time * 3.0) if sim.net else 0.0
		a = maxf(a, _net_flash)
		var y := Simulation.NET_Y
		var x0 := C.PLAY_RECT.position.x
		var x1 := C.PLAY_RECT.end.x
		f.draw_line(Vector2(x0, y), Vector2(x1, y), Color(C.COLOR_CYAN, 0.2 * a), 10.0, true)
		f.draw_line(Vector2(x0, y), Vector2(x1, y), Color(C.COLOR_CYAN, 0.8 * a), 2.0, true)
		var zig := PackedVector2Array()
		var n := 24
		for i in n + 1:
			zig.append(Vector2(lerpf(x0, x1, float(i) / n), y + (-4.0 if i % 2 == 0 else 4.0)))
		f.draw_polyline(zig, Color(C.COLOR_CYAN, 0.35 * a), 1.2, true)

	if sim.is_active(Bonus.Kind.WARP) or _warp_flash > 0.0:
		# Проход в правой стене на уровне планки: светящаяся щель и бегущие к ней шевроны.
		var open := 1.0 if sim.is_active(Bonus.Kind.WARP) else 0.0
		var a := maxf(open * (0.75 + 0.25 * sin(_time * 8.0)), minf(_warp_flash, 1.0))
		var wx := C.PLAY_RECT.end.x
		var gate := Rect2(wx - 3.0, C.PADDLE_Y - 70.0, 30.0, 120.0)
		f.draw_texture_rect(TEX_SPARK, Rect2(gate.position - Vector2(30, 30), gate.size + Vector2(60, 60)), false, Color(BonusIcons.POSITIVE_COLOR, 0.5 * a))
		f.draw_rect(Rect2(wx - 2.0, gate.position.y, 4.0, gate.size.y), Color(1, 1, 1, 0.9 * a))
		if open > 0.0:
			for i in 4:
				var k := fmod(_time * 1.6 + i * 0.25, 1.0)
				var cx := lerpf(wx - 170.0, wx - 20.0, k)
				var ca := sin(k * PI) * 0.8
				f.draw_polyline(PackedVector2Array([Vector2(cx - 9, C.PADDLE_Y - 14), Vector2(cx, C.PADDLE_Y), Vector2(cx - 9, C.PADDLE_Y + 14)]),
					Color(BonusIcons.POSITIVE_COLOR, ca), 3.0, true)

	if sim.is_active(Bonus.Kind.INVERT):
		var off := Vector2(randf_range(3.0, 6.0), 0)
		_draw_paddle(Rect2(pr.position + off, pr.size), Color(C.COLOR_MAGENTA, 0.35), f)
		_draw_paddle(Rect2(pr.position - off, pr.size), Color(C.COLOR_CYAN, 0.35), f)

	# Лёгкая подсветка тумана снизу, чтобы граница не была «мёртвой».
	if _fog > 0.0:
		f.draw_rect(Rect2(C.PLAY_RECT.position.x, FOG_SOLID_Y - 4.0, C.PLAY_RECT.size.x, 3.0), Color(0.5, 0.35, 0.8, 0.08 * _fog))


## Луч сканера: раз в SCAN_PERIOD секунд проходит сверху вниз; скрытые невидимые
## кирпичи на миг проступают, когда луч проходит через их ряд.
func _draw_scanner(f: CanvasItem) -> void:
	var hidden: Array[SimBrick] = []
	for brick in sim.bricks:
		if brick.alive and brick.type == SimBrick.Type.INVISIBLE and not brick.revealed:
			hidden.append(brick)
	if hidden.is_empty():
		return
	var t := fmod(_time, SCAN_PERIOD)
	if t > SCAN_DURATION:
		return
	var k := t / SCAN_DURATION
	var top := C.GRID_ORIGIN.y - 30.0
	var bottom := C.GRID_ORIGIN.y + C.GRID_MAX_ROWS * C.BRICK_SIZE.y
	var y := lerpf(top, bottom, k)
	var fade := sin(k * PI)
	var pr := C.PLAY_RECT
	f.draw_rect(Rect2(pr.position.x, y - 10.0, pr.size.x, 20.0), Color(HOLO_COLOR, 0.05 * fade))
	f.draw_rect(Rect2(pr.position.x, y - 1.0, pr.size.x, 2.0), Color(HOLO_COLOR, 0.35 * fade))
	for brick in hidden:
		var a := clampf(1.0 - absf(brick.rect.get_center().y - y) / 40.0, 0.0, 1.0)
		if a > 0.0:
			f.draw_texture_rect(TEX_HOLO, brick.rect.grow(BRICK_PAD), false, Color(1, 1, 1, 0.55 * a * fade))
