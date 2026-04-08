extends Control

const MAIN_MENU := "res://scenes/encounters_menu.tscn"
const PACKAGE_LIST := "MainContainer/Body/PackageList"

@onready var status_label: Label = $MainContainer/MarginContainer/Status
@onready var package_list: VBoxContainer = $MainContainer/Body/PackageList
@onready var menu_button: Button = $MainContainer/Menu
@onready var http_payment: HTTPRequest = $HttpPayment

var remote_package_array: Array = []

func _ready():
	menu_button.pressed.connect(_on_menu_pressed)

func _on_menu_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_MENU)
	
# Show Apple iOS and Google Android payment
