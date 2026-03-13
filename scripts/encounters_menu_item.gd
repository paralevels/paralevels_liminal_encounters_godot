extends Button

class_name EncountersMenuItem

@onready var title_label: Label = $MarginContainer/LabelContainer/TitleLabel
@onready var status_label: Label = $MarginContainer/LabelContainer/StatusLabel

var encounter_id: int
var encounter_title: String
var encounter_code: int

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
			status_label.add_theme_color_override("font_color", Settings.ACTION_GREEN)
		1:
			# Orange label
			status_label.text = "IN PROGRESS"
			status_label.add_theme_color_override("font_color", Settings.PROGRESS_ORANGE)
		2:
			# Indigo label
			status_label.text = "COMPLETED"
			status_label.add_theme_color_override("font_color", Settings.COMPLETE_PURPLE)

func _decorate_install() -> void:
	status_label.text = "INSTALL"
	status_label.add_theme_color_override("font_color", Settings.ACTION_GREEN)
	return

func _decorate_locked() -> void:
	status_label.text = "LOCKED"
	status_label.add_theme_color_override("font_color", Settings.LOCKED_GRAY)
	return

func _is_encounter_installed() -> bool:
	return FileAccess.file_exists("{0}/{1}/encounter.json".format(
		[Settings.USER_CONTENT_ENCOUNTERS, encounter_id]))

func setup_from_data(data: Dictionary) -> void:
	encounter_id     = data.get("id", -1)
	encounter_title  = data.get("title", "Untitled")
	encounter_code   = data.get("code", Settings.CODE_DOWNLOAD_FREE)
	name = "encounter_%d" % encounter_id
	title_label.text = encounter_title

	if not _is_encounter_installed():
		if encounter_code == Settings.CODE_DOWNLOAD_PAID:
			# Show locked status if payment required
			_decorate_locked()
			return
		elif encounter_code == Settings.CODE_DOWNLOAD_FREE:
			# Show install status if download required
			_decorate_install()
			return

	# Show normal status
	_decorate_status()
