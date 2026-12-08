extends Node2D

@export var enemy_scene: PackedScene
@export var max_garage_hp: float = 100.0
@export var base_spawn_interval: float = 2.0

var garage_hp: float
var is_game_over: bool = false

@onready var lane_markers: Array[Node] = $LaneMarkers.get_children()
@onready var enemy_container: Node = $EnemyContainer
@onready var spawn_timer: Timer = $SpawnTimer
@onready var garage_hp_bar: ProgressBar = $HUD/GarageHpBar
@onready var game_over_panel: Control = $HUD/GameOverPanel
@onready var restart_button: Button = $HUD/GameOverPanel/RestartButton

func _ready() -> void:
	garage_hp = max_garage_hp
	if game_over_panel:
		game_over_panel.visible = false
	if restart_button:
		restart_button.pressed.connect(_on_restart_pressed)
	spawn_timer.timeout.connect(_on_spawn_timer_timeout)
	_update_garage_ui()
	_reset_spawn_timer()

func _reset_spawn_timer() -> void:
	var mult: float = VolumeManager.get_enemy_spawn_multiplier()
	spawn_timer.wait_time = maxf(0.35, base_spawn_interval / mult)
	spawn_timer.start()

func _on_spawn_timer_timeout() -> void:
	if is_game_over or enemy_scene == null or lane_markers.is_empty():
		return

	var lane_idx: int = randi() % lane_markers.size()
	var marker: Marker2D = lane_markers[lane_idx]

	var enemy := enemy_scene.instantiate()
	enemy.global_position = marker.global_position
	enemy.lane_index = lane_idx
	enemy.reached_garage.connect(_on_enemy_reached_garage)
	enemy_container.add_child(enemy)

	_reset_spawn_timer()

func _on_enemy_reached_garage(damage: float) -> void:
	if is_game_over:
		return
	garage_hp = maxf(0.0, garage_hp - damage)
	_update_garage_ui()
	print("DEBUG: garage_hp = ", garage_hp, " | is_game_over = ", is_game_over)

	if garage_hp <= 0.0:
		_trigger_game_over()

func _update_garage_ui() -> void:
	if garage_hp_bar:
		garage_hp_bar.max_value = max_garage_hp
		garage_hp_bar.value = garage_hp

func _trigger_game_over() -> void:
	is_game_over = true
	spawn_timer.stop()
	
	if game_over_panel:
		game_over_panel.visible = true
		game_over_panel.move_to_front()
	
	get_tree().paused = true

func _on_restart_pressed() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
