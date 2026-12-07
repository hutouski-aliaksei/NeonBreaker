extends Node
## Состояние текущей партии (режим, уровень, очки, жизни) и прогресс кампании —
## сколько уровней открыто (user://progress.cfg).

signal score_changed(score: int)
signal lives_changed(lives: int)

const C := preload("res://scripts/core/game_config.gd")

enum Mode { CAMPAIGN, ENDLESS, CUSTOM }

var mode: Mode = Mode.CAMPAIGN
var level_index: int = 0
## С какого уровня (с 0) начать следующую партию — выбирается в меню.
var start_level: int = 0
## Путь своего уровня (режим CUSTOM).
var custom_level_path := ""
## Зерно партии бесконечного режима (уровни генерируются из него и номера).
var endless_seed := 0
## Бесконечный режим: каждые столько пройденных секторов — +1 жизнь.
const ENDLESS_LIFE_EVERY := 5
## Магазин бесконечного режима: купленные уровни улучшений (id → уровень) и потраченные кредиты.
## Кредиты = счёт партии − потрачено. Сбрасывается с новой партией.
var endless_upgrades := {}
var endless_spent := 0


func reset_endless_run() -> void:
	endless_upgrades = {}
	endless_spent = 0


func endless_credits(current_score: int) -> int:
	return maxi(0, current_score - endless_spent)
## Сколько уровней кампании открыто (не меньше 1).
var unlocked_levels: int = 1

# --- Конструктор уровней ---
## Файл, открываемый в конструкторе ("" — новый уровень).
var editor_path := ""
## Черновик конструктора (сетка, параметры, история правок) — переживает тест-игру.
var editor_draft := {}
## Игра запущена из конструктора (тест-игра) — выход ведёт обратно в него.
var return_to_editor := false
var score: int = 0:
	set(value):
		score = value
		score_changed.emit(score)
var lives: int = C.START_LIVES:
	set(value):
		lives = clampi(value, 0, C.MAX_LIVES)
		lives_changed.emit(lives)


const PROGRESS_PATH := "user://progress.cfg"


func _ready() -> void:
	load_progress()


## Ключ режима для таблицы лидеров.
func mode_key(p_mode: Mode = mode) -> String:
	return Mode.keys()[p_mode]


## Рекорд режима — первая строка таблицы лидеров.
func best_score(p_mode: Mode = mode) -> int:
	return Leaderboard.best(mode_key(p_mode))


func load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PROGRESS_PATH) == OK:
		unlocked_levels = maxi(1, int(cfg.get_value("campaign", "unlocked_levels", 1)))


func save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("campaign", "unlocked_levels", unlocked_levels)
	cfg.save(PROGRESS_PATH)


## Уровень кампании index (с 0) пройден — открыть следующий.
func level_cleared(index: int, total_levels: int) -> void:
	if mode != Mode.CAMPAIGN:
		return
	var n := mini(index + 2, total_levels)
	if n > unlocked_levels:
		unlocked_levels = n
		save_progress()


func reset_progress() -> void:
	unlocked_levels = 1
	save_progress()


func new_game(p_mode: Mode, p_level: int = 0) -> void:
	mode = p_mode
	level_index = p_level
	score = 0
	lives = C.START_LIVES
