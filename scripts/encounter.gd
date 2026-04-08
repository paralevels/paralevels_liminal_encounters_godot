extends Control

class_name Encounter

const MAIN_MENU := "res://scenes/encounters_menu.tscn"
const CHOICE_WRAPPER := preload("res://scenes/encounter_dialogue_choice.tscn")
const BUILT_IN_MAX_ID = 1000003

# Image scroll control numbers
const IMAGE_BG_SCROLL_LEFT_STATE = -1
const IMAGE_BG_SCROLL_CENTER_STATE = 0
const IMAGE_BG_SCROLL_RIGHT_STATE = 1
const IMAGE_BG_SCROLL_LEFT = -1       # Image is 3000x2000. Viewport is 1080x2000.
const IMAGE_BG_SCROLL_RIGHT = 1       # 3 even cuts of 0-1080, 960-1920, 1920-3000.
const IMAGE_BG_LEFT_POS_X = 0.0       # Image viewport is centered at x = -960.
const IMAGE_BG_CENTER_POS_X = -960.0  # Add / subtract 960 each way to scroll.
const IMAGE_BG_RIGHT_POS_X = -1920.0
const IMAGE_BG_POS_Y = 0.0            # Image y value stays at 0.0

@onready var image_bg: TextureRect = $ImageBg
@onready var image_fg_left_top: TextureRect = $ImageFgLeftTop
@onready var image_fg_left: TextureRect = $ImageFgLeft
@onready var image_fg_center_top: TextureRect = $ImageFgCenterTop
@onready var image_fg_center: TextureRect = $ImageFgCenter
@onready var image_fg_right_top: TextureRect = $ImageFgRightTop
@onready var image_fg_right: TextureRect = $ImageFgRight
@onready var image_bg_scroll_left: Button = $ScrollContainer/HRow/Left
@onready var image_bg_scroll_right: Button = $ScrollContainer/HRow/Right
@onready var dialogue: Label = $DialogueContainer/VRow/Dialogue
@onready var previous_button: Button = $DialogueContainer/VRow/HRow/Left/Previous
@onready var proceed_button: Button = $DialogueContainer/VRow/HRow/Right/Proceed
@onready var menu_button: Button = $DialogueContainer/VRow/HRow/Center/Menu
@onready var choice_container: HBoxContainer = $DialogueContainer/VRow/HRow/Right/Choices

# Navigation rules:
# - current_scene, previous_scene, next_scene are indices into scenes[].
# - Proceed normally moves linear (current+1), unless a choice sets scene_offset.
# - Choices do NOT move immediately; they just set scene_offset for Proceed.
# - Previous returns to the previous_scene index-1 and choice branch origin.

var encounter_id: int = EncounterAutoloadSingleton.CURRENT_ENCOUNTER_ID
var save_key: String = "encounter_%d" % encounter_id

var scenes: Array = []       # Saves scenes from JSON
var previous_scene: int = -1 # Previous scene array index
var current_scene: int = 0   # Current scene array index
var next_scene: int = 1      # Next scene array index
var last_scene: int = -1     # Last scene array index
var scene_offset: int = 0    # Scene array index offset

# Only allow going back 1 scene with previous_button.
# If previous_button was pressed in the previous scene,
# hide previous_button in the current scene.
var previous_button_pressed = false
var logged_scene: int = -1
var logged_encounter_end := false

var image_bg_scroll_state: int = IMAGE_BG_SCROLL_CENTER_STATE
var has_image_fg_left_top: bool = false
var has_image_fg_left: bool = false
var has_image_fg_center_top: bool = false
var has_image_fg_center: bool = false
var has_image_fg_right_top: bool = false
var has_image_fg_right: bool = false

func _ready():
	_ensure_user_content()
	_load_encounter_data()
	if not scenes.is_empty():
		Event.log_encounter_event(Event.EVENT_ENCOUNTER_ENTERED, encounter_id, current_scene)
	_setup_button_signals()
	_show_scene()

