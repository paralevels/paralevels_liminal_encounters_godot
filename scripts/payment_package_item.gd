extends Control

class_name PaymentPackageItem

signal selection_changed(encounter_id: int, selected: bool)

@onready var catalog_label: Label = $MarginContainer/HBox/VBox/CatalogLabel
@onready var encounter_label: Label = $MarginContainer/HBox/VBox/EncounterLabel
@onready var price_label: Label = $MarginContainer/HBox/VBox/PriceLabel
@onready var check_button: CheckButton = $MarginContainer/HBox/CheckButton
@onready var ready_label: Label = $MarginContainer/HBox/ReadyLabel

var encounter_id := -1
var purchased := false

func _ready() -> void:
	check_button.button_pressed = false
	check_button.toggled.connect(_on_check_button_toggled)
	ready_label.visible = false

func setup_from_data(data: Dictionary) -> void:
	encounter_id = int(data.get("encounter_id", -1))
	catalog_label.text = str(data.get("catalog_title", "Untitled Catalog"))
	encounter_label.text = str(data.get("encounter_title", "Untitled Encounter"))
	price_label.text = str(Settings.PRICE_DOWNLOAD_PAID)
	check_button.button_pressed = false
	set_purchased(bool(data.get("purchased", false)))

func set_purchased(is_purchased: bool) -> void:
	purchased = is_purchased
	check_button.visible = not purchased
	check_button.disabled = purchased
	if purchased:
		check_button.button_pressed = false
	ready_label.visible = purchased

func set_selected(selected: bool) -> void:
	if purchased or check_button.disabled:
		return
	check_button.button_pressed = selected

func set_selectable(enabled: bool) -> void:
	if not purchased:
		check_button.disabled = not enabled

func is_selected() -> bool:
	return check_button.visible and check_button.button_pressed

func _on_check_button_toggled(toggled_on: bool) -> void:
	emit_signal("selection_changed", encounter_id, toggled_on)
