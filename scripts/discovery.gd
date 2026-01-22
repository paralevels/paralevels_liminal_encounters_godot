extends Control

const PACKAGE_ITEM_SCENE := preload("res://scenes/discovery_package_item.tscn")
const PACKAGE_LIST_REMOTE_SRC := "https://paralevels.com/resources/data/le/catalog/list.json"
const MAIN_MENU := "res://scenes/encounters_menu.tscn"
const CONTENT_PATH := "user://content"
const DOWNLOADS_PATH := "user://cache/downloads/packages"
const EXTRACT_PATH := "user://cache/downloads/packages/extract"
const PACKAGE_LIST_BUTTON_NAME := "MainContainer/Body/PackageList/PackageButton"

@onready var status_label: Label = $MainContainer/MarginContainer/Status
@onready var package_list: VBoxContainer = $MainContainer/Body/PackageList
@onready var menu_button: Button = $MainContainer/Menu
@onready var http_package_list: HTTPRequest = $HttpPackageList
@onready var http_package: HTTPRequest = $HttpPackage

var remote_package_array: Array = []
var downloads_queue: Array = []
var downloading: bool = false

func _ready():
	_ensure_user_downloads_dir()
	menu_button.pressed.connect(_on_menu_pressed)
	http_package_list.request_completed.connect(_on_package_list_request_completed)
	http_package.request_completed.connect(_on_package_download_request_completed)
	_fetch_remote_package_list()

func _ensure_user_downloads_dir() -> void:
	var dir := DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive(CONTENT_PATH + "/catalog")
		dir.make_dir_recursive(CONTENT_PATH + "/encounters")
		dir.make_dir_recursive(DOWNLOADS_PATH)
		dir.make_dir_recursive(EXTRACT_PATH)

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
		button.name = "PackageButton%s" % pack["id"]
		button.setup_from_data(pack)
		button.pressed.connect(_on_package_item_pressed.bind(button, pack))
		if _is_package_installed(pack.get("catalog_file", "")):
			button.set_package_status(2) # Set INSTALLED status
			button.disabled = true

func _on_package_item_pressed(
	button: DiscoveryPackageItem, package: Dictionary) -> void:
	button.set_package_status(1) # Set INSTALLING status
	downloads_queue.append(package)
	if not downloading:
		_download_package()

func _is_package_installed(catalog_file: String) -> bool:
	if FileAccess.file_exists(CONTENT_PATH + "/catalog/" + catalog_file):
		return true
	return false

func _is_package_cached(package_file: String) -> bool:
	if FileAccess.file_exists(DOWNLOADS_PATH + "/" + package_file):
		return true
	return false

func _download_package():
	downloading = true
	var package = downloads_queue[0]
	if _is_package_cached(package.get("package_file")):
		downloads_queue.pop_at(0) # Skip download, go to extraction
		_extract_downloaded_archive(package)
	else:
		var err := http_package.request(package.get("package_url"))
		if err != OK:
			status_label.text = "Invalid package %s" % package.get("package_url")
			return

func _on_package_download_request_completed(
	result:        int,
	response_code: int,
	_headers:       PackedStringArray,
	body:          PackedByteArray) -> void:

	if result != HTTPRequest.RESULT_SUCCESS or \
		response_code < 200 or response_code >= 300:
		status_label.text = "Failed to download package archive."
		return

	# Write package file to downloads directory
	var package: Dictionary = downloads_queue.pop_at(0)
	var package_file: String = package.get("package_file")
	var filepath: String = DOWNLOADS_PATH + "/" + package_file
	var file := FileAccess.open(filepath, FileAccess.WRITE)

	if not file:
		status_label.text = "Failed to save downloaded package."
		return

	file.store_buffer(body)
	file.close()

	_extract_downloaded_archive(package)

