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


const RECORDS_PATH := "user://records.cfg"


## Рекорд режима (до таблицы лидеров этапа 8 — просто лучший счёт).
func best_score(p_mode: Mode) -> int:
	var cfg := ConfigFile.new()
	if cfg.load(RECORDS_PATH) != OK:
		return 0
	return int(cfg.get_value("best", Mode.keys()[p_mode], 0))


## Записывает счёт, если он лучше рекорда. Возвращает true, если это новый рекорд.
func submit_score(p_mode: Mode, p_score: int) -> bool:
	if p_score <= best_score(p_mode):
		return false
	var cfg := ConfigFile.new()
	cfg.load(RECORDS_PATH)
	cfg.set_value("best", Mode.keys()[p_mode], p_score)
	cfg.save(RECORDS_PATH)
	return true


func new_game(p_mode: Mode, p_level: int = 0) -> void:
	mode = p_mode
	level_index = p_level
	score = 0
	lives = C.START_LIVES
