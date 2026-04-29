extends Node

@onready var http_package: HTTPRequest = $HttpPackage
@onready var http_remote_list: HTTPRequest = $HttpRemoteList

signal download_status_changed(content_type: String, content_id: int, status: int)

# status enum (use ints)
const STATUS_FAILED := -2
const STATUS_RETRY := -1
const STATUS_NEW := 0
const STATUS_QUEUED := 1
const STATUS_DOWNLOADING := 2
const STATUS_INSTALLING := 3
const STATUS_INSTALLED := 4

var package_status: Dictionary = {} # { "type:id": status (int)}
var downloads_queue: Array = []
var remote_content_cache: Dictionary = {
	"package": {},
	"encounter": {},
}
var pending_remote_list_type: String = ""

func _ready():
	_ensure_user_downloads_dir()
	http_package.request_completed.connect(_install_package)
	http_remote_list.request_completed.connect(_on_remote_list_request_completed)

func _ensure_user_downloads_dir() -> void:
	var dir := DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive(Settings.USER_CONTENT_CATALOGS)
		dir.make_dir_recursive(Settings.USER_CONTENT_ENCOUNTERS)
		dir.make_dir_recursive(Settings.USER_CACHE_DOWNLOADS_PACKAGES)

func get_download_status(content_type: String, content_id: int) -> int:
	var key := _status_key(content_type, content_id)
	if package_status.has(key):
		return package_status.get(key, STATUS_NEW)
	elif _read_save_file(content_type, content_id).get("id") == content_id:
		# No active status but save file left behind
		return STATUS_RETRY
	return STATUS_NEW

func _set_package_status(content_type: String, content_id: int, status: int) -> void:
	var key := _status_key(content_type, content_id)
	if status == STATUS_INSTALLED:
		package_status.erase(key)
		_delete_save_file(content_type, content_id)
	else:
		package_status[key] = status
		_write_save_file(content_type, content_id, status)
	_log_download_status_event(content_type, content_id, status)
	emit_signal("download_status_changed", content_type, content_id, status)

func queue_package(package: Dictionary) -> void:
	queue_content(package)

func queue_encounter(encounter_id: int) -> void:
	queue_content({
		"content_type": "encounter",
		"id": encounter_id,
	})

func queue_content(package: Dictionary) -> void:
	var content_type := str(package.get("content_type", "package"))
	var package_id: int = int(package.get("id", -1))
	if _is_package_in_queue(content_type, package_id):
		return
	if _read_save_file(content_type, package_id).get("id") == package_id:
		# Save file already exists. Delete save file, fresh retry
		_delete_save_file(content_type, package_id)
	downloads_queue.append(package)
	_set_package_status(content_type, package_id, STATUS_QUEUED)
	if downloads_queue.size() == 1:
		_process_queue()

func get_active_download_progress() -> Dictionary:
	if downloads_queue.is_empty():
		return {}
	var current_item: Dictionary = downloads_queue[0]
	var content_type := str(current_item.get("content_type", "package"))
	var content_id := int(current_item.get("id", -1))
	return {
		"content_type": content_type,
		"id": content_id,
		"status": get_download_status(content_type, content_id),
		"downloaded_bytes": http_package.get_downloaded_bytes(),
		"body_size": http_package.get_body_size(),
	}

func _is_package_in_queue(content_type: String, package_id: int) -> bool:
	for p in downloads_queue:
		if str(p.get("content_type", "package")) == content_type \
		and int(p.get("id", -1)) == package_id:
			return true
	return false

func _delete_cache(package_file: String) -> void:
	var parent_dir := DirAccess.open(Settings.USER_CACHE_DOWNLOADS_PACKAGES)
	if parent_dir:
		parent_dir.remove(package_file)

func _process_queue() -> void:
	if downloads_queue.is_empty():
		push_warning("Queue is empty.")
		return
	var package = downloads_queue[0]
	var content_type := str(package.get("content_type", "package"))
	var pid: int = int(package.get("id", -1))
	if get_download_status(content_type, pid) != STATUS_QUEUED:
		_safe_fail(package, STATUS_RETRY, "Tried to download content that's not on queue.")
		return

	if not _is_content_resolved(package):
		if not _resolve_content(package):
			_request_remote_descriptor(content_type)
			return

	_set_package_status(content_type, pid, STATUS_DOWNLOADING)
	# Make HTTP request to download content archive
	var archive_url := _get_download_url(package)
	var err := http_package.request(archive_url)
	if err != OK:
		_safe_fail(package, STATUS_RETRY, "Invalid package %s" % archive_url)

