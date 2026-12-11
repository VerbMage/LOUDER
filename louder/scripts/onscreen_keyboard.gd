extends Control

signal virtual_key_triggered(action_name: String)
signal full_keyboard_solo_triggered()

const NUMBER_ACTIONS := ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]
const LETTER_ACTIONS := [
	"a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m",
	"n", "o", "p", "q", "r", "s", "t", "u", "v", "w", "x", "y", "z"
]
const SPECIAL_ACTIONS := ["Shift", "Shift 2", "Enter", "Space"]

@export var combo_label_path: NodePath
@export var smash_bar_path: NodePath
@export var smash_label_path: NodePath

@export var normal_color := Color(1.0, 1.0, 1.0, 1.0)
@export var used_color := Color(0.55, 1.0, 0.65, 1.0)
@export var active_color := Color(0.35, 0.78, 1.0, 1.0)
@export var locked_color := Color(0.35, 0.35, 0.4, 0.65)

var action_to_button: Dictionary = {}
var action_to_keycode: Dictionary = {}
var used_actions: Dictionary = {}
var held_actions: Dictionary = {}

var _boss_solo_active: bool = false
var _solo_fired_this_wave: bool = false

@onready var combo_label: Label = get_node_or_null(combo_label_path) as Label
@onready var smash_bar: ProgressBar = get_node_or_null(smash_bar_path) as ProgressBar
@onready var smash_label: Label = get_node_or_null(smash_label_path) as Label

func _ready() -> void:
	_build_action_keycode_map()
	_register_buttons(self)

	if AttackManager:
		AttackManager.combo_changed.connect(_on_combo_changed)
		AttackManager.smash_meter_changed.connect(_on_smash_meter_changed)
		AttackManager.wave_unlocked.connect(_on_wave_unlocked)
		_on_combo_changed(AttackManager.variety_combo, AttackManager.last_key)
		_on_smash_meter_changed(AttackManager.smash_meter)
		if AttackManager.current_wave >= 4:
			_boss_solo_active = true

	_refresh_all_key_states()

func _build_action_keycode_map() -> void:
	action_to_keycode.clear()
	for digit in NUMBER_ACTIONS:
		action_to_keycode[digit] = KEY_0 + int(digit)
	for letter in LETTER_ACTIONS:
		action_to_keycode[letter] = OS.find_keycode_from_string(letter.to_upper())
	action_to_keycode["Space"] = KEY_SPACE
	action_to_keycode["Shift"] = KEY_SHIFT
	action_to_keycode["Shift 2"] = KEY_SHIFT
	action_to_keycode["Enter"] = KEY_ENTER

func _is_action_unlocked(action_name: String) -> bool:
	if AttackManager == null or not action_to_keycode.has(action_name):
		return true
	var code: int = action_to_keycode[action_name]
	if AttackManager.key_defs.has(code):
		return bool(AttackManager.key_defs[code].get("unlocked", true))
	return true

func _register_buttons(root: Node) -> void:
	for child in root.get_children():
		if child is Button:
			var matched_action := _match_button_to_action(child)
			if matched_action != "":
				action_to_button[matched_action] = child
				child.focus_mode = Control.FOCUS_NONE
				child.button_down.connect(_on_button_down.bind(matched_action, child))
				child.button_up.connect(_on_button_up.bind(matched_action, child))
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

func _mark_action_used(action_name: String) -> void:
	used_actions[action_name] = true
	if action_name == "Shift" and action_to_button.has("Shift 2"):
		used_actions["Shift 2"] = true
	elif action_name == "Shift 2" and action_to_button.has("Shift"):
		used_actions["Shift"] = true
	_check_full_keyboard_solo()

func _input(event: InputEvent) -> void:
	if event.is_echo():
		return

	for action_name in action_to_button.keys():
		var btn: Button = action_to_button[action_name]
		if event.is_action_pressed(action_name):
			if not _is_action_unlocked(action_name):
				continue
			held_actions[action_name] = true
			_mark_action_used(action_name)
			_set_visual_state(action_name, btn, true)
		elif event.is_action_released(action_name):
			held_actions.erase(action_name)
			_set_visual_state(action_name, btn, false)

func _on_button_down(action_name: String, btn: Button) -> void:
	if not _is_action_unlocked(action_name):
		return
	held_actions[action_name] = true
	_mark_action_used(action_name)
	_set_visual_state(action_name, btn, true)
	virtual_key_triggered.emit(action_name)

func _on_button_up(action_name: String, btn: Button) -> void:
	held_actions.erase(action_name)
	_set_visual_state(action_name, btn, false)

func _check_full_keyboard_solo() -> void:
	if not _boss_solo_active or _solo_fired_this_wave:
		return
	if action_to_button.is_empty():
		return

	if used_actions.size() >= action_to_button.size():
		_solo_fired_this_wave = true
		_play_solo_keyboard_wave()
		full_keyboard_solo_triggered.emit()

func _play_solo_keyboard_wave() -> void:
	var idx: int = 0
	for action_name in action_to_button.keys():
		var btn: Button = action_to_button[action_name]
		if not is_instance_valid(btn):
			continue
		btn.self_modulate = Color(1.0, 0.92, 0.25, 1.0)
		var tween := create_tween()
		tween.tween_interval(float(idx) * 0.012)
		tween.tween_property(btn, "scale", Vector2(1.18, 1.18), 0.08)
		tween.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.14)
		idx += 1

func _set_visual_state(action_name: String, btn: Button, is_pressed: bool) -> void:
	btn.pivot_offset = btn.size * 0.5
	var unlocked: bool = _is_action_unlocked(action_name)
	var is_used: bool = used_actions.has(action_name)

	var target_color: Color = normal_color
	if not unlocked:
		target_color = locked_color
	elif is_pressed:
		target_color = active_color
	elif is_used:
		target_color = used_color

	var tween := create_tween()
	if is_pressed and unlocked:
		btn.self_modulate = target_color
		tween.tween_property(btn, "scale", Vector2(0.92, 0.92), 0.05)
	else:
		btn.self_modulate = target_color
		tween.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.08)

func _refresh_all_key_states() -> void:
	for action_name in action_to_button.keys():
		var btn: Button = action_to_button[action_name]
		var is_held: bool = held_actions.has(action_name)
		_set_visual_state(action_name, btn, is_held)

func _on_wave_unlocked(wave: int) -> void:
	if wave >= 4:
		_boss_solo_active = true
		_solo_fired_this_wave = false
		used_actions.clear()
	_refresh_all_key_states()

func _on_combo_changed(combo: int, _last_key: int) -> void:
	if combo_label:
		combo_label.text = "COMBO: x%d" % combo if combo > 0 else "COMBO: x0"
		combo_label.modulate = Color.GOLD if combo >= 5 else Color.WHITE

func _on_smash_meter_changed(meter: float) -> void:
	if smash_bar:
		smash_bar.value = meter
	if smash_label:
		if meter >= 100.0:
			smash_label.text = "BAND SMASH READY! [ENTER]"
			smash_label.modulate = Color.CYAN
		else:
			smash_label.text = "SMASH: %d%%" % int(floor(meter))
			smash_label.modulate = Color.WHITE
