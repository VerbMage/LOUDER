extends Node

@export var shred_base_damage: float = 28.0
@export var shred_base_cooldown: float = 1.6

@export var crash_base_damage: float = 32.0
@export var crash_base_stun: float = 1.25
@export var crash_base_cooldown: float = 1.8

@export var bass_drop_base_damage: float = 42.0
@export var bass_drop_base_knockback: float = 68.0
@export var bass_drop_base_cooldown: float = 2.0

@export var kick_base_damage: float = 18.0
@export var kick_base_knockback: float = 55.0
@export var kick_base_cooldown: float = 0.65

@export var smash_base_damage: float = 85.0
@export var smash_base_knockback: float = 95.0

@export var lane_half_width: float = 85.0

@onready var lane_markers: Array[Node] = $"../LaneMarkers".get_children()
@onready var enemy_container: Node = $"../EnemyContainer"
@onready var garage_door: Node2D = $"../GarageDoor"

var _cooldowns: Dictionary = {
	"shred": 0.0,
	"crash": 0.0,
	"bass_drop": 0.0,
	"kick": 0.0
}

func _ready() -> void:
	if AttackManager:
		AttackManager.ability_triggered.connect(_on_ability_triggered)
		AttackManager.power_chord_changed.connect(_on_power_chord_changed)

func _process(delta: float) -> void:
	for ability_name in _cooldowns.keys():
		if _cooldowns[ability_name] > 0.0:
			_cooldowns[ability_name] = maxf(0.0, _cooldowns[ability_name] - delta)

func _on_ability_triggered(payload: Dictionary) -> void:
	var ability: String = payload.get("ability", "")
	match ability:
		"shred":
			_try_cast_shred(payload)
		"crash":
			_try_cast_crash(payload)
		"bass_drop":
			_try_cast_bass_drop(payload)
		"kick":
			_try_cast_kick(payload)
		"full_band_smash":
			_cast_full_band_smash(payload)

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

# 1. Shred (1-3 / Left / Lane 0): rapid multi-hit burst down Lane 0
func _try_cast_shred(payload: Dictionary) -> void:
	if not _can_cast("shred"):
		return

	var col_t: float = payload.get("col_t", 0.5)
	var power_mult: float = payload.get("power_mult", 1.0)
	var combo_mult: float = payload.get("combo_mult", 1.0)
	var vol_dmg: float = VolumeManager.get_damage_multiplier() if VolumeManager else 1.0

	_start_cooldown("shred", shred_base_cooldown, col_t)

	var hits: int = 3 if col_t < 0.35 else (4 if col_t < 0.75 else 6)
	var step_delay: float = maxf(0.02, lerpf(0.065, 0.03, col_t) * (VolumeManager.get_cooldown_multiplier() if VolumeManager else 1.0))
	var dmg_per_hit: float = (shred_base_damage * power_mult * combo_mult * vol_dmg) / float(hits)

	for i in range(hits):
		_spawn_shred_vfx(0, col_t)
		var enemies := _get_enemies_in_lanes([0])
		for enemy in enemies:
			if is_instance_valid(enemy) and enemy.has_method("take_damage"):
				enemy.take_damage(dmg_per_hit)
		if i < hits - 1:
			await get_tree().create_timer(step_delay).timeout

func _spawn_shred_vfx(lane_index: int, pitch_t: float) -> void:
	var parent := _get_vfx_parent()
	if not parent:
		return

	var x: float = _get_lane_x(lane_index) + randf_range(-30.0, 30.0)
	var start_y: float = _get_garage_y() - 25.0
	var end_y: float = 35.0

	var bolt := ColorRect.new()
	bolt.size = Vector2(18.0, 36.0)
	bolt.pivot_offset = bolt.size * 0.5
	bolt.global_position = Vector2(x - 9.0, start_y)
	bolt.rotation_degrees = randf_range(-10.0, 10.0)
	bolt.color = Color(0.1, 1.0, 0.95, 0.95).lerp(Color(1.0, 0.9, 0.1, 0.95), pitch_t)
	parent.add_child(bolt)

	var tween := create_tween()
	tween.tween_property(bolt, "global_position:y", end_y, 0.13)
	tween.parallel().tween_property(bolt, "modulate:a", 0.0, 0.13)
	tween.tween_callback(bolt.queue_free)

