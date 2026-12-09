extends Node2D

signal wave_started(wave: int, unlock_banner: String)
signal wave_cleared(wave: int)
signal all_waves_cleared()

@export var enemy_scene: PackedScene
@export var base_spawn_interval: float = 2.0
@export var min_spawn_interval: float = 0.25
@export var max_garage_hp: float = 100.0
@export var intermission_duration: float = 3.0

# Enemy count per wave (Waves 1 to 4)
@export var enemies_per_wave: Array[int] = [12, 18, 25, 34]
# Optional: scale enemy HP slightly each wave
@export var enemy_hp_per_wave: Array[float] = [30.0, 40.0, 52.0, 65.0]

const WAVE_UNLOCK_BANNERS := {
	1: "WAVE 1: HOME ROW UNLOCKED (Strum / Snare / Low Note)",
	2: "WAVE 2: TOP ROW UNLOCKED (Chord / Tom Roll / Slap)",
	3: "WAVE 3: BOTTOM ROW UNLOCKED (Palm Mute / Hi-Hat / Walking Line)",
	4: "WAVE 4: NUMBER ROW + FULL BAND UNLOCKED (Shred / Crash / Bass Drop / Shift / Space / Enter)"
}

var garage_hp: float = 100.0
var is_game_over: bool = false

var current_wave: int = 1
var enemies_to_spawn: int = 0
var enemies_alive: int = 0
var wave_in_progress: bool = false

@onready var lane_markers: Array[Node] = $LaneMarkers.get_children()
@onready var enemy_container: Node = $EnemyContainer
@onready var spawn_timer: Timer = $SpawnTimer
@onready var garage_hp_bar: ProgressBar = $HUD/GarageHpBar
@onready var game_over_panel: Control = $HUD/GameOverPanel
@onready var restart_button: Button = $HUD/GameOverPanel/RestartButton

# Optional HUD labels (safe if not added to scene yet)
@onready var wave_label: Label = get_node_or_null("HUD/WaveLabel") as Label
@onready var banner_label: Label = get_node_or_null("HUD/BannerLabel") as Label

func _ready() -> void:
	garage_hp = max_garage_hp
	is_game_over = false
	get_tree().paused = false

	if game_over_panel:
		game_over_panel.visible = false
	if restart_button:
		restart_button.pressed.connect(_on_restart_pressed)

	spawn_timer.one_shot = true
	spawn_timer.timeout.connect(_on_spawn_timer_timeout)
	_update_garage_ui()
	_start_wave(1)

func _process(_delta: float) -> void:
	if is_game_over or not wave_in_progress:
		return
	_sync_spawn_interval()

func _start_wave(wave: int) -> void:
	current_wave = wave
	var idx: int = clampi(wave - 1, 0, enemies_per_wave.size() - 1)
	enemies_to_spawn = enemies_per_wave[idx]
	enemies_alive = 0
	wave_in_progress = true

	# Unlock the matching keyboard row in AttackManager (which also refreshes KeyboardHUD)
	if AttackManager:
		AttackManager.set_wave(current_wave)

	var banner_text: String = WAVE_UNLOCK_BANNERS.get(
		current_wave,
		"WAVE %d: ENCORE!" % current_wave
	)
	wave_started.emit(current_wave, banner_text)
	_update_wave_ui(banner_text)

	# Spawn the first enemy immediately, then schedule the rest
	_spawn_next_wave_enemy()

func _spawn_next_wave_enemy() -> void:
	if is_game_over or not wave_in_progress:
		return
	if enemies_to_spawn <= 0:
		return

	enemies_to_spawn -= 1
	_spawn_enemy()
	_update_wave_ui()

	if enemies_to_spawn > 0:
		spawn_timer.wait_time = _get_scaled_spawn_interval()
		spawn_timer.start()

func _on_spawn_timer_timeout() -> void:
	_spawn_next_wave_enemy()