func _is_package_cached(package_file: String) -> bool:
	return FileAccess.file_exists("{0}/{1}".format(
		[Settings.USER_CACHE_DOWNLOADS_PACKAGES, package_file]))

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
	var content_type := str(package.get("content_type", "package"))
	var pid: int = int(package.get("id", -1))
	var package_file: String = _get_download_file_name(package)
	var filepath: String = "{0}/{1}".format(
		[Settings.USER_CACHE_DOWNLOADS_PACKAGES, package_file])

	if res != HTTPRequest.RESULT_SUCCESS or res_code < 200 or res_code >= 300:
		_safe_fail(package, STATUS_RETRY, "Failed to download package.")
		return

	var file := FileAccess.open(filepath, FileAccess.WRITE)
	if not file:
		_safe_fail(package, STATUS_RETRY, "Failed to save downloaded package.")
		return

	# Write data to file
	file.store_buffer(body)
	file.close()

	_set_package_status(content_type, pid, STATUS_INSTALLING)
	_extract_package(package)

func _extract_package(package: Dictionary) -> void:
	var pid := int(package.get("id", -1))
	var content_type := str(package.get("content_type", "package"))
	var zip_path: String = "{0}/{1}".format(
		[Settings.USER_CACHE_DOWNLOADS_PACKAGES, _get_download_file_name(package)])
	var zr := ZIPReader.new()
	var err := zr.open(zip_path)
	if err != OK:
		_safe_fail_install(package, "ZIP open failed: %d" % err)
		return

	# 1) Read manifest from zip (no extraction)
	var manifest_info := _read_manifest_from_zip(zr)
	if manifest_info.is_empty():
		_safe_fail_install(package, "Missing/invalid manifest.json in package.", zr)
		return
	var manifest: Dictionary = manifest_info.get("manifest", {})
	var manifest_path_prefix: String = str(manifest_info.get("root_prefix", ""))
	var root_prefix: String = _resolve_manifest_root_prefix(manifest, manifest_path_prefix)
	if root_prefix == "":
		_safe_fail_install(package, "Manifest root is invalid.", zr)
		return

	# 2) Validate manifest matches package
	if content_type == "encounter" and manifest.has("id") and int(manifest.get("id", -2)) != pid:
		_safe_fail_install(package, "Manifest id mismatch. expected=%d got=%s" \
			% [pid, str(manifest.get("id"))], zr)
		return

	var files: Array = manifest.get("files", [])
	if files.is_empty():
		_safe_fail_install(package, "Manifest has no files[].", zr)
		return

	# 3) Build allowed set of zip entries
	var allowed := {}
	allowed[root_prefix + "manifest.json"] = true
	for rel in files:
		var rel_s := String(rel)
		if rel_s.begins_with("/") or rel_s.contains("..") or rel_s.contains("\\"):
			_safe_fail_install(package, "Manifest has suspicious path: %s" % rel_s, zr)
			return
		var install_rel := _normalize_manifest_install_path(content_type, pid, rel_s)
		if install_rel == "":
			_safe_fail_install(package, "Manifest path not installable: %s" % rel_s, zr)
			return
		allowed[root_prefix + rel_s] = true

	# 4) Strict validation against zip file list
	var zip_files := zr.get_files()
	for z in zip_files:
		var zpath := String(z)
		if zpath.ends_with("/"):
			continue # ignore dir entries if present
		if not allowed.has(zpath):
			_safe_fail_install(package, "Zip contains unexpected file: %s" % zpath, zr)
			return

	# 4b) Every required file must exist in zip
	for k in allowed.keys():
		if String(k).ends_with("/"):
			continue
		# skip manifest itself here
		if k == root_prefix + "manifest.json":
			continue
		if not zip_files.has(k):
			_safe_fail_install(package, "Zip missing required file: %s" % k, zr)
			return

	# 5) Extract only required files to final destinations
	for rel in files:
		var rel_s := String(rel)
		var zip_entry := root_prefix + rel_s
		if not zip_files.has(zip_entry):
			_safe_fail_install(package, "Missing file: %s" % zip_entry, zr)
			return
		var bytes: PackedByteArray = zr.read_file(zip_entry)
		var install_rel := _normalize_manifest_install_path(content_type, pid, rel_s)
		var out_path := _map_package_rel_to_install_path(install_rel)
		if out_path == "":
			_safe_fail_install(package, "Manifest path not installable: %s" % rel_s, zr)
			return

		_ensure_parent_dir(out_path)

		# overwrite behavior
		if FileAccess.file_exists(out_path):
			var dd := DirAccess.open(out_path.get_base_dir())
			if dd:
				dd.remove(out_path.get_file())

		var out := FileAccess.open(out_path, FileAccess.WRITE)
		if out == null:
			_safe_fail_install(package, "Failed to write: %s" % out_path, zr)
			return
		out.store_buffer(bytes)
		out.close()

	zr.close()

	_set_package_status(content_type, pid, STATUS_INSTALLED)
	_delete_cache(_get_download_file_name(package))
	_finish_download()

