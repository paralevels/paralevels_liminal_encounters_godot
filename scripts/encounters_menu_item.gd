extends Button

class_name EncountersMenuItem

@onready var title_label: Label = $MarginContainer/LabelContainer/TitleLabel
@onready var status_label: Label = $MarginContainer/LabelContainer/StatusLabel

var encounter_id: int
var encounter_title: String
var encounter_key: String
var encounter_locked: bool

func _get_encounter_status() -> int:
	var key: String ="encounter_%d" % encounter_id
	var data: Dictionary = EncounterAutoloadSingleton.read_save_file(key)
	return data.get("status_id", 0)

func _decorate_status() -> void:
	# Decorate label based on saved status
	match _get_encounter_status():
		0:
			# Green label
			status_label.text = "NEW"
			status_label.add_theme_color_override("font_color", Color(0.0, 0.58, 0.30))
		1:
			# Orange label
			status_label.text = "IN PROGRESS"
			status_label.add_theme_color_override("font_color", Color(1.0, 0.64, 0.25))
		2:
			# Indigo label
			status_label.text = "COMPLETED"
			status_label.add_theme_color_override("font_color", Color(0.17, 0.0, 0.70))

func _decorate_locked() -> void:
	disabled = true # Disable button
	status_label.text = "LOCKED"
	status_label.add_theme_color_override("font_color", Color(0.21, 0.21, 0.21))
	return

func setup_from_data(data: Dictionary) -> void:
	encounter_id     = data.get("id", -1)
	encounter_title  = data.get("title", "Untitled")
	encounter_key    = data.get("key", "encounter_key")
	encounter_locked = data.get("locked", false)
	title_label.text = encounter_title
	if encounter_locked:
		_decorate_locked()
	else:
		_decorate_status()
