class_name LevelGenerator
extends RefCounted
## Генератор уровней бесконечного режима (docs/GDD.md, раздел 14).
## Уровень полностью определяется номером и зерном партии: одинаковые — одинаковый уровень
## (например, после «Начать уровень заново»).
##
## Шаг 1 — форма по одному из шаблонов (обычно зеркально-симметричная).
## Шаг 2 — материалы: крепкие, особые и металл — по сложности, слабее внизу, крепче вверху.
## Шаг 3 — золото, ремонт (замурованные кирпичи, лимит золотых) и бюджет работы (сумма ударов),
##         чтобы уровень не затягивался. Итог всегда проходит LevelData.validate().

const C := preload("res://scripts/core/game_config.gd")

const TEMPLATES := ["monolith", "diamond", "checkers", "wave", "frames", "columns", "clusters", "stripes", "lattice"]
const TEMPLATE_NAMES := {
	"monolith": "Монолит", "diamond": "Ромб", "checkers": "Шахматы", "wave": "Волна", "frames": "Рамки",
	"columns": "Колонны", "clusters": "Созвездие", "stripes": "Полосы", "lattice": "Решётка",
}
const PALETTE_KEYS := ["neon", "ice", "sunset", "toxic"]
const GOLD_COUNT := 4
const SPEED_MAX := 1.6

var _rng := RandomNumberGenerator.new()
var _n := 1


## Сложность по номеру уровня (с 1): скорость, шанс бонуса, доля штрафов.
static func difficulty(n: int) -> Dictionary:
	return {
		"speed": minf(1.0 + 0.025 * (n - 1), SPEED_MAX),
		"bonus_chance": maxf(0.05, 0.10 - 0.002 * (n - 1)),
		"negative_share": minf(0.5, 0.33 + 0.006 * (n - 1)),
	}


## Сумма ударов, нужных на уровень (крепкий-4 — 4 и т. д.), — не больше этого.
static func work_budget(n: int) -> int:
	return mini(80 + 5 * n, 190)


## Уровень номер n (с 1) для партии с зерном game_seed.
static func generate(n: int, game_seed: int) -> LevelData:
	var g := LevelGenerator.new()
	return g._generate(n, game_seed)


func _generate(n: int, game_seed: int) -> LevelData:
	_n = maxi(n, 1)
	_rng.seed = hash([game_seed, _n])
	# Шаблоны идут «мешком»: в каждой девятке секторов все 9 по разу, в случайном порядке.
	# Шаблон, давший слишком мало кирпичей, сначала пробуется с бо́льшим числом рядов,
	# потом заменяется следующим из мешка.
	var bag := _template_bag(game_seed, (_n - 1) / TEMPLATES.size())
	var base_rows := clampi(6 + _n / 3 + _rng.randi_range(-1, 1), 5, 13)
	var template := ""
	var grid := []
	for attempt in 12:
		template = bag[((_n - 1) + attempt / 3) % bag.size()]
		var rows := clampi(base_rows + (attempt % 3) * 2, 5, 13)
		grid = _materials(_shape(template, rows), rows)
		if _brick_count(grid) >= min_bricks(_n):
			break
	var top_gap := _rng.randi_range(0, 2)
	_place_gold(grid)
	var level := LevelData.new()
	var d := difficulty(_n)
	level.name = "Сектор %d · %s" % [_n, TEMPLATE_NAMES[template]]
	level.author = "Генератор"
	level.speed = snappedf(d["speed"], 0.01)
	level.bonus_chance = snappedf(d["bonus_chance"], 0.001)
	level.negative_share = snappedf(d["negative_share"], 0.01)
	level.palette = PALETTE_KEYS[(_n - 1) % PALETTE_KEYS.size()]
	var out := PackedStringArray()
	for i in top_gap:
		out.append(".".repeat(C.GRID_COLS))
	for r in grid:
		out.append("".join(r))
	level.grid = out
	_repair(level)
	return level


