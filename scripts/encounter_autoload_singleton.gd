extends Node

# Autoloaded singleton scene
# Scenes have access without explicit import

var CURRENT_CATALOG_ID : int = 0
var CURRENT_ENCOUNTER_ID: int = -1
var PAYMENT_ENCOUNTER_ID: int = -1
var PAYMENT_ENCOUNTER_TITLE: String = ""
var PAYMENT_CATALOG_ID: int = -1

func _ensure_save_dir():
	var dir := DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive(Settings.USER_DATA_SAVE)

func _save_file_path(key: String) -> String:
	return "{0}/{1}.json".format([Settings.USER_DATA_SAVE, key])

func _create_save_file(key: String) -> void:
	_ensure_save_dir()
	var file := FileAccess.open(_save_file_path(key), FileAccess.WRITE)
	file.store_string("{}")
	file.close()

func write_save_file(key: String, data: Dictionary) -> void:
	_ensure_save_dir()
	var file := FileAccess.open(_save_file_path(key), FileAccess.WRITE)
	var json := JSON.stringify(data, "\t")
	file.store_string(json)
	file.close()

func read_save_file(key: String) -> Dictionary:
	var file := FileAccess.open(_save_file_path(key), FileAccess.READ)
	if file == null:
		# File does not exist. Create file, read again.
		_create_save_file(key)
		file = FileAccess.open(_save_file_path(key), FileAccess.READ)
	var text := file.get_as_text()
	file.close()
	if text.length() > 0:
		var data : Variant = JSON.parse_string(text)
		if data is Dictionary:
			# Parsing JSON converts numbers to floats.
			# Convert floats back to ints
			_float_to_int(data)
			return data
		else:
			# Failed. Make new save file.
			_create_save_file(key)
	return {}

func _float_to_int(data: Dictionary) -> void:
	var convert_list: Array[String] = [
		"status_id",
		"previous_scene",
		"current_scene",
		"next_scene"
	]
	for field in convert_list:
		if field in data:
			data[field] = int(data[field])
