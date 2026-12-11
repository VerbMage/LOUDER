extends Node

@export var chord_base_damage: float = 16.0
@export var chord_base_cooldown: float = 1.4

@export var tom_roll_base_damage: float = 12.0
@export var tom_roll_base_stun: float = 1.1
@export var tom_roll_base_cooldown: float = 1.3

@export var slap_base_damage: float = 34.0
@export var slap_max_y_distance: float = 240.0
@export var slap_base_cooldown: float = 1.2

@export var lane_half_width: float = 85.0

@onready var lane_markers: Array[Node] = $"../LaneMarkers".get_children()
@onready var enemy_container: Node = $"../EnemyContainer"
@onready var garage_door: Node2D = $"../GarageDoor"

var _cooldowns: Dictionary = {
	"chord": 0.0,
	"tom_roll": 0.0,
	"slap": 0.0
}

func _ready() -> void:
	if AttackManager:
		AttackManager.ability_triggered.connect(_on_ability_triggered)

func _process(delta: float) -> void:
	for ability_name in _cooldowns.keys():
		if _cooldowns[ability_name] > 0.0:
			_cooldowns[ability_name] = maxf(0.0, _cooldowns[ability_name] - delta)

func _on_ability_triggered(payload: Dictionary) -> void:
	var ability: String = payload.get("ability", "")
	match ability:
		"chord":
			_try_cast_chord(payload)
		"tom_roll":
			_try_cast_tom_roll(payload)
		"slap":
			_try_cast_slap(payload)

func _can_cast(ability_name: String) -> bool:
	return _cooldowns.get(ability_name, 0.0) <= 0.0

func _start_cooldown(ability_name: String, base_cd: float, col_t: float) -> void:
	var vol_cd: float = VolumeManager.get_cooldown_multiplier() if VolumeManager else 1.0
	var col_cd_mult: float = lerpf(1.2, 0.8, col_t)
	_cooldowns[ability_name] = maxf(0.18, base_cd * col_cd_mult * vol_cd)

func _get_vfx_parent() -> Node:
	if enemy_container and enemy_container.get_parent():
		return enemy_container.get_parent()
	return get_tree().current_scene

func _get_lane_x(lane_index: int) -> float:
	if lane_index >= 0 and lane_index < lane_markers.size():
		return lane_markers[lane_index].global_position.x
	return 640.0

func _get_garage_y() -> float:
	return garage_door.global_position.y if garage_door else 620.0

func _enemy_matches_lane(enemy: Area2D, lane_x: float) -> bool:
	if enemy.has_method("is_in_lane"):
		return enemy.is_in_lane(lane_x, lane_half_width)
	return absf(enemy.global_position.x - lane_x) <= lane_half_width

func _get_enemies_in_lanes(lane_indices: Array[int]) -> Array[Area2D]:
	var result: Array[Area2D] = []
	if enemy_container == null or lane_markers.is_empty():
		return result

	var lane_xs: Array[float] = []
	for idx in lane_indices:
		if idx >= 0 and idx < lane_markers.size():
			lane_xs.append(lane_markers[idx].global_position.x)

	for child in enemy_container.get_children():
		if not (child is Area2D):
			continue
		for lx in lane_xs:
			if _enemy_matches_lane(child, lx):
				result.append(child)
				break
	return result

# 1. Acoustic Guitarist (Left / Lane 0): wide burst hitting Lane 0 + neighbouring lanes (1 & 2)
func _try_cast_chord(payload: Dictionary) -> void:
	if not _can_cast("chord"):
		return

	var col_t: float = payload.get("col_t", 0.5)
	var power_mult: float = payload.get("power_mult", 1.0)
	var combo_mult: float = payload.get("combo_mult", 1.0)
	var vol_dmg: float = VolumeManager.get_damage_multiplier() if VolumeManager else 1.0

	_start_cooldown("chord", chord_base_cooldown, col_t)

	var spread_scale: float = lerpf(0.95, 1.35, col_t)
	var dmg: float = chord_base_damage * power_mult * combo_mult * vol_dmg

	_spawn_chord_vfx(spread_scale, col_t)

	var targets := _get_enemies_in_lanes([0, 1, 2])
	for enemy in targets:
		if is_instance_valid(enemy) and enemy.has_method("take_damage"):
			enemy.take_damage(dmg)