## Случайная перестановка шаблонов для девятки секторов номер block.
static func _template_bag(game_seed: int, block: int) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = hash([game_seed, block, "templates"])
	var bag := TEMPLATES.duplicate()
	for i in range(bag.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var t = bag[i]
		bag[i] = bag[j]
		bag[j] = t
	return bag


# --- Шаг 1: форма -------------------------------------------------------------

## Маска формы: rows × 12 (true — кирпич). Строится левая половина и отражается.
func _shape(template: String, rows: int) -> Array:
	var m := []
	for r in rows:
		var line := []
		line.resize(C.GRID_COLS)
		line.fill(false)
		m.append(line)
	var half := C.GRID_COLS / 2
	match template:
		"monolith":
			for r in rows:
				for c in half:
					m[r][c] = _rng.randf() > 0.08
		"diamond":
			var cy := (rows - 1) * 0.5
			for r in rows:
				var w := 1.0 - absf(r - cy) / (cy + 1.0)
				for c in half:
					m[r][c] = (half - c) <= ceili(w * half + 0.5)
		"checkers":
			var off := _rng.randi_range(0, 1)
			for r in rows:
				for c in half:
					m[r][c] = (r + c + off) % 2 == 0 or r % 3 == 2
		"wave":
			var periods := _rng.randf_range(1.0, 2.0)
			var amp := minf(2.0, rows / 4.0)
			var thick := maxi(3, rows / 2)
			for c in C.GRID_COLS:
				var y := roundi(amp + amp * sin((c + 0.5) / C.GRID_COLS * TAU * periods * 0.5))
				for k in thick:
					if y + k < rows:
						m[y + k][c] = true
			return m  # волна не симметрична
		"frames":
			for r in rows:
				for c in half:
					var ring := mini(mini(r, rows - 1 - r), c)
					m[r][c] = ring % 2 == 0
			# проходы в рамках
			for r in rows:
				if r % 2 == 1:
					m[r][half - 1] = true
		"columns":
			var period := _rng.randi_range(2, 3)
			for r in rows:
				for c in half:
					m[r][c] = c % period != period - 1 or r == rows - 1
		"clusters":
			for k in _rng.randi_range(4, 7):
				var cx := _rng.randi_range(0, half - 1)
				var cy2 := _rng.randi_range(0, rows - 1)
				var rad := _rng.randf_range(1.5, 3.0)
				for r in rows:
					for c in half:
						if Vector2(c - cx, (r - cy2) * 1.6).length() <= rad:
							m[r][c] = true
			for c in half:
				m[rows - 1][c] = true
		"stripes":
			for r in rows:
				var full := r % 2 == 0 or _rng.randf() < 0.3
				for c in half:
					m[r][c] = full
		"lattice":
			for r in rows:
				for c in half:
					m[r][c] = r % 3 == 0 or c % 3 == 0
	# Зеркало: правая половина — отражение левой.
	for r in rows:
		for c in half:
			m[r][C.GRID_COLS - 1 - c] = m[r][c]
	return m


# --- Шаг 2: материалы ---------------------------------------------------------

func _materials(mask: Array, rows: int) -> Array:
	var p_strong := minf(0.15 + 0.03 * _n, 0.7)
	var p_metal := 0.0 if _n < 3 else minf(0.02 + 0.004 * _n, 0.08)
	var p_explosive := 0.0 if _n < 2 else minf(0.02 + 0.003 * _n, 0.07)
	var p_electric := 0.0 if _n < 4 else minf(0.015 + 0.002 * _n, 0.05)
	var p_invisible := 0.0 if _n < 5 else minf(0.03 + 0.004 * _n, 0.12)
	var half := C.GRID_COLS / 2
	var g := []
	for r in rows:
		var line := []
		line.resize(C.GRID_COLS)
		line.fill(".")
		g.append(line)
	for r in rows:
		# Чем выше ряд, тем крепче кирпичи.
		var height := 1.0 - float(r) / maxf(rows - 1, 1)
		for c in half:
			if not mask[r][c] and not mask[r][C.GRID_COLS - 1 - c]:
				continue
			var ch := "1"
			var roll := _rng.randf()
			if roll < p_metal and r < rows - 1 and c > 0:
				ch = "M"  # не у стен — там металл образует «карманы»
			elif roll < p_metal + p_explosive:
				ch = "X"
			elif roll < p_metal + p_explosive + p_electric:
				ch = "E"
			elif roll < p_metal + p_explosive + p_electric + p_invisible:
				ch = "I"
			elif _rng.randf() < p_strong * (0.5 + height):
				ch = _strong_kind(height)
			# Зеркально (кроме несимметричной волны — там ставим по маске).
			if mask[r][c]:
				g[r][c] = ch
			if mask[r][C.GRID_COLS - 1 - c]:
				g[r][C.GRID_COLS - 1 - c] = ch
	return g


func _strong_kind(height: float) -> String:
	var top := 2
	if _n >= 4:
		top = 3
	if _n >= 9:
		top = 4
	var k := clampi(2 + roundi(_rng.randf() * height * (top - 2) + _rng.randf() * 0.6), 2, top)
	return str(k)


# --- Шаг 3: золото, ремонт, бюджет ---------------------------------------------

## Сколько кирпичей минимум (чтобы уровень не был пустым и коротким).
static func min_bricks(n: int) -> int:
	return mini(30 + 2 * n, 70)


static func _brick_count(g: Array) -> int:
	var k := 0
	for line in g:
		for ch in line:
			if ch != ".":
				k += 1
	return k


func _place_gold(g: Array) -> void:
	# Парами (зеркально) и в пределах лимита золотых.
	var allowed := mini(GOLD_COUNT, LevelData.gold_limit(_brick_count(g)))
	var cells := []
	for r in g.size():
		for c in C.GRID_COLS / 2:
			if g[r][c] in ["1", "2", "3"] and g[r][C.GRID_COLS - 1 - c] in ["1", "2", "3"]:
				cells.append(Vector2i(c, r))
	var placed := 0
	while placed + 2 <= allowed and not cells.is_empty():
		var p: Vector2i = cells[_rng.randi_range(0, cells.size() - 1)]
		cells.erase(p)
		g[p.y][p.x] = "G"
		g[p.y][C.GRID_COLS - 1 - p.x] = "G"
		placed += 2


## Привести уровень к корректному: снять металл у замурованных, уложиться в бюджет ударов
## и лимит золотых. Металл, отрезающий кирпичи, превращается в крепкий-3.
func _repair(level: LevelData) -> void:
	for attempt in 30:
		var walled := level.walled_in_bricks()
		if walled.is_empty():
			break
		for p in walled:
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var q: Vector2i = p + d
				if q.y >= 0 and q.y < level.grid.size() and q.x >= 0 and q.x < C.GRID_COLS and level.grid[q.y][q.x] == "M":
					_put_cell(level, q, "3")
					_put_mirror(level, q, "M", "3")
	_open_pockets(level)
	# Бюджет работы: самые крепкие кирпичи ослабляются, пока сумма ударов не уложится.
	var budget := work_budget(_n)
	for attempt in 400:
		var work := 0
		var strongest := []
		var top := 1
		for r in level.grid.size():
			for c in C.GRID_COLS:
				var hp := _hits(level.grid[r][c])
				work += hp
				if hp > top:
					top = hp
					strongest = [Vector2i(c, r)]
				elif hp == top and hp > 1:
					strongest.append(Vector2i(c, r))
		if work <= budget or strongest.is_empty():
			break
		var p: Vector2i = strongest[_rng.randi_range(0, strongest.size() - 1)]
		var weaker := str(top - 1) if top > 2 else "1"
		var was := level.grid[p.y][p.x]
		_put_cell(level, p, weaker)
		_put_mirror(level, p, was, weaker)
	# Лимит золотых (на маленьком уровне 4 золотых может быть много).
	var stats := level.count_bricks()
	var extra: int = stats["gold"] - LevelData.gold_limit(stats["total"])
	for r in level.grid.size():
		for c in C.GRID_COLS:
			if extra > 0 and level.grid[r][c] == "G":
				_put_cell(level, Vector2i(c, r), "1")
				extra -= 1


## «Карман»: кирпич, у которого три стороны из четырёх закрыты металлом или стеной, — шарик
## бьёт его только с одной стороны и может долго не попадать. Соседний металл становится крепким-2.
func _open_pockets(level: LevelData) -> void:
	var rows := level.grid.size()
	for r in rows:
		for c in C.GRID_COLS:
			var ch := level.grid[r][c]
			if ch == "." or ch == "M":
				continue
			var blocked := []
			var closed := 0
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var q: Vector2i = Vector2i(c, r) + d
				if q.x < 0 or q.x >= C.GRID_COLS:
					closed += 1
				elif q.y >= 0 and q.y < rows and level.grid[q.y][q.x] == "M":
					closed += 1
					blocked.append(q)
			if closed >= 3:
				for q in blocked:
					_put_cell(level, q, "2")
					_put_mirror(level, q, "M", "2")


static func _hits(ch: String) -> int:
	match ch:
		"1", "G", "X", "E":
			return 1
		"I":
			return 2
		"2", "3", "4":
			return int(ch)
	return 0


## Зеркальную клетку тоже заменить, если в ней то же, что было в p (симметрия сохраняется).
static func _put_mirror(level: LevelData, p: Vector2i, was: String, ch: String) -> void:
	var m := Vector2i(C.GRID_COLS - 1 - p.x, p.y)
	if m != p and level.grid[m.y][m.x] == was:
		_put_cell(level, m, ch)


static func _put_cell(level: LevelData, p: Vector2i, ch: String) -> void:
	var row := level.grid[p.y]
	level.grid[p.y] = row.left(p.x) + ch + row.substr(p.x + 1)
