extends MarginContainer

class_name EncounterDialogueChoice

@onready var choice_button :Button = $Choice

var choice_index: int
var choice_id: int
var choice_label: String
var choice_next_scene: int

func setup_from_data(data: Dictionary, index: int):
	choice_index = index
	choice_id = data.get("id")
	choice_label = data.get("label")
	choice_next_scene = data.get("next_scene")
	choice_button.text = choice_label
