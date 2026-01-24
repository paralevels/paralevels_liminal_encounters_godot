extends Node

const CONTENT_PATH := "user://content"
const DOWNLOADS_PATH := "user://cache/downloads/packages"

@onready var http_package: HTTPRequest = $HttpPackage

signal package_status_changed(package_id: int, status: int)

# status enum (use ints)
const STATUS_FAILED := -2
const STATUS_RETRY := -1
const STATUS_NEW := 0
const STATUS_QUEUED := 1
const STATUS_DOWNLOADING := 2
const STATUS_INSTALLING := 3
const STATUS_INSTALLED := 4

var package_status: Dictionary = {} # { package_id (int): status (int)}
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
	else:
		package_status[package_id] = status
		_write_save_file(package_id, status)
	emit_signal("package_status_changed", package_id, status)

func queue_package(package: Dictionary) -> void:
	var package_id: int = int(package.get("id", -1))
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
	if downloads_queue.is_empty():
		push_warning("Queue is empty.")
		return
	var package = downloads_queue[0]
	if get_package_status(int(package.get("id", -1))) != STATUS_QUEUED:
		push_error("Attempted to download package that is not on queue.")
		_set_package_status(int(package.get("id")), STATUS_RETRY)
		_finish_download()
		return
	if _is_package_cached(package.get("package_file")):
		# Skip download, extract cached package
		_extract_package(package)
	else:
		_set_package_status(int(package.get("id", -1)), STATUS_DOWNLOADING)
		# Make HTTP request to download package
		var err := http_package.request(package.get("package_url"))
		if err != OK:
			push_error("Invalid package %s" % package.get("package_url"))
			_set_package_status(int(package.get("id", -1)), STATUS_RETRY)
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

	if downloads_queue.is_empty():
		push_warning("Download completed but queue is empty.")
		return

	# Prepare path and file
	var package: Dictionary = downloads_queue[0]
	var package_file: String = package.get("package_file")
	var filepath: String = DOWNLOADS_PATH + "/" + package_file
	var file := FileAccess.open(filepath, FileAccess.WRITE)

	if res != HTTPRequest.RESULT_SUCCESS or res_code < 200 or res_code >= 300:
		push_error("Failed to download package.")
		_set_package_status(int(package.get("id", -1)), STATUS_RETRY)
		_finish_download()
		return

	if not file:
		push_error("Failed to save downloaded package.")
		_set_package_status(int(package.get("id", -1)), STATUS_RETRY)
		_finish_download()
		return

	# Write data to file
	file.store_buffer(body)
	file.close()

	_set_package_status(int(package.get("id", -1)), STATUS_INSTALLING)

	_extract_package(package)