# 2. Crash (4-6 / Centre / Lane 1): heavy cymbal shockwave + brief stun in Lane 1
func _try_cast_crash(payload: Dictionary) -> void:
	if not _can_cast("crash"):
		return

	var col_t: float = payload.get("col_t", 0.5)
	var power_mult: float = payload.get("power_mult", 1.0)
	var combo_mult: float = payload.get("combo_mult", 1.0)
	var vol_dmg: float = VolumeManager.get_damage_multiplier() if VolumeManager else 1.0

	_start_cooldown("crash", crash_base_cooldown, col_t)

	var stun_dur: float = crash_base_stun * lerpf(1.25, 0.85, col_t)
	var dmg: float = crash_base_damage * power_mult * combo_mult * vol_dmg

	_spawn_crash_vfx(1, power_mult)

	var enemies := _get_enemies_in_lanes([1])
	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		if enemy.has_method("apply_stun"):
			enemy.apply_stun(stun_dur)
		if enemy.has_method("take_damage"):
			enemy.take_damage(dmg)

func _spawn_crash_vfx(lane_index: int, power_mult: float) -> void:
	var parent := _get_vfx_parent()
	if not parent:
		return

	var x: float = _get_lane_x(lane_index)
	var y: float = _get_garage_y() - 140.0
	var width: float = 130.0 * clampf(power_mult, 0.8, 2.2)

	var ring := ColorRect.new()
	ring.size = Vector2(width, 44.0)
	ring.pivot_offset = ring.size * 0.5
	ring.global_position = Vector2(x - width * 0.5, y)
	ring.color = Color(1.0, 0.65, 0.1, 0.9)
	parent.add_child(ring)

	var tween := create_tween()
	tween.tween_property(ring, "scale", Vector2(1.5, 2.5), 0.2)
	tween.parallel().tween_property(ring, "modulate:a", 0.0, 0.2)
	tween.tween_callback(ring.queue_free)

# 3. Bass Drop (7-0 / Right / Lane 2): heavy sub slam + knockback in Lane 2
func _try_cast_bass_drop(payload: Dictionary) -> void:
	if not _can_cast("bass_drop"):
		return

	var col_t: float = payload.get("col_t", 0.5)
	var power_mult: float = payload.get("power_mult", 1.0)
	var combo_mult: float = payload.get("combo_mult", 1.0)
	var vol_dmg: float = VolumeManager.get_damage_multiplier() if VolumeManager else 1.0

	_start_cooldown("bass_drop", bass_drop_base_cooldown, col_t)

	var dmg: float = bass_drop_base_damage * power_mult * combo_mult * vol_dmg
	var kb_dist: float = bass_drop_base_knockback * power_mult * combo_mult

	_spawn_bass_drop_vfx(2, power_mult)

	var enemies := _get_enemies_in_lanes([2])
	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		if enemy.has_method("knockback"):
			enemy.knockback(kb_dist)
		if enemy.has_method("take_damage"):
			enemy.take_damage(dmg)

func _spawn_bass_drop_vfx(lane_index: int, power_mult: float) -> void:
	var parent := _get_vfx_parent()
	if not parent:
		return

	var x: float = _get_lane_x(lane_index)
	var y: float = _get_garage_y() - 90.0
	var width: float = 120.0 * clampf(power_mult, 0.8, 2.2)

	var drop := ColorRect.new()
	drop.size = Vector2(width, 64.0)
	drop.pivot_offset = drop.size * 0.5
	drop.global_position = Vector2(x - width * 0.5, y)
	drop.color = Color(0.55, 0.1, 1.0, 0.92)
	parent.add_child(drop)

	var tween := create_tween()
	tween.tween_property(drop, "scale", Vector2(1.45, 1.8), 0.24)
	tween.parallel().tween_property(drop, "modulate:a", 0.0, 0.24)
	tween.tween_callback(drop.queue_free)