func _is_built_in_encounter() -> bool:
	return encounter_id <= BUILT_IN_MAX_ID

func _encounter_dir() -> String:
	if _is_built_in_encounter():
		return Settings.RES_CONTENT_ENCOUNTERS
	return Settings.USER_CONTENT_ENCOUNTERS

func _encounter_json() -> String:
	return "{0}/{1}/{2}".format(
		[_encounter_dir(), encounter_id, Settings.ENCOUNTER_FILE])

func _ensure_user_content():
	var dir := DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive(Settings.USER_CONTENT_ENCOUNTERS)

func _encounter_completed():
	return current_scene > last_scene

func _load_encounter_data():
	var filename: String = _encounter_json()
	var file := FileAccess.open(filename, FileAccess.READ)
	if file == null:
		push_error("Failed to open encounter json: %s" % filename)
		_go_to_main_menu()
		return
	var text := file.get_as_text()
	var data : Variant = JSON.parse_string(text)
	if data is Dictionary and data.has("scenes"):
		scenes = data["scenes"]
		last_scene = scenes.size() - 1
		var save_data: Dictionary = \
			EncounterAutoloadSingleton.read_save_file(save_key)
		# Status 1 = In Progress. Load scene state.
		if save_data.get("status_id") == 1:
			previous_scene = save_data.get("previous_scene", previous_scene)
			current_scene = save_data.get("current_scene", current_scene)
			next_scene = save_data.get("next_scene", next_scene)
	else:
		push_error("Failed to load encounter data.")
		_go_to_main_menu()
		return

func _save_data():
	var save_data: Dictionary = \
		EncounterAutoloadSingleton.read_save_file(save_key)
	if _encounter_completed():
		# Status 2 = Completed
		# Encounter will start from the beginning
		save_data["status_id"] = 2
	else:
		# Status 1 = In Progress
		save_data["status_id"] = 1
		# Save scene state
		save_data["previous_scene"] = previous_scene
		save_data["current_scene"] = current_scene
		save_data["next_scene"] = next_scene
	EncounterAutoloadSingleton.write_save_file(save_key, save_data)