func _safe_fail(package: Dictionary, status: int, msg: String) -> void:
	push_error(msg)
	_set_package_status(
		str(package.get("content_type", "package")),
		int(package.get("id", -1)),
		status)
	_finish_download()

func _safe_fail_install(package: Dictionary, msg: String, zr: ZIPReader = null) -> void:
	if zr != null:
		zr.close()
	_delete_cache(_get_download_file_name(package))
	_safe_fail(package, STATUS_FAILED, msg)

func _finish_download():
	if not downloads_queue.is_empty():
		# End current download.
		downloads_queue.pop_at(0)
		if downloads_queue.size() > 0:
			# Start next download.
			_process_queue()

func _log_download_status_event(content_type: String, content_id: int, status: int) -> void:
	var event_id := -1
	match content_type:
		"encounter":
			match status:
				STATUS_QUEUED:
					event_id = Event.EVENT_ENCOUNTER_PACKAGE_QUEUED
				STATUS_DOWNLOADING:
					event_id = Event.EVENT_ENCOUNTER_PACKAGE_DOWNLOADING
				STATUS_INSTALLING:
					event_id = Event.EVENT_ENCOUNTER_PACKAGE_INSTALLING
				STATUS_INSTALLED:
					event_id = Event.EVENT_ENCOUNTER_PACKAGE_INSTALLED
		"package":
			match status:
				STATUS_QUEUED:
					event_id = Event.EVENT_DISCOVERY_PACKAGE_QUEUED
				STATUS_DOWNLOADING:
					event_id = Event.EVENT_DISCOVERY_PACKAGE_DOWNLOADING
				STATUS_INSTALLING:
					event_id = Event.EVENT_DISCOVERY_PACKAGE_INSTALLING
				STATUS_INSTALLED:
					event_id = Event.EVENT_DISCOVERY_PACKAGE_INSTALLED
	if event_id < 0:
		return
	if content_type == "encounter":
		Event.log_encounter_event(event_id, content_id, status)
	else:
		Event.log_package_event(event_id, content_id, status)

func _request_remote_descriptor(content_type: String) -> void:
	if pending_remote_list_type != "":
		return
	var src := _get_remote_source(content_type)
	if src == "":
		_safe_fail(downloads_queue[0], STATUS_FAILED, "Unknown content type: %s" % content_type)
		return
	pending_remote_list_type = content_type
	var err := http_remote_list.request(src)
	if err != OK:
		pending_remote_list_type = ""
		_safe_fail(downloads_queue[0], STATUS_RETRY, "Failed to request remote list: %s" % src)

func _on_remote_list_request_completed(
	res:      int,
	res_code: int,
	_headers: PackedStringArray,
	body:     PackedByteArray) -> void:

	var content_type := pending_remote_list_type
	pending_remote_list_type = ""
	if downloads_queue.is_empty():
		return

	if res != HTTPRequest.RESULT_SUCCESS or res_code < 200 or res_code >= 300:
		_safe_fail(downloads_queue[0], STATUS_RETRY, "Failed to load remote list for %s." % content_type)
		return

	var text := body.get_string_from_utf8()
	var data : Variant = JSON.parse_string(text)
	if not (data is Array):
		_safe_fail(downloads_queue[0], STATUS_FAILED, "Invalid remote list data for %s." % content_type)
		return

	_cache_remote_list(content_type, data)
	if downloads_queue.is_empty():
		return

	var current_item: Dictionary = downloads_queue[0]
	if str(current_item.get("content_type", "package")) != content_type:
		_process_queue()
		return

	if not _resolve_content(current_item):
		_safe_fail(current_item, STATUS_FAILED, "Remote content %s %d was not found." % [
			content_type,
			int(current_item.get("id", -1)),
		])
		return

	_process_queue()

func _read_manifest_from_zip(zr: ZIPReader) -> Dictionary:
	var manifest_path := ""
	for zip_entry in zr.get_files():
		var entry_path := String(zip_entry)
		if entry_path.ends_with("/"):
			continue
		if entry_path.ends_with("/manifest.json") or entry_path == "manifest.json":
			manifest_path = entry_path
			break

	if manifest_path == "":
		return {}

	var bytes: PackedByteArray = zr.read_file(manifest_path)
	if bytes.is_empty():
		return {}

	var text := bytes.get_string_from_utf8()
	var v: Variant = JSON.parse_string(text)
	if not (v is Dictionary):
		return {}

	var root_prefix := manifest_path.trim_suffix("manifest.json")
	return {
		"manifest": v,
		"root_prefix": root_prefix,
	}

