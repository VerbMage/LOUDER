extends Node

@export var palm_mute_base_slow_duration: float = 3.2
@export var palm_mute_slow_factor: float = 0.45
@export var palm_mute_base_damage: float = 4.0
@export var palm_mute_base_cooldown: float = 2.0

@export var hi_hat_base_damage: float = 3.0
@export var hi_hat_base_volume_gain: float = 1.6
@export var hi_hat_base_cooldown: float = 0.75

@export var walking_line_base_duration: float = 3.0
@export var walking_line_base_damage: float = 6.0
@export var walking_line_zone_height: float = 140.0
@export var walking_line_base_cooldown: float = 3.2

@export var lane_half_width: float = 85.0

@onready var lane_markers: Array[Node] = $"../LaneMarkers".get_children()
@onready var enemy_container: Node = $"../EnemyContainer"
@onready var garage_door: Node2D = $"../GarageDoor"

var _cooldowns: Dictionary = {
	"palm_mute": 0.0,
	"hi_hat": 0.0,
	"walking_line": 0.0
}

var _barriers: Array[Dictionary] = []

func _ready() -> void:
	if AttackManager:
		AttackManager.ability_triggered.connect(_on_ability_triggered)

func _process(delta: float) -> void:
	for ability_name in _cooldowns.keys():
		if _cooldowns[ability_name] > 0.0:
			_cooldowns[ability_name] = maxf(0.0, _cooldowns[ability_name] - delta)

	_update_active_barriers(delta)

func _on_ability_triggered(payload: Dictionary) -> void:
	var ability: String = payload.get("ability", "")
	match ability:
		"palm_mute":
			_try_cast_palm_mute(payload)
		"hi_hat":
			_try_cast_hi_hat(payload)
		"walking_line":
			_try_cast_walking_line(payload)

func _can_cast(ability_name: String) -> bool:
	return _cooldowns.get(ability_name, 0.0) <= 0.0

func _start_cooldown(ability_name: String, base_cd: float, col_t: float) -> void:
	var vol_cd: float = VolumeManager.get_cooldown_multiplier() if VolumeManager else 1.0
	var col_cd_mult: float = lerpf(1.2, 0.8, col_t)
	_cooldowns[ability_name] = maxf(0.15, base_cd * col_cd_mult * vol_cd)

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
	if enemy_container == null or lane_index < 0 or lane_index >= lane_markers.size():
		return result
	var lane_x: float = lane_markers[lane_index].global_position.x
	for child in enemy_container.get_children():
		if child is Area2D and _enemy_matches_lane(child, lane_x):
			result.append(child)
	return result

# 1. Acoustic Guitarist (Left / Lane 0): slows every enemy in Lane 0 for a few seconds
func _try_cast_palm_mute(payload: Dictionary) -> void:
	if not _can_cast("palm_mute"):
		return

	var col_t: float = payload.get("col_t", 0.5)
	var power_mult: float = payload.get("power_mult", 1.0)
	var combo_mult: float = payload.get("combo_mult", 1.0)
	var vol_dmg: float = VolumeManager.get_damage_multiplier() if VolumeManager else 1.0

	_start_cooldown("palm_mute", palm_mute_base_cooldown, col_t)

	var slow_dur: float = palm_mute_base_slow_duration * lerpf(1.3, 0.75, col_t) * clampf(power_mult, 0.75, 2.0)
	var dmg: float = palm_mute_base_damage * power_mult * combo_mult * vol_dmg

	_spawn_palm_mute_vfx(0, slow_dur)

	var enemies := _get_lane_enemies(0)
	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		if enemy.has_method("apply_slow"):
			enemy.apply_slow(slow_dur, palm_mute_slow_factor)
		if enemy.has_method("take_damage"):
			enemy.take_damage(dmg)

func _spawn_palm_mute_vfx(lane_index: int, duration: float) -> void:
	var parent := _get_vfx_parent()
	if not parent:
		return

	var x: float = _get_lane_x(lane_index)
	var top_y: float = 60.0
	var height: float = maxf(160.0, _get_garage_y() - top_y - 20.0)

	var mute_field := ColorRect.new()
	mute_field.size = Vector2(92.0, height)
	mute_field.global_position = Vector2(x - 46.0, top_y)
	mute_field.color = Color(0.2, 0.75, 1.0, 0.28)
	parent.add_child(mute_field)

	var tween := create_tween()
	tween.tween_property(mute_field, "modulate:a", 0.0, minf(0.85, duration * 0.35))
	tween.tween_callback(mute_field.queue_free)