func _spawn_chord_vfx(spread_scale: float, pitch_t: float) -> void:
	var parent := _get_vfx_parent()
	if not parent:
		return

	var left_x: float = _get_lane_x(0)
	var right_x: float = _get_lane_x(mini(2, lane_markers.size() - 1))
	var center_x: float = (left_x + right_x) * 0.5
	var span_w: float = maxf(240.0, absf(right_x - left_x) + 140.0) * spread_scale
	var y: float = _get_garage_y() - 130.0

	var chord_bar := ColorRect.new()
	chord_bar.size = Vector2(span_w, 34.0)
	chord_bar.pivot_offset = chord_bar.size * 0.5
	chord_bar.global_position = Vector2(center_x - span_w * 0.5, y)
	chord_bar.color = Color(0.25, 0.95, 0.85, 0.85).lerp(Color(1.0, 0.85, 0.25, 0.85), pitch_t)
	parent.add_child(chord_bar)

	var tween := create_tween()
	tween.tween_property(chord_bar, "scale", Vector2(1.08, 2.1), 0.18)
	tween.parallel().tween_property(chord_bar, "modulate:a", 0.0, 0.18)
	tween.tween_callback(chord_bar.queue_free)

# 2. Drummer (Centre / Lane 1): brief stun across everything in Lane 1
func _try_cast_tom_roll(payload: Dictionary) -> void:
	if not _can_cast("tom_roll"):
		return

	var col_t: float = payload.get("col_t", 0.5)
	var power_mult: float = payload.get("power_mult", 1.0)
	var combo_mult: float = payload.get("combo_mult", 1.0)
	var vol_dmg: float = VolumeManager.get_damage_multiplier() if VolumeManager else 1.0

	_start_cooldown("tom_roll", tom_roll_base_cooldown, col_t)

	var stun_duration: float = tom_roll_base_stun * lerpf(1.3, 0.75, col_t) * clampf(power_mult, 0.75, 2.2)
	var dmg: float = tom_roll_base_damage * power_mult * combo_mult * vol_dmg

	_spawn_tom_roll_vfx(1, stun_duration)

	var targets := _get_enemies_in_lanes([1])
	for enemy in targets:
		if not is_instance_valid(enemy):
			continue
		if enemy.has_method("apply_stun"):
			enemy.apply_stun(stun_duration)
		if enemy.has_method("take_damage"):
			enemy.take_damage(dmg)

func _spawn_tom_roll_vfx(lane_index: int, stun_duration: float) -> void:
	var parent := _get_vfx_parent()
	if not parent:
		return

	var x: float = _get_lane_x(lane_index)
	var y: float = _get_garage_y() - 110.0

	for i in range(3):
		var pulse := ColorRect.new()
		pulse.size = Vector2(76.0, 14.0)
		pulse.pivot_offset = pulse.size * 0.5
		pulse.global_position = Vector2(x - 38.0, y - float(i) * 26.0)
		pulse.color = Color(1.0, 0.45, 0.15, 0.9)
		parent.add_child(pulse)

		var tween := create_tween()
		tween.tween_interval(float(i) * 0.04)
		tween.tween_property(pulse, "scale", Vector2(1.3, 1.8), 0.12 + stun_duration * 0.05)
		tween.parallel().tween_property(pulse, "modulate:a", 0.0, 0.14)
		tween.tween_callback(pulse.queue_free)

# 3. Bass Guitarist (Right / Lane 2): close-range hit with big damage
func _try_cast_slap(payload: Dictionary) -> void:
	if not _can_cast("slap"):
		return

	var col_t: float = payload.get("col_t", 0.5)
	var power_mult: float = payload.get("power_mult", 1.0)
	var combo_mult: float = payload.get("combo_mult", 1.0)
	var vol_dmg: float = VolumeManager.get_damage_multiplier() if VolumeManager else 1.0

	_start_cooldown("slap", slap_base_cooldown, col_t)

	var dmg: float = slap_base_damage * power_mult * combo_mult * vol_dmg
	var front_y: float = _get_garage_y()

	_spawn_slap_vfx(2, power_mult)

	var targets := _get_enemies_in_lanes([2])
	for enemy in targets:
		if not is_instance_valid(enemy):
			continue
		if absf(front_y - enemy.global_position.y) <= slap_max_y_distance:
			if enemy.has_method("take_damage"):
				enemy.take_damage(dmg)

func _spawn_slap_vfx(lane_index: int, power_mult: float) -> void:
	var parent := _get_vfx_parent()
	if not parent:
		return

	var x: float = _get_lane_x(lane_index)
	var y: float = _get_garage_y() - 75.0
	var width: float = 96.0 * clampf(power_mult, 0.75, 2.0)

	var slap_block := ColorRect.new()
	slap_block.size = Vector2(width, 44.0)
	slap_block.pivot_offset = slap_block.size * 0.5
	slap_block.global_position = Vector2(x - width * 0.5, y)
	slap_block.color = Color(0.85, 0.2, 0.95, 0.92)
	parent.add_child(slap_block)

	var tween := create_tween()
	tween.tween_property(slap_block, "scale", Vector2(1.4, 1.5), 0.12)
	tween.parallel().tween_property(slap_block, "modulate:a", 0.0, 0.12)
	tween.tween_callback(slap_block.queue_free)
