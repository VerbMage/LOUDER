extends Area2D

signal enemy_died(enemy: Node)
signal reached_garage(damage: float)

@export var max_hp: float = 30.0
@export var move_speed: float = 75.0
@export var door_damage: float = 15.0
@export var min_y: float = 20.0

var hp: float
var lane_index: int = 0
var slow_timer: float = 0.0
var slow_factor: float = 1.0

@onready var hp_label: Label = $HpLabel

func _ready() -> void:
	hp = max_hp
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)
	_update_ui()

func _process(delta: float) -> void:
	if slow_timer > 0.0:
		slow_timer -= delta
		if slow_timer <= 0.0:
			slow_factor = 1.0

	var speed_mult: float = slow_factor
	var overload_ratio: float = VolumeManager.get_overload_ratio()
	if overload_ratio > 0.0:
		speed_mult *= 1.0 + overload_ratio * 0.8

	position.y += move_speed * speed_mult * delta

func knockback(distance: float) -> void:
	position.y = maxf(min_y, position.y - distance)

func apply_slow(duration: float, factor: float = 0.5) -> void:
	slow_timer = maxf(slow_timer, duration)
	slow_factor = minf(slow_factor, factor)

func take_damage(amount: float) -> void:
	hp -= amount
	_update_ui()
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
