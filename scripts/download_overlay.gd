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
const PROGRESS_INTERVAL := 0.2

var download_callback: Callable = Callable()
var progress_timer: Timer
var active_content_type := ""
var active_content_id := -1
var is_downloading := false

func _ready():
	hide()  # start hidden
	cancel_button.pressed.connect(_on_cancel_pressed)
	download_button.pressed.connect(_on_download_pressed)
	progress_timer = Timer.new()
	progress_timer.wait_time = PROGRESS_INTERVAL
	progress_timer.one_shot = false
	add_child(progress_timer)
	progress_timer.timeout.connect(_on_progress_timer_timeout)
	if not DownloadManagerAutoload.download_status_changed.is_connected(_on_download_status_changed):
		DownloadManagerAutoload.download_status_changed.connect(_on_download_status_changed)

func update_progress(value: String) -> void:
	progress_value.text = value

func show_overlay(data: Dictionary, callback: Callable):
	if int(data.get("encounter_id", 0)) > 0:
		header_value.text = HEADER_ENCOUNTER_PACKAGE
	else:
		header_value.text = HEADER_DISCOVERY_PACKAGE
	name_value.text = str(data.get("name", "Package name"))
	size_value.text = str(data.get("size", "0 MB"))
	active_content_type = str(data.get("content_type", "package"))
	active_content_id = int(data.get("id", data.get("encounter_id", -1)))
	is_downloading = false
	cancel_button.disabled = false
	download_button.disabled = false
	update_progress("0 MB (0 %)")
	download_callback = callback
	control.mouse_filter = Control.MOUSE_FILTER_STOP
	show()

func hide_overlay():
	download_callback = Callable()
	progress_timer.stop()
	active_content_type = ""
	active_content_id = -1
	is_downloading = false
	cancel_button.disabled = false
	download_button.disabled = false
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()

func _on_cancel_pressed():
	hide_overlay()

func _on_download_pressed():
	if download_callback.is_valid():
		download_callback.call()
	download_callback = Callable()
	is_downloading = true
	cancel_button.disabled = true
	download_button.disabled = true
	progress_timer.start()

func _on_progress_timer_timeout() -> void:
	if not is_downloading or active_content_id < 0:
		return
	var progress := DownloadManagerAutoload.get_active_download_progress()
	if progress.is_empty():
		return
	if str(progress.get("content_type", "")) != active_content_type \
	or int(progress.get("id", -1)) != active_content_id:
		return
	var downloaded_bytes := int(progress.get("downloaded_bytes", 0))
	var body_size := int(progress.get("body_size", 0))
	update_progress(_format_progress(downloaded_bytes, body_size))

func _on_download_status_changed(content_type: String, content_id: int, status: int) -> void:
	if content_type != active_content_type or content_id != active_content_id:
		return
	match status:
		DownloadManagerAutoload.STATUS_QUEUED:
			update_progress("0 MB (0 %)")
		DownloadManagerAutoload.STATUS_DOWNLOADING:
			if not progress_timer.is_stopped():
				return
			progress_timer.start()
		DownloadManagerAutoload.STATUS_INSTALLING:
			var progress := DownloadManagerAutoload.get_active_download_progress()
			var body_size := int(progress.get("body_size", 0))
			update_progress(_format_progress(body_size, body_size))
		DownloadManagerAutoload.STATUS_INSTALLED, DownloadManagerAutoload.STATUS_FAILED, DownloadManagerAutoload.STATUS_RETRY:
			hide_overlay()

func _format_progress(downloaded_bytes: int, body_size: int) -> String:
	var downloaded_mb := float(downloaded_bytes) / (1024.0 * 1024.0)
	var percent := 0
	if body_size > 0:
		percent = int(round((float(downloaded_bytes) / float(body_size)) * 100.0))
		percent = clamp(percent, 0, 100)
	return "%.1f MB (%d %%)" % [downloaded_mb, percent]