func _show_scene():
	# Save first
	_save_data()

	# The End
	if _encounter_completed():
		if not logged_encounter_end:
			logged_encounter_end = true
			Event.log_encounter_event(Event.EVENT_ENCOUNTER_ENDED, encounter_id, last_scene)
		_go_to_main_menu()
		return

	# Error
	if scenes.size() == 0:
		return

	# Get scene
	var scene: Dictionary = scenes[current_scene]

	# A scene must have a background image
	if not scene.get("image_bg", ""):
		push_error("Required background image is missing.")
		return

	if logged_scene != current_scene:
		logged_scene = current_scene
		Event.log_encounter_event(Event.EVENT_ENCOUNTER_SCENE_CHANGED, encounter_id, current_scene)

	# Reset background image
	image_bg.texture = _load_texture(scene["image_bg"])
	# Reset background image scroll and position
	image_bg_scroll_state = IMAGE_BG_SCROLL_CENTER_STATE
	image_bg.set_position(Vector2(IMAGE_BG_CENTER_POS_X, IMAGE_BG_POS_Y))
	_update_scroll_button_states()

	# Reset left, center, right foreground images
	has_image_fg_left_top = false
	has_image_fg_left = false
	has_image_fg_center_top = false
	has_image_fg_center = false
	has_image_fg_right_top = false
	has_image_fg_right = false

	image_fg_left_top.texture = null
	image_fg_left_top.visible = false
	if scene.get("image_fg_left_top", ""):
		image_fg_left_top.texture = _load_texture(scene["image_fg_left_top"])
		has_image_fg_left_top = image_fg_left_top.texture != null

	image_fg_center_top.texture = null
	image_fg_center_top.visible = false
	if scene.get("image_fg_center_top", ""):
		image_fg_center_top.texture = _load_texture(scene["image_fg_center_top"])
		has_image_fg_center_top = image_fg_center_top.texture != null

	image_fg_right_top.texture = null
	image_fg_right_top.visible = false
	if scene.get("image_fg_right_top", ""):
		image_fg_right_top.texture = _load_texture(scene["image_fg_right_top"])
		has_image_fg_right_top = image_fg_right_top.texture != null

	image_fg_left.texture = null
	image_fg_left.visible = false
	if scene.get("image_fg_left", ""):
		image_fg_left.texture = _load_texture(scene["image_fg_left"])
		has_image_fg_left = image_fg_left.texture != null

	image_fg_center.texture = null
	image_fg_center.visible = false
	if scene.get("image_fg_center", ""):
		image_fg_center.texture = _load_texture(scene["image_fg_center"])
		has_image_fg_center = image_fg_center.texture != null

	image_fg_right.texture = null
	image_fg_right.visible = false
	if scene.get("image_fg_right", ""):
		image_fg_right.texture = _load_texture(scene["image_fg_right"])
		has_image_fg_right = image_fg_right.texture != null

	_update_image_fg_visible()

	# Set dialogue text
	dialogue.text = scene.get("dialogue", "")
	if dialogue.text.length() > 280:
		push_error("Scene %d dialogue text length exceeds limit." % current_scene)

	# Reset Previous button
	previous_button.visible = current_scene > 0 and not previous_button_pressed
	previous_button_pressed = false

	# Reset Proceed button
	proceed_button.visible = false
	if current_scene < last_scene:
		proceed_button.text = "Proceed"
	else:
		proceed_button.text = "The End"

	if scene.has("proceed"):
		var scene_proceed: String = str(scene["proceed"])
		proceed_button.text = scene_proceed

	# Reset offset
	scene_offset = 0
	if scene.get("offset", 0):
		scene_offset = scene.get("offset")

	# Delete old choices
	_delete_choices()

	# Either show choices or the Proceed button
	if scene.get("choices", []).size() > 0:
		var choices_data: Array = scene.get("choices")
		for i in range(choices_data.size()):
			var choice_data: Dictionary = choices_data[i]
			var choice_wrapper: MarginContainer = CHOICE_WRAPPER.instantiate()
			# Add choice button objects to the scene tree
			choice_container.add_child(choice_wrapper)
			# Set up choice button data
			choice_wrapper.setup_from_data(choice_data, i)
			# Connect choice button press to handler
			choice_wrapper.choice_button.pressed.connect(
				_on_choice_pressed.bind(choice_wrapper))
	else:
		proceed_button.visible = true

func _load_texture(filename: String) -> Texture2D:
	var path := "{0}/{1}/images/{2}".format([_encounter_dir(), encounter_id, filename])

	if _is_built_in_encounter():
		# Imported resource, safe to load
		var tex := load(path)
		return tex if tex is Texture2D else null

	if not _is_built_in_encounter():
		# Raw file on disk, load via Image
		if not FileAccess.file_exists(path):
			push_error("Image missing on disk: %s" % path)
			return null

		var img := Image.new()
		var err := OK

		# If you're always using webp, use this:
		err = img.load(path)

		if err != OK:
			push_error("Failed to load image file: %s" % path)
			return null

		return ImageTexture.create_from_image(img)

	push_error("Unsupported image path: %s" % path)
	return null

func _setup_button_signals():
	previous_button.pressed.connect(_on_previous_pressed)
	proceed_button.pressed.connect(_on_proceed_pressed)
	image_bg_scroll_left.pressed.connect(_on_image_bg_scroll_left_pressed)
	image_bg_scroll_right.pressed.connect(_on_image_bg_scroll_right_pressed)
	menu_button.pressed.connect(_on_menu_pressed)

func _on_previous_pressed():
	# Compute next, current, previous scene indexes
	# for the previous scene
	next_scene = previous_scene + 1
	current_scene = previous_scene
	previous_scene = previous_scene - 1
	# Save previous button pressed state
	previous_button_pressed = true
	# Show the previous scene
	_show_scene()

