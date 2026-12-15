class_name FlightFx
extends Node
## Cảm giác tốc độ khi bay: FOV và camera bị bỏ lại theo vận tốc thật, vạch tốc độ ở rìa màn hình,
## vệt điện khi tăng tốc, vòng sóng khí + chớp sáng mỗi cú lướt, cột gió lúc cất cánh, bụi khi đáp nhanh.
## Phần tính toán nằm ở FlightFeel (có test). Node này chỉ lấy vận tốc, đặt biến lên CameraRig và dựng hiệu ứng.
## _process chỉ chạy khi đang bay hoặc đang tắt dần.

signal speed_changed(intensity: float)
## Đáp xuống ngay sau khi bay nhanh: nối tới Animator.on_landed để nhún gối sâu hơn (squash lấy max nên không cộng dồn).
signal hard_landing(fall_speed: float)

# ---------------------------------------------------------------- hằng số chỉnh nhanh
const SPEED_LINES_ENABLED := true
const SPEED_LINES_COLOR := Color(0.82, 0.95, 1.0)
const SPEED_LINES_ALPHA := 0.55
const SPEED_LINES_MIN_INTENSITY := 0.01
const SPEED_LINES_SHADER := """shader_type canvas_item;
render_mode blend_add;
uniform float intensity = 0.0;
uniform float aspect = 1.78;
uniform float alpha_scale = 0.55;
uniform vec4 line_color : source_color = vec4(0.82, 0.95, 1.0, 1.0);
float hash11(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}
void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(aspect, 1.0);
	float r = length(p);
	float turn = atan(p.y, p.x) / TAU + 0.5;
	float cell = turn * 96.0;
	float id = floor(cell);
	float h = hash11(id + floor(TIME * 12.0 + hash11(id + 3.0) * 7.0) * 31.0);
	float present = step(1.0 - (0.2 + 0.5 * intensity), h);
	float across = 1.0 - abs(fract(cell) - 0.5) * 2.0;
	float body = smoothstep(0.35, 0.9, across);
	float inner = mix(0.62, 0.36, intensity) + hash11(id + 11.0) * 0.12;
	float reach = smoothstep(inner, inner + 0.3, r);
	COLOR = vec4(line_color.rgb, present * body * reach * intensity * alpha_scale);
}
"""

const TRAIL_ENABLED := true
const TRAIL_COLOR := Color(0.25, 1.0, 0.85, 0.9)  # xanh ngọc; đổi sang vàng nếu muốn: Color(1.0, 0.85, 0.3, 0.9)
## Spam Q (vạch nhiệt FlightController.heat_changed): vệt chuyển dần sang cam.
const TRAIL_HEAT_COLOR := Color(1.0, 0.5, 0.1, 0.9)
const TRAIL_COUNT := 2
const TRAIL_RADIUS := 0.55
const TRAIL_HEIGHT := 0.9
const TRAIL_SPIN := 16.0  # rad/s
const TRAIL_JITTER := 0.7  # rad, độ giật ngoằn ngoèo
const TRAIL_JITTER_HZ := 21.0
const TRAIL_WIDTH := 0.1
const TRAIL_LIFETIME := 0.3
## Tăng tốc = mức 3 của Player.flight_speed_changed.
const BOOST_LEVEL := 3

const RUMBLE_BOOST := 0.35
const RUMBLE_RATE := 6.0

const DASH_RING_COLOR := Color(0.7, 0.95, 1.0, 0.8)
const DASH_RING_RADII := Vector2(0.55, 0.62)  # (trong, ngoài)
const DASH_RING_SCALE := Vector2(0.4, 2.6)  # (lúc đầu, lúc cuối)
const DASH_RING_TIME := 0.35
const DASH_FLASH_COLOR := Color(0.85, 0.95, 1.0)
const DASH_FLASH_ALPHA := 0.22
const DASH_FLASH_TIME := 0.18

const TAKEOFF_COUNT := 16
const TAKEOFF_LIFETIME := 0.45
const TAKEOFF_RADIUS := 0.55
const TAKEOFF_COLOR := Color(0.65, 0.92, 1.0, 0.45)

