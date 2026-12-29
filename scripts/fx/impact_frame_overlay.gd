class_name ImpactFrameOverlay
extends CanvasLayer
## Lớp hậu kỳ toàn màn hình cho hiệu ứng Impact Frame (tham chiếu 1.mp4):
## Chớp đen-trắng 2 pha đảo cực + tia tốc độ hướng tâm theo vị trí va chạm 3D,
## chạy bằng thời gian thực (không bị Engine.time_scale làm kẹt), tôn trọng cooldown chống mỏi mắt
## và công tắc "Giảm nháy Impact Frame" trong PauseMenu.

const IMPACT_SHADER := preload("res://shaders/impact_frame.gdshader")
const MIN_COOLDOWN := 0.42
const DEFAULT_DURATION := 0.048
const CHROMA_OUT_TIME := 0.075
const CHROMA_PEAK := 0.011
const REDUCED_VIGNETTE_ALPHA := 0.28

@export var camera_rig: CameraRig

var reduced_flashes: bool = false

var _rect: ColorRect
var _mat: ShaderMaterial
var _active: bool = false
var _elapsed: float = 0.0
var _duration: float = DEFAULT_DURATION
var _invert_flash: bool = true
var _cooldown_left: float = 0.0
var _chroma_left: float = 0.0
var _seed_counter: float = 1.0
var _last_ticks_usec: int = 0
var _fov_token: int = 0
var _ambient_vignette: float = 0.0


func _ready() -> void:
	layer = 0
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"impact_frame_overlay")
	_rect = ColorRect.new()
	_rect.name = "ImpactRect"
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.visible = false
	_mat = ShaderMaterial.new()
	_mat.shader = IMPACT_SHADER
	_mat.set_shader_parameter(&"strength", 0.0)
	_mat.set_shader_parameter(&"invert", 0.0)
	_mat.set_shader_parameter(&"chroma", 0.0)
	_mat.set_shader_parameter(&"impact_uv", Vector2(0.5, 0.5))
	_rect.material = _mat
	add_child(_rect)
	_last_ticks_usec = Time.get_ticks_usec()
	set_process(false)


func set_reduced_flashes(enabled: bool) -> void:
	reduced_flashes = enabled
	if enabled and _active:
		_mat.set_shader_parameter(&"strength", 0.0)


func trigger(world_pos: Vector3, duration: float = DEFAULT_DURATION, invert_flash: bool = true,
		crimson_tint: float = 0.0) -> bool:
	if _cooldown_left > 0.0:
		return false
	_cooldown_left = MIN_COOLDOWN
	_seed_counter = fmod(_seed_counter + 1.37, 97.0) + 1.0
	var uv := _project_uv(world_pos)
	_mat.set_shader_parameter(&"impact_uv", uv)
	_mat.set_shader_parameter(&"seed", _seed_counter)
	_mat.set_shader_parameter(&"tint_mix", clampf(crimson_tint, 0.0, 1.0))

	_active = true
	_elapsed = 0.0
	_duration = clampf(duration, 0.025, 0.11)
	_invert_flash = invert_flash
	_chroma_left = CHROMA_OUT_TIME
	_last_ticks_usec = Time.get_ticks_usec()
	_rect.visible = true
	set_process(true)

	if reduced_flashes:
		_mat.set_shader_parameter(&"strength", 0.0)
		_mat.set_shader_parameter(&"chroma", CHROMA_PEAK * 0.55)
	else:
		_mat.set_shader_parameter(&"strength", 1.0)
		_mat.set_shader_parameter(&"invert", 0.0)
		_mat.set_shader_parameter(&"chroma", CHROMA_PEAK)
		_pulse_camera_fov()
	return true


func set_ambient_vignette(strength: float, color: Color = Color(0.45, 0.02, 0.08)) -> void:
	_ambient_vignette = clampf(strength, 0.0, 1.0)
	if _mat:
		_mat.set_shader_parameter(&"vignette_strength", _ambient_vignette)
		_mat.set_shader_parameter(&"vignette_color", color)
	if _rect:
		_rect.visible = _active or _chroma_left > 0.0 or _ambient_vignette > 0.005


