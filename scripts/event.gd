extends Node

@onready var http_event: HTTPRequest = $HTTPEvent

# Event ID
const EVENT_APP_LAUNCHED                  = 0
const EVENT_ENCOUNTER_ENTERED             = 1
const EVENT_ENCOUNTER_SCENE_CHANGED       = 2
const EVENT_ENCOUNTER_ENDED               = 3
const EVENT_ENCOUNTER_CHOICE_MADE         = 4
const EVENT_ENCOUNTER_PACKAGE_QUEUED      = 10
const EVENT_ENCOUNTER_PACKAGE_DOWNLOADING = 11
const EVENT_ENCOUNTER_PACKAGE_INSTALLING  = 12
const EVENT_ENCOUNTER_PACKAGE_INSTALLED   = 13
const EVENT_DISCOVERY_ENTERED             = 20
const EVENT_DISCOVERY_PACKAGE_QUEUED      = 21
const EVENT_DISCOVERY_PACKAGE_DOWNLOADING = 22
const EVENT_DISCOVERY_PACKAGE_INSTALLING  = 23
const EVENT_DISCOVERY_PACKAGE_INSTALLED   = 24
const EVENT_PAYMENT_ENTERED               = 30
const EVENT_PAYMENT_PACKAGE_TOGGLED_TRUE  = 31
const EVENT_PAYMENT_PACKAGE_TOGGLED_FALSE = 32
const EVENT_PAYMENT_PURCHASE_BUTTON_PRESSED = 33
const EVENT_PAYMENT_PURCHASE_RESPONSE_SUCCESS = 34
const EVENT_PAYMENT_PURCHASE_RESPONSE_FAILURE = 35
const EVENT_PAYMENT_RESTORE_BUTTON_PRESSED = 36

# Event app server
const APP_SERVER := "https://paralevels.com/api/event"

# Content-Type
const CONTENT_TYPE := "Content-Type: application/json"

# Version
const APP_VERSION := "1.1.3"
const USER_ID_FILE := "user://data/event_user_id.txt"

# Body
const BODY := {
	"type":   "le_app",     # (Required) Event type. Must be le_app for this app.
	"id":     -1,           # (Required) Event ID. See constant integers above.
	"app":    "Unknown",    # (Required) Installed application version
	"user":   "Unknown",    # (Required) Client user identifier
	"device": "Unknown",    # (Required) Device name, e.g. iPhone 12
	"request_id": "",       # (Optional) Request ID, e.g. UUID or unique string
	"client_timestamp": "", # (Optional) Current time, e.g. 2024-07-09T13:25:12Z
	"prop": {}              # (Optional) Put encounter properties, put here
}

# Event prop
#const PROPERTIES := {
#	"pid": -1, # Package (Catalog) ID
#	"eid": -1, # Encounter ID
#	"sid": -1, # Scene ID, download status ID
#	"cid": -1, # Choice ID
#	"store": "app_store",
#	"product_id": "com.paralevels.liminalencounters.encounter.1000000.1",
#	"purchase_id": "1000001234567890",
#	"purchase_state": "success",
#	"purchase_source": "direct",
#	"purchase_timestamp": "2025-09-09T14:35:00Z",
#	"selected_eids": "1000000",
#	"selected_pids": "1000",
#	"selected_product_ids": "com.paralevels.liminalencounters.encounter.1000000.1",
#	"failure_stage": "",
#	"failure_code": "",
#	"failure_message": ""
#}

var event_queue: Array = []
var event_request_in_flight := false
var client_user_id := ""

func _ready() -> void:
	http_event.request_completed.connect(_on_event_request_completed)
	if client_user_id == "":
		client_user_id = _get_or_create_user_identifier()
	log_event(EVENT_APP_LAUNCHED)

func log_event(event_id: int, prop: Dictionary = {}) -> void:
	var body := BODY.duplicate(true)
	body["id"] = event_id
	body["app"] = _app_version()
	body["user"] = client_user_id
	body["device"] = _device_identifier()
	body["request_id"] = _make_request_id(event_id)
	body["client_timestamp"] = _utc_timestamp()
	body["prop"] = prop.duplicate(true)
	event_queue.append(body)
	_process_event_queue()

func log_encounter_event(event_id: int, encounter_id: int, scene_id: int = -1, choice_id: int = -1) -> void:
	var prop := {
		"eid": encounter_id,
	}
	if scene_id >= 0:
		prop["sid"] = scene_id
	if choice_id >= 0:
		prop["cid"] = choice_id
	log_event(event_id, prop)

func log_package_event(event_id: int, package_id: int, status_id: int = -1) -> void:
	var prop := {
		"pid": package_id,
	}
	if status_id >= 0:
		prop["sid"] = status_id
	log_event(event_id, prop)

func log_payment_event(
	event_id: int,
	catalog_id: int = -1,
	encounter_id: int = -1,
	extra_prop: Dictionary = {}
) -> void:
	var prop := {}
	if catalog_id >= 0:
		prop["pid"] = catalog_id
	if encounter_id >= 0:
		prop["eid"] = encounter_id
	for key in extra_prop.keys():
		prop[key] = extra_prop[key]
	log_event(event_id, prop)

func _process_event_queue() -> void:
	if event_request_in_flight or event_queue.is_empty():
		return
	event_request_in_flight = true
	var body: Dictionary = event_queue[0]
	var err := http_event.request(
		APP_SERVER,
		_event_headers(),
		HTTPClient.METHOD_POST,
		JSON.stringify(body))
	if err != OK:
		push_warning("Failed to send event request: %d" % err)
		event_request_in_flight = false
		event_queue.pop_at(0)
		_process_event_queue()

func _on_event_request_completed(
	res: int,
	res_code: int,
	_headers: PackedStringArray,
	_body: PackedByteArray) -> void:

	if not event_queue.is_empty():
		event_queue.pop_at(0)
	event_request_in_flight = false
	if res != HTTPRequest.RESULT_SUCCESS or res_code < 200 or res_code >= 300:
		push_warning("Event request failed with result=%d status=%d" % [res, res_code])
	_process_event_queue()

func _make_request_id(event_id: int) -> String:
	return "%s-%d-%d" % [_app_version(), event_id, Time.get_ticks_usec()]

func _utc_timestamp() -> String:
	return Time.get_datetime_string_from_system(true) + "Z"

func _event_headers() -> PackedStringArray:
	return PackedStringArray([CONTENT_TYPE, "X-App-Version: %s" % _app_version()])

func _app_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", APP_VERSION))

func _device_identifier() -> String:
	var model := OS.get_model_name()
	if model != "":
		return model
	return OS.get_name()

func _get_or_create_user_identifier() -> String:
	if FileAccess.file_exists(USER_ID_FILE):
		var file := FileAccess.open(USER_ID_FILE, FileAccess.READ)
		if file:
			var existing := file.get_as_text().strip_edges()
			file.close()
			if existing != "":
				return existing

	var dir := DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive("user://data")

	var generated := _make_client_user_identifier()
	var write_file := FileAccess.open(USER_ID_FILE, FileAccess.WRITE)
	if write_file:
		write_file.store_string(generated)
		write_file.close()
	else:
		push_error("Failed to save user identifier to: %s" % USER_ID_FILE)
	return generated

func _make_client_user_identifier() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "user_%d_%d" % [int(Time.get_unix_time_from_system()), rng.randi()]
