extends Control

const CATALOGS_ITEM_SCENE := preload("res://scenes/catalogs_menu_item.tscn")
const ENCOUNTERS_ITEM_SCENE := preload("res://scenes/encounters_menu_item.tscn")
const ENCOUNTER_SCENE := "res://scenes/encounter.tscn"
const DISCOVERY_SCENE := "res://scenes/discovery.tscn"
const PAYMENT_SCENE := "res://scenes/payment.tscn"
const SHOW_ALL_ID := 0
const DEFAULT_DOWNLOAD_SIZE := "Unknown"

@onready var current_catalog: Button = $MainLayout/CurrentCatalog
@onready var items_list: VBoxContainer = $MainLayout/ScrollContainer/ItemsList
@onready var portal_button: Button = $MainLayout/Portal
@onready var http_encounters_list: HTTPRequest = $HTTPEncountersList

var catalogs: Array = []
var encounters: Array = []
var remote_encounter_sizes: Dictionary = {}
var is_loading_remote_encounter_sizes := false
var pending_encounter_overlay: Dictionary = {}

func _ready():
	_load_data()
	_load_catalogs_menu()
	_load_encounters_menu()
	current_catalog.pressed.connect(_on_current_catalog_pressed)
	portal_button.pressed.connect(_on_portal_pressed)
	http_encounters_list.request_completed.connect(_on_encounters_list_request_completed)
	# Connect event to callback only once
	if not DownloadManagerAutoload.download_status_changed.is_connected(_on_download_status_changed):
		DownloadManagerAutoload.download_status_changed.connect(_on_download_status_changed)
	_fetch_remote_encounters_list()

func _ensure_user_content_dir():
	var dir := DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive(Settings.USER_CONTENT_CATALOGS)
		dir.make_dir_recursive(Settings.USER_CONTENT_ENCOUNTERS)

func _load_data() -> void:
	_ensure_user_content_dir()
	# Prepend "Show All"
	catalogs.append({
		"id"    : SHOW_ALL_ID,
		"title" : "Show All",
		"code"  : Settings.CODE_NULL,
		"encounters": [],
	})
	# Load catalogs directory
	for c_dir in [Settings.RES_CONTENT_CATALOGS, Settings.USER_CONTENT_CATALOGS]:
		var dir := DirAccess.open(c_dir)
		if not dir:
			push_error("Catalogs directory not found: %s" % c_dir)
			continue
		# Each catalog now lives in its own directory under content/catalogs.
		var catalog_dirs := dir.get_directories()
		for c_dir2 in catalog_dirs:
			var path : String = "{0}/{1}/{2}".format(
				[c_dir, c_dir2, Settings.CATALOG_FILE])
			_load_catalog_file(path)

func _load_catalog_file(path: String) -> void:
	if not FileAccess.file_exists(path):
		push_error("Catalog file not found: %s" % path)
		return

	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		push_error("Failed to open catalog file: %s" % path)
		return

	var text := file.get_as_text()
	file.close()

	var data : Variant = JSON.parse_string(text)
	if not data is Dictionary:
		push_error("Catalog file %s is corrupt." % path)
		return

	catalogs.append({
		"id":      int(data.get("id", -1)),
		"title":   str(data.get("title", "Untitled")),
		"code":    int(data.get("code", Settings.CODE_DOWNLOAD_FREE)),
	})

	catalogs[-1]["encounters"] = []
	if data.has("encounters") and data["encounters"] is Array:
		for encounter in data["encounters"]:
			var e: Dictionary = {
				"id": int(encounter.get("id", -1)),
				"catalog_id": int(encounter.get("catalog_id", data.get("id", -1))),
				"title": str(encounter.get("title", "Untitled")),
				"code": int(encounter.get("code", Settings.CODE_DOWNLOAD_FREE)),
			}
			catalogs[-1]["encounters"].append(e)

func _fetch_remote_encounters_list() -> void:
	is_loading_remote_encounter_sizes = true
	var err := http_encounters_list.request(Settings.ENCOUNTER_REMOTE_SRC)
	if err != OK:
		is_loading_remote_encounter_sizes = false
		push_warning("Failed to request remote encounter list.")

func _on_encounters_list_request_completed(
	res: int,
	res_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray) -> void:

	is_loading_remote_encounter_sizes = false
	if res != HTTPRequest.RESULT_SUCCESS or res_code < 200 or res_code >= 300:
		pending_encounter_overlay = {}
		push_warning("Failed to load remote encounters list.")
		return

	var data: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (data is Array):
		pending_encounter_overlay = {}
		push_warning("Invalid remote encounters list data.")
		return

	remote_encounter_sizes.clear()
	for item in data:
		if not (item is Dictionary):
			continue
		var encounter_id := int(item.get("id", -1))
		if encounter_id < 0:
			continue
		remote_encounter_sizes[encounter_id] = str(item.get("package_size", DEFAULT_DOWNLOAD_SIZE))

	if not pending_encounter_overlay.is_empty():
		var pending_encounter_id := int(pending_encounter_overlay.get("encounter_id", -1))
		if remote_encounter_sizes.has(pending_encounter_id):
			_show_encounter_download_overlay(
				pending_encounter_id,
				str(pending_encounter_overlay.get("name", "Package name")))
		pending_encounter_overlay = {}

func _encounter_download_size(encounter_id: int) -> String:
	return str(remote_encounter_sizes.get(encounter_id, DEFAULT_DOWNLOAD_SIZE))

func _show_encounter_download_overlay(encounter_id: int, encounter_title: String) -> void:
	DownloadOverlay.show_overlay(
		{
			"content_type": "encounter",
			"id": encounter_id,
			"encounter_id": encounter_id,
			"name": encounter_title,
			"size": _encounter_download_size(encounter_id),
		},
		DownloadManagerAutoload.queue_encounter.bind(encounter_id))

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
	if not item.is_encounter_installed():
		var can_download := item.encounter_code == Settings.CODE_DOWNLOAD_FREE
		if item.encounter_code == Settings.CODE_DOWNLOAD_PAID and item.has_purchase_privilege():
			can_download = true

		if can_download:
			if _encounter_download_size(item.encounter_id) == DEFAULT_DOWNLOAD_SIZE:
				pending_encounter_overlay = {
					"encounter_id": item.encounter_id,
					"name": item.encounter_title,
				}
				if not is_loading_remote_encounter_sizes:
					_fetch_remote_encounters_list()
				return
			_show_encounter_download_overlay(item.encounter_id, item.encounter_title)
		elif item.encounter_code == Settings.CODE_DOWNLOAD_PAID:
			_go_to_payment(item)
		return

	# Switch to encounter scene
	EncounterAutoloadSingleton.CURRENT_ENCOUNTER_ID = item.encounter_id
	get_tree().change_scene_to_file(ENCOUNTER_SCENE)

func _go_to_payment(item: EncountersMenuItem) -> void:
	EncounterAutoloadSingleton.PAYMENT_ENCOUNTER_ID = item.encounter_id
	get_tree().change_scene_to_file(PAYMENT_SCENE)

func _on_portal_pressed() -> void:
	# Portal button pressed, switch to discover scene
	get_tree().change_scene_to_file(DISCOVERY_SCENE)

func _on_download_status_changed(content_type: String, content_id: int, status: int) -> void:
	if content_type != "encounter":
		return
	var item: EncountersMenuItem = get_node_or_null(
		"MainLayout/ScrollContainer/ItemsList/encounter_%d" % content_id)
	if item:
		item.update_download_status(status)
