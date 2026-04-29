extends CanvasLayer

@onready var control: Control = $Control
@onready var header_value: Label = $Control/MainLayout/HeaderMargin/HeaderValue
@onready var name_value: Label = $Control/MainLayout/NameMargin/NameRow/NameValue
@onready var size_value: Label = $Control/MainLayout/SizeMargin/SizeRow/SizeValue
@onready var progress_value: Label = $Control/MainLayout/ProgressMargin/ProgressRow/ProgressValue
@onready var cancel_button: Button = $Control/MainLayout/ButtonMargin/ButtonRow/ButtonCancel
@onready var download_button: Button = $Control/MainLayout/ButtonMargin/ButtonRow/ButtonDownload

const HEADER_DISCOVERY_PACKAGE := "Download Discovery Package"
const HEADER_ENCOUNTER_PACKAGE := "Download Encounter Package"

var download_callback: Callable = Callable()

func _ready():
	hide()  # start hidden
	cancel_button.pressed.connect(_on_cancel_pressed)
	download_button.pressed.connect(_on_download_pressed)

func show_overlay(data: Dictionary, callback: Callable):
	if int(data.get("encounter_id", 0)) > 0:
		header_value.text = HEADER_ENCOUNTER_PACKAGE
	else:
		header_value.text = HEADER_DISCOVERY_PACKAGE
	name_value.text = str(data.get("name", "Package name"))
	size_value.text = str(data.get("size", "0 MB"))
	download_callback = callback
	control.mouse_filter = Control.MOUSE_FILTER_STOP
	show()

func hide_overlay():
	download_callback = Callable()
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()

func _on_cancel_pressed():
	hide_overlay()

func _on_download_pressed():
	if download_callback.is_valid():
		download_callback.call()
	download_callback = Callable()
	hide_overlay()
