extends Control

const CATALOGS_DIR := ["res://content/catalogs", "user://content/catalogs"]
const CATALOGS_ITEM_SCENE := preload("res://scenes/catalogs_menu_item.tscn")
const ENCOUNTERS_ITEM_SCENE := preload("res://scenes/encounters_menu_item.tscn")
const ENCOUNTER_SCENE := "res://scenes/encounter.tscn"
const DISCOVERY_SCENE := "res://scenes/discovery.tscn"
const SHOW_ALL_ID := 0

@onready var current_catalog: Button = $MainLayout/CurrentCatalog
@onready var items_list: VBoxContainer = $MainLayout/ScrollContainer/ItemsList
@onready var portal_button: Button = $MainLayout/Portal

var catalogs: Array = []
var encounters: Array = []

func _ready():
	_load_data()
	_load_catalogs_menu()
	_load_encounters_menu()
	current_catalog.pressed.connect(_on_current_catalog_pressed)
	portal_button.pressed.connect(_on_portal_pressed)

func _ensure_user_content_catalogs_dir():
	var path := "user://content/catalogs"
	var dir := DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive(path)

func _ensure_user_content_encounters_dir():
	var path := "user://content/encounters"
	var dir := DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive(path)

func _load_data() -> void:
	_ensure_user_content_catalogs_dir()
	_ensure_user_content_encounters_dir()
	# Prepend "Show All"
	catalogs.append({
		"id"    : SHOW_ALL_ID,
		"title" : "Show All",
		"code"  : Settings.CODE_NULL,
		"encounters": [],
	})
	# Load catalogs directory
	for c_dir in CATALOGS_DIR:
		var dir := DirAccess.open(c_dir)
		if not dir:
			push_error("Catalogs directory not found: %s" % c_dir)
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
					if data is Dictionary:
						# First read catalog data
						catalogs.append({
							"id":      int(data.get("id", -1)),
							"title":   str(data.get("title", "Untitled")),
							"code":    int(data.get("code", Settings.CODE_DOWNLOAD_FREE)),
						})
						# Then encounters under catalog
						catalogs[-1]["encounters"] = []
						if data.has("encounters") and data["encounters"] is Array:
							for encounter in data["encounters"]:
								var e: Dictionary = {
									"id":      int(encounter.get("id", -1)),
									"title":   str(encounter.get("title", "Untitled")),
									"code":    int(encounter.get("code", Settings.CODE_DOWNLOAD_FREE)),
								}
								catalogs[-1]["encounters"].append(e)
					else:
						push_error("Catalog file %s is corrupt." % path)
					file.close()

func _load_catalogs_menu() -> void:
	_clear_menu()
	# Add catalogs to menu
	for catalog in catalogs:
		var button: CatalogsMenuItem = CATALOGS_ITEM_SCENE.instantiate()
		items_list.add_child(button)
		button.setup_from_data(catalog)
		button.pressed.connect(_on_catalog_item_pressed.bind(button))

		# Update current catalog label
		if catalog["id"] == EncounterAutoloadSingleton.CURRENT_CATALOG_ID:
			current_catalog.text = catalog["title"]

func _load_encounters_menu() -> void:
	_clear_menu()
	# Read current catalog
	var filter_id := EncounterAutoloadSingleton.CURRENT_CATALOG_ID
	for catalog in catalogs:
		# Add encounters that match current catalog or current is "Show All"
		if filter_id == catalog["id"] or filter_id == SHOW_ALL_ID:
			for encounter in catalog["encounters"]:
				var button: EncountersMenuItem = ENCOUNTERS_ITEM_SCENE.instantiate()
				items_list.add_child(button)
				button.setup_from_data(encounter)
				button.pressed.connect(_on_encounter_item_pressed.bind(button))

func _clear_menu() -> void:
	# Clear old menu buttons
	for item in items_list.get_children():
		item.queue_free()

func _on_current_catalog_pressed() -> void:
	# Current catalog pressed, load catalog menu
	_load_catalogs_menu()

func _on_catalog_item_pressed(item: CatalogsMenuItem) -> void:
	# Catalogs menu item pressed, switch catalog
	EncounterAutoloadSingleton.CURRENT_CATALOG_ID = item.catalog_id
	# Update catalog label
	current_catalog.text = item.catalog_title
	# Load encounters under new catalog
	_load_encounters_menu()

func _on_encounter_item_pressed(item: EncountersMenuItem) -> void:
	# Encounters menu item pressed
	if item.encounter_code == Settings.CODE_DOWNLOAD_PAID:
		# Encounter is locked, switch to discovery scene to unlock
		get_tree().change_scene_to_file(DISCOVERY_SCENE)
	else:
		# Switch to encounter scene
		EncounterAutoloadSingleton.CURRENT_ENCOUNTER_ID = item.encounter_id
		get_tree().change_scene_to_file(ENCOUNTER_SCENE)

func _on_portal_pressed() -> void:
	# Portal button pressed, switch to discover scene
	get_tree().change_scene_to_file(DISCOVERY_SCENE)
