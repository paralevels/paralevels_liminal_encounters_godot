extends Node

# Event ID, event weight
const EVENT_APP_LAUNCHED                  = Vector2i(0, 1)
const EVENT_ENCOUNTER_ENTERED             = Vector2i(1, 2)
const EVENT_ENCOUNTER_SCENE_CHANGE        = Vector2i(2, 1)
const EVENT_ENCOUNTER_ENDED               = Vector2i(3, 2)
const EVENT_ENCOUNTER_CHOICE_MADE         = Vector2i(4, 1)
const EVENT_ENCOUNTER_PACKAGE_QUEUED      = Vector2i(10, 2)
const EVENT_ENCOUNTER_PACKAGE_DOWNLOADING = Vector2i(11, 1)
const EVENT_ENCOUNTER_PACKAGE_INSTALLING  = Vector2i(12, 1)
const EVENT_ENCOUNTER_PACKAGE_INSTALLED   = Vector2i(13, 2)
const EVENT_DISCOVERY_ENTERED             = Vector2i(20, 1)
const EVENT_DISCOVERY_PACKAGE_QUEUED      = Vector2i(21, 2)
const EVENT_DISCOVERY_PACKAGE_DOWNLOADING = Vector2i(22, 1)
const EVENT_DISCOVERY_PACKAGE_INSTALLING  = Vector2i(23, 1)
const EVENT_DISCOVERY_PACKAGE_INSTALLED   = Vector2i(24, 3)
