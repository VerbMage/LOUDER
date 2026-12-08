extends Node2D

@export var enemy_scene: PackedScene
@export var base_spawn_interval: float = 2.0
@export var min_spawn_interval: float = 0.25
@export var max_garage_hp: float = 100.0

var garage_hp: float = 100.0
var is_game_over: bool = false

@onready var lane_markers: Array[Node] = $LaneMarkers.get_children()
@onready var enemy_container: Node = $EnemyContainer
@onready var spawn_timer: Timer = $SpawnTimer
@onready var garage_hp_bar: ProgressBar = $HUD/GarageHpBar
@onready var game_over_panel: Control = $HUD/GameOverPanel
@onready var restart_button: Button = $HUD/GameOverPanel/RestartButton

func _ready() -> void:
	garage_hp = max_garage_hp
	is_game_over = false
	get_tree().paused = false

	if game_over_panel:
		game_over_panel.visible = false
	if restart_button:
		restart_button.pressed.connect(_on_restart_pressed)

	spawn_timer.timeout.connect(_on_spawn_timer_timeout)
	_update_garage_ui()
	_start_or_update_spawn_timer()
	_spawn_enemy()

func _process(_delta: float) -> void:
	if is_game_over:
		return
	_sync_spawn_interval()

func _get_scaled_spawn_interval() -> float:
	var spawn_mult: float = 1.0
	if VolumeManager:
		spawn_mult = maxf(0.1, VolumeManager.get_enemy_spawn_multiplier())
	return clampf(base_spawn_interval / spawn_mult, min_spawn_interval, base_spawn_interval * 2.0)

func _start_or_update_spawn_timer() -> void:
	spawn_timer.wait_time = _get_scaled_spawn_interval()
	spawn_timer.start()

func _sync_spawn_interval() -> void:
	if spawn_timer.is_stopped():
		return

	var target_wait: float = _get_scaled_spawn_interval()
	if absf(spawn_timer.wait_time - target_wait) > 0.04:
		var progress_ratio: float = 0.0
		if spawn_timer.wait_time > 0.0:
			progress_ratio = clampf(spawn_timer.time_left / spawn_timer.wait_time, 0.0, 1.0)

		spawn_timer.wait_time = target_wait
		spawn_timer.start(maxf(0.05, target_wait * progress_ratio))

func _on_spawn_timer_timeout() -> void:
	if is_game_over:
		return
	_spawn_enemy()
	_start_or_update_spawn_timer()

func _spawn_enemy() -> void:
	if enemy_scene == null or lane_markers.is_empty():
		return

	var lane_count: int = mini(3, lane_markers.size())
	var lane_idx: int = randi() % lane_count
	var marker: Marker2D = lane_markers[lane_idx] as Marker2D
	if marker == null:
		return

	var enemy := enemy_scene.instantiate()
	enemy.global_position = marker.global_position
	enemy.lane_index = lane_idx
	enemy.reached_garage.connect(_on_enemy_reached_garage)
	enemy_container.add_child(enemy)

func _on_enemy_reached_garage(damage: float) -> void:
	if is_game_over:
		return
	garage_hp = maxf(0.0, garage_hp - damage)
	_update_garage_ui()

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
