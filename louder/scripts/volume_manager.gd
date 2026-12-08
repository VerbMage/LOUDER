extends Node

signal volume_changed(new_volume: float, overload_ratio: float)
signal heat_changed(new_heat: float)
signal amp_blown_out(duration: float)
signal amp_recovered()

@export var min_volume: float = 1.0
@export var max_overload_volume: float = 20.0
@export var blowout_duration: float = 4.0

# Input sensitivities
@export var wheel_step: float = 0.75
@export var drag_sensitivity: float = 0.03
@export var circle_sensitivity: float = 1.8

var volume: float = 1.0
var heat: float = 0.0
var is_blown_out: bool = false
var blowout_timer: float = 0.0

# State for dragging & circular spinning
var _is_cranking: bool = false
var _crank_pivot: Vector2 = Vector2.ZERO
var _last_angle: float = 0.0

func _unhandled_input(event: InputEvent) -> void:
	if is_blown_out:
		return

	# Mouse Wheel
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			adjust_volume(wheel_step)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			adjust_volume(-wheel_step)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_is_cranking = true
			_crank_pivot = event.position
			_last_angle = 0.0

	elif event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_is_cranking = false

	# Right-Click Drag OR Circular Spin
	elif event is InputEventMouseMotion and _is_cranking:
		var offset: Vector2 = event.position - _crank_pivot
		if offset.length() > 25.0:
			var current_angle: float = offset.angle()
			if _last_angle != 0.0:
				var angle_delta: float = wrapf(current_angle - _last_angle, -PI, PI)
				adjust_volume((angle_delta / TAU) * circle_sensitivity)
			_last_angle = current_angle
		else:
			adjust_volume(-event.relative.y * drag_sensitivity)

func _process(delta: float) -> void:
	if is_blown_out:
		blowout_timer -= delta
		heat = maxf(0.0, heat - (100.0 / blowout_duration) * delta)
		heat_changed.emit(heat)

		if blowout_timer <= 0.0:
			is_blown_out = false
			volume = 3.0
			amp_recovered.emit()
			_emit_volume()
		return

	# Heat accumulation & cooling logic
	if volume > 11.0:
		var over: float = volume - 11.0
		heat += (14.0 + over * 3.2) * delta
	elif volume > 8.5:
		heat += (volume - 8.5) * 2.5 * delta
	else:
		heat -= (10.0 + (8.5 - volume) * 2.5) * delta

	heat = clampf(heat, 0.0, 100.0)
	heat_changed.emit(heat)

	if heat >= 100.0:
		_trigger_blowout()

func adjust_volume(delta_vol: float) -> void:
	if is_blown_out:
		return
	var prev_vol: float = volume
	volume = clampf(volume + delta_vol, min_volume, max_overload_volume)
	if not is_equal_approx(prev_vol, volume):
		_emit_volume()

func _trigger_blowout() -> void:
	is_blown_out = true
	_is_cranking = false
	blowout_timer = blowout_duration
	volume = 0.5
	amp_blown_out.emit(blowout_duration)
	_emit_volume()

func _emit_volume() -> void:
	var ratio: float = get_overload_ratio()
	volume_changed.emit(volume, ratio)

# --- HELPER GETTERS FOR OTHER SYSTEMS ---

func get_overload_ratio() -> float:
	if is_blown_out or volume <= 11.0:
		return 0.0
	return clampf((volume - 11.0) / (max_overload_volume - 11.0), 0.0, 1.0)

func get_damage_multiplier() -> float:
	if is_blown_out:
		return 0.25
	if volume <= 11.0:
		return lerpf(1.0, 2.0, (volume - 1.0) / 10.0)
	return 2.0 + get_overload_ratio() * 4.0

func get_fire_rate_multiplier() -> float:
	if is_blown_out:
		return 0.65
	if volume <= 11.0:
		return lerpf(1.0, 1.45, (volume - 1.0) / 10.0)
	return 1.45 + get_overload_ratio() * 1.05

func get_cooldown_multiplier() -> float:
	return 1.0 / maxf(0.1, get_fire_rate_multiplier())

func get_enemy_spawn_multiplier() -> float:
	if is_blown_out:
		return 0.75
	if volume <= 11.0:
		return lerpf(1.0, 1.5, (volume - 1.0) / 10.0)
	return 1.5 + get_overload_ratio() * 1.7

func get_screen_shake_strength() -> float:
	if is_blown_out:
		return 1.5
	if volume <= 8.0:
		return 0.0
	if volume <= 11.0:
		return lerpf(0.0, 3.0, (volume - 8.0) / 3.0)
	return 3.0 + get_overload_ratio() * 15.0
