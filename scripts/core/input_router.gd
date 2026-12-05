extends Node
## Единый слой ввода. Игровой код не знает про мышь, клавиатуру, геймпад или тач —
## он читает только состояние и сигналы отсюда. Это задел для порта на Android.
##
## Как планка использует ввод (см. docs/GDD.md, раздел 2):
##   source == MOUSE     → планка встаёт под pointer_position (абсолютно);
##   get_axis() != 0     → планка движется со скоростью PADDLE_KEY_SPEED;
##   consume_drag()      → относительный сдвиг пальцем (тач), уже в логических px.

signal launch_requested
signal pause_requested

enum Source { NONE, KEYBOARD, MOUSE, GAMEPAD, TOUCH }

const STICK_DEADZONE := 0.2

## Последнее устройство, которым пользовался игрок.
var source: Source = Source.NONE
## Позиция курсора в координатах окна (логических, после растяжения).
var pointer_position := Vector2.ZERO

## Перемещение пальца больше этого (px) — это перетаскивание, а не тап.
const TAP_MAX_TRAVEL := 16.0

var _drag_dx := 0.0
var _touch_travel := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_actions()


## Ось движения −1…1 от клавиатуры/геймпада.
func get_axis() -> float:
	var axis := Input.get_axis(&"move_left", &"move_right")
	if absf(axis) < STICK_DEADZONE:
		return 0.0
	return axis


## Забирает накопленный с прошлого вызова относительный сдвиг пальцем.
func consume_drag() -> float:
	var dx := _drag_dx
	_drag_dx = 0.0
	return dx


func _input(event: InputEvent) -> void:
	# На Android касания дублируются эмулированными событиями мыши — их пропускаем.
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	if event is InputEventMouseMotion:
		source = Source.MOUSE
		pointer_position = event.position
	elif event is InputEventScreenDrag:
		source = Source.TOUCH
		_drag_dx += event.relative.x
		_touch_travel += event.relative.length()
	elif event is InputEventKey and event.pressed:
		if event.is_action(&"move_left") or event.is_action(&"move_right"):
			source = Source.KEYBOARD
	elif event is InputEventJoypadButton or \
			(event is InputEventJoypadMotion and absf(event.axis_value) >= STICK_DEADZONE):
		source = Source.GAMEPAD


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	# exact_match: Alt+Enter — это полный экран, а не запуск.
	if event.is_action_pressed(&"pause", false, true):
		pause_requested.emit()
	elif event.is_action_pressed(&"launch", false, true):
		launch_requested.emit()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		source = Source.MOUSE
		pointer_position = event.position
		launch_requested.emit()
	elif event is InputEventScreenTouch:
		source = Source.TOUCH
		# Запуск — по короткому тапу (отпускание без заметного перетаскивания).
		if event.pressed:
			_touch_travel = 0.0
		elif not event.canceled and _touch_travel < TAP_MAX_TRAVEL:
			launch_requested.emit()


func _notification(what: int) -> void:
	# Системная кнопка «Назад» на Android.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		pause_requested.emit()


func _setup_actions() -> void:
	_add_keys(&"move_left", [KEY_LEFT, KEY_A])
	_add_keys(&"move_right", [KEY_RIGHT, KEY_D])
	_add_keys(&"launch", [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER])
	_add_keys(&"pause", [KEY_ESCAPE, KEY_P])

	_add_joy_button(&"move_left", JOY_BUTTON_DPAD_LEFT)
	_add_joy_button(&"move_right", JOY_BUTTON_DPAD_RIGHT)
	_add_joy_button(&"launch", JOY_BUTTON_A)
	_add_joy_button(&"pause", JOY_BUTTON_START)
	_add_joy_axis(&"move_left", JOY_AXIS_LEFT_X, -1.0)
	_add_joy_axis(&"move_right", JOY_AXIS_LEFT_X, 1.0)


func _ensure_action(action: StringName) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, STICK_DEADZONE)


func _add_keys(action: StringName, keys: Array) -> void:
	_ensure_action(action)
	for key in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event(action, ev)


func _add_joy_button(action: StringName, button: JoyButton) -> void:
	_ensure_action(action)
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _add_joy_axis(action: StringName, axis: JoyAxis, value: float) -> void:
	_ensure_action(action)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)
