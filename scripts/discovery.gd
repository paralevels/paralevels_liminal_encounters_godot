extends Control

const MAIN_MENU := "res://scenes/encounters_menu.tscn"
const CONTENT_PATH := "user://content"
const DOWNLOADS_PATH := "user://cache/downloads/packages"
const PACKAGE_ITEM_SCENE := preload("res://scenes/discovery_package_item.tscn")
const PACKAGE_LIST_REMOTE_SRC := "https://paralevels.com/resources/data/le/catalog/list.json"
const PACKAGE_LIST_BUTTON_NAME := "MainContainer/Body/PackageList/PackageButton"

@onready var status_label: Label = $MainContainer/MarginContainer/Status
@onready var package_list: VBoxContainer = $MainContainer/Body/PackageList
@onready var menu_button: Button = $MainContainer/Menu
@onready var http_package_list: HTTPRequest = $HttpPackageList

var remote_package_array: Array = []

func _ready():
	menu_button.pressed.connect(_on_menu_pressed)
	http_package_list.request_completed.connect(_on_package_list_request_completed)
	# Must check signal is_connected to limit 1 connection on scene re-entry
	if not DownloadManagerAutoload.download_completed.is_connected(_on_download_completed):
		DownloadManagerAutoload.download_completed.connect(_on_download_completed)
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

	for pack in remote_package_array:
		pack["id"] = int(pack.get("id", -1))
		var button: DiscoveryPackageItem = PACKAGE_ITEM_SCENE.instantiate()
		package_list.add_child(button)
		button.name = "PackageButton%d" % pack["id"]
		button.setup_from_data(pack)
		button.pressed.connect(_on_package_item_pressed.bind(button, pack))
		if _is_package_installing(pack.get("catalog_file", "")):
			button.set_package_status(1) # Set INSTALLING status
			button.disabled = true
		elif _is_package_installed(pack.get("catalog_file", "")):
			button.set_package_status(2) # Set INSTALLED status
			button.disabled = true

func _on_package_item_pressed(
	button: DiscoveryPackageItem, package: Dictionary) -> void:
	button.set_package_status(1) # Set INSTALLING status
	button.disabled = true
	DownloadManagerAutoload.write_save_file(package.get("catalog_file"), package)
	DownloadManagerAutoload.downloads_queue.append(package)
	if not DownloadManagerAutoload.is_downloading:
		DownloadManagerAutoload.download_package()

func _is_package_installed(catalog_file: String) -> bool:
	if FileAccess.file_exists(CONTENT_PATH + "/catalog/" + catalog_file):
		return true
	return false

func _is_package_installing(catalog_file: String) -> bool:
	if FileAccess.file_exists(DOWNLOADS_PATH + "/" + catalog_file):
		return true
	return false

func _on_download_completed(package_id: int, status: int):
	var button : DiscoveryPackageItem = \
		get_node(PACKAGE_LIST_BUTTON_NAME + "%d" % package_id)
	button.set_package_status(status)