func clear_active() -> void:
	_active = false
	_elapsed = 0.0
	_cooldown_left = 0.0
	_chroma_left = 0.0
	_ambient_vignette = 0.0
	_fov_token += 1
	if _mat:
		_mat.set_shader_parameter(&"strength", 0.0)
		_mat.set_shader_parameter(&"invert", 0.0)
		_mat.set_shader_parameter(&"chroma", 0.0)
		_mat.set_shader_parameter(&"tint_mix", 0.0)
		_mat.set_shader_parameter(&"vignette_strength", 0.0)
	if _rect:
		_rect.visible = false
	if is_instance_valid(camera_rig):
		camera_rig.punch_fov(0.0, 0.08)
	set_process(false)


func is_active() -> bool:
	return _active


func current_strength() -> float:
	return float(_mat.get_shader_parameter(&"strength")) if _mat else 0.0


func current_invert() -> float:
	return float(_mat.get_shader_parameter(&"invert")) if _mat else 0.0


## Tách step theo dt thực để test headless chủ động tiến thời gian không cần đợi timer.
func tick_realtime(real_dt: float) -> void:
	var dt := maxf(real_dt, 0.0)
	_cooldown_left = maxf(_cooldown_left - dt, 0.0)
	if _active:
		_elapsed += dt
		if _elapsed < _duration:
			if not reduced_flashes:
				var phase_t := _elapsed / _duration
				var inv := 1.0 if (_invert_flash and phase_t >= 0.55) else 0.0
				_mat.set_shader_parameter(&"strength", 1.0)
				_mat.set_shader_parameter(&"invert", inv)
		else:
			_active = false
			_mat.set_shader_parameter(&"strength", 0.0)
			_mat.set_shader_parameter(&"invert", 0.0)
	if _chroma_left > 0.0:
		_chroma_left = maxf(_chroma_left - dt, 0.0)
		var c := CHROMA_PEAK * (_chroma_left / CHROMA_OUT_TIME)
		_mat.set_shader_parameter(&"chroma", c)
	if not _active and _chroma_left <= 0.0:
		_mat.set_shader_parameter(&"chroma", 0.0)
		_rect.visible = _ambient_vignette > 0.005
		if _cooldown_left <= 0.0:
			set_process(false)


func _process(delta: float) -> void:
	var now_usec := Time.get_ticks_usec()
	var real_dt := float(now_usec - _last_ticks_usec) / 1_000_000.0
	_last_ticks_usec = now_usec
	if real_dt <= 0.0 or real_dt > 0.25:
		real_dt = delta / maxf(Engine.time_scale, 0.001)
	tick_realtime(real_dt)


func _project_uv(world_pos: Vector3) -> Vector2:
	var cam := camera_rig.camera_node() if is_instance_valid(camera_rig) else (
		get_viewport().get_camera_3d() if get_viewport() else null)
	if cam == null or not is_instance_valid(cam) or not world_pos.is_finite():
		return Vector2(0.5, 0.5)
	if cam.is_position_behind(world_pos):
		return Vector2(0.5, 0.5)
	var vp_size := get_viewport().get_visible_rect().size if get_viewport() else Vector2(1280.0, 720.0)
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return Vector2(0.5, 0.5)
	var screen := cam.unproject_position(world_pos)
	return Vector2(clampf(screen.x / vp_size.x, 0.06, 0.94), clampf(screen.y / vp_size.y, 0.06, 0.94))


func _pulse_camera_fov() -> void:
	if not is_instance_valid(camera_rig):
		return
	_fov_token += 1
	var token := _fov_token
	camera_rig.punch_fov(-4.5, 0.035)
	if is_inside_tree():
		await get_tree().create_timer(0.085, true, false, true).timeout
		if token == _fov_token and is_instance_valid(camera_rig):
			camera_rig.punch_fov(0.0, 0.14)
