extends Button

class_name DiscoveryPackageItem

@onready var thumbnail: TextureRect = $MarginContainer/Thumbnail
@onready var title_label: Label = $MarginContainer/LabelContainer/TitleLabel
@onready var desc_label: Label = $MarginContainer/LabelContainer/DescLabel
@onready var status_label: Label = $MarginContainer/LabelContainer/HRow/StatusLabel
@onready var unlock_button: Button = $MarginContainer/LabelContainer/HRow/Unlock
@onready var http_image: HTTPRequest = $HttpImage

var content_type  : String = "package"
var package_id    : int = -1
var code          : int = -1
var title         : String = ""
var description   : String = ""
var catalog_file  : String = ""
var package_file  : String = ""
var image_file    : String = ""
var catalog_url   : String = ""
var package_url   : String = ""
var image_url     : String = ""
var cached_image  : String = ""
var version       : String = ""
var package_status: int = 0 # See _decorate_status()

func _ready():
	_ensure_user_cache_dir()
	unlock_button.pressed.connect(_on_unlock_pressed)
	http_image.request_completed.connect(_on_cache_image_request_completed)

func _ensure_user_cache_dir() -> void:
	var dir := DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive(Settings.USER_CACHE_PACKAGES_IMAGES)

func _cache_image():
	if image_url == "":
		return
	var err := http_image.request(image_url)
	if err != OK:
		status_label.text = "Failed to cache image %s." % image_url

func _on_cache_image_request_completed(
	result:        int,
	response_code: int,
	_headers:      PackedStringArray,
	body:          PackedByteArray) -> void:

	if result != HTTPRequest.RESULT_SUCCESS or \
		response_code < 200 or response_code >= 300:
		return

	var file := FileAccess.open(cached_image, FileAccess.WRITE)
	if not file:
		push_warning("Failed to cache image %s." % image_url)
		return
	file.store_buffer(body)
	file.close()
	_place_thumbnail()

func _place_thumbnail():
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(cached_image)
	var image = Image.new()
	# Try webp, png, and jpg formats
	var err := image.load_webp_from_buffer(bytes)
	if err != OK:
		err = image.load_png_from_buffer(bytes)
	if err != OK:
		err = image.load_jpg_from_buffer(bytes)
	if err != OK:
		return
	var texture := ImageTexture.create_from_image(image)
	thumbnail.texture = texture

func _decorate_status() -> void:
	# Decorate label based on status
	match package_status:
		-2:
			# Red label
			status_label.text = "FAILED"
			status_label.add_theme_color_override("font_color", Settings.ALARM_RED)
			disabled = true
		-1:
			# Green label
			status_label.text = "RETRY"
			status_label.add_theme_color_override("font_color", Settings.ACTION_GREEN)
			disabled = false
		0:
			# Green label
			status_label.text = "NEW"
			status_label.add_theme_color_override("font_color", Settings.ACTION_GREEN)
			disabled = false
		1:
			# Orange label
			status_label.text = "QUEUED"
			status_label.add_theme_color_override("font_color", Settings.PROGRESS_ORANGE)
			disabled = true
		2:
			# Orange label
			status_label.text = "DOWNLOADING"
			status_label.add_theme_color_override("font_color", Settings.PROGRESS_ORANGE)
			disabled = true
		3:
			# Orange label
			status_label.text = "INSTALLING"
			status_label.add_theme_color_override("font_color", Settings.PROGRESS_ORANGE)
			disabled = true
		4:
			# Indigo label
			status_label.text = "INSTALLED"
			status_label.add_theme_color_override("font_color", Settings.COMPLETE_PURPLE)
			disabled = true

func _is_locked():
	return code == Settings.CODE_DOWNLOAD_PAID

func _on_unlock_pressed():
	push_warning("Unlocked pressed")

func set_package_status(status: int) -> void:
	package_status = status
	if package_status == 4 and _is_locked():
		# Visible if INSTALLED and locked
		unlock_button.visible = true
	_decorate_status()

func setup_from_data(pack: Dictionary) -> void:
	content_type = str(pack.get("content_type", "package"))
	package_id   = int(pack.get("id", -1))
	code         = pack.get("code", Settings.CODE_DOWNLOAD_FREE)
	title        = pack.get("title", "Untitled")
	description  = pack.get("description", "")
	catalog_file = pack.get("catalog_file", "")
	package_file = pack.get("package_file", "")
	image_file   = pack.get("image_file", "")
	catalog_url  = pack.get("catalog_url", "")
	package_url  = pack.get("package_url", "")
	image_url    = pack.get("image_url", "")
	version      = pack.get("version", "")
	if image_file == "" and image_url != "":
		image_file = image_url.get_file()
	name         = "%s_%d" % [content_type, package_id]
	title_label.text = title
	desc_label.text = description
	_decorate_status()
	
	# Download, cache thumbnail if file does not exist
	if image_file != "":
		cached_image = "{0}/{1}".format([Settings.USER_CACHE_PACKAGES_IMAGES, image_file])
		if not FileAccess.file_exists(cached_image):
			_cache_image()
		else:
			_place_thumbnail()
	else:
		thumbnail.texture = null
