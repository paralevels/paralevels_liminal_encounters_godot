extends Button

class_name EncountersMenuItem

const PURCHASES_FILE := "user://data/purchases.json"

@onready var title_label: Label = $MarginContainer/LabelContainer/TitleLabel
@onready var status_label: Label = $MarginContainer/LabelContainer/StatusLabel

var encounter_id: int
var encounter_catalog_id: int
var encounter_title: String
var encounter_code: int

func _read_purchase_privileges() -> Dictionary:
	if not FileAccess.file_exists(PURCHASES_FILE):
		return {}
	var file := FileAccess.open(PURCHASES_FILE, FileAccess.READ)
	if not file:
		return {}
	var text := file.get_as_text()
	file.close()
	if text == "":
		return {}
	var data: Variant = JSON.parse_string(text)
	return data if data is Dictionary else {}

func _has_purchase_privilege() -> bool:
	return _read_purchase_privileges().has("encounter_%d" % encounter_id)

func _get_encounter_progress_status() -> int:
	var key: String ="encounter_%d" % encounter_id
	var data: Dictionary = EncounterAutoloadSingleton.read_save_file(key)
	return data.get("status_id", 0)

func _decorate_status() -> void:
	# Decorate label based on saved status
	match _get_encounter_progress_status():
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

func _decorate_download_status(download_status: int) -> void:
	match download_status:
		DownloadManagerAutoload.STATUS_QUEUED:
			status_label.text = "QUEUED"
			status_label.add_theme_color_override("font_color", Settings.PROGRESS_ORANGE)
			disabled = true
		DownloadManagerAutoload.STATUS_DOWNLOADING:
			status_label.text = "DOWNLOADING"
			status_label.add_theme_color_override("font_color", Settings.PROGRESS_ORANGE)
			disabled = true
		DownloadManagerAutoload.STATUS_INSTALLING:
			status_label.text = "INSTALLING"
			status_label.add_theme_color_override("font_color", Settings.PROGRESS_ORANGE)
			disabled = true
		DownloadManagerAutoload.STATUS_FAILED, DownloadManagerAutoload.STATUS_RETRY:
			status_label.text = "RETRY"
			status_label.add_theme_color_override("font_color", Settings.ACTION_GREEN)
			disabled = false
		_:
			_decorate_install()

func is_encounter_installed() -> bool:
	# Check res://content/encounters
	var res : String = "{0}/{1}/{2}".format(
		[Settings.RES_CONTENT_ENCOUNTERS, encounter_id, Settings.ENCOUNTER_FILE])
	# Check user://content/encounters
	var user : String = "{0}/{1}/{2}".format(
		[Settings.USER_CONTENT_ENCOUNTERS, encounter_id, Settings.ENCOUNTER_FILE])
	return FileAccess.file_exists(res) or FileAccess.file_exists(user)

func _refresh_status() -> void:
	disabled = false
	if not is_encounter_installed():
		if encounter_code == Settings.CODE_DOWNLOAD_PAID and not _has_purchase_privilege():
			_decorate_locked()
			return
		var download_status := DownloadManagerAutoload.get_download_status("encounter", encounter_id)
		if download_status == DownloadManagerAutoload.STATUS_NEW \
		or download_status == DownloadManagerAutoload.STATUS_INSTALLED:
			_decorate_install()
		else:
			_decorate_download_status(download_status)
		return

	_decorate_status()

func setup_from_data(data: Dictionary) -> void:
	encounter_id         = data.get("id", -1)
	encounter_catalog_id = data.get("catalog_id", -1)
	encounter_title      = data.get("title", "Untitled")
	encounter_code       = data.get("code", Settings.CODE_DOWNLOAD_FREE)
	name = "encounter_%d" % encounter_id
	title_label.text = encounter_title
	_refresh_status()

func update_download_status(download_status: int) -> void:
	if download_status == DownloadManagerAutoload.STATUS_INSTALLED:
		_refresh_status()
		return
	if not is_encounter_installed():
		_decorate_download_status(download_status)