const CIRCLE_SHADER := preload("res://shaders/spell_circle.gdshader")
const SPRING_ARTS := [
	preload("res://assets/spell/ring_ground.png"),
	preload("res://assets/spell/ring_outer.png"),
	preload("res://assets/spell/ring_mid.png"),
	preload("res://assets/spell/ring_core.png"),
]
const WIND_MAIN := Color(0.45, 0.85, 1.0)
const WIND_ACCENT := Color(0.92, 0.99, 1.0)
const SPRING_RADII: Array[float] = [1.45, 1.12, 0.84, 0.58]
const SPRING_HEIGHTS: Array[float] = [0.16, 0.72, 1.38, 2.10]
const SPRING_SPINS_DEG: Array[float] = [210.0, -270.0, 330.0, -390.0]
const SPRING_DURATION := 0.52
const SPRING_INTENSITY := 1.05
const DASH_PAD_COUNT := 3
const DASH_PAD_DELAY := 0.04
const DASH_PAD_DURATION := 0.38
const DASH_PAD_RADII: Array[float] = [1.18, 0.88, 0.62]
const DASH_PAD_OFFSETS: Array[float] = [-1.45, -0.78, -0.18]
const DASH_PAD_INTENSITY := 0.95

const LAND_DUST_COUNT := 22
const LAND_DUST_LIFETIME := 0.65
const LAND_DUST_COLOR := Color(0.7, 0.72, 0.78, 0.5)
## Tốc độ (m/s) coi là bay nhanh, và trong bao lâu (giây) sau đó đáp xuống còn tính là "đáp sau bay nhanh".
const FAST_LAND_SPEED := 12.0
const FAST_LAND_WINDOW := 1.5
const FAST_LAND_BOOST := 1.6

const SETTLE := 0.01

@export var player: CharacterBody3D
@export var camera_rig: CameraRig
@export var flight: FlightController

var _flying: bool = false
var _level: int = 0
var _fov: float = 0.0
var _lag: float = 0.0
var _kick: float = 0.0
var _intensity: float = 0.0
var _reported: float = 0.0
var _rumble: float = 0.0
var _roll: float = 0.0
var _clock: float = 0.0
var _time_left: float = 99.0
var _heat: float = 0.0
var _last_fast_msec: int = -1000000
var _trailing: bool = false
var _trails: Array[RibbonTrail] = []
var _anchors: Array[Node3D] = []
var _lines_rect: ColorRect
var _lines_material: ShaderMaterial
var _flash: ColorRect
var _flash_tween: Tween
var _takeoff: GPUParticles3D
var _land_dust: GPUParticles3D
var _rings: Array[Dictionary] = []


func _ready() -> void:
	set_process(false)
	if player == null or camera_rig == null:
		push_warning("FlightFx: chưa gán player hoặc camera_rig.")
		return
	_build_overlay()
	_build_trails()
	_takeoff = _build_burst(_takeoff_material(), _takeoff_mesh(), TAKEOFF_COUNT, TAKEOFF_LIFETIME)
	_land_dust = _build_burst(_land_dust_material(), _land_dust_mesh(), LAND_DUST_COUNT, LAND_DUST_LIFETIME)
	player.connect(&"flight_changed", _on_flight_changed)
	player.connect(&"flight_speed_changed", _on_flight_speed_changed)
	player.connect(&"landed", _on_landed)
	if flight:
		flight.dashed.connect(on_dashed)
		flight.time_changed.connect(_on_time_changed)
		flight.heat_changed.connect(_on_heat_changed)
	else:
		push_warning("FlightFx: chưa gán flight, bỏ qua hiệu ứng lướt và chập chờn.")


# ---------------------------------------------------------------- dựng hiệu ứng
func _unshaded_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = color
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 0  # dưới HUD (layer 1), trên cảnh 3D, cùng tầng với vignette
	_lines_rect = ColorRect.new()
	_lines_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lines_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines_rect.visible = false
	if SPEED_LINES_ENABLED:
		var shader := Shader.new()
		shader.code = SPEED_LINES_SHADER
		_lines_material = ShaderMaterial.new()
		_lines_material.shader = shader
		_lines_material.set_shader_parameter("line_color", SPEED_LINES_COLOR)
		_lines_material.set_shader_parameter("alpha_scale", SPEED_LINES_ALPHA)
		_lines_rect.material = _lines_material
	layer.add_child(_lines_rect)
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(DASH_FLASH_COLOR, 0.0)
	layer.add_child(_flash)
	add_child(layer)


func _build_trails() -> void:
	if not TRAIL_ENABLED:
		return
	for i in TRAIL_COUNT:
		var anchor := Node3D.new()
		anchor.top_level = true
		add_child(anchor)
		var ribbon := RibbonTrail.new()
		ribbon.target = anchor
		ribbon.color = TRAIL_COLOR
		ribbon.max_width = TRAIL_WIDTH
		ribbon.lifetime = TRAIL_LIFETIME
		add_child(ribbon)
		_anchors.append(anchor)
		_trails.append(ribbon)