func _extract_package(package: Dictionary) -> void:
	var pid := int(package.get("id", -1))
	var zip_path: String = DOWNLOADS_PATH + "/" + package.get("package_file", "")
	var zr := ZIPReader.new()
	var err := zr.open(zip_path)
	if err != OK:
		push_error("ZIP open failed: %d" % err)
		_set_package_status(pid, STATUS_FAILED)
		_finish_download()
		return

	# 1) Read manifest from zip (no extraction)
	var manifest := _read_manifest_from_zip(zr, pid)
	if manifest.is_empty():
		push_error("Missing/invalid manifest.json in package.")
		_set_package_status(pid, STATUS_FAILED)
		_finish_download()
		return

	# 2) Validate manifest matches package
	if int(manifest.get("id", -2)) != pid:
		push_error("Manifest id mismatch. expected=%d got=%s" % [pid, str(manifest.get("id"))])
		_set_package_status(pid, STATUS_FAILED)
		_finish_download()
		return

	var root := String(manifest.get("root", ""))
	if root == "" or not root.ends_with("/"):
		push_error("Invalid manifest root: %s" % root)
		_set_package_status(pid, STATUS_FAILED)
		_finish_download()
		return

	var files: Array = manifest.get("files", [])
	if files.is_empty():
		push_error("Manifest has no files[].")
		_set_package_status(pid, STATUS_FAILED)
		_finish_download()
		return

	# 3) Build allowed set of zip entries
	var allowed := {} # Dictionary-as-set: { "catalog_2001/encounters/...": true }
	allowed[root + "manifest.json"] = true
	for rel in files:
		var rel_s := String(rel)
		if rel_s.begins_with("/") or rel_s.contains("..") or rel_s.contains("\\"):
			push_error("Manifest contains suspicious path: %s" % rel_s)
			_set_package_status(pid, STATUS_FAILED)
			_finish_download()
			return
		allowed[root + rel_s] = true

	# 4) Strict validation against zip file list
	var zip_files := zr.get_files()

	for z in zip_files:
		var zpath := String(z)
		if zpath.ends_with("/"):
			continue # ignore dir entries if present
		if not allowed.has(zpath):
			push_error("Zip contains unexpected file: %s" % zpath)
			_set_package_status(pid, STATUS_FAILED)
			_finish_download()
			return

	# 4b) Every required file must exist in zip
	for k in allowed.keys():
		if String(k).ends_with("/"):
			continue
		# skip manifest itself here
		if k == root + "manifest.json":
			continue
		if not zip_files.has(k):
			push_error("Zip missing required file: %s" % k)
			_set_package_status(pid, STATUS_FAILED)
			_finish_download()
			return

	# 5) Extract only required files to final destinations
	for rel in files:
		var rel_s := String(rel)
		var zip_entry := root + rel_s
		if not zip_files.has(zip_entry):
			push_error("Missing file: %s" % zip_entry)
			_set_package_status(pid, STATUS_FAILED)
			_finish_download()
			return
		var bytes: PackedByteArray = zr.read_file(zip_entry)

		var out_path := _map_package_rel_to_install_path(rel_s)
		if out_path == "":
			push_error("Manifest path not installable: %s" % rel_s)
			_set_package_status(pid, STATUS_FAILED)
			_finish_download()
			return

		_ensure_parent_dir(out_path)

		# overwrite behavior
		if FileAccess.file_exists(out_path):
			var dd := DirAccess.open(out_path.get_base_dir())
			if dd:
				dd.remove(out_path.get_file())

		var out := FileAccess.open(out_path, FileAccess.WRITE)
		if out == null:
			push_error("Failed to write: %s" % out_path)
			_set_package_status(pid, STATUS_FAILED)
			_finish_download()
			return
		out.store_buffer(bytes)
		out.close()

	zr.close()

	_set_package_status(pid, STATUS_INSTALLED)
	_finish_download()

func _read_manifest_from_zip(zr: ZIPReader, pid: int) -> Dictionary:
	# Find *any* manifest.json in the zip; require root folder.
	var manifest_path := ""
	for z in zr.get_files():
		var zpath := String(z)
		if zpath.ends_with("/"):
			continue
		if zpath.ends_with("/manifest.json"):
			manifest_path = zpath
			break

	if manifest_path == "":
		return {}

	var expected_root := "catalog_%d/" % pid
	if not manifest_path.begins_with(expected_root):
		return {}

	var bytes: PackedByteArray = zr.read_file(manifest_path)
	if bytes.is_empty():
		return {}

	var text := bytes.get_string_from_utf8()
	var v: Variant = JSON.parse_string(text)
	if v is Dictionary:
		if v.has("root") and manifest_path != v["root"] + "manifest.json":
			push_error("Manifest path mismatch: %s" % manifest_path)
			return {}
		# If root not set, infer root from location of manifest.json
		if not v.has("root"):
			v["root"] = manifest_path.trim_suffix("manifest.json")
		return v
	return {}

func _map_package_rel_to_install_path(rel: String) -> String:
	# Only allow these two roots. Everything else aborts.
	if rel.begins_with("catalog/"):
		return CONTENT_PATH + "/" + rel
	if rel.begins_with("encounters/"):
		return CONTENT_PATH + "/" + rel
	return ""

func _ensure_parent_dir(full_path: String) -> void:
	var dir := DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive(full_path.get_base_dir())

func _finish_download():
	if not downloads_queue.is_empty():
		# End current download.
		downloads_queue.pop_at(0)
		if downloads_queue.size() > 0:
			# Start next download.
			_download_package()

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
