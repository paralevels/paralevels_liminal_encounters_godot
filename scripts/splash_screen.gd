extends Control

@onready var timer = $AutoTransitionTimer
@onready var fade_rect = $FadeLayer/FadeRect

func _ready():
	# Already autostarting timer
	timer.timeout.connect(_on_timeout)

func _on_timeout():
	fade_out()

func fade_out():
	var tween = create_tween()
	tween.tween_property(fade_rect, "color:a", 0.7, 0.4)  # fade to black in 0.4s
	tween.finished.connect(_go_to_menu)

func _go_to_menu():
	get_tree().change_scene_to_file("res://scenes/encounters_menu.tscn")
