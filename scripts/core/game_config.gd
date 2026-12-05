class_name GameConfig
extends RefCounted
## Константы игры: геометрия поля, базовые параметры, неоновая палитра.
## Значения соответствуют docs/GDD.md — меняйте их в обоих местах.

# --- Поле (логические пиксели) ---
const FIELD_SIZE := Vector2(720, 1280)
const HUD_HEIGHT := 80.0
const WALL := 24.0
const GRID_COLS := 12
const GRID_MAX_ROWS := 20
const BRICK_SIZE := Vector2(56, 28)
const GRID_TOP_GAP := 56.0

## Внутренняя (игровая) область между стенами. Снизу стены нет.
## x: WALL, y: HUD_HEIGHT + WALL, ширина: 720 - 2*WALL, высота: 1280 - HUD_HEIGHT - WALL.
const PLAY_RECT := Rect2(24, 104, 672, 1176)
## Левый верхний угол сетки кирпичей: (WALL, HUD_HEIGHT + WALL + GRID_TOP_GAP).
const GRID_ORIGIN := Vector2(24, 160)

# --- Планка ---
const PADDLE_Y := 1180.0
const PADDLE_HEIGHT := 20.0
const PADDLE_BASE_WIDTH := 112.0
const PADDLE_MIN_WIDTH := PADDLE_BASE_WIDTH / 3.0
const PADDLE_MAX_WIDTH := PADDLE_BASE_WIDTH * 3.0
const PADDLE_KEY_SPEED := 900.0

# --- Шарик ---
const BALL_RADIUS_SMALL := 6.0
const BALL_RADIUS_NORMAL := 9.0
const BALL_RADIUS_BIG := 15.0
const BALL_BASE_SPEED := 624.0
const BALL_MIN_SPEED := 430.0
const BALL_MAX_SPEED := 1250.0
const PADDLE_MAX_BOUNCE_DEG := 60.0

# --- Жизни ---
const START_LIVES := 5
const MAX_LIVES := 9

# --- Неоновая палитра ---
const COLOR_BG := Color("07060f")
const COLOR_CYAN := Color("00f0ff")
const COLOR_MAGENTA := Color("ff2bd6")
const COLOR_PURPLE := Color("8a2be2")
const COLOR_YELLOW := Color("ffe600")
const COLOR_LIME := Color("39ff14")
const COLOR_ORANGE := Color("ff7a00")
const COLOR_GOLD := Color("ffd23f")
const COLOR_CHROME := Color("9aa7c7")

## Цветовые схемы обычных кирпичей (поле palette уровня): цвета чередуются по рядам.
## Фиолетовый, золото и хром зарезервированы за крепкими, золотыми и металлическими кирпичами.
const PALETTES := {
	"neon": [COLOR_MAGENTA, COLOR_ORANGE, COLOR_YELLOW, COLOR_LIME, COLOR_CYAN],
	"ice": [COLOR_CYAN, Color("4db8ff"), Color("8fe9ff"), Color("3d7bff")],
	"sunset": [COLOR_MAGENTA, Color("ff4f7b"), COLOR_ORANGE, COLOR_YELLOW],
	"toxic": [COLOR_LIME, Color("b6ff2b"), COLOR_YELLOW, Color("00ffa3")],
}
