extends Control

@export var shake_target_path: NodePath

@onready var knob_visual: Control = $KnobVisual
@onready var volume_label: Label = $VolumeLabel
@onready var heat_bar: ProgressBar = $HeatBar
@onready var shake_target: Node = get_node_or_null(shake_target_path)

var _base_pos: Vector2
var _target_base_pos: Vector2

func _ready() -> void:
	_base_pos = position
	if shake_target is Camera2D:
		_target_base_pos = (shake_target as Camera2D).offset
	elif shake_target is Node2D:
		_target_base_pos = (shake_target as Node2D).position
	elif shake_target is Control:
		_target_base_pos = (shake_target as Control).position

	VolumeManager.volume_changed.connect(_on_volume_changed)
	VolumeManager.heat_changed.connect(_on_heat_changed)
	VolumeManager.amp_blown_out.connect(_on_amp_blown_out)
	VolumeManager.amp_recovered.connect(_on_amp_recovered)
	_on_volume_changed(VolumeManager.volume, VolumeManager.get_overload_ratio())

func _process(_delta: float) -> void:
	var shake_px: float = VolumeManager.get_screen_shake_strength()
	var is_overloaded: bool = VolumeManager.volume > 11.0 and not VolumeManager.is_blown_out

	if is_overloaded:
		var hud_shake: float = (VolumeManager.volume - 11.0) * 0.9
		position = _base_pos + Vector2(randf_range(-hud_shake, hud_shake), randf_range(-hud_shake, hud_shake))
		rotation_degrees = randf_range(-hud_shake * 0.45, hud_shake * 0.45)
		volume_label.modulate = Color.RED.lerp(Color.YELLOW, 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.025))
	else:
		position = _base_pos
		rotation_degrees = 0.0

	if shake_target:
		var jitter := Vector2.ZERO
		if shake_px > 0.05:
			jitter = Vector2(randf_range(-shake_px, shake_px), randf_range(-shake_px, shake_px))
		if shake_target is Camera2D:
			(shake_target as Camera2D).offset = _target_base_pos + jitter
		elif shake_target is Node2D:
			(shake_target as Node2D).position = _target_base_pos + jitter
		elif shake_target is Control:
			(shake_target as Control).position = _target_base_pos + jitter

func _on_volume_changed(new_vol: float, _overload_ratio: float) -> void:
	var t: float = clampf((new_vol - 1.0) / 10.0, 0.0, 1.5)
	knob_visual.rotation_degrees = lerpf(-135.0, 135.0, clampf(t, 0.0, 1.0))

	if VolumeManager.is_blown_out:
		volume_label.text = "AMP BLOWN!"
		volume_label.modulate = Color.GRAY
	elif new_vol > 11.0:
		volume_label.text = "VOL: %d (OVERLOAD!)" % int(round(new_vol))
	else:
		volume_label.text = "VOL: %d" % int(round(new_vol))
		volume_label.modulate = Color.WHITE

func _on_heat_changed(new_heat: float) -> void:
	heat_bar.value = new_heat

func _on_amp_blown_out(_duration: float) -> void:
	knob_visual.modulate = Color(0.4, 0.4, 0.4)

func _on_amp_recovered() -> void:
	knob_visual.modulate = Color.WHITE
