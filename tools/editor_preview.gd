extends Node
## Превью конструктора: рисует уровень (сначала с замурованным кирпичом), открывает параметры,
## исправляет ошибку, запускает проверку ботом. Ничего не сохраняет.
## Запуск: godot --path . res://tools/editor_preview.tscn

var _ed: Node
var _t := 0.0
var _step := 0

const DESIGN := [
	"............",
	"..44444444..",
	".3XXX33XXX3.",
	"222222222222",
	"1E11IIII11E1",
	"111111111111",
	"..G......M..",
	"M.M.........",
	"MMM.........",
]


func _ready() -> void:
	GameState.editor_path = ""
	GameState.editor_draft = {}
	_ed = load("res://scenes/editor.tscn").instantiate()
	add_child(_ed)


func _process(delta: float) -> void:
	_t += delta
	if _step == 0 and _t > 0.5:
		_step = 1
		var g: EditorGrid = _ed._grid
		g.stroke_started.emit()
		for r in DESIGN.size():
			for c in 12:
				g.set_cell(c, r, DESIGN[r][c])
		_ed.level.name = "Пробный рисунок"
		_ed._select_tool("X")
		_ed._refresh()
	elif _step == 1 and _t > 3.0:
		_step = 2
		_ed._show_properties()
	elif _step == 2 and _t > 5.5:
		_step = 3
		_ed._close_overlay()
		_ed._grid.set_cell(1, 8, ".")   # проход к замурованному кирпичу
		_ed._grid.mirror = true
		_ed._refresh()
	elif _step == 3 and _t > 6.5:
		_step = 4
		_ed._start_bot()
