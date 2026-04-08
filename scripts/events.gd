extends Node

@onready var http_events: HTTPRequest = $HTTPEvents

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

# Events app server
const APP_SERVER := "https://paralevels.com/api/event"

# REQUEST METHOD
const REQUEST_METHOD := "POST"

# Content-Type
const CONTENT_TYPE := "Content-Type: application/json"

# Version
const VERSION := "X-APP-VERSION: 1.0.0"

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
	"eid": -1, # Encounter ID
	"sid": -1, # Scene ID
	"cid": -1  # Choice ID
}
