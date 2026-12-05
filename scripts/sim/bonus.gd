class_name Bonus
extends RefCounted
## Бонусы и штрафы: виды, веса выпадения, длительности, названия (docs/GDD.md, раздел 5).
## Только данные и выбор вида; применяет эффекты Simulation.

enum Kind {
	# Положительные.
	EXPAND, BIG, PIERCE, MULTI, SLOW, LIFE, STICKY, LASER, NET, MAGNET, SCORE2, WARP,
	# Отрицательные (штрафы).
	SHRINK, SMALL, FAST, CUT, RESET, INVERT, FOG, DROP, DISGUISE,
}

const POSITIVE: Array[Kind] = [
	Kind.EXPAND, Kind.BIG, Kind.PIERCE, Kind.MULTI, Kind.SLOW, Kind.LIFE,
	Kind.STICKY, Kind.LASER, Kind.NET, Kind.MAGNET, Kind.SCORE2, Kind.WARP,
]
const NEGATIVE: Array[Kind] = [
	Kind.SHRINK, Kind.SMALL, Kind.FAST, Kind.CUT, Kind.RESET, Kind.INVERT, Kind.FOG, Kind.DROP,
	Kind.DISGUISE,
]

## Относительные веса выпадения внутри своей группы (положительные / штрафы).
const WEIGHTS := {
	Kind.EXPAND: 12, Kind.BIG: 9, Kind.PIERCE: 6, Kind.MULTI: 10, Kind.SLOW: 10, Kind.LIFE: 3,
	Kind.STICKY: 8, Kind.LASER: 7, Kind.NET: 6, Kind.MAGNET: 6, Kind.SCORE2: 6, Kind.WARP: 1,
	Kind.SHRINK: 12, Kind.SMALL: 8, Kind.FAST: 12, Kind.CUT: 8, Kind.RESET: 6,
	Kind.INVERT: 6, Kind.FOG: 6, Kind.DROP: 6, Kind.DISGUISE: 6,
}

## Длительность временных эффектов, с. Остальные действуют сразу или до потери жизни.
const DURATION := {
	Kind.SLOW: 15.0, Kind.FAST: 15.0, Kind.STICKY: 20.0, Kind.LASER: 10.0, Kind.MAGNET: 15.0,
	Kind.SCORE2: 20.0, Kind.WARP: 10.0, Kind.INVERT: 8.0, Kind.FOG: 12.0, Kind.DISGUISE: 30.0,
}

const NAMES := {
	Kind.EXPAND: "Удлинение", Kind.BIG: "Большой шарик", Kind.PIERCE: "Бронебойный",
	Kind.MULTI: "Мультишар", Kind.SLOW: "Замедление", Kind.LIFE: "+1 жизнь",
	Kind.STICKY: "Липкая планка", Kind.LASER: "Лазер", Kind.NET: "Страховочная сетка",
	Kind.MAGNET: "Магнит", Kind.SCORE2: "Очки ×2", Kind.WARP: "Варп",
	Kind.SHRINK: "Укорочение", Kind.SMALL: "Малый шарик", Kind.FAST: "Ускорение",
	Kind.CUT: "Минус шарики", Kind.RESET: "Сброс", Kind.INVERT: "Инверсия",
	Kind.FOG: "Туман", Kind.DROP: "Обвал", Kind.DISGUISE: "Маскировка",
}

## Варп выпадает не раньше этого уровня.
const WARP_MIN_LEVEL := 5


static func is_positive(kind: Kind) -> bool:
	return kind < Kind.SHRINK


static func is_timed(kind: Kind) -> bool:
	return DURATION.has(kind)


## Случайный вид из группы по весам. level_number — номер уровня с 1 (для варпа).
static func pick(rng: RandomNumberGenerator, positive: bool, level_number: int) -> Kind:
	var pool: Array[Kind] = POSITIVE if positive else NEGATIVE
	var total := 0
	for k in pool:
		total += _weight(k, level_number)
	var roll := rng.randi_range(0, total - 1)
	for k in pool:
		roll -= _weight(k, level_number)
		if roll < 0:
			return k
	return pool[0]


static func _weight(kind: Kind, level_number: int) -> int:
	if kind == Kind.WARP and level_number < WARP_MIN_LEVEL:
		return 0
	return WEIGHTS[kind]