func _spawn_enemy() -> void:
	if enemy_scene == null or lane_markers.is_empty():
		return

	var lane_count: int = mini(3, lane_markers.size())
	var lane_idx: int = randi() % lane_count
	var marker: Marker2D = lane_markers[lane_idx] as Marker2D
	if marker == null:
		return

	var enemy := enemy_scene.instantiate()
	var wave_idx: int = clampi(current_wave - 1, 0, enemy_hp_per_wave.size() - 1)
	enemy.max_hp = enemy_hp_per_wave[wave_idx]
	enemy.global_position = marker.global_position
	enemy.lane_index = lane_idx

	enemy.enemy_died.connect(_on_enemy_removed)
	enemy.reached_garage.connect(_on_enemy_reached_garage)

	enemies_alive += 1
	enemy_container.add_child(enemy)

func _on_enemy_removed(_enemy: Node) -> void:
	enemies_alive = maxi(0, enemies_alive - 1)
	_update_wave_ui()
	_check_wave_cleared()

func _on_enemy_reached_garage(damage: float) -> void:
	if is_game_over:
		return
	enemies_alive = maxi(0, enemies_alive - 1)
	garage_hp = maxf(0.0, garage_hp - damage)
	_update_garage_ui()
	_update_wave_ui()

	if garage_hp <= 0.0:
		_trigger_game_over()
		return

	_check_wave_cleared()

func _check_wave_cleared() -> void:
	if is_game_over or not wave_in_progress:
		return
	if enemies_to_spawn > 0 or enemies_alive > 0:
		return

	wave_in_progress = false
	spawn_timer.stop()
	wave_cleared.emit(current_wave)

	if current_wave >= enemies_per_wave.size():
		all_waves_cleared.emit()
		_update_wave_ui("SETLIST COMPLETE! ALL 4 WAVES CLEARED!")
		# Optional: trigger victory screen here, or keep looping encore waves
		return

	_update_wave_ui("WAVE %d CLEARED! Next row unlocking..." % current_wave)
	await get_tree().create_timer(intermission_duration).timeout
	if not is_game_over:
		_start_wave(current_wave + 1)

func _get_scaled_spawn_interval() -> float:
	var spawn_mult: float = 1.0
	if VolumeManager:
		spawn_mult = maxf(0.1, VolumeManager.get_enemy_spawn_multiplier())
	return clampf(base_spawn_interval / spawn_mult, min_spawn_interval, base_spawn_interval * 2.0)

func _sync_spawn_interval() -> void:
	if spawn_timer.is_stopped():
		return
	var target_wait: float = _get_scaled_spawn_interval()
	if absf(spawn_timer.wait_time - target_wait) > 0.04:
		var ratio: float = clampf(spawn_timer.time_left / spawn_timer.wait_time, 0.0, 1.0)
		spawn_timer.wait_time = target_wait
		spawn_timer.start(maxf(0.05, target_wait * ratio))

func _update_wave_ui(banner_override: String = "") -> void:
	if wave_label:
		var remaining: int = enemies_to_spawn + enemies_alive
		wave_label.text = "WAVE %d / %d  |  ENEMIES LEFT: %d" % [
			current_wave,
			enemies_per_wave.size(),
			remaining
		]
	if banner_label and banner_override != "":
		banner_label.text = banner_override
		banner_label.modulate = Color.GOLD
		var tween := create_tween()
		tween.tween_interval(2.2)
		tween.tween_property(banner_label, "modulate", Color(1, 1, 1, 0.75), 0.4)

func _update_garage_ui() -> void:
	if garage_hp_bar:
		garage_hp_bar.max_value = max_garage_hp
		garage_hp_bar.value = garage_hp

func _trigger_game_over() -> void:
	is_game_over = true
	wave_in_progress = false
	spawn_timer.stop()

	if game_over_panel:
		game_over_panel.visible = true
		game_over_panel.move_to_front()

	get_tree().paused = true

func _on_restart_pressed() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
