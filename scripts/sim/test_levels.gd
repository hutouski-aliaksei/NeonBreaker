extends RefCounted
## Временные уровни для прототипа (этап 2). На этапе 3 переедут в JSON-файлы.

const LEVELS := [
	{
		"name": "Прототип",
		"speed": 1.0,
		"grid": [
			"............",
			".4........4.",
			"..33333333..",
			".2222222222.",
			"111111111111",
			"11111G111111",
			"111111111111",
			"..M......M..",
		],
	},
]


static func get_level(index: int) -> LevelData:
	var d: Dictionary = LEVELS[index % LEVELS.size()]
	return LevelData.from_grid(PackedStringArray(d["grid"]), d["name"], d["speed"])