func _takeoff_material() -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = TAKEOFF_RADIUS
	pm.emission_ring_inner_radius = TAKEOFF_RADIUS * 0.4
	pm.emission_ring_height = 0.1
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = 5.0
	pm.initial_velocity_max = 10.0
	pm.gravity = Vector3.ZERO
	pm.damping_min = 3.0
	pm.damping_max = 6.0
	pm.particle_flag_align_y = true
	return pm


func _takeoff_mesh() -> Mesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.03, 0.55, 0.03)
	mesh.material = _unshaded_material(TAKEOFF_COLOR)
	return mesh


func _land_dust_material() -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 0.8
	pm.emission_ring_inner_radius = 0.2
	pm.emission_ring_height = 0.1
	pm.direction = Vector3.UP
	pm.spread = 80.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 4.0
	pm.gravity = Vector3(0.0, -1.5, 0.0)
	pm.damping_min = 1.0
	pm.damping_max = 2.0
	return pm


func _land_dust_mesh() -> Mesh:
	var mesh := SphereMesh.new()
	mesh.radius = 0.14
	mesh.height = 0.28
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = _unshaded_material(LAND_DUST_COLOR)
	return mesh


func _build_burst(pm: ParticleProcessMaterial, mesh: Mesh, amount: int, lifetime: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.top_level = true
	p.local_coords = false
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = lifetime
	p.explosiveness = 1.0
	p.process_material = pm
	p.draw_pass_1 = mesh
	add_child(p)
	return p


func _fire(burst: GPUParticles3D, at: Vector3) -> void:
	burst.global_position = at + Vector3.UP * 0.1
	burst.restart()
	burst.emitting = true


# ---------------------------------------------------------------- signal
func _on_flight_changed(flying: bool) -> void:
	_flying = flying
	if flying:
		_time_left = 99.0
		set_process(true)
		_fire(_takeoff, player.global_position)
		_spawn_takeoff_spring(player.global_position)


func _on_flight_speed_changed(level: int) -> void:
	_level = level
	_set_trailing(level == BOOST_LEVEL)


func _on_time_changed(left: float, _total: float) -> void:
	_time_left = left


func _on_heat_changed(stacks: float) -> void:
	_heat = stacks


func _on_landed(fall_speed: float) -> void:
	if Time.get_ticks_msec() - _last_fast_msec > int(FAST_LAND_WINDOW * 1000.0):
		return
	_fire(_land_dust, player.global_position)
	hard_landing.emit(fall_speed * FAST_LAND_BOOST)


## Nối với `dashed` của FlightController (không dùng `rolled` giả): giật camera lùi, chớp sáng, vòng sóng khí.
func on_dashed() -> void:
	_kick = FlightFeel.DASH_KICK
	_flash_screen()
	var origin := player.global_position + Vector3.UP * TRAIL_HEIGHT
	# Vận tốc lướt được đặt sau khi signal phát: chờ một khung vật lý rồi mới đọc hướng.
	await get_tree().physics_frame
	if is_instance_valid(player):
		_spawn_ring(origin, player.velocity)


# ---------------------------------------------------------------- mỗi khung
func _process(delta: float) -> void:
	_clock += delta
	_update_rings(delta)
	var speed := player.velocity.length() if _flying else 0.0
	if speed >= FAST_LAND_SPEED:
		_last_fast_msec = Time.get_ticks_msec()
	_fov = FlightFeel.follow(_fov, FlightFeel.fov_for_speed(speed),
		FlightFeel.FOV_RATE_UP, FlightFeel.FOV_RATE_DOWN, delta)
	_lag = FlightFeel.follow(_lag, FlightFeel.lag_for_speed(speed),
		FlightFeel.LAG_RATE_UP, FlightFeel.LAG_RATE_DOWN, delta)
	_kick = FlightFeel.decay_kick(_kick, delta)
	_intensity = FlightFeel.follow(_intensity, FlightFeel.intensity_for_speed(speed),
		FlightFeel.INTENSITY_RATE_UP, FlightFeel.INTENSITY_RATE_DOWN, delta)
	var rumble_target := RUMBLE_BOOST if _flying and _level == BOOST_LEVEL else 0.0
	_rumble = lerpf(_rumble, rumble_target, 1.0 - exp(-RUMBLE_RATE * delta))
	var roll_target := 0.0
	if _flying:
		# Đo theo camera, không theo Body: Body tự xoay theo hướng bay nên vận tốc ngang so với Body luôn ~0.
		var local := camera_rig.global_basis.inverse() * player.velocity
		roll_target = FlightFeel.roll_for(local.x, FlightPose.SIDE_FULL_SPEED)
	_roll = FlightFeel.follow(_roll, roll_target, FlightFeel.ROLL_RATE_UP, FlightFeel.ROLL_RATE_DOWN, delta)
	if not _flying and _is_settled() and _rings.is_empty():
		_settle()
		return
	_apply_to_camera()
	_update_lines()
	_update_trails()
	if absf(_intensity - _reported) >= SETTLE:
		_reported = _intensity
		speed_changed.emit(_intensity)


func _is_settled() -> bool:
	return _fov < SETTLE and _lag < SETTLE and _kick < SETTLE and _intensity < SETTLE and _rumble < SETTLE \
		and absf(_roll) < FlightFeel.ROLL_SETTLE


func _apply_to_camera() -> void:
	camera_rig.fov_speed = _fov
	camera_rig.back_offset = FlightFeel.camera_back(_lag, _kick)
	camera_rig.rumble = _rumble
	camera_rig.fly_roll_deg = _roll


## Về đúng trạng thái nghỉ rồi ngủ: trả camera về 0 và báo cường độ 0 một lần cuối.
func _settle() -> void:
	_fov = 0.0
	_lag = 0.0
	_kick = 0.0
	_intensity = 0.0
	_rumble = 0.0
	_roll = 0.0
	_apply_to_camera()
	_update_lines()
	if _reported != 0.0:
		_reported = 0.0
		speed_changed.emit(0.0)
	set_process(false)


func _update_lines() -> void:
	_lines_rect.visible = _intensity > SPEED_LINES_MIN_INTENSITY
	if _lines_material == null or not _lines_rect.visible:
		return
	var size := get_viewport().get_visible_rect().size
	_lines_material.set_shader_parameter("intensity", _intensity)
	_lines_material.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))


