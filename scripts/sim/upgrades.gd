class_name Upgrades
extends RefCounted
## Каталог улучшений магазина бесконечного режима (docs/GDD.md, раздел 15).
## Платят кредитами: каждое заработанное в партии очко даёт кредит, траты счёт не уменьшают.
## Уровни купленных улучшений — словарь id → уровень (0 — не куплено).

const C := preload("res://scripts/core/game_config.gd")

## id, название, описание по уровням, цены по уровням, значок (Bonus.Kind бонуса или имя своего
## значка для BonusIcons.draw_named).
## «life» — покупается сколько угодно раз (цена растёт), «revive» — одноразовое (сгорает при срабатывании).
const CATALOG := [
	{"id": "life", "name": "+1 жизнь", "desc": ["Сразу +1 жизнь (не больше 9)"], "icon": Bonus.Kind.LIFE,
		"repeat": true, "base": 2000, "step": 500},
	{"id": "wide", "name": "Широкая планка", "desc": ["Ширина планки +15 %", "Ширина планки +30 %", "Ширина планки +45 %"],
		"icon": Bonus.Kind.EXPAND, "prices": [2500, 5000, 12000]},
	{"id": "luck", "name": "Удача", "desc": ["Капсулы выпадают в 1,5 раза чаще", "Капсулы выпадают вдвое чаще"],
		"icon": "luck", "prices": [3000, 10000]},
	{"id": "filter", "name": "Фильтр штрафов", "desc": ["Штрафов среди капсул на 25 % меньше", "Штрафов среди капсул вдвое меньше"],
		"icon": "filter", "prices": [3000, 8000]},
	{"id": "brake", "name": "Тормоз", "desc": ["Шарик медленнее на 5 %", "Шарик медленнее на 10 %"],
		"icon": Bonus.Kind.SLOW, "prices": [3000, 9000]},
	{"id": "long", "name": "Долгие бонусы", "desc": ["Временные бонусы дольше на 50 %", "Временные бонусы вдвое дольше"],
		"icon": "long", "prices": [2500, 7000]},
	{"id": "short", "name": "Короткие штрафы", "desc": ["Временные штрафы вдвое короче"],
		"icon": "short", "prices": [3000]},
	{"id": "score", "name": "Множитель очков", "desc": ["Очки и кредиты ×1,25", "Очки и кредиты ×1,5"],
		"icon": Bonus.Kind.SCORE2, "prices": [4000, 14000]},
	{"id": "magnet", "name": "Вечный магнит", "desc": ["Капсулы всегда притягиваются к планке"],
		"icon": Bonus.Kind.MAGNET, "prices": [4000]},
	{"id": "laser", "name": "Лазерный старт", "desc": ["Первые 10 с каждого сектора — лазер"],
		"icon": Bonus.Kind.LASER, "prices": [4000]},
	{"id": "net", "name": "Страховка", "desc": ["Каждая жизнь — со страховочной сеткой"],
		"icon": Bonus.Kind.NET, "prices": [7000]},
	{"id": "big", "name": "Большой шарик", "desc": ["Каждая жизнь — с большим шариком (бьёт за 2)"],
		"icon": Bonus.Kind.BIG, "prices": [9000]},
	{"id": "revive", "name": "Второй шанс", "desc": ["Один раз: потеряв последнюю жизнь, продолжить с одной"],
		"icon": "revive", "prices": [12000], "consumable": true},
	{"id": "pierce", "name": "Бронебойный", "desc": ["Шарики всегда ломают металл"],
		"icon": Bonus.Kind.PIERCE, "prices": [20000]},
]


## Нарисовать значок улучшения (свой или значок бонуса).
static func draw_icon(ci: CanvasItem, id: String, c: Vector2, s: float, col: Color, w: float, font: Font) -> void:
	var icon = item(id)["icon"]
	if icon is String:
		BonusIcons.draw_named(ci, icon, c, s, col, w)
	else:
		BonusIcons.draw(ci, icon, c, s, col, w, font)


static func item(id: String) -> Dictionary:
	for it in CATALOG:
		if it["id"] == id:
			return it
	return {}


static func level_of(levels: Dictionary, id: String) -> int:
	return int(levels.get(id, 0))


## Сколько уровней у улучшения (у «+1 жизни» — без предела).
static func max_level(id: String) -> int:
	var it := item(id)
	return 1 << 20 if it.get("repeat", false) else it["prices"].size()


## Цена следующего уровня; −1 — больше купить нельзя.
static func price(id: String, levels: Dictionary) -> int:
	var it := item(id)
	var lv := level_of(levels, id)
	if it.get("repeat", false):
		return it["base"] + it["step"] * lv
	if lv >= it["prices"].size():
		return -1
	return it["prices"][lv]


## Описание того, что даст следующая покупка (или текущий уровень, если всё куплено).
static func next_desc(id: String, levels: Dictionary) -> String:
	var it := item(id)
	var descs: Array = it["desc"]
	var lv := level_of(levels, id)
	if it.get("repeat", false):
		return descs[0]
	return descs[mini(lv, descs.size() - 1)]


## Итоговые параметры партии из купленных уровней.
static func perks_for(levels: Dictionary) -> RunPerks:
	var p := RunPerks.new()
	p.paddle_width_mult = 1.0 + 0.15 * level_of(levels, "wide")
	p.bonus_chance_mult = [1.0, 1.5, 2.0][level_of(levels, "luck")]
	p.negative_share_mult = [1.0, 0.75, 0.5][level_of(levels, "filter")]
	p.speed_mult = [1.0, 0.95, 0.9][level_of(levels, "brake")]
	p.positive_duration_mult = [1.0, 1.5, 2.0][level_of(levels, "long")]
	p.negative_duration_mult = 0.5 if level_of(levels, "short") > 0 else 1.0
	p.score_mult = [1.0, 1.25, 1.5][level_of(levels, "score")]
	p.always_magnet = level_of(levels, "magnet") > 0
	p.start_laser = 10.0 if level_of(levels, "laser") > 0 else 0.0
	p.start_net = level_of(levels, "net") > 0
	p.start_ball_size = 2 if level_of(levels, "big") > 0 else 1
	p.second_chance = level_of(levels, "revive") > 0
	p.start_pierce = level_of(levels, "pierce") > 0
	return p


## Можно ли купить сейчас (хватает кредитов, не максимум; жизнь — только если меньше 9).
static func can_buy(id: String, levels: Dictionary, credits: int, lives: int) -> bool:
	var cost := price(id, levels)
	if cost < 0 or cost > credits:
		return false
	if id == "life" and lives >= C.MAX_LIVES:
		return false
	return true
