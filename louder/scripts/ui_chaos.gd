extends Control

@export var tilt_bars: Array[Control] = []
@export var vibrate_labels: Array[Control] = []
@export var crack_container_path: NodePath

@export var max_tilt_degrees: float = 9.0
@export var max_text_jitter_px: float = 4.5
@export var max_cracks: int = 12

var _rest_positions: Dictionary = {}
var _rest_rotations: Dictionary = {}
var _cracks: Array[Line2D] = []
var _crack_container: Control = null

func _ready() -> void:
	# Auto-include $HUD/GarageHpBar if present and not already in tilt_bars
	var default_hp_bar := get_node_or_null("../GarageHpBar") as Control
	if default_hp_bar == null:
		default_hp_bar = get_node_or_null("GarageHpBar") as Control
	if default_hp_bar != null and not tilt_bars.has(default_hp_bar):
		tilt_bars.append(default_hp_bar)

	# Auto-collect common HUD labels if vibrate_labels is left empty
	if vibrate_labels.is_empty():
		for path in ["../WaveLabel", "../BannerLabel", "../ComboLabel", "../SmashLabel", "WaveLabel", "BannerLabel", "ComboLabel", "SmashLabel"]:
			var lbl := get_node_or_null(path) as Control
			if lbl != null and not vibrate_labels.has(lbl):
				vibrate_labels.append(lbl)

	for ctrl in tilt_bars:
		if is_instance_valid(ctrl):
			ctrl.pivot_offset = ctrl.size * 0.5
			_rest_positions[ctrl] = ctrl.position
			_rest_rotations[ctrl] = ctrl.rotation_degrees

	for ctrl in vibrate_labels:
		if is_instance_valid(ctrl):
			ctrl.pivot_offset = ctrl.size * 0.5
			_rest_positions[ctrl] = ctrl.position
			_rest_rotations[ctrl] = ctrl.rotation_degrees

	_setup_crack_container()

	if VolumeManager:
		VolumeManager.amp_blown_out.connect(_on_amp_blown_out)
		VolumeManager.amp_recovered.connect(_on_amp_recovered)

func _setup_crack_container() -> void:
	if not crack_container_path.is_empty():
		_crack_container = get_node_or_null(crack_container_path) as Control

	if _crack_container == null:
		_crack_container = Control.new()
		_crack_container.name = "ScreenCracks"
		_crack_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crack_container.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(_crack_container)

func _process(_delta: float) -> void:
	if VolumeManager == null:
		return

	var vol: float = VolumeManager.volume
	var overload: float = VolumeManager.get_overload_ratio()
	var blown: bool = VolumeManager.is_blown_out

	# Chaos ramps up from Vol 8+ and hits peak past Vol 11
	var chaos_t: float = 0.0
	if blown:
		chaos_t = 0.85
	elif vol > 11.0:
		chaos_t = clampf(0.45 + overload * 0.55, 0.45, 1.0)
	elif vol > 8.0:
		chaos_t = clampf(((vol - 8.0) / 3.0) * 0.45, 0.0, 0.45)

	_update_tilting_bars(chaos_t, overload)
	_update_vibrating_labels(chaos_t, overload)
	_update_screen_cracks(vol, overload, blown)

func _update_tilting_bars(chaos_t: float, overload: float) -> void:
	var t_sec: float = Time.get_ticks_msec() * 0.006
	for ctrl in tilt_bars:
		if not is_instance_valid(ctrl):
			continue
		ctrl.pivot_offset = ctrl.size * 0.5
		var base_rot: float = _rest_rotations.get(ctrl, 0.0)
		var base_pos: Vector2 = _rest_positions.get(ctrl, ctrl.position)

		if chaos_t <= 0.01:
			ctrl.rotation_degrees = lerpf(ctrl.rotation_degrees, base_rot, 0.25)
			ctrl.position = ctrl.position.lerp(base_pos, 0.25)
			continue

		var wave_tilt: float = sin(t_sec) * max_tilt_degrees * chaos_t
		var jitter_rot: float = randf_range(-3.5, 3.5) * overload
		ctrl.rotation_degrees = base_rot + wave_tilt + jitter_rot

		var jitter_pos := Vector2(
			randf_range(-2.5, 2.5) * overload,
			randf_range(-2.5, 2.5) * overload
		)
		ctrl.position = base_pos + jitter_pos

func _update_vibrating_labels(chaos_t: float, overload: float) -> void:
	for ctrl in vibrate_labels:
		if not is_instance_valid(ctrl):
			continue
		ctrl.pivot_offset = ctrl.size * 0.5
		var base_pos: Vector2 = _rest_positions.get(ctrl, ctrl.position)
		var base_rot: float = _rest_rotations.get(ctrl, 0.0)

		if chaos_t <= 0.05:
			ctrl.position = ctrl.position.lerp(base_pos, 0.25)
			ctrl.rotation_degrees = lerpf(ctrl.rotation_degrees, base_rot, 0.25)
			continue

		var amp: float = max_text_jitter_px * chaos_t
		ctrl.position = base_pos + Vector2(
			randf_range(-amp, amp),
			randf_range(-amp * 0.7, amp * 0.7)
		)
		ctrl.rotation_degrees = base_rot + randf_range(-2.0, 2.0) * overload

func _update_screen_cracks(vol: float, overload: float, blown: bool) -> void:
	if _crack_container == null:
		return

	var target_count: int = 0
	if blown:
		target_count = max_cracks
	elif vol > 11.0:
		target_count = clampi(1 + int(ceil(overload * float(max_cracks - 1))), 1, max_cracks)

	while _cracks.size() < target_count:
		_spawn_crack_line()

	while _cracks.size() > target_count:
		var old_line: Line2D = _cracks.pop_back()
		if is_instance_valid(old_line):
			old_line.queue_free()

	for line in _cracks:
		if is_instance_valid(line):
			line.modulate.a = clampf(0.45 + overload * 0.55, 0.45, 1.0)

func _spawn_crack_line() -> void:
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 10.0 or vp_size.y <= 10.0:
		vp_size = Vector2(1280.0, 720.0)

	var line := Line2D.new()
	line.width = randf_range(2.0, 4.5)
	line.default_color = Color(0.95, 0.98, 1.0, 0.85)
	line.antialiased = true

	# Start near an edge or corner and zig-zag inward
	var start := Vector2(
		randf_range(0.0, vp_size.x) if randf() > 0.5 else (0.0 if randf() > 0.5 else vp_size.x),
		randf_range(0.0, vp_size.y) if randf() > 0.5 else (0.0 if randf() > 0.5 else vp_size.y)
	)
	var to_center: Vector2 = (vp_size * 0.5 - start).normalized()
	var perp := Vector2(-to_center.y, to_center.x)

	var cursor: Vector2 = start
	line.add_point(cursor)

	var segments: int = randi_range(4, 7)
	var step_len: float = randf_range(38.0, 75.0)
	for i in range(segments):
		cursor += to_center * step_len + perp * randf_range(-26.0, 26.0)
		line.add_point(cursor)

	_crack_container.add_child(line)
	_cracks.append(line)

func _on_amp_blown_out(_duration: float) -> void:
	while _cracks.size() < max_cracks:
		_spawn_crack_line()

func _on_amp_recovered() -> void:
	for line in _cracks:
		if is_instance_valid(line):
			line.queue_free()
	_cracks.clear()
