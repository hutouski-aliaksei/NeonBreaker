class_name LevelLoader
extends RefCounted
## Чтение и запись файлов уровней, списки уровней кампании и пользовательских уровней.
##
## Кампания: res://levels/campaign/index.json — упорядоченный список имён файлов
## (явный список надёжнее перебора папки в экспортированной игре).
## Свои уровни (конструктор): user://levels/*.json.

const CAMPAIGN_DIR := "res://levels/campaign/"
const CAMPAIGN_INDEX := "res://levels/campaign/index.json"
const CUSTOM_DIR := "user://levels/"


## Загружает уровень. Возвращает {"level": LevelData или null, "errors": Array[String]}.
static func load_file(path: String) -> Dictionary:
	var errors: Array[String] = []
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		var err := FileAccess.get_open_error()
		errors.append("не удалось прочитать файл (%s)" % (error_string(err) if err != OK else "пустой файл"))
		return {"level": null, "errors": errors}
	var level := parse_json(text, errors)
	return {"level": level, "errors": errors}


static func parse_json(text: String, errors: Array[String]) -> LevelData:
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("ошибка JSON в строке %d: %s" % [json.get_error_line(), json.get_error_message()])
		return null
	if not json.data is Dictionary:
		errors.append("ожидается JSON-объект { ... }")
		return null
	return LevelData.from_dict(json.data, errors)


## Сохраняет уровень (с отступами — файлы удобно читать и сравнивать в git).
static func save_file(level: LevelData, path: String) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(to_json(level))
	f.close()
	return OK


## JSON уровня: поля с отступами, каждый ряд сетки — на своей строке.
static func to_json(level: LevelData) -> String:
	var d := level.to_dict()
	var grid: Array = d["grid"]
	d.erase("grid")
	var head := JSON.stringify(d, "  ", false)
	var rows := PackedStringArray()
	for row in grid:
		rows.append("    " + JSON.stringify(row))
	# Вставляем grid последним полем вместо закрывающей скобки.
	return head.left(head.rfind("}")).rstrip("\n") + ",\n  \"grid\": [\n" + ",\n".join(rows) + "\n  ]\n}\n"


## Пути уровней кампании по порядку. Ошибки индекса дописываются в errors.
static func campaign_paths(errors: Array[String] = []) -> PackedStringArray:
	var paths := PackedStringArray()
	var text := FileAccess.get_file_as_string(CAMPAIGN_INDEX)
	var data: Variant = JSON.parse_string(text) if not text.is_empty() else null
	if not data is Dictionary or not data.get("levels") is Array:
		errors.append("%s: ожидается {\"levels\": [\"файл.json\", ...]}" % CAMPAIGN_INDEX)
		return paths
	for file in data["levels"]:
		if file is String:
			paths.append(CAMPAIGN_DIR + file)
		else:
			errors.append("%s: имя файла должно быть строкой" % CAMPAIGN_INDEX)
	return paths


## Пути пользовательских уровней, по алфавиту.
static func custom_paths() -> PackedStringArray:
	var paths := PackedStringArray()
	var dir := DirAccess.open(CUSTOM_DIR)
	if dir == null:
		return paths
	for file in dir.get_files():
		if file.get_extension().to_lower() == "json":
			paths.append(CUSTOM_DIR + file)
	paths.sort()
	return paths