func _extract_downloaded_archive(package: Dictionary):
	var zip_reader := ZIPReader.new()
	var err := zip_reader.open(DOWNLOADS_PATH + "/" + package.get("package_file"))
	if err != OK:
		status_label.text = "Failed to extract downloaded package."
		return

	# Loop over files in the package zip file
	var files := zip_reader.get_files()
	for path in files:
		# Prevent zip slip
		if path.contains("..") or path.begins_with("/") or path.begins_with("\\"):
			continue
		
		# Append file to extract path
		var extract_path := EXTRACT_PATH.path_join(path)

		# A directory. Create it and skip.
		if path.ends_with("/"):
			_create_dir(extract_path)
			continue

		# A file. Create parent directories.
		_create_dir(extract_path)
		
		# Write file
		var data: PackedByteArray = zip_reader.read_file(path)
		var file2 := FileAccess.open(extract_path, FileAccess.WRITE)
		if file2 == null:
			push_error("Failed to extract file %s" % extract_path)
			continue
		file2.store_buffer(data)
		file2.close()

	# Move extracted files to the content directory
	var extracted_dir = "{0}/catalog_{1}".format([EXTRACT_PATH, package.get("id")])
	_move_dir_contents(extracted_dir, CONTENT_PATH)

	# Set button status INSTALLED
	var button: Button = get_node(PACKAGE_LIST_BUTTON_NAME + str(package["id"]))
	button.set_package_status(2) # Set INSTALLED status
	downloading = false 	# Reset downloads
	if downloads_queue.size() > 0:
		_download_package()

func _create_dir(full_path: String) -> void:
	var dir := DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive(full_path.get_base_dir())

func _move_dir_contents(src_dir: String, dst_dir: String) -> void:
	var dir := DirAccess.open(src_dir)
	if dir == null:
		push_error("Cannot open dir: %s" % src_dir)
		return

	# Move files in this directory
	for f in dir.get_files():
		_move_file(src_dir.path_join(f), dst_dir.path_join(f))

	# Recurse into subdirectories
	for d in dir.get_directories():
		var src_sub := src_dir.path_join(d)
		var dst_sub := dst_dir.path_join(d)
		_move_dir_recursive(src_sub, dst_sub)

	# After moving contents, remove now-empty src_dir (best-effort)
	var parent := src_dir.get_base_dir()
	var base := src_dir.get_file()
	var parent_dir := DirAccess.open(parent)
	if parent_dir:
		parent_dir.remove(base) # remove the directory entry if empty

func _move_dir_recursive(src_dir: String, dst_dir: String) -> void:
	var dir := DirAccess.open(src_dir)
	if dir == null:
		push_error("Cannot open dir: %s" % src_dir)
		return

	# Move files
	for f in dir.get_files():
		_move_file(src_dir.path_join(f), dst_dir.path_join(f))

	# Recurse directories
	for d in dir.get_directories():
		_move_dir_recursive(src_dir.path_join(d), dst_dir.path_join(d))

	# Remove now-empty source directory
	var parent := src_dir.get_base_dir()
	var base := src_dir.get_file()
	var parent_dir := DirAccess.open(parent)
	if parent_dir:
		parent_dir.remove(base)

func _move_file(src: String, dst: String) -> void:
	# If dst exists, remove it.
	if FileAccess.file_exists(dst):
		var dst_dir := DirAccess.open(dst.get_base_dir())
		if dst_dir:
			dst_dir.remove(dst.get_file())

	# Create sub-directories
	_create_dir(dst)

	# Move
	var src_dir := DirAccess.open(src.get_base_dir())
	if src_dir == null:
		push_error("Cannot open src dir for move: %s" % src)
		return

	var err := src_dir.rename(src, dst)
	if err != OK:
		push_error("Failed to move %s -> %s (err=%d)" % [src, dst, err])

func _delete_dir_recursive(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return

	var dir := DirAccess.open(path)
	if dir == null:
		push_error("Cannot open dir for delete: %s" % path)
		return

	# Delete files
	for f in dir.get_files():
		var errf := dir.remove(f)
		if errf != OK:
			push_warning("Failed to remove file %s/%s (err=%d)" % [path, f, errf])

	# Delete subdirs
	for d in dir.get_directories():
		_delete_dir_recursive(path.path_join(d))

	# Remove this directory from its parent
	var parent := path.get_base_dir()
	var base := path.get_file()
	var pdir := DirAccess.open(parent)
	if pdir:
		var errd := pdir.remove(base)
		if errd != OK:
			push_warning("Failed to remove dir %s (err=%d)" % [path, errd])