# 2. Drummer (Centre / Lane 1): tiny damage, but boosts Volume meter rapidly as a crank button
func _try_cast_hi_hat(payload: Dictionary) -> void:
	if not _can_cast("hi_hat"):
		return

	var col_t: float = payload.get("col_t", 0.5)
	var combo_mult: float = payload.get("combo_mult", 1.0)
	var vol_dmg: float = VolumeManager.get_damage_multiplier() if VolumeManager else 1.0

	_start_cooldown("hi_hat", hi_hat_base_cooldown, col_t)

	var vol_gain: float = hi_hat_base_volume_gain * lerpf(0.8, 1.35, col_t)
	if VolumeManager and not VolumeManager.is_blown_out:
		VolumeManager.adjust_volume(vol_gain)

	var dmg: float = hi_hat_base_damage * combo_mult * vol_dmg
	_spawn_hi_hat_vfx(1, vol_gain)

	var enemies := _get_lane_enemies(1)
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.has_method("take_damage"):
			enemy.take_damage(dmg)

func _spawn_hi_hat_vfx(lane_index: int, vol_gain: float) -> void:
	var parent := _get_vfx_parent()
	if not parent:
		return

	var x: float = _get_lane_x(lane_index)
	var y: float = _get_garage_y() - 95.0
	var radius_w: float = 54.0 + vol_gain * 12.0

	var chick := ColorRect.new()
	chick.size = Vector2(radius_w, 12.0)
	chick.pivot_offset = chick.size * 0.5
	chick.global_position = Vector2(x - radius_w * 0.5, y)
	chick.color = Color(0.95, 1.0, 0.35, 0.9)
	parent.add_child(chick)

	var tween := create_tween()
	tween.tween_property(chick, "scale", Vector2(1.4, 2.2), 0.1)
	tween.parallel().tween_property(chick, "modulate:a", 0.0, 0.1)
	tween.tween_callback(chick.queue_free)

# 3. Bass Guitarist (Right / Lane 2): rumbling barrier that blocks enemies for a few seconds
func _try_cast_walking_line(payload: Dictionary) -> void:
	if not _can_cast("walking_line"):
		return

	var col_t: float = payload.get("col_t", 0.5)
	var power_mult: float = payload.get("power_mult", 1.0)
	var combo_mult: float = payload.get("combo_mult", 1.0)
	var vol_dmg: float = VolumeManager.get_damage_multiplier() if VolumeManager else 1.0

	_start_cooldown("walking_line", walking_line_base_cooldown, col_t)

	var duration: float = walking_line_base_duration * lerpf(1.3, 0.75, col_t) * clampf(power_mult, 0.75, 2.0)
	var dps: float = walking_line_base_damage * power_mult * combo_mult * vol_dmg

	var y_bottom: float = _get_garage_y() - 35.0
	var y_top: float = y_bottom - walking_line_zone_height

	var bar := _spawn_walking_line_vfx(2, y_top, y_bottom)
	_barriers.append({
		"y_top": y_top,
		"y_bottom": y_bottom,
		"timer": duration,
		"dps": dps,
		"vfx": bar
	})

func _spawn_walking_line_vfx(lane_index: int, y_top: float, y_bottom: float) -> Control:
	var parent := _get_vfx_parent()
	var x: float = _get_lane_x(lane_index)
	var height: float = maxf(36.0, y_bottom - y_top)

	var wall := ColorRect.new()
	wall.size = Vector2(110.0, height)
	wall.pivot_offset = wall.size * 0.5
	wall.global_position = Vector2(x - 55.0, y_top)
	wall.color = Color(0.65, 0.2, 0.95, 0.45)
	if parent:
		parent.add_child(wall)
	return wall

func _update_active_barriers(delta: float) -> void:
	if _barriers.is_empty():
		return

	var enemies := _get_lane_enemies(2)
	var i: int = _barriers.size() - 1
	while i >= 0:
		var b: Dictionary = _barriers[i]
		b["timer"] = float(b["timer"]) - delta

		var vfx: Control = b.get("vfx") as Control
		if is_instance_valid(vfx):
			var base_x: float = _get_lane_x(2) - vfx.size.x * 0.5
			vfx.global_position.x = base_x + randf_range(-3.0, 3.0)

		for enemy in enemies:
			if not is_instance_valid(enemy):
				continue
			var ey: float = enemy.global_position.y
			if ey >= float(b["y_top"]) and ey <= float(b["y_bottom"]):
				enemy.global_position.y = minf(enemy.global_position.y, float(b["y_top"]))
				if enemy.has_method("apply_slow"):
					enemy.apply_slow(0.15, 0.05)
				if enemy.has_method("take_damage"):
					enemy.take_damage(float(b["dps"]) * delta)

		if float(b["timer"]) <= 0.0:
			if is_instance_valid(vfx):
				vfx.queue_free()
			_barriers.remove_at(i)
		else:
			_barriers[i] = b

		i -= 1