# ---------------------------------------------------------------- vệt điện
func _set_trailing(on: bool) -> void:
	if on == _trailing or _trails.is_empty():
		return
	_trailing = on
	if on:
		_update_trails()  # đặt mốc đầu ngay để vệt không kéo từ gốc tọa độ
		for ribbon in _trails:
			ribbon.start()
	else:
		for ribbon in _trails:
			ribbon.stop()


func _update_trails() -> void:
	if not _trailing:
		return
	var forward := player.velocity
	if forward.length_squared() < 0.25:
		forward = -camera_rig.global_basis.z
	var centre := player.global_position + Vector3.UP * TRAIL_HEIGHT
	var alpha := FlightFeel.flicker_alpha(_time_left, _clock)
	for i in _trails.size():
		var angle := _clock * TRAIL_SPIN + TAU * i / _trails.size() \
			+ sin(_clock * TRAIL_JITTER_HZ + i) * TRAIL_JITTER
		_anchors[i].global_position = centre + FlightFeel.spiral_offset(angle, forward, TRAIL_RADIUS)
		var base := TRAIL_COLOR.lerp(TRAIL_HEAT_COLOR, FlightFeel.heat_blend(_heat))
		_trails[i].color = Color(base, base.a * alpha)


# ---------------------------------------------------------------- lướt
func _flash_screen() -> void:
	if _flash == null:
		return
	if _flash_tween:
		_flash_tween.kill()
	_flash.color.a = DASH_FLASH_ALPHA
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash, "color:a", 0.0, DASH_FLASH_TIME)


## Đệm bật vòng phép vuông góc với hướng lướt: 3 vòng cổ ngữ bung nối tiếp như đệm bật.
func _spawn_ring(origin: Vector3, direction: Vector3) -> void:
	var dir := direction.normalized()
	if dir.length_squared() < 0.5:
		return
	var q := Quaternion(Vector3.RIGHT, PI) if dir.dot(Vector3.UP) < -0.999 else Quaternion(Vector3.UP, dir)
	var basis := Basis(q)
	var main_c := WIND_MAIN.lerp(TRAIL_HEAT_COLOR, FlightFeel.heat_blend(_heat))
	for i in DASH_PAD_COUNT:
		var art := SPRING_ARTS[(i + 1) % SPRING_ARTS.size()] as Texture2D
		var entry := _make_magic_ring(art, main_c, WIND_ACCENT, DASH_PAD_INTENSITY)
		var node := entry["node"] as MeshInstance3D
		var pos := origin + dir * DASH_PAD_OFFSETS[i]
		entry["basis"] = basis
		entry["start_pos"] = pos
		entry["end_pos"] = pos - dir * 0.35
		entry["start_scale"] = DASH_PAD_RADII[i] * 0.45
		entry["end_scale"] = DASH_PAD_RADII[i] * 1.3
		entry["spin"] = (240.0 + 70.0 * i) * (1.0 if i % 2 == 0 else -1.0)
		entry["delay"] = float(i) * DASH_PAD_DELAY
		entry["duration"] = DASH_PAD_DURATION
		entry["peak_intensity"] = DASH_PAD_INTENSITY
		node.global_transform = Transform3D(basis.scaled(Vector3.ONE * 0.01), pos)
		node.visible = false
		_rings.append(entry)
	set_process(true)


