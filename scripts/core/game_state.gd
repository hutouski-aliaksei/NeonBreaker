extends Node
## Состояние текущей партии: режим, уровень, очки, жизни.
## Наполняется на этапах 2–8; сейчас — минимальный каркас.

signal score_changed(score: int)
signal lives_changed(lives: int)

const C := preload("res://scripts/core/game_config.gd")

enum Mode { CAMPAIGN, ENDLESS, CUSTOM }

var mode: Mode = Mode.CAMPAIGN
var level_index: int = 0
var score: int = 0:
	set(value):
		score = value
		score_changed.emit(score)
var lives: int = C.START_LIVES:
	set(value):
		lives = clampi(value, 0, C.MAX_LIVES)
		lives_changed.emit(lives)


func new_game(p_mode: Mode, p_level: int = 0) -> void:
	mode = p_mode
	level_index = p_level
	score = 0
	lives = C.START_LIVES