func _resolve_manifest_root_prefix(manifest: Dictionary, manifest_path_prefix: String) -> String:
	var manifest_root := str(manifest.get("root", ""))
	if manifest_root != "":
		if manifest_root.begins_with("/") or manifest_root.contains("..") or manifest_root.contains("\\"):
			return ""
		if not manifest_root.ends_with("/"):
			manifest_root += "/"
		if manifest_path_prefix == "":
			return manifest_root
		if manifest_path_prefix == manifest_root:
			return manifest_root
		return manifest_path_prefix
	return manifest_path_prefix

func _map_package_rel_to_install_path(rel: String) -> String:
	if rel.begins_with("catalogs/") or rel.begins_with("encounters/"):
		return "{0}/{1}".format([Settings.USER_CONTENT, rel])
	return ""

func _normalize_manifest_install_path(content_type: String, content_id: int, rel: String) -> String:
	match content_type:
		"package":
			if rel.begins_with("catalogs/") or rel.begins_with("encounters/"):
				return rel
			return ""
		"encounter":
			if rel == Settings.ENCOUNTER_FILE or rel.begins_with("images/"):
				return "encounters/{0}/{1}".format([content_id, rel])
			if rel.begins_with("encounters/"):
				return rel
			return ""
	return ""

func _get_download_url(package: Dictionary) -> String:
	var package_url := str(package.get("package_url", ""))
	if package_url != "":
		return package_url
	return str(package.get("archive_url", ""))

func _get_download_file_name(package: Dictionary) -> String:
	var package_file := str(package.get("package_file", ""))
	if package_file != "":
		return package_file
	return "%s_%d.zip" % [
		str(package.get("content_type", "package")),
		int(package.get("id", -1)),
	]

func _status_key(content_type: String, content_id: int) -> String:
	return "%s:%d" % [content_type, content_id]

func _is_content_resolved(package: Dictionary) -> bool:
	return _get_download_url(package) != "" and _get_download_file_name(package) != ""

func _get_remote_source(content_type: String) -> String:
	match content_type:
		"package":
			return Settings.PACKAGE_REMOTE_SRC
		"encounter":
			return Settings.ENCOUNTER_REMOTE_SRC
	return ""

func _cache_remote_list(content_type: String, data: Array) -> void:
	for item in data:
		if not (item is Dictionary):
			continue
		var content_id := int(item.get("id", -1))
		if content_id < 0:
			continue
		remote_content_cache[content_type][content_id] = _normalize_remote_item(content_type, item)

func _normalize_remote_item(content_type: String, item: Dictionary) -> Dictionary:
	var normalized := {
		"content_type": content_type,
		"id": int(item.get("id", -1)),
		"package_file": str(item.get("package_file", "")),
		"package_url": str(item.get("package_url", "")),
		"archive_url": str(item.get("archive_url", "")),
	}
	if content_type == "package":
		normalized["title"] = str(item.get("title", "Untitled Package"))
		normalized["description"] = str(item.get("description", ""))
		normalized["image_url"] = str(item.get("image_url", ""))
		normalized["version"] = str(item.get("version", ""))
	return normalized

func _resolve_content(package: Dictionary) -> bool:
	if _is_content_resolved(package):
		return true
	var content_type := str(package.get("content_type", "package"))
	var content_id := int(package.get("id", -1))
	if not remote_content_cache.has(content_type):
		return false
	var cached_item: Dictionary = remote_content_cache[content_type].get(content_id, {})
	if cached_item.is_empty():
		return false
	for key in cached_item.keys():
		if not package.has(key) or str(package.get(key, "")) == "":
			package[key] = cached_item[key]
	return _is_content_resolved(package)

func _ensure_parent_dir(full_path: String) -> void:
	var dir := DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive(full_path.get_base_dir())

func _save_file_path(content_type: String, content_id: int) -> String:
	return "{0}/download_{1}_{2}.json".format(
		[Settings.USER_CACHE_DOWNLOADS_PACKAGES, content_type, content_id])

func _write_save_file(content_type: String, content_id: int, status: int) -> void:
	var file := FileAccess.open(_save_file_path(content_type, content_id), FileAccess.WRITE)
	var json := JSON.stringify(
		{ "content_type": content_type, "id": content_id, "status": status }, "\t")
	file.store_string(json)
	file.close()

func _read_save_file(content_type: String, content_id: int) -> Dictionary:
	var path := _save_file_path(content_type, content_id)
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

func _delete_save_file(content_type: String, content_id: int) -> void:
	var path := _save_file_path(content_type, content_id)
	var parent := path.get_base_dir()
	var file := path.get_file()
	var parent_dir := DirAccess.open(parent)
	if parent_dir:
		parent_dir.remove(file)
