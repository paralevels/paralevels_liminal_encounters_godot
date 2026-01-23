extends Node

const CONTENT_PATH := "user://content"
const DOWNLOADS_PATH := "user://cache/downloads/packages"
const EXTRACT_PATH := "user://cache/downloads/packages/extract"

@onready var http_package: HTTPRequest = $HttpPackage

signal package_status_changed(package_id: int, status: int)

# status enum (use ints)
const STATUS_RETRY := -1
const STATUS_NEW := 0
const STATUS_QUEUED := 1
const STATUS_DOWNLOADING := 2
const STATUS_INSTALLING := 3
const STATUS_INSTALLED := 4

var package_status: Dictionary = {} # { package_id (int): status (int)}
var package_extract_path: String = ""
var downloads_queue: Array = []

func _ready():
	_ensure_user_downloads_dir()
	http_package.request_completed.connect(_install_package)

func _ensure_user_downloads_dir() -> void:
	var dir := DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive(CONTENT_PATH + "/catalog")
		dir.make_dir_recursive(CONTENT_PATH + "/encounters")
		dir.make_dir_recursive(DOWNLOADS_PATH)
		dir.make_dir_recursive(EXTRACT_PATH)

func get_package_status(package_id: int) -> int:
	if package_status.has(package_id):
		return package_status.get(package_id, STATUS_NEW)
	elif _read_save_file(package_id).get("id") == package_id:
		# No active status but save file left behind
		return STATUS_RETRY
	return STATUS_NEW

func _set_package_status(package_id: int, status: int) -> void:
	if status == STATUS_INSTALLED:
		package_status.erase(package_id)
		_delete_save_file(package_id)
		_delete_dir_recursive(package_extract_path)
	else:
		package_status[package_id] = status
		_write_save_file(package_id, status)
	emit_signal("package_status_changed", package_id, status)

func queue_package(package: Dictionary) -> void:
	var package_id: int = package.get("id", -1)
	if _is_package_in_queue(package_id):
		return
	if _read_save_file(package_id).get("id") == package_id:
		# Save file already exists. Delete cache, and retry
		_delete_cache(package.get("package_file", ""))
	downloads_queue.append(package)
	_set_package_status(package_id, STATUS_QUEUED)
	if downloads_queue.size() == 1:
		_download_package()

func _is_package_in_queue(package_id: int) -> bool:
	for p in downloads_queue:
		if int(p.get("id", -1)) == package_id:
			return true
	return false

func _delete_cache(package_file: String) -> void:
	var parent_dir := DirAccess.open(DOWNLOADS_PATH)
	if parent_dir:
		parent_dir.remove(package_file)

func _download_package() -> void:
	var package = downloads_queue[0]
	if _is_package_cached(package.get("package_file")):
		# Skip download, extract cached package
		_extract_package(package)
	else:
		_set_package_status(package.get("id"), STATUS_DOWNLOADING)
		# Make HTTP request to download package
		var err := http_package.request(package.get("package_url"))
		if err != OK:
			push_error("Invalid package %s" % package.get("package_url"))
			_finish_download()

func _is_package_cached(package_file: String) -> bool:
	if FileAccess.file_exists(DOWNLOADS_PATH + "/" + package_file):
		return true
	return false

func _install_package(
	res:      int,
	res_code: int,
	_headers: PackedStringArray,
	body:     PackedByteArray) -> void:

	if res != HTTPRequest.RESULT_SUCCESS or res_code < 200 or res_code >= 300:
		push_error("Failed to download package archive.")
		_finish_download()
		return

	# Prepare path and file
	var package: Dictionary = downloads_queue[0]
	var package_file: String = package.get("package_file")
	var filepath: String = DOWNLOADS_PATH + "/" + package_file
	var file := FileAccess.open(filepath, FileAccess.WRITE)

	_set_package_status(package.get("id"), STATUS_INSTALLING)

	if not file:
		push_error("Failed to save downloaded package.")
		_finish_download()
		return

	# Write data to file
	file.store_buffer(body)
	file.close()

	_extract_package(package)

func _extract_package(package: Dictionary) -> void:
	var reader := ZIPReader.new()
	var err := reader.open(DOWNLOADS_PATH + "/" + package.get("package_file"))
	if err != OK:
		push_error("Failed to extract downloaded package.")
		_finish_download()
		return

	# Loop over files in the package archive
	var files := reader.get_files()
	for path in files:
		# Skip over attempts to leave the current directory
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
		var data: PackedByteArray = reader.read_file(path)
		var file2 := FileAccess.open(extract_path, FileAccess.WRITE)
		if file2 == null:
			push_error("Failed to extract file %s" % extract_path)
			continue
		file2.store_buffer(data)
		file2.close()

	# Move extracted files to the content directory
	package_extract_path = "%s/catalog_%d" % [EXTRACT_PATH, package.get("id")]
	_move_dir_contents(package_extract_path, CONTENT_PATH)

	_set_package_status(package.get("id"), STATUS_INSTALLED)

	_finish_download()

func _finish_download():
	if not downloads_queue.is_empty():
		# End current download.
		downloads_queue.pop_at(0)
		if downloads_queue.size() > 0:
			# Start next download.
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
		_move_dir_recursive(src_dir.path_join(d), dst_dir.path_join(d))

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

func _save_file_path(package_id: int) -> String:
	return DOWNLOADS_PATH + "/download_%d.json" % package_id

func _write_save_file(package_id: int, status: int) -> void:
	var file := FileAccess.open(_save_file_path(package_id), FileAccess.WRITE)
	var json := JSON.stringify({ "id":package_id, "status": status }, "\t")
	file.store_string(json)
	file.close()

func _read_save_file(package_id: int) -> Dictionary:
	var path := _save_file_path(package_id)
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text := file.get_as_text()
	file.close()
	if text.length() > 0:
		var data : Variant = JSON.parse_string(text)
		if data is Dictionary:
			# Parsing JSON converts numbers to floats.
			# Convert floats back to ints
			data["id"] = int(data.get("id", -1))
			return data
	return {}

func _delete_save_file(package_id: int) -> void:
	var path := _save_file_path(package_id)
	var parent := path.get_base_dir()
	var file := path.get_file()
	var parent_dir := DirAccess.open(parent)
	if parent_dir:
		parent_dir.remove(file)
