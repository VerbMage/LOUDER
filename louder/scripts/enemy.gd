extends Area2D

signal enemy_died(enemy: Node)
signal reached_garage(damage: float)

enum Archetype { NORMAL, NOISE_INSPECTOR, LANDLORD }

@export var archetype: Archetype = Archetype.NORMAL
@export var max_hp: float = 30.0
@export var move_speed: float = 75.0
@export var door_damage: float = 15.0
@export var min_y: float = 20.0
@export var boss_span_width: float = 420.0

# Noise Inspector settings: heavy damage reduction below Volume 11, pierced at Volume 11+
@export var earmuff_damage_mult: float = 0.15
@export var overload_pierce_mult: float = 1.35

# Landlord boss settings
@export var boss_slam_interval: float = 3.2

var hp: float
var lane_index: int = 0
var slow_timer: float = 0.0
var slow_factor: float = 1.0
var _boss_slam_timer: float = 0.0
var _earmuffs_pierced: bool = false

@onready var hp_label: Label = $HpLabel

var _earmuff_badge: ColorRect = null
var _archetype_tag: Label = null

func _ready() -> void:
	if archetype == Archetype.NOISE_INSPECTOR:
		if is_equal_approx(max_hp, 30.0):
			max_hp = 55.0
		if is_equal_approx(move_speed, 75.0):
			move_speed = 62.0
	elif archetype == Archetype.LANDLORD:
		if is_equal_approx(max_hp, 30.0):
			max_hp = 950.0
		if is_equal_approx(move_speed, 75.0):
			move_speed = 22.0
		if is_equal_approx(door_damage, 15.0):
			door_damage = 65.0
		_boss_slam_timer = boss_slam_interval

	hp = max_hp
	_setup_archetype_visuals()
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)
	_update_ui()

func _setup_archetype_visuals() -> void:
	if archetype == Archetype.NOISE_INSPECTOR:
		_earmuff_badge = ColorRect.new()
		_earmuff_badge.name = "EarmuffBadge"
		_earmuff_badge.size = Vector2(44.0, 10.0)
		_earmuff_badge.position = Vector2(-22.0, -34.0)
		_earmuff_badge.color = Color(0.25, 0.75, 1.0, 0.95)
		add_child(_earmuff_badge)

		_archetype_tag = Label.new()
		_archetype_tag.text = "INSPECTOR"
		_archetype_tag.position = Vector2(-34.0, -52.0)
		_archetype_tag.modulate = Color(0.7, 0.9, 1.0)
		add_child(_archetype_tag)
	elif archetype == Archetype.LANDLORD:
		scale = Vector2(2.6, 1.55)
		_archetype_tag = Label.new()
		_archetype_tag.text = "THE LANDLORD — LIGHT ALL KEYS FOR SOLO!"
		_archetype_tag.position = Vector2(-95.0, -56.0)
		_archetype_tag.modulate = Color(1.0, 0.35, 0.25)
		add_child(_archetype_tag)

func _process(delta: float) -> void:
	if slow_timer > 0.0:
		slow_timer -= delta
		if slow_timer <= 0.0:
			slow_factor = 1.0

	var speed_mult: float = slow_factor
	var overload_ratio: float = VolumeManager.get_overload_ratio() if VolumeManager else 0.0
	if overload_ratio > 0.0:
		speed_mult *= 1.0 + overload_ratio * 0.8

	position.y += move_speed * speed_mult * delta

	if archetype == Archetype.NOISE_INSPECTOR:
		var pierced_now: bool = VolumeManager != null and VolumeManager.volume >= 11.0 and not VolumeManager.is_blown_out
		if pierced_now != _earmuffs_pierced:
			_earmuffs_pierced = pierced_now
		if _earmuff_badge:
			if _earmuffs_pierced:
				_earmuff_badge.color = Color(1.0, 0.25, 0.25, 0.95)
			else:
				_earmuff_badge.color = Color(0.25, 0.75, 1.0, 0.95)
	elif archetype == Archetype.LANDLORD:
		_boss_slam_timer -= delta
		if _boss_slam_timer <= 0.0:
			_boss_slam_timer = boss_slam_interval
			_trigger_landlord_eviction_pulse()

func is_in_lane(lane_x: float, half_width: float) -> bool:
	if archetype == Archetype.LANDLORD:
		return absf(global_position.x - lane_x) <= maxf(half_width, boss_span_width * 0.5)
	return absf(global_position.x - lane_x) <= half_width

func _trigger_landlord_eviction_pulse() -> void:
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector2(2.85, 1.35), 0.1)
	tween.tween_property(self, "scale", Vector2(2.6, 1.55), 0.14)

func knockback(distance: float) -> void:
	var kb_mult: float = 0.35 if archetype == Archetype.LANDLORD else 1.0
	position.y = maxf(min_y, position.y - distance * kb_mult)

func apply_stun(duration: float) -> void:
	apply_slow(duration, 0.05)

func apply_slow(duration: float, factor: float = 0.5) -> void:
	var effective_dur: float = duration * (0.45 if archetype == Archetype.LANDLORD else 1.0)
	slow_timer = maxf(slow_timer, effective_dur)
	slow_factor = minf(slow_factor, factor)

func take_damage(amount: float) -> void:
	var final_damage: float = amount

	if archetype == Archetype.NOISE_INSPECTOR:
		var vol: float = VolumeManager.volume if VolumeManager else 1.0
		var blown: bool = VolumeManager.is_blown_out if VolumeManager else false
		if vol >= 11.0 and not blown:
			final_damage *= overload_pierce_mult
		else:
			final_damage *= earmuff_damage_mult

	hp -= final_damage
	_update_ui()

	if archetype == Archetype.NOISE_INSPECTOR and (VolumeManager == null or VolumeManager.volume < 11.0 or VolumeManager.is_blown_out):
		modulate = Color(0.45, 0.85, 2.0, 1.0)
	else:
		modulate = Color(2.0, 0.5, 0.5, 1.0)

	var tween := create_tween()
	tween.tween_property(self, "modulate", Color.WHITE, 0.1)

	if hp <= 0.0:
		enemy_died.emit(self)
		queue_free()

func _update_ui() -> void:
	if hp_label:
		hp_label.text = str(ceili(hp))

func _on_area_entered(area: Area2D) -> void:
	if area.is_in_group("garage_door"):
		reached_garage.emit(door_damage)
		queue_free()

func _on_body_entered(body: Node) -> void:
	if body.is_in_group("garage_door"):
		reached_garage.emit(door_damage)
		queue_free()
