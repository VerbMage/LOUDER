extends Control

signal virtual_key_triggered(action_name: String)

const NUMBER_ACTIONS := ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]
const LETTER_ACTIONS := [
	"a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m",
	"n", "o", "p", "q", "r", "s", "t", "u", "v", "w", "x", "y", "z"
]
const SPECIAL_ACTIONS := ["Shift", "Shift 2", "Enter", "Space"]

# Maps action name (e.g. "0", "a", "Shift", "Shift 2", "Enter", "Space") -> Button node
var action_to_button: Dictionary = {}

@export var normal_color := Color(1.0, 1.0, 1.0, 1.0)
@export var active_color := Color(0.35, 0.78, 1.0, 1.0)

func _ready() -> void:
	_register_buttons(self)

func _register_buttons(root: Node) -> void:
	for child in root.get_children():
		if child is Button:
			var matched_action := _match_button_to_action(child)
			if matched_action != "":
				action_to_button[matched_action] = child
				child.focus_mode = Control.FOCUS_NONE
				child.button_down.connect(_on_button_down.bind(matched_action, child))
				child.button_up.connect(_on_button_up.bind(child))
		if child.get_child_count() > 0:
			_register_buttons(child)

func _match_button_to_action(btn: Button) -> String:
	var candidates: Array[String] = [btn.name.strip_edges(), btn.text.strip_edges()]
	for candidate in candidates:
		var lower: String = candidate.to_lower()
		if lower in NUMBER_ACTIONS and InputMap.has_action(lower):
			return lower
		if lower in LETTER_ACTIONS and InputMap.has_action(lower):
			return lower
		for special in SPECIAL_ACTIONS:
			if lower == special.to_lower() and InputMap.has_action(special):
				return special
	return ""

func _input(event: InputEvent) -> void:
	if event.is_echo():
		return

	for action_name in action_to_button.keys():
		var btn: Button = action_to_button[action_name]
		if event.is_action_pressed(action_name):
			_set_visual_state(btn, true)
		elif event.is_action_released(action_name):
			_set_visual_state(btn, false)

func _on_button_down(action_name: String, btn: Button) -> void:
	_set_visual_state(btn, true)
	virtual_key_triggered.emit(action_name)

func _on_button_up(btn: Button) -> void:
	_set_visual_state(btn, false)

func _set_visual_state(btn: Button, is_pressed: bool) -> void:
	btn.pivot_offset = btn.size * 0.5
	var tween := create_tween()
	if is_pressed:
		btn.self_modulate = active_color
		tween.tween_property(btn, "scale", Vector2(0.92, 0.92), 0.05)
	else:
		btn.self_modulate = normal_color
		tween.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.08)