## Lò xo vòng phép dưới chân khi bấm đôi Space: 4 vòng cổ ngữ xếp tầng giãn dọc theo trục Y.
func _spawn_takeoff_spring(origin: Vector3) -> void:
	var base := origin + Vector3.UP * 0.08
	for i in SPRING_RADII.size():
		var art := SPRING_ARTS[i] as Texture2D
		var entry := _make_magic_ring(art, WIND_MAIN, WIND_ACCENT, SPRING_INTENSITY)
		var node := entry["node"] as MeshInstance3D
		entry["basis"] = Basis.IDENTITY
		entry["start_pos"] = base + Vector3.UP * (0.04 * float(i))
		entry["end_pos"] = base + Vector3.UP * SPRING_HEIGHTS[i]
		entry["start_scale"] = SPRING_RADII[i] * 0.7
		entry["end_scale"] = SPRING_RADII[i] * 1.15
		entry["spin"] = SPRING_SPINS_DEG[i]
		entry["delay"] = float(i) * 0.025
		entry["duration"] = SPRING_DURATION
		entry["peak_intensity"] = SPRING_INTENSITY
		node.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.01), base)
		node.visible = false
		_rings.append(entry)
	set_process(true)


func _make_magic_ring(art: Texture2D, main_c: Color, accent_c: Color, intensity: float) -> Dictionary:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	quad.orientation = PlaneMesh.FACE_Y
	var mat := ShaderMaterial.new()
	mat.shader = CIRCLE_SHADER
	mat.set_shader_parameter("art", art)
	mat.set_shader_parameter("tint", main_c)
	mat.set_shader_parameter("accent", accent_c)
	mat.set_shader_parameter("intensity", intensity)
	mat.set_shader_parameter("glow_near", 0.14)
	mat.set_shader_parameter("glow_far", 0.04)
	mat.set_shader_parameter("edge_hot", 0.25)
	mat.set_shader_parameter("reveal", 1.0)
	mat.set_shader_parameter("dissolve", 0.0)
	mat.set_shader_parameter("sweep_strength", 0.45)
	mat.set_shader_parameter("scan_strength", 0.0)
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.material_override = mat
	node.top_level = true
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return {
		"node": node,
		"mat": mat,
		"age": 0.0,
		"angle": randf_range(0.0, TAU),
	}


func _update_rings(delta: float) -> void:
	for i in range(_rings.size() - 1, -1, -1):
		var r: Dictionary = _rings[i]
		r["age"] = float(r["age"]) + delta
		var age := float(r["age"]) - float(r["delay"])
		var node := r["node"] as MeshInstance3D
		if age < 0.0:
			continue
		var dur := float(r["duration"])
		if age >= dur:
			if is_instance_valid(node):
				node.queue_free()
			_rings.remove_at(i)
			continue
		var t := clampf(age / dur, 0.0, 1.0)
		var ease_t := 1.0 - pow(1.0 - t, 3.0)
		var pos := (r["start_pos"] as Vector3).lerp(r["end_pos"] as Vector3, ease_t)
		var scl := lerpf(float(r["start_scale"]), float(r["end_scale"]), ease_t)
		var angle := float(r["angle"]) + deg_to_rad(float(r["spin"])) * age
		var basis := (r["basis"] as Basis) * Basis(Vector3.UP, angle)
		node.visible = true
		node.global_transform = Transform3D(basis.scaled(Vector3.ONE * maxf(scl, 0.01)), pos)
		var mat := r["mat"] as ShaderMaterial
		var reveal := clampf(t / 0.18, 0.0, 1.0)
		var dissolve := clampf((t - 0.45) / 0.55, 0.0, 1.0)
		mat.set_shader_parameter("reveal", reveal)
		mat.set_shader_parameter("dissolve", dissolve)
		mat.set_shader_parameter("intensity", float(r["peak_intensity"]) * (1.0 - 0.5 * t))
