extends Button

class_name CatalogsMenuItem

@onready var title_label: Label = $MarginContainer/LabelContainer/TitleLabel
@onready var status_label: Label = $MarginContainer/LabelContainer/StatusLabel

var catalog_id: int
var catalog_title: String
var catalog_code: int

func _decorate_locked() -> void:
	status_label.visible = true
	status_label.text = "LOCKED"
	status_label.add_theme_color_override("font_color", Settings.LOCKED_GRAY)
	return

func setup_from_data(data: Dictionary) -> void:
	catalog_id     = data.get("id", -1)
	catalog_title  = data.get("title", "Untitled")
	catalog_code   = data.get("code", Settings.CODE_DOWNLOAD_FREE)
	name = "catalog_%d" % catalog_id
	title_label.text = catalog_title
	status_label.visible = false

	# Show locked status if payment required
	if catalog_code == Settings.CODE_DOWNLOAD_PAID:
		_decorate_locked()
