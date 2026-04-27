extends Control

@onready var header_value: Label = $MainLayout/HeaderMargin/HeaderValue
@onready var name_value: Label = $MainLayout/NameMargin/NameRow/NameValue
@onready var size_value: Label = $MainLayout/SizeMargin/SizeRow/SizeValue
@onready var cancel_button: Label = $MainLayout/ButtonMargin/ButtonRow/ButtonCancel
@onready var download_button: Label = $MainLayout/ButtonMargin/ButtonRow/ButtonDownload

const HEADER_DISCOVERY_PACKAGE := "Download Discovery Package"
const HEADER_ENCOUNTEr_PACJAGE := "Download Encounter Package"



func _ready():
	pass # Replace with function body.