# 4. Kick (Space / Centre / Lane 1): quick thump + knockback in Lane 1
func _try_cast_kick(payload: Dictionary) -> void:
	if not _can_cast("kick"):
		return

	var col_t: float = payload.get("col_t", 0.5)
	var power_mult: float = payload.get("power_mult", 1.0)
	var combo_mult: float = payload.get("combo_mult", 1.0)
	var vol_dmg: float = VolumeManager.get_damage_multiplier() if VolumeManager else 1.0

	_start_cooldown("kick", kick_base_cooldown, col_t)

	var dmg: float = kick_base_damage * power_mult * combo_mult * vol_dmg
	var kb_dist: float = kick_base_knockback * power_mult * combo_mult

	_spawn_kick_vfx(1)

	var enemies := _get_enemies_in_lanes([1])
	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		if enemy.has_method("knockback"):
			enemy.knockback(kb_dist)
		if enemy.has_method("take_damage"):
			enemy.take_damage(dmg)

func _spawn_kick_vfx(lane_index: int) -> void:
	var parent := _get_vfx_parent()
	if not parent:
		return

	var x: float = _get_lane_x(lane_index)
	var y: float = _get_garage_y() - 55.0

	var thump := ColorRect.new()
	thump.size = Vector2(104.0, 26.0)
	thump.pivot_offset = thump.size * 0.5
	thump.global_position = Vector2(x - 52.0, y)
	thump.color = Color(1.0, 0.35, 0.25, 0.9)
	parent.add_child(thump)

	var tween := create_tween()
	tween.tween_property(thump, "scale", Vector2(1.35, 1.9), 0.12)
	tween.parallel().tween_property(thump, "modulate:a", 0.0, 0.12)
	tween.tween_callback(thump.queue_free)

# 5. Power Chord visual indicator (Shift arms 2x power on next attack in AttackManager)
func _on_power_chord_changed(armed: bool) -> void:
	if not armed:
		return
	var parent := _get_vfx_parent()
	if not parent:
		return

	var left_x: float = _get_lane_x(0)
	var right_x: float = _get_lane_x(mini(2, lane_markers.size() - 1))
	var center_x: float = (left_x + right_x) * 0.5
	var width: float = maxf(260.0, absf(right_x - left_x) + 160.0)
	var y: float = _get_garage_y() - 25.0

	var aura := ColorRect.new()
	aura.size = Vector2(width, 18.0)
	aura.pivot_offset = aura.size * 0.5
	aura.global_position = Vector2(center_x - width * 0.5, y)
	aura.color = Color(1.0, 0.95, 0.2, 0.85)
	parent.add_child(aura)

	var tween := create_tween()
	tween.tween_property(aura, "scale", Vector2(1.05, 2.0), 0.22)
	tween.parallel().tween_property(aura, "modulate:a", 0.0, 0.22)
	tween.tween_callback(aura.queue_free)

# 6. Full Band Smash (Enter): hits all 3 lanes with big damage + knockback
func _cast_full_band_smash(payload: Dictionary) -> void:
	var power_mult: float = payload.get("power_mult", 1.5)
	var combo_mult: float = payload.get("combo_mult", 1.0)
	var vol_dmg: float = VolumeManager.get_damage_multiplier() if VolumeManager else 1.0

	var dmg: float = smash_base_damage * power_mult * combo_mult * vol_dmg
	var kb_dist: float = smash_base_knockback * power_mult * combo_mult

	_spawn_full_band_smash_vfx()

	var enemies := _get_enemies_in_lanes([0, 1, 2])
	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		if enemy.has_method("knockback"):
			enemy.knockback(kb_dist)
		if enemy.has_method("take_damage"):
			enemy.take_damage(dmg)

func _spawn_full_band_smash_vfx() -> void:
	var parent := _get_vfx_parent()
	if not parent:
		return

	var vp := get_viewport()
	var vp_size: Vector2 = vp.get_visible_rect().size if vp else Vector2(1280.0, 720.0)
	if vp_size.x <= 10.0 or vp_size.y <= 10.0:
		vp_size = Vector2(1280.0, 720.0)

	var flash := ColorRect.new()
	flash.size = vp_size
	flash.global_position = Vector2.ZERO
	flash.color = Color(1.0, 0.9, 0.35, 0.55)
	parent.add_child(flash)

	var tween := create_tween()
	tween.tween_property(flash, "modulate:a", 0.0, 0.35)
	tween.tween_callback(flash.queue_free)
