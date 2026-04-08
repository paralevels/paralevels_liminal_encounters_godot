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

# Event app server
const APP_SERVER := "https://paralevels.com/api/event"

# REQUEST METHOD
const REQUEST_METHOD := "POST"

# Content-Type
const CONTENT_TYPE := "Content-Type: application/json"

# Version
const VERSION := "X-App-Version: 1.0.0"

# Body
const BODY := {
	"type":   "le_app",     # (Required) Event type. Must be le_app for this app.
	"id":     -1,           # (Required) Event ID. See constant integers above.
	"app":    "Unknown",    # (Required) Installed application identifier
	"user":   "Unknown",    # (Required) User, e.g. user@example.com, U1234777
	"device": "Unknown",    # (Required) Device name, e.g. iPhone 12
	"request_id": "",       # (Optional) Request ID, e.g. UUID or unique string
	"client_timestamp": "", # (Optional) Current time, e.g. 2024-07-09T13:25:12Z
	"prop": {}              # (Optional) Put encounter properties, put here
}

# Encounter properties
const PROPERTIES := {
	"pid": -1, # Package (Catalog) ID
	"eid": -1, # Encounter ID
	"sid": -1, # Scene ID, download status ID
	"cid": -1  # Choice ID
}

var event_queue: Array = []
var event_request_in_flight := false

func _ready() -> void:
	http_event.request_completed.connect(_on_event_request_completed)
	log_event(EVENT_APP_LAUNCHED)

func log_event(event_id: int, prop: Dictionary = {}) -> void:
	var body := BODY.duplicate(true)
	body["id"] = event_id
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

func _process_event_queue() -> void:
	if event_request_in_flight or event_queue.is_empty():
		return
	event_request_in_flight = true
	var body: Dictionary = event_queue[0]
	var err := http_event.request(
		APP_SERVER,
		[CONTENT_TYPE, VERSION],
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
	return "%s-%d-%d" % [str(BODY.get("app", "unknown")), event_id, Time.get_ticks_usec()]

func _utc_timestamp() -> String:
	return Time.get_datetime_string_from_system(true) + "Z"
