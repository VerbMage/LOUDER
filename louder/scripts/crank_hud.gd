extends Control

@onready var knob_visual: Control = $KnobVisual
@onready var volume_label: Label = $VolumeLabel
@onready var heat_bar: ProgressBar = $HeatBar

var _base_pos: Vector2

func _ready() -> void:
	_base_pos = position
	VolumeManager.volume_changed.connect(_on_volume_changed)
	VolumeManager.heat_changed.connect(_on_heat_changed)
	VolumeManager.amp_blown_out.connect(_on_amp_blown_out)
	VolumeManager.amp_recovered.connect(_on_amp_recovered)
	_on_volume_changed(VolumeManager.volume, 0.0)

func _process(_delta: float) -> void:
	if VolumeManager.volume > 11.0 and not VolumeManager.is_blown_out:
		var shake: float = (VolumeManager.volume - 11.0) * 0.8
		position = _base_pos + Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
		rotation_degrees = randf_range(-shake * 0.4, shake * 0.4)
	else:
		position = _base_pos
		rotation_degrees = 0.0

func _on_volume_changed(new_vol: float, overload_ratio: float) -> void:
	var t: float = (new_vol - 1.0) / 10.0
	knob_visual.rotation_degrees = lerpf(-135.0, 135.0, t)
	
	if VolumeManager.is_blown_out:
		volume_label.text = "AMP BLOWN!"
		volume_label.modulate = Color.GRAY
	elif new_vol > 11.0:
		volume_label.text = "VOL: %d (OVERLOAD!)" % int(round(new_vol))
		volume_label.modulate = Color.RED.lerp(Color.YELLOW, randf())
	else:
		volume_label.text = "VOL: %d" % int(round(new_vol))
		volume_label.modulate = Color.WHITE

func _on_heat_changed(new_heat: float) -> void:
	heat_bar.value = new_heat

func _on_amp_blown_out(_duration: float) -> void:
	knob_visual.modulate = Color(0.4, 0.4, 0.4)

func _on_amp_recovered() -> void:
	knob_visual.modulate = Color.WHITE
