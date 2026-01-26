extends MarginContainer

class_name EncounterDialogueChoice

@onready var choice_button :Button = $Choice

var choice_index:   int
var choice_id:      int
var choice_label:   String
var choice_text:    String
var choice_offset:  int
var choice_proceed: String

func setup_from_data(data: Dictionary, index: int):
	choice_index       = index
	choice_id          = int(data.get("id"))
	choice_label       = str(data.get("label", ""))
	choice_text        = str(data.get("text", ""))
	choice_offset      = int(data.get("offset", 0))
	choice_proceed     = str(data.get("proceed", ""))
	choice_button.text = choice_label
	choice_button.text = choice_label
