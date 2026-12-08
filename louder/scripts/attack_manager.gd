extends Node

signal ability_triggered(payload: Dictionary)
signal combo_changed(combo: int, last_key: int)
signal power_chord_changed(armed: bool)
signal smash_meter_changed(meter: float)
signal wave_unlocked(wave: int)

@export var smash_gain_per_varied_hit: float = 8.0
@export var combo_bonus_per_step: float = 0.05
@export var max_combo: int = 12

var current_wave: int = 1
var last_key: int = -1
var variety_combo: int = 0
var power_chord_armed: bool = false
var smash_meter: float = 0.0
var key_defs: Dictionary = {}

func _ready() -> void:
	_build_key_table()
	set_wave(1)

func _build_key_table() -> void:
	key_defs.clear()

	_register_group([KEY_A, KEY_S, KEY_D], "left", "home", 0, "strum", 0)
	_register_group([KEY_Q, KEY_W, KEY_E], "left", "top", 0, "chord", 3)
	_register_group([KEY_Z, KEY_X, KEY_C], "left", "bottom", 0, "palm_mute", 6)
	_register_group([KEY_1, KEY_2, KEY_3], "left", "number", 0, "shred", 9)

	_register_group([KEY_F, KEY_G, KEY_H], "centre", "home", 1, "snare", 12)
	_register_group([KEY_R, KEY_T, KEY_Y], "centre", "top", 1, "tom_roll", 15)
	_register_group([KEY_V, KEY_B, KEY_N], "centre", "bottom", 1, "hi_hat", 18)
	_register_group([KEY_4, KEY_5, KEY_6], "centre", "number", 1, "crash", 21)

	_register_group([KEY_J, KEY_K, KEY_L], "right", "home", 2, "low_note", 24)
	_register_group([KEY_U, KEY_I, KEY_O, KEY_P], "right", "top", 2, "slap", 27)
	_register_group([KEY_M], "right", "bottom", 2, "walking_line", 31)
	_register_group([KEY_7, KEY_8, KEY_9, KEY_0], "right", "number", 2, "bass_drop", 32)


	key_defs[KEY_SPACE] = {
		"zone": "centre", "row": "special", "lane": -1,
		"col_t": 0.5, "scale_step": 14, "unlocked": false, "ability": "kick"
	}
	key_defs[KEY_SHIFT] = {
		"zone": "band", "row": "special", "lane": -1,
		"col_t": 0.0, "scale_step": 0, "unlocked": false, "ability": "power_chord"
	}
	key_defs[KEY_ENTER] = {
		"zone": "band", "row": "special", "lane": -1,
		"col_t": 1.0, "scale_step": 20, "unlocked": false, "ability": "full_band_smash"
	}

func _register_group(
	keys: Array,
	zone: String,
	row: String,
	lane: int,
	ability: String,
	base_step: int
) -> void:
	var count: int = keys.size()
	for i in range(count):
		var col_t: float = 0.5 if count <= 1 else float(i) / float(count - 1)
		key_defs[keys[i]] = {
			"zone": zone,
			"row": row,
			"lane": lane,
			"col_t": col_t,
			"scale_step": base_step + i,
			"unlocked": false,
			"ability": ability
		}

func set_wave(wave: int) -> void:
	current_wave = maxi(1, wave)
	for code in key_defs.keys():
		var row: String = key_defs[code]["row"]
		var unlocked: bool = false
		if current_wave >= 1 and row == "home":
			unlocked = true
		if current_wave >= 2 and row == "top":
			unlocked = true
		if current_wave >= 3 and row == "bottom":
			unlocked = true
		if current_wave >= 4 and row == "number":
			unlocked = true
		if current_wave >= 4 and code in [KEY_SPACE, KEY_SHIFT, KEY_ENTER]:
			unlocked = true
		key_defs[code]["unlocked"] = unlocked
	wave_unlocked.emit(current_wave)

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var code: int = event.keycode
	if not key_defs.has(code):
		return
	var entry: Dictionary = key_defs[code]
	if not entry["unlocked"]:
		return

	if code == KEY_SHIFT:
		power_chord_armed = true
		power_chord_changed.emit(true)
		return

	if code == KEY_ENTER:
		if smash_meter >= 100.0:
			smash_meter = 0.0
			smash_meter_changed.emit(smash_meter)
			ability_triggered.emit({
				"keycode": code,
				"ability": "full_band_smash",
				"lane": -1,
				"col_t": 0.5,
				"scale_step": entry["scale_step"],
				"power_mult": 1.5,
				"speed_mult": 1.0,
				"combo_mult": 1.0 + variety_combo * combo_bonus_per_step
			})
		return

	if code != last_key:
		variety_combo = mini(max_combo, variety_combo + 1)
		smash_meter = minf(100.0, smash_meter + smash_gain_per_varied_hit)
		smash_meter_changed.emit(smash_meter)
	else:
		variety_combo = 0
	last_key = code
	combo_changed.emit(variety_combo, last_key)

	var col_t: float = entry["col_t"]
	var power_mult: float = lerpf(1.30, 0.75, col_t)
	var speed_mult: float = lerpf(0.75, 1.30, col_t)

	if power_chord_armed:
		power_mult *= 2.0
		power_chord_armed = false
		power_chord_changed.emit(false)

	var combo_mult: float = 1.0 + float(variety_combo) * combo_bonus_per_step

	ability_triggered.emit({
		"keycode": code,
		"ability": entry["ability"],
		"lane": entry["lane"],
		"col_t": col_t,
		"scale_step": entry["scale_step"],
		"power_mult": power_mult,
		"speed_mult": speed_mult,
		"combo_mult": combo_mult
	})
