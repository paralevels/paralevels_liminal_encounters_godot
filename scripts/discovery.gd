extends Control

const MAIN_MENU := "res://scenes/encounters_menu.tscn"
const CONTENT_PATH := "user://content"
const PACKAGE_ITEM_SCENE := preload("res://scenes/discovery_package_item.tscn")
const PACKAGE_LIST_REMOTE_SRC := "https://paralevels.com/resources/data/le/catalog/list.json"
const PACKAGE_BUTTON := "MainContainer/Body/PackageList/PackageButton"

@onready var status_label: Label = $MainContainer/MarginContainer/Status
@onready var package_list: VBoxContainer = $MainContainer/Body/PackageList
@onready var menu_button: Button = $MainContainer/Menu
@onready var http_package_list: HTTPRequest = $HttpPackageList

var remote_package_array: Array = []

func _ready():
	menu_button.pressed.connect(_on_menu_pressed)
	http_package_list.request_completed.connect(_on_package_list_request_completed)
	# Check signal is_connected to limit 1 connection on reload
	if not DownloadManagerAutoload.package_status_changed.is_connected(_on_package_status_changed):
		DownloadManagerAutoload.package_status_changed.connect(_on_package_status_changed)
	_fetch_remote_package_list()

func _on_menu_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_MENU)

func _fetch_remote_package_list() -> void:
	status_label.text = "...loading remote package list."
	var err := http_package_list.request(PACKAGE_LIST_REMOTE_SRC)
	if err != OK:
		status_label.text = "Failed to load remote package list."

func _on_package_list_request_completed(
	result:        int,
	response_code: int,
	_headers:       PackedStringArray,
	body:          PackedByteArray) -> void:

	if result != HTTPRequest.RESULT_SUCCESS or \
		response_code < 200 or response_code >= 300:
		status_label.text = "Failed to load remote package list."
		return
	var text := body.get_string_from_utf8()
	var data : Variant = JSON.parse_string(text)

	if data is Array and data.size() > 0 and data[0].has("catalog_file"):
		remote_package_array = data
		_build_package_list()
	else:
		status_label.text = "Invalid remote package list data."

func _build_package_list():
	# Clear previous
	for child in package_list.get_children():
		child.queue_free()

	if remote_package_array.is_empty():
		status_label.text = "No packages available."
		return

	status_label.text = "Press to install an extension package."

	for package in remote_package_array:
		package["id"] = int(package.get("id", -1))
		var button: DiscoveryPackageItem = PACKAGE_ITEM_SCENE.instantiate()
		package_list.add_child(button)
		button.name = "PackageButton%d" % package["id"]
		button.setup_from_data(package)
		button.pressed.connect(_on_package_item_pressed.bind(package))
		if _is_package_installed(package.get("catalog_file", "")):
			button.set_package_status(4) # Set INSTALLED status
		else:
			button.set_package_status(
				DownloadManagerAutoload.get_package_status(package["id"]))

func _on_package_item_pressed(package: Dictionary) -> void:
	DownloadManagerAutoload.queue_package(package)

func _is_package_installed(catalog_file: String) -> bool:
	if FileAccess.file_exists(CONTENT_PATH + "/catalog/" + catalog_file):
		return true
	return false

func _on_package_status_changed(package_id: int, status: int):
	var btn : DiscoveryPackageItem = get_node(PACKAGE_BUTTON + str(package_id))
	btn.set_package_status(status)
