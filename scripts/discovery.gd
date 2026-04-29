extends Control

const MAIN_MENU := "res://scenes/encounters_menu.tscn"
const PACKAGE_ITEM_SCENE := preload("res://scenes/discovery_package_item.tscn")
const PACKAGE_LIST := "MainContainer/Body/PackageList"

@onready var status_label: Label = $MainContainer/MarginContainer/Status
@onready var package_list: VBoxContainer = $MainContainer/Body/PackageList
@onready var menu_button: Button = $MainContainer/Menu
@onready var http_package_list: HTTPRequest = $HttpPackageList

var remote_package_array: Array = []

func _ready():
	Event.log_event(Event.EVENT_DISCOVERY_ENTERED)
	menu_button.pressed.connect(_on_menu_pressed)
	http_package_list.request_completed.connect(_on_package_list_request_completed)
	# Check signal is_connected to limit 1 connection on reload
	if not DownloadManagerAutoload.download_status_changed.is_connected(_on_download_status_changed):
		DownloadManagerAutoload.download_status_changed.connect(_on_download_status_changed)
	_fetch_remote_package_list()

func _on_menu_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_MENU)

func _fetch_remote_package_list() -> void:
	status_label.text = "...loading remote packages."
	var package_err := http_package_list.request(Settings.PACKAGE_REMOTE_SRC)
	if package_err != OK:
		status_label.text = "Failed to request package list."

func _on_package_list_request_completed(
	res:      int,
	res_code: int,
	_headers: PackedStringArray,
	body:     PackedByteArray) -> void:

	if res != HTTPRequest.RESULT_SUCCESS or res_code < 200 or res_code >= 300:
		status_label.text = "Failed to load remote package list."
		return

	var text := body.get_string_from_utf8()
	var data : Variant = JSON.parse_string(text)

	if data is Array:
		remote_package_array = _normalize_packages(data)
	else:
		status_label.text = "Invalid remote package list data."
		return

	_build_package_list()

func _normalize_packages(data: Array) -> Array:
	var packages: Array = []
	for item in data:
		if not (item is Dictionary):
			continue
		packages.append({
			"content_type": "package",
			"id": int(item.get("id", -1)),
			"title": str(item.get("title", "Untitled Package")),
			"description": str(item.get("description", "")),
			"package_file": str(item.get("package_file", "")),
			"package_size": str(item.get("package_size", "")),
			"package_url": str(item.get("package_url", "")),
			"archive_url": str(item.get("archive_url", "")),
			"image_url": str(item.get("image_url", "")),
			"version": str(item.get("version", "")),
		})
	return packages

func _build_package_list():
	# Clear previous
	for child in package_list.get_children():
		child.queue_free()

	if remote_package_array.is_empty():
		status_label.text = "No remote packages available."
		return

	status_label.text = "Press to install an extension package."

	for package in remote_package_array:
		var button: DiscoveryPackageItem = PACKAGE_ITEM_SCENE.instantiate()
		package_list.add_child(button)
		button.setup_from_data(package)
		button.pressed.connect(_on_package_item_pressed.bind(package))
		if _is_package_installed(int(package.get("id", -1))):
			button.set_package_status(4) # Set INSTALLED status
		else:
			button.set_package_status(
				DownloadManagerAutoload.get_download_status("package", int(package.get("id", -1))))

func _on_package_item_pressed(package: Dictionary) -> void:
	DownloadOverlay.show_overlay(
		{
			"content_type": "package",
			"id": int(package.get("id", -1)),
			"name": package.get("title", "Untitled"),
			"size": package.get("package_size", "Unknown"),
		},
		DownloadManagerAutoload.queue_package.bind(package))

func _is_package_installed(package_id: int) -> bool:
	return FileAccess.file_exists("{0}/{1}/{2}".format([
		Settings.USER_CONTENT_CATALOGS,
		package_id,
		Settings.CATALOG_FILE,
	]))

func _on_download_status_changed(content_type: String, content_id: int, status: int):
	if content_type != "package":
		return
	var btn : DiscoveryPackageItem = get_node_or_null(
		PACKAGE_LIST + "/%s_%d" % [content_type, content_id])
	if btn:
		btn.set_package_status(status)
