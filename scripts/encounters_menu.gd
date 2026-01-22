extends Control

const CATALOG_DIR := ["res://content/catalog", "user://content/catalog"]
const MENU_ITEM_SCENE := preload("res://scenes/encounters_menu_item.tscn")
const ENCOUNTER_SCENE := "res://scenes/encounter.tscn"
const DISCOVERY_SCENE := "res://scenes/discovery.tscn"

@onready var catalog_filter: OptionButton = $MainLayout/CatalogFilter/Select
@onready var encounter_list: VBoxContainer = $MainLayout/ScrollContainer/EncountersList
@onready var portal_button: Button = $MainLayout/Footer/Portal

const default_catalog_filter := "Show All"

var catalog_array: Array = []
var current_catalog_filter : String = "Show All" 

func _ready():
	_load_catalog_array()
	_load_catalog_filter()
	_setup_catalog_filter()
	_load_menu()
	portal_button.pressed.connect(_on_portal_pressed)

func _ensure_user_content():
	var path := "user://content/catalog"
	var dir := DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive(path)

func _load_catalog_filter() -> void:
	# Extract unique catalog names
	var filter_values: Dictionary = {}
	for catalog in catalog_array:
		filter_values[catalog.get("catalog", "Untitled")] = true
	# Clear filters
	catalog_filter.clear()
	# Put default option first
	catalog_filter.add_item(default_catalog_filter, 0)
	var i: int = 1 # Start index from 1
	# Put catalog names as options
	var filter_array := filter_values.keys()
	filter_array.sort() # Create order from key values
	for filter_value in filter_array:
		catalog_filter.add_item(filter_value, i)
		i += 1

func _setup_catalog_filter():
	# _load_catalog_filter() can be called repeatedly
	# _setup_catalog_filter() only once
	catalog_filter.item_selected.connect(_on_filter_selected)
	# Set font size in the inner dropdown list
	var filter_popup := catalog_filter.get_popup()
	filter_popup.add_theme_font_size_override("font_size", 48)

	# Panel background (dropdown container)
	var styleboxflat := StyleBoxFlat.new()
	styleboxflat.bg_color = Color(0, 0, 0, 0.95) # nearly black background
	styleboxflat.content_margin_left = 0
	styleboxflat.content_margin_right = 0
	styleboxflat.content_margin_top = 0
	styleboxflat.content_margin_bottom = 0
	filter_popup.add_theme_stylebox_override("panel", styleboxflat)
	filter_popup.add_theme_stylebox_override("panel_disabled", styleboxflat)

	# Set stylebox to empty (no background)
	var styleboxempty := StyleBoxEmpty.new()
	filter_popup.add_theme_stylebox_override("pressed", styleboxempty)
	filter_popup.add_theme_stylebox_override("hover", styleboxempty)
	filter_popup.add_theme_stylebox_override("focus", styleboxempty)

	# Add padding to items
	filter_popup.add_theme_constant_override("item_margin_left", 12)
	filter_popup.add_theme_constant_override("item_margin_right", 12)
	filter_popup.add_theme_constant_override("item_margin_top", 12)
	filter_popup.add_theme_constant_override("item_margin_bottom", 12)

	# Space between rows
	filter_popup.add_theme_constant_override("v_separation", 12)

func _on_filter_selected(index: int) -> void:
	var filter_value := catalog_filter.get_item_text(index)
	if filter_value == default_catalog_filter:
		current_catalog_filter = default_catalog_filter
	else:
		current_catalog_filter = filter_value
	_load_menu()

func _load_catalog_array() -> void:
	_ensure_user_content()
	# Load catalog directory
	for c_dir in CATALOG_DIR:
		var dir := DirAccess.open(c_dir)
		if not dir:
			push_warning("Catalog directory not found: %s" % c_dir)
			continue
		# Read files in catalog directory
		var files := dir.get_files()
		for file_name in files:
			if file_name.begins_with("catalog_") and file_name.ends_with(".json"):
				var path : String = c_dir + "/" + file_name
				var file := FileAccess.open(path, FileAccess.READ)
				if file:
					var text := file.get_as_text()
					var data : Variant = JSON.parse_string(text)
					if data is Array:
						for catalog in data:
							catalog["id"] = int(catalog["id"])
							catalog_array.append(catalog)
					else:
						push_warning("Catalog file %s is corrupt." % path)
					file.close()

func _load_menu() -> void:
	# Clear old menu buttons
	for encounter in encounter_list.get_children():
		encounter.queue_free()
	# Add catalog data to encounter buttons
	for catalog in catalog_array:
		if current_catalog_filter == catalog.get("catalog") or \
			current_catalog_filter == default_catalog_filter:
			var button: EncountersMenuItem = MENU_ITEM_SCENE.instantiate()
			encounter_list.add_child(button)
			button.name = catalog.get("key", "encounter_key")
			button.setup_from_data(catalog)
			button.pressed.connect(_on_encounter_item_pressed.bind(button))

func _on_encounter_item_pressed(encounter: EncountersMenuItem) -> void:
	# Set global variable for all scenes
	EncounterAutoloadSingleton.CURRENT_ENCOUNTER_ID = encounter.encounter_id
	get_tree().change_scene_to_file(ENCOUNTER_SCENE)

func _on_portal_pressed() -> void:
	get_tree().change_scene_to_file(DISCOVERY_SCENE)
