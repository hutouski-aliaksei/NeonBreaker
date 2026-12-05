extends Node2D
## Превью раскладки для телефона на ПК: игра запускается во вложенном окне 720×1600
## (логический размер портретного экрана 9:20) и показывается уменьшенной.
## Запуск: godot --path . res://tools/phone_preview.tscn [-- флаги игры, например --autoplay]
## Без флагов открывается главное меню, с флагами разработчика — сразу игра.

const PHONE_SIZE := Vector2i(720, 1600)


func _ready() -> void:
	var vp := SubViewport.new()
	vp.size = PHONE_SIZE
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	vp.add_child(load("res://scenes/main_menu.tscn").instantiate())
	var view := TextureRect.new()
	view.texture = vp.get_texture()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	view.size = get_viewport_rect().size
	add_child(view)
