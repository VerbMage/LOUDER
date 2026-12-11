extends Node

@export var strum_base_damage: float = 8.0
@export var snare_base_damage: float = 10.0
@export var snare_base_knockback: float = 42.0
@export var low_note_base_damage: float = 22.0

@export var lane_half_width: float = 85.0
@export var snare_max_y_distance: float = 260.0

@onready var lane_markers: Array[Node] = $"../LaneMarkers".get_children()
@onready var enemy_container: Node = $"../EnemyContainer"
@onready var garage_door: Node2D = $"../GarageDoor"

func _ready() -> void:
	AttackManager.ability_triggered.connect(_on_ability_triggered)

func _on_ability_triggered(payload: Dictionary) -> void:
	var ability: String = payload.get("ability", "")
	match ability:
		"strum":
			_cast_strum(payload)
		"snare":
			_cast_snare(payload)
		"low_note":
			_cast_low_note(payload)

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

func _get_lane_enemies(lane_index: int) -> Array[Area2D]:
	var result: Array[Area2D] = []
	if lane_index < 0 or lane_index >= lane_markers.size():
		return result
	var lane_x: float = lane_markers[lane_index].global_position.x
	for child in enemy_container.get_children():
		if child is Area2D and _enemy_matches_lane(child, lane_x):
			result.append(child)
	return result

# Acoustic Guitarist (Left / Lane 0): rapid stream of small notes down the lane
func _cast_strum(payload: Dictionary) -> void:
	var col_t: float = payload.get("col_t", 0.5)
	var power_mult: float = payload.get("power_mult", 1.0)
	var combo_mult: float = payload.get("combo_mult", 1.0)
	var vol_dmg: float = VolumeManager.get_damage_multiplier()

	var note_count: int = 1 if col_t < 0.35 else (2 if col_t < 0.75 else 3)
	var spacing_delay: float = maxf(0.025, 0.07 * VolumeManager.get_cooldown_multiplier())
	var dmg_per_note: float = (strum_base_damage * power_mult * combo_mult * vol_dmg) / float(note_count)

	for i in range(note_count):
		_spawn_strum_vfx(0, col_t)
		_spawn_strum_pulse(0, dmg_per_note)
		if i < note_count - 1:
			await get_tree().create_timer(spacing_delay).timeout

func _spawn_strum_pulse(lane_index: int, damage: float) -> void:
	var enemies := _get_lane_enemies(lane_index)
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.has_method("take_damage"):
			enemy.take_damage(damage)

func _spawn_strum_vfx(lane_index: int, pitch_t: float) -> void:
	var parent := _get_vfx_parent()
	if not parent:
		return

	var x: float = _get_lane_x(lane_index) + randf_range(-24.0, 24.0)
	var start_y: float = _get_garage_y() - 20.0
	var end_y: float = 40.0

	var bolt := ColorRect.new()
	bolt.size = Vector2(14.0, 28.0)
	bolt.pivot_offset = bolt.size * 0.5
	bolt.global_position = Vector2(x - 7.0, start_y)
	bolt.color = Color.CYAN.lerp(Color.YELLOW, pitch_t)
	parent.add_child(bolt)

	var tween := create_tween()
	tween.tween_property(bolt, "global_position:y", end_y, 0.16)
	tween.parallel().tween_property(bolt, "modulate:a", 0.0, 0.16)
	tween.tween_callback(bolt.queue_free)

# Drummer (Centre / Lane 1): short-range crack that knocks enemies back
func _cast_snare(payload: Dictionary) -> void:
	var power_mult: float = payload.get("power_mult", 1.0)
	var combo_mult: float = payload.get("combo_mult", 1.0)
	var vol_dmg: float = VolumeManager.get_damage_multiplier()

	var dmg: float = snare_base_damage * power_mult * combo_mult * vol_dmg
	var kb_dist: float = snare_base_knockback * power_mult * combo_mult

	_spawn_snare_vfx(1, power_mult)

	var reference_y: float = garage_door.global_position.y if garage_door else 650.0
	var enemies := _get_lane_enemies(1)

	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		if absf(reference_y - enemy.global_position.y) <= snare_max_y_distance:
			if enemy.has_method("knockback"):
				enemy.knockback(kb_dist)
			if enemy.has_method("take_damage"):
				enemy.take_damage(dmg)

func _spawn_snare_vfx(lane_index: int, power_mult: float) -> void:
	var parent := _get_vfx_parent()
	if not parent:
		return

	var x: float = _get_lane_x(lane_index)
	var y: float = _get_garage_y() - 60.0

	var wave := ColorRect.new()
	var width: float = 90.0 * clampf(power_mult, 0.7, 1.8)
	wave.size = Vector2(width, 16.0)
	wave.pivot_offset = wave.size * 0.5
	wave.global_position = Vector2(x - width * 0.5, y)
	wave.color = Color(1.0, 0.85, 0.2, 0.9)
	parent.add_child(wave)

	var tween := create_tween()
	tween.tween_property(wave, "scale", Vector2(1.35, 2.2), 0.14)
	tween.parallel().tween_property(wave, "modulate:a", 0.0, 0.14)
	tween.tween_callback(wave.queue_free)

# Bass Guitarist (Right / Lane 2): slow, heavy note that pierces every enemy in the lane
func _cast_low_note(payload: Dictionary) -> void:
	var col_t: float = payload.get("col_t", 0.5)
	var power_mult: float = payload.get("power_mult", 1.0)
	var combo_mult: float = payload.get("combo_mult", 1.0)
	var vol_dmg: float = VolumeManager.get_damage_multiplier()

	var travel_delay: float = lerpf(0.14, 0.06, col_t)
	var dmg: float = low_note_base_damage * power_mult * combo_mult * vol_dmg

	_spawn_low_note_vfx(2, power_mult)

	var enemies := _get_lane_enemies(2)
	enemies.sort_custom(func(a, b): return a.global_position.y > b.global_position.y)

	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		if enemy.has_method("take_damage"):
			enemy.take_damage(dmg)
		await get_tree().create_timer(travel_delay).timeout

func _spawn_low_note_vfx(lane_index: int, power_mult: float) -> void:
	var parent := _get_vfx_parent()
	if not parent:
		return

	var x: float = _get_lane_x(lane_index)
	var start_y: float = _get_garage_y() - 20.0
	var end_y: float = 30.0

	var sub := ColorRect.new()
	var width: float = 56.0 * clampf(power_mult, 0.7, 1.8)
	sub.size = Vector2(width, 36.0)
	sub.pivot_offset = sub.size * 0.5
	sub.global_position = Vector2(x - width * 0.5, start_y)
	sub.color = Color(0.75, 0.25, 1.0, 0.85)
	parent.add_child(sub)

	var tween := create_tween()
	tween.tween_property(sub, "global_position:y", end_y, 0.35)
	tween.parallel().tween_property(sub, "scale:x", 1.25, 0.35)
	tween.parallel().tween_property(sub, "modulate:a", 0.0, 0.35)
	tween.tween_callback(sub.queue_free)
