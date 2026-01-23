extends Node

const CONTENT_PATH := "user://content"
const DOWNLOADS_PATH := "user://cache/downloads/packages"
const EXTRACT_PATH := "user://cache/downloads/packages/extract"

@onready var http_package: HTTPRequest = $HttpPackage

signal download_completed(package_id: int, status: int)

var downloads_queue: Array = []
var is_downloading: bool = false

func _ready():
	_ensure_user_downloads_dir()
	http_package.request_completed.connect(_on_package_download_request_completed)

func _ensure_user_downloads_dir() -> void:
	var dir := DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive(CONTENT_PATH + "/catalog")
		dir.make_dir_recursive(CONTENT_PATH + "/encounters")
		dir.make_dir_recursive(DOWNLOADS_PATH)
		dir.make_dir_recursive(EXTRACT_PATH)

func download_package():
	is_downloading = true
	var package = downloads_queue[0]
	if _is_package_cached(package.get("package_file")):
		# Skip download, extract cached package
		downloads_queue.pop_at(0)
		_extract_downloaded_archive(package)
	else:
		# Make HTTP request to download package
		var err := http_package.request(package.get("package_url"))
		if err != OK:
			push_error("Invalid package %s" % package.get("package_url"))
			return

func _is_package_cached(package_file: String) -> bool:
	if FileAccess.file_exists(DOWNLOADS_PATH + "/" + package_file):
		return true
	return false

func _on_package_download_request_completed(
	result:        int,
	response_code: int,
	_headers:       PackedStringArray,
	body:          PackedByteArray) -> void:

	if result != HTTPRequest.RESULT_SUCCESS or \
		response_code < 200 or response_code >= 300:
		push_error("Failed to download package archive.")
		return

	# Prepare path and file
	var package: Dictionary = downloads_queue.pop_at(0)
	var package_file: String = package.get("package_file")
	var filepath: String = DOWNLOADS_PATH + "/" + package_file
	var file := FileAccess.open(filepath, FileAccess.WRITE)

	if not file:
		push_error("Failed to save downloaded package.")
		return

	# Write data to file
	file.store_buffer(body)
	file.close()

	# Extract data
	_extract_downloaded_archive(package)

func _extract_downloaded_archive(package: Dictionary):
	var reader := ZIPReader.new()
	var err := reader.open(DOWNLOADS_PATH + "/" + package.get("package_file"))
	if err != OK:
		push_error("Failed to extract downloaded package.")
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
	var extracted = "{0}/catalog_{1}".format([EXTRACT_PATH, package.get("id")])
	_move_dir_contents(extracted, CONTENT_PATH)

	# Delete download save file
	delete_save_file(package.get("catalog_file"))

	# Emit download completion signal
	emit_signal("download_completed", package.get("id"), 2)

	is_downloading = false 	# Reset downloads
	if downloads_queue.size() > 0:
		download_package()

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

func _save_file_path(key: String) -> String:
	return DOWNLOADS_PATH + "/" + key

func _create_save_file(key: String) -> void:
	var file := FileAccess.open(_save_file_path(key), FileAccess.WRITE)
	file.store_string("{}")
	file.close()

func write_save_file(key: String, data: Dictionary) -> void:
	var file := FileAccess.open(_save_file_path(key), FileAccess.WRITE)
	var json := JSON.stringify(data, "\t")
	file.store_string(json)
	file.close()

func read_save_file(key: String) -> Dictionary:
	var file := FileAccess.open(_save_file_path(key), FileAccess.READ)
	if file == null:
		# File does not exist. Create file, read again.
		_create_save_file(key)
		file = FileAccess.open(_save_file_path(key), FileAccess.READ)
	var text := file.get_as_text()
	file.close()
	if text.length() > 0:
		var data : Variant = JSON.parse_string(text)
		if data is Dictionary:
			# Parsing JSON converts numbers to floats.
			# Convert floats back to ints
			data["id"] = int(data.get("id", -1))
			return data
		else:
			# Failed. Make new save file.
			_create_save_file(key)
	return {}

func delete_save_file(key: String) -> void:
	var path := _save_file_path(key)
	var parent := path.get_base_dir()
	var file := path.get_file()
	var parent_dir := DirAccess.open(parent)
	if parent_dir:
		parent_dir.remove(file)