func _on_proceed_pressed():
	# Compute previous, current, next scene indexes
	# for the next scene
	previous_scene = current_scene
	current_scene = next_scene + scene_offset
	next_scene = current_scene + 1
	# Show to next scene
	_show_scene()

func _get_image_bg_scroll_position(scroll_direction: int):
	# Get new scroll state while staying inbounds
	image_bg_scroll_state = clamp(
		image_bg_scroll_state + scroll_direction, # New scroll state
		IMAGE_BG_SCROLL_LEFT_STATE,               # Left state minimum
		IMAGE_BG_SCROLL_RIGHT_STATE)              # Right state maximum
	# Match new scroll state to image positions
	match image_bg_scroll_state:
		IMAGE_BG_SCROLL_LEFT_STATE:
			return Vector2(IMAGE_BG_LEFT_POS_X, IMAGE_BG_POS_Y)
		IMAGE_BG_SCROLL_CENTER_STATE:
			return Vector2(IMAGE_BG_CENTER_POS_X, IMAGE_BG_POS_Y)
		IMAGE_BG_SCROLL_RIGHT_STATE:
			return Vector2(IMAGE_BG_RIGHT_POS_X, IMAGE_BG_POS_Y)

func _get_image_fg_left_visible():
	return image_bg_scroll_state == IMAGE_BG_SCROLL_LEFT_STATE

func _get_image_fg_center_visible():
	return image_bg_scroll_state == IMAGE_BG_SCROLL_CENTER_STATE

func _get_image_fg_right_visible():
	return image_bg_scroll_state == IMAGE_BG_SCROLL_RIGHT_STATE

func _update_scroll_button_states():
	image_bg_scroll_left.disabled = (image_bg_scroll_state == IMAGE_BG_SCROLL_LEFT_STATE)
	image_bg_scroll_right.disabled = (image_bg_scroll_state == IMAGE_BG_SCROLL_RIGHT_STATE)

func _update_image_fg_visible():
	image_fg_left_top.visible =   _get_image_fg_left_visible() and has_image_fg_left_top
	image_fg_left.visible =       _get_image_fg_left_visible() and has_image_fg_left
	image_fg_center_top.visible = _get_image_fg_center_visible() and has_image_fg_center_top
	image_fg_center.visible =     _get_image_fg_center_visible() and has_image_fg_center
	image_fg_right_top.visible =  _get_image_fg_right_visible() and has_image_fg_right_top
	image_fg_right.visible =      _get_image_fg_right_visible() and has_image_fg_right

func _on_image_bg_scroll_left_pressed():
	image_bg.set_position(_get_image_bg_scroll_position(IMAGE_BG_SCROLL_LEFT))
	_update_image_fg_visible()
	_update_scroll_button_states()

func _on_image_bg_scroll_right_pressed():
	image_bg.set_position(_get_image_bg_scroll_position(IMAGE_BG_SCROLL_RIGHT))
	_update_image_fg_visible()
	_update_scroll_button_states()

func _delete_choices():
	# Delete old choices when scene changes or choice made
	for choice_button in choice_container.get_children():
		choice_button.queue_free()

func _on_choice_pressed(choice: EncounterDialogueChoice):
	Event.log_encounter_event(
		Event.EVENT_ENCOUNTER_CHOICE_MADE,
		encounter_id,
		current_scene,
		choice.choice_id)
	_delete_choices()

	# Normally step 1 scene. Offset of 1 means step 2 scenes.
	scene_offset = choice.choice_offset

	# Update dialogue label text
	if choice.choice_dialogue:
		dialogue.text = choice.choice_dialogue

	# Update proceed button text
	if choice.choice_proceed:
		proceed_button.text = choice.choice_proceed

	proceed_button.visible = true

	### No scene change after making a choice ###

func _on_menu_pressed():
	_go_to_main_menu()

func _go_to_main_menu():
	get_tree().change_scene_to_file(MAIN_MENU)
