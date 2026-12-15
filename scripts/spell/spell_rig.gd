class_name SpellRig
extends Node3D
## Phần hình ảnh của kỹ năng phép: bốn lớp vòng chính (lõi, giữa, ngoài, mặt đất), các vòng vệ tinh,
## tia sáng, hạt và ánh sáng. Chỉ nghe signal của SpellCaster, không điều khiển logic.
##
## Mọi lớp là một mặt phẳng (QuadMesh) có shader cộng sáng, nằm vuông góc trục bắn (-Z của node này)
## ở các độ sâu khác nhau nên có thị sai. Ba tư thế:
##   thi triển : các vòng mọc từ lõi, nở ra có vọt, quay nhanh rồi chậm lại
##   chờ (giữ) : các vòng co lại và chồng sát nhau, quay nhanh dần, sáng dần theo cấp nạp
##   bắn       : các vòng xếp thành đường hầm, bung ra, quay ngược; tia bắn xuyên qua; rồi tan thành hạt

const CIRCLE_SHADER := preload("res://shaders/spell_circle.gdshader")
const BEAM_SHADER := preload("res://shaders/spell_beam.gdshader")
const ART_CORE := preload("res://assets/spell/ring_core.png")
const ART_MID := preload("res://assets/spell/ring_mid.png")
const ART_OUTER := preload("res://assets/spell/ring_outer.png")
const ART_GROUND := preload("res://assets/spell/ring_ground.png")
const ART_SAT = [
	preload("res://assets/spell/ring_sat_0.png"),
	preload("res://assets/spell/ring_sat_1.png"),
	preload("res://assets/spell/ring_sat_2.png"),
	preload("res://assets/spell/ring_sat_3.png"),
]

enum Kind { MAIN, GROUND, SATELLITE }

@export var caster: SpellCaster
## Người chơi (lấy vị trí) và Body (lấy hướng mặt).
@export var character: Node3D
@export var body: Node3D
@export var chest_height: float = 1.3
## Tâm các vòng nằm trước ngực nhân vật bấy nhiêu mét.
@export var forward_offset: float = 0.7
@export var yaw_smoothing: float = 14.0
@export var satellite_count: int = 6
## Độ sáng chung của vòng phép, tia và ánh sáng (1.0 = như bản đầu, nhỏ hơn thì dịu lại).
@export_range(0.2, 1.5, 0.05) var brightness: float = 0.55
## Độ rộng lõi tia so với quầng (nhỏ = lõi trắng nóng mảnh, rõ lớp hơn).
@export_range(0.1, 0.6, 0.02) var beam_core_ratio: float = 0.24
## Sóng xung kích trên mặt đất khi bắn: thời lượng (s) và độ sáng đỉnh.
@export var shockwave_duration: float = 0.7
@export var shockwave_peak: float = 1.6


class Layer:
	extends RefCounted
	var node: MeshInstance3D
	var mat: ShaderMaterial
	var kind: int = 0
	var order: int = 0
	var radius: float = 1.0
	var z: float = 0.0
	var z_compact: float = 0.0
	var z_tunnel: float = 0.0
	var spin: float = 0.0
	var delay: float = 0.0
	var duration: float = 0.4
	var intensity: float = 1.0
	var far: float = 0.0
	var phase_seed: float = 0.0
	var angle: float = 0.0
	var spin_now: float = 0.0
	var scale_now: float = 0.0
	var z_now: float = 0.0
	var intensity_now: float = 0.0
	# vệ tinh
	var orbit_radius: float = 0.0
	var orbit_angle: float = 0.0
	var orbit_speed: float = 0.0
	var tilt: Vector2 = Vector2.ZERO


class Burst:
	extends RefCounted
	var node: MeshInstance3D
	var mat: ShaderMaterial
	var time: float = 99.0
	var duration: float = 0.5
	var start_scale: float = 1.0
	var end_scale: float = 3.0
	var peak: float = 2.0


var _skill: SpellSkill
var _layers: Array[Layer] = []
var _phase: int = SpellCaster.Phase.IDLE
var _active: bool = false
var _t: float = 0.0          # giây từ lúc bắt đầu thi triển
var _pt: float = 0.0         # giây trong pha hiện tại
var _f: float = -1.0         # giây từ lúc tia bắn (âm = chưa bắn)
var _pre: float = 0.0        # tiến độ đoạn dồn lực trước khi bắn
var _charge: float = 0.0
var _charge_target: float = 0.0
var _level: int = 1
var _pulse_t: float = 99.0
var _fizzle: bool = false
var _failed: bool = false    # tan vì gõ hỏng: chớp tối thay vì lóe sáng
var _fz: float = 0.0
var _yaw: float = 0.0
var _pitch: float = 0.0
var _yaw_locked: bool = false
var _beam_length: float = 14.0
var _beam_radius: float = 0.5
var _beam_glow: MeshInstance3D
var _beam_core: MeshInstance3D
var _beam_glow_mat: ShaderMaterial
var _beam_core_mat: ShaderMaterial
var _light: OmniLight3D
var _flash: float = 0.0
var _ring_front: Burst
var _ring_ground: Burst
var _p_embers: GPUParticles3D
var _p_intake: GPUParticles3D
var _p_burst: GPUParticles3D
var _p_sparks: GPUParticles3D
var _p_shards: GPUParticles3D
var _fade_start: float = 0.4
var _air: bool = false       # lượt này bắt đầu lúc đang bay: bỏ vòng lớn + vệ tinh (AirCastRig thay thế)


func _ready() -> void:
	top_level = true
	visible = false
	_build_layers()
	_build_beam()
	_build_effects()
	set_process(false)
	if caster == null:
		push_warning("SpellRig: chưa gán caster.")
		return
	caster.phase_changed.connect(_on_phase_changed)
	caster.charge_updated.connect(_on_charge_updated)
	caster.released.connect(_on_released)
	caster.interrupted.connect(_on_interrupted)
	caster.beat.connect(_on_beat)
	caster.fizzled.connect(func() -> void: _failed = true)


# ------------------------------------------------------------------ dựng node
func _build_layers() -> void:
	_add_layer(Kind.MAIN, 0, ART_CORE, 0.62, -0.30, -0.25, -0.55, 70.0, 0.00, 0.35, 1.0, 0.0)
	_add_layer(Kind.MAIN, 1, ART_MID, 1.25, -0.85, -0.55, -1.50, -38.0, 0.10, 0.42, 0.85, 0.0)
	_add_layer(Kind.MAIN, 2, ART_OUTER, 2.3, -1.70, -0.90, -3.00, 16.0, 0.20, 0.50, 0.8, 0.15)
	_add_layer(Kind.GROUND, 3, ART_GROUND, 2.9, -2.5, -1.3, -4.4, -20.0, 0.00, 0.45, 0.8, 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20241204
	for i in satellite_count:
		var layer := _add_layer(Kind.SATELLITE, 4 + i, ART_SAT[i % ART_SAT.size()],
			rng.randf_range(0.26, 0.46), -0.5 - 0.3 * i, -0.4, -2.0, rng.randf_range(40.0, 90.0) * (1.0 if i % 2 == 0 else -1.0),
			0.30 + 0.05 * i, 0.35, 1.0, 0.7 if i % 2 == 1 else 0.25)
		layer.orbit_radius = 1.45 + 0.3 * (i % 3)
		layer.orbit_angle = 360.0 * i / satellite_count
		layer.orbit_speed = (22.0 + 7.0 * i) * (-1.0 if i % 2 == 0 else 1.0)
		layer.tilt = Vector2(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.6, 0.6))


func _add_layer(kind: int, order: int, art: Texture2D, radius: float, z: float, z_compact: float,
		z_tunnel: float, spin: float, delay: float, duration: float, intensity: float, far: float) -> Layer:
	var layer := Layer.new()
	layer.kind = kind
	layer.order = order
	layer.radius = radius
	layer.z = z
	layer.z_compact = z_compact
	layer.z_tunnel = z_tunnel
	layer.spin = spin
	layer.delay = delay
	layer.duration = duration
	layer.intensity = intensity
	layer.far = far
	layer.phase_seed = float(order) * 3.7
	layer.angle = float(order) * 41.0
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mesh := MeshInstance3D.new()
	mesh.mesh = quad
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = CIRCLE_SHADER
	mat.set_shader_parameter("art", art)
	mat.set_shader_parameter("seed", layer.phase_seed)
	mat.set_shader_parameter("sweep_speed", 0.8 + 0.25 * float(order % 3))
	mesh.material_override = mat
	mesh.visible = false
	add_child(mesh)
	layer.node = mesh
	layer.mat = mat
	_layers.append(layer)
	return layer


func _build_beam() -> void:
	_beam_glow_mat = ShaderMaterial.new()
	_beam_glow_mat.shader = BEAM_SHADER
	_beam_glow_mat.set_shader_parameter("intensity", 2.0)
	_beam_core_mat = ShaderMaterial.new()
	_beam_core_mat.shader = BEAM_SHADER
	_beam_core_mat.set_shader_parameter("intensity", 5.0)
	_beam_core_mat.set_shader_parameter("core_power", 0.8)
	_beam_core_mat.set_shader_parameter("tint", Color(0.85, 1.0, 1.0, 1.0))
	_beam_glow = _make_beam_mesh(_beam_glow_mat)
	_beam_core = _make_beam_mesh(_beam_core_mat)


func _make_beam_mesh(mat: ShaderMaterial) -> MeshInstance3D:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 1.0
	cylinder.bottom_radius = 1.0
	cylinder.height = 1.0
	cylinder.radial_segments = 32
	cylinder.rings = 1
	var mesh := MeshInstance3D.new()
	mesh.mesh = cylinder
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.visible = false
	add_child(mesh)
	return mesh


func _build_effects() -> void:
	_light = OmniLight3D.new()
	_light.omni_range = 14.0
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	_light.position = Vector3(0.0, 0.0, -0.4)
	add_child(_light)
	_ring_front = _make_burst(ART_SAT[0], false)
	_ring_ground = _make_burst(ART_GROUND, true)

	_p_intake = _make_particles(110, 0.9, 0.07, false)
	var intake := _p_intake.process_material as ParticleProcessMaterial
	intake.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	intake.emission_sphere_radius = 2.4
	intake.radial_accel_min = -16.0
	intake.radial_accel_max = -9.0
	intake.tangential_accel_min = 3.0
	intake.tangential_accel_max = 8.0
	_p_intake.position = Vector3(0.0, 0.0, -0.5)

	_p_burst = _make_particles(180, 0.9, 0.09, true)
	var burst := _p_burst.process_material as ParticleProcessMaterial
	burst.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	burst.emission_sphere_radius = 0.4
	burst.spread = 180.0
	burst.initial_velocity_min = 5.0
	burst.initial_velocity_max = 15.0
	burst.damping_min = 3.0
	burst.damping_max = 6.0
	_p_burst.position = Vector3(0.0, 0.0, -0.5)

	_p_sparks = _make_particles(260, 0.8, 0.05, true)
	var sparks := _p_sparks.process_material as ParticleProcessMaterial
	sparks.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sparks.emission_box_extents = Vector3(0.6, 0.6, 5.0)
	sparks.spread = 180.0
	sparks.initial_velocity_min = 0.8
	sparks.initial_velocity_max = 4.5
	sparks.damping_min = 1.0
	sparks.damping_max = 2.0

	# Tàn lửa lơ lửng dọc đường tia: sống lâu hơn tia nên đường bắn còn lưu lại một lúc.
	_p_embers = _make_particles(90, 1.8, 0.045, true)
	var embers := _p_embers.process_material as ParticleProcessMaterial
	embers.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	embers.emission_box_extents = Vector3(0.5, 0.5, 5.0)
	embers.spread = 180.0
	embers.initial_velocity_min = 0.2
	embers.initial_velocity_max = 1.0
	embers.gravity = Vector3(0.0, 0.5, 0.0)
	embers.damping_min = 0.5
	embers.damping_max = 1.0

	_p_shards = _make_particles(70, 0.55, 0.12, true)
	var shards := _p_shards.process_material as ParticleProcessMaterial
	shards.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	shards.emission_sphere_radius = 0.3
	shards.direction = Vector3(0.0, 0.0, -1.0)
	shards.spread = 7.0
	shards.initial_velocity_min = 22.0
	shards.initial_velocity_max = 44.0
	_p_shards.position = Vector3(0.0, 0.0, -0.6)


func _make_particles(amount: int, lifetime: float, size: float, one_shot: bool) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = lifetime
	particles.one_shot = one_shot
	particles.explosiveness = 1.0 if one_shot else 0.0
	particles.emitting = false
	particles.visibility_aabb = AABB(Vector3(-25.0, -10.0, -50.0), Vector3(50.0, 24.0, 70.0))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new()
	process.gravity = Vector3.ZERO
	process.scale_min = 0.6
	process.scale_max = 1.4
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = gradient
	process.color_ramp = ramp
	particles.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var soft := Gradient.new()
	soft.offsets = PackedFloat32Array([0.0, 1.0])
	soft.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = soft
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = texture
	material.vertex_color_use_as_albedo = true
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = material
	particles.draw_pass_1 = quad
	add_child(particles)
	return particles


func _make_burst(art: Texture2D, flat: bool) -> Burst:
	var burst := Burst.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mesh := MeshInstance3D.new()
	mesh.mesh = quad
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = CIRCLE_SHADER
	mat.set_shader_parameter("art", art)
	mat.set_shader_parameter("sweep_strength", 0.0)
	mat.set_shader_parameter("scan_strength", 0.0)
	mesh.material_override = mat
	mesh.visible = false
	add_child(mesh)
	burst.node = mesh
	burst.mat = mat
	return burst


# ------------------------------------------------------------------ signal từ SpellCaster
func _on_phase_changed(phase: int, level: int) -> void:
	if caster.active_skill and caster.active_skill.effect_kind >= SpellSkill.EffectKind.BARRAGE:
		return  # Vạn Pháp Trận và các phép nguyên tố có rig riêng, không dựng vòng tia
	# Mini game và chờ ngắm trông như đang gồng.
	if phase == SpellCaster.Phase.CHALLENGE or phase == SpellCaster.Phase.READY:
		phase = SpellCaster.Phase.CHARGE
	var previous := _phase
	_phase = phase
	if phase == SpellCaster.Phase.CAST:
		_begin_cast()
		return
	if phase == previous:
		# cùng pha CHARGE nhưng lên cấp mới: một nhịp xung
		if phase == SpellCaster.Phase.CHARGE and level > _level:
			_level = level
			_pulse_t = 0.0
			if not _air:
				_trigger_burst(_ring_front, 0.5, 0.7, 3.0, 2.4)
			_flash = maxf(_flash, 1.0)
		return
	_pt = 0.0
	if phase == SpellCaster.Phase.CHARGE:
		_p_intake.emitting = true
	else:
		_p_intake.emitting = false
	if phase == SpellCaster.Phase.IDLE and _f < 0.0 and not _fizzle:
		_start_fizzle()


func _begin_cast() -> void:
	_skill = caster.active_skill
	_t = 0.0
	_pt = 0.0
	_f = -1.0
	_pre = 0.0
	_charge = 0.0
	_charge_target = 0.0
	_level = 1
	_pulse_t = 99.0
	_fizzle = false
	_failed = false
	_air = caster.air_cast
	_fz = 0.0
	_yaw_locked = false
	_pitch = 0.0
	_flash = 0.0
	_fade_start = 0.4
	if _skill:
		_fade_start = maxf(_skill.release_time * 0.55 - _skill.fire_delay, 0.2)
		_apply_colors()
	_beam_glow.visible = false
	_beam_core.visible = false
	_active = true
	visible = true
	set_process(true)
	_snap_to_player()


func _on_charge_updated(progress: float, level: int) -> void:
	_charge_target = progress
	_level = maxi(_level, level)


## Giật nhịp mỗi chữ gõ đúng.
func _on_beat() -> void:
	_pulse_t = 0.0
	_flash = maxf(_flash, 0.5)


func _on_released(level: int, yaw: float) -> void:
	_f = 0.0
	_yaw = yaw
	_pitch = caster.aim_pitch
	_yaw_locked = true
	_p_intake.emitting = false
	var length := _skill.length_for(level) if _skill else 14.0
	var width := _skill.width_for(level) if _skill else 1.4
	_beam_length = length
	_beam_radius = width * 0.5 * 0.85
	var sparks := _p_sparks.process_material as ParticleProcessMaterial
	sparks.emission_box_extents = Vector3(_beam_radius, _beam_radius, length * 0.5)
	_p_sparks.position = Vector3(0.0, 0.0, -length * 0.5)
	_p_sparks.amount = int(160 + 60 * level)
	_p_sparks.restart()
	_p_sparks.emitting = true
	_p_burst.restart()
	_p_burst.emitting = true
	_p_shards.restart()
	_p_shards.emitting = true
	var embers := _p_embers.process_material as ParticleProcessMaterial
	embers.emission_box_extents = Vector3(_beam_radius, _beam_radius, length * 0.5)
	_p_embers.position = Vector3(0.0, 0.0, -length * 0.5)
	_p_embers.restart()
	_p_embers.emitting = true
	if not _air:
		_trigger_burst(_ring_front, 0.55, 0.6, 4.0 + level, 3.0)
	if not caster.aim_airborne:  # trên không thì không có sóng dưới đất
		_trigger_burst(_ring_ground, shockwave_duration, 0.5, 4.0 + 1.5 * level, shockwave_peak)
	_flash = 3.0
	_beam_glow.visible = true
	_beam_core.visible = true


func _on_interrupted() -> void:
	_start_fizzle()


func _start_fizzle() -> void:
	_fizzle = true
	_fz = 0.0
	_p_intake.emitting = false
	_p_burst.restart()
	_p_burst.emitting = true


func _apply_colors() -> void:
	for layer in _layers:
		var tint := _skill.color_main.lerp(_skill.color_far, layer.far)
		layer.mat.set_shader_parameter("tint", tint)
		layer.mat.set_shader_parameter("accent", _skill.color_accent)
	_ring_front.mat.set_shader_parameter("tint", _skill.color_main)
	_ring_front.mat.set_shader_parameter("accent", _skill.color_accent)
	_ring_ground.mat.set_shader_parameter("tint", _skill.color_main)
	_ring_ground.mat.set_shader_parameter("accent", _skill.color_accent)
	_beam_glow_mat.set_shader_parameter("tint", _skill.color_main)
	_beam_glow_mat.set_shader_parameter("core_color", _skill.color_accent)
	_light.light_color = _skill.color_main
	for particles in [_p_intake, _p_burst, _p_sparks, _p_shards, _p_embers]:
		(particles.process_material as ParticleProcessMaterial).color = _skill.color_main.lerp(_skill.color_accent, 0.35)


func _trigger_burst(burst: Burst, duration: float, start_scale: float, end_scale: float, peak: float) -> void:
	burst.time = 0.0
	burst.duration = duration
	burst.start_scale = start_scale
	burst.end_scale = end_scale
	burst.peak = peak
	burst.node.visible = true


# ------------------------------------------------------------------ mỗi khung hình
func _process(delta: float) -> void:
	if not _active:
		return
	_t += delta
	_pt += delta
	_pulse_t += delta
	if _f >= 0.0:
		_f += delta
	if _fizzle:
		_fz += delta
	_charge = lerpf(_charge, _charge_target, 1.0 - exp(-6.0 * delta))
	_pre = 0.0
	if _phase == SpellCaster.Phase.RELEASE and _f < 0.0 and _skill:
		_pre = SpellCurves.segment(_pt, 0.0, _skill.fire_delay)
	_follow_player(delta)
	for layer in _layers:
		_update_layer(layer, delta)
	_update_beam()
	_update_bursts(delta)
	_update_light(delta)
	if _p_intake.emitting:
		_p_intake.amount_ratio = 0.3 + 0.7 * _charge
	_check_finished()


func _snap_to_player() -> void:
	if body:
		_yaw = body.rotation.y
	_place()


func _follow_player(delta: float) -> void:
	if body and not _yaw_locked:
		_yaw = lerp_angle(_yaw, body.rotation.y, 1.0 - exp(-yaw_smoothing * delta))
		_pitch = lerpf(_pitch, caster.aim_pitch if caster else 0.0, 1.0 - exp(-yaw_smoothing * delta))
	_place()


func _place() -> void:
	if character == null:
		return
	var forward := Basis.from_euler(Vector3(_pitch, _yaw, 0.0)) * Vector3.FORWARD
	global_position = character.global_position + Vector3.UP * chest_height + forward * forward_offset
	rotation = Vector3(_pitch, _yaw, 0.0)


func _update_layer(layer: Layer, delta: float) -> void:
	if _air:
		layer.node.visible = false
		return
	var appear_raw := SpellCurves.segment(_t, layer.delay, layer.duration)
	var appear := SpellCurves.ease_out_back(appear_raw, 1.1)
	var c := _charge
	var pulse := SpellCurves.decay_pulse(_pulse_t, 5.0)
	var breathe := 1.0 + 0.025 * sin(_t * (5.0 + 5.0 * c) + layer.phase_seed)
	var scale_t := layer.radius * appear * (1.0 - 0.26 * c) * breathe * (1.0 + 0.16 * pulse)
	var z_base := lerpf(layer.z, layer.z_compact, c)
	var z_t := lerpf(-0.15, z_base, appear)
	var spin_t := layer.spin * (1.0 + 2.6 * c) * (1.0 + 5.0 * (1.0 - appear_raw))
	var intensity_t := layer.intensity * appear_raw * (0.8 + 0.9 * c + 1.0 * pulse)
	var dissolve := 0.0
	var orbit_scale := (1.0 - 0.35 * c) * appear
	var orbit_speed := layer.orbit_speed * (1.0 + 2.2 * c)

	if _pre > 0.0 and _f < 0.0:  # dồn lực ngay trước khi bắn
		scale_t *= 1.0 - 0.18 * SpellCurves.ease_in_cubic(_pre)
		z_t += 0.2 * _pre
		intensity_t *= 1.0 + _pre
		spin_t *= 1.0 + 2.0 * _pre
	if _f >= 0.0:  # đã bắn: xếp thành đường hầm, bung ra, quay ngược, rồi tan
		var snap := SpellCurves.ease_out_cubic(SpellCurves.segment(_f, 0.0, 0.28))
		scale_t = layer.radius * appear * lerpf(0.74, 1.35, snap) * (1.0 + 0.1 * _f)
		z_t = lerpf(z_base, layer.z_tunnel, snap)
		spin_t = -layer.spin * 5.0 * SpellCurves.decay_pulse(_f, 3.0) + layer.spin * 0.5
		intensity_t = layer.intensity * (1.0 + 2.2 * SpellCurves.decay_pulse(_f, 5.0))
		var order := float(maxi(2 - layer.order, 0)) if layer.order < 3 else float(layer.order - 3) * 0.5
		dissolve = SpellCurves.ease_in_out(SpellCurves.segment(_f, _fade_start + order * 0.07, 0.35))
		orbit_scale *= 1.0 + 1.4 * SpellCurves.ease_out_cubic(SpellCurves.segment(_f, 0.0, 0.5))
		z_t -= 8.0 * SpellCurves.ease_out_cubic(SpellCurves.segment(_f, 0.0, 0.6)) if layer.kind == Kind.SATELLITE else 0.0
	if _fizzle:
		dissolve = SpellCurves.ease_in_out(SpellCurves.segment(_fz, float(layer.order) * 0.03, 0.25))
		intensity_t *= 1.0 + (-0.75 if _failed else 0.8) * SpellCurves.decay_pulse(_fz, 8.0)
		spin_t *= 3.0
		scale_t *= 1.0 - 0.15 * SpellCurves.ease_out_cubic(SpellCurves.segment(_fz, 0.0, 0.3))

	var k := 1.0 - exp(-22.0 * delta)
	layer.spin_now = lerpf(layer.spin_now, spin_t, 1.0 - exp(-6.0 * delta))
	layer.angle += layer.spin_now * delta
	layer.scale_now = lerpf(layer.scale_now, scale_t, k) if appear_raw > 0.999 else scale_t
	layer.z_now = lerpf(layer.z_now, z_t, k) if appear_raw > 0.999 else z_t
	layer.intensity_now = lerpf(layer.intensity_now, intensity_t, k) if appear_raw > 0.999 else intensity_t

	var rot := Basis.IDENTITY
	var pos := Vector3.ZERO
	match layer.kind:
		Kind.MAIN, Kind.GROUND:  # vòng thứ 4 xếp chồng thẳng đứng cùng ba vòng chính
			rot = Basis(Vector3.BACK, deg_to_rad(layer.angle))
			pos = Vector3(0.0, 0.0, layer.z_now)
		_:
			layer.orbit_angle += orbit_speed * delta
			var orbit := layer.orbit_radius * orbit_scale
			rot = Basis(Vector3.UP, layer.tilt.y) * Basis(Vector3.RIGHT, layer.tilt.x) \
				* Basis(Vector3.BACK, deg_to_rad(layer.angle))
			pos = Vector3(cos(deg_to_rad(layer.orbit_angle)) * orbit,
				sin(deg_to_rad(layer.orbit_angle)) * orbit, layer.z_now)
	var scale_value := maxf(layer.scale_now, 0.0001)
	layer.node.transform = Transform3D(rot.scaled(Vector3.ONE * scale_value), pos)
	layer.node.visible = layer.scale_now > 0.001 and layer.intensity_now > 0.001 and dissolve < 0.999
	layer.mat.set_shader_parameter("intensity", layer.intensity_now * brightness)
	layer.mat.set_shader_parameter("reveal", appear_raw)
	layer.mat.set_shader_parameter("dissolve", dissolve)


func _update_beam() -> void:
	if _f < 0.0:
		return
	var travel := SpellCurves.ease_out_cubic(SpellCurves.segment(_f, 0.0, 0.22))
	var swell := SpellCurves.ease_out_back(SpellCurves.segment(_f, 0.0, 0.15))
	var thin := 1.0 - 0.6 * SpellCurves.ease_in_cubic(SpellCurves.segment(_f, 0.3, 0.5))
	var fade := 1.0 - SpellCurves.ease_in_out(SpellCurves.segment(_f, 0.3, 0.5))
	var radius := _beam_radius * (0.2 + 0.8 * swell) * thin
	_set_beam_transform(_beam_glow, radius, travel)
	_set_beam_transform(_beam_core, radius * beam_core_ratio, travel)
	_beam_glow_mat.set_shader_parameter("progress", travel)
	_beam_core_mat.set_shader_parameter("progress", travel)
	_beam_glow_mat.set_shader_parameter("fade", fade * (0.5 + 0.5 * brightness))
	_beam_core_mat.set_shader_parameter("fade", fade * (0.5 + 0.5 * brightness))
	if fade <= 0.001:
		_beam_glow.visible = false
		_beam_core.visible = false


func _set_beam_transform(mesh: MeshInstance3D, radius: float, _travel: float) -> void:
	var length := _beam_length
	var rot := Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(maxf(radius, 0.001), length, maxf(radius, 0.001)))
	mesh.transform = Transform3D(rot, Vector3(0.0, 0.0, -length * 0.5))


func _update_bursts(delta: float) -> void:
	_tick_burst(_ring_front, delta, false)
	_tick_burst(_ring_ground, delta, true)


func _tick_burst(burst: Burst, delta: float, flat: bool) -> void:
	if burst.time > burst.duration:
		burst.node.visible = false
		return
	burst.time += delta
	var x := clampf(burst.time / burst.duration, 0.0, 1.0)
	var s := lerpf(burst.start_scale, burst.end_scale, SpellCurves.ease_out_cubic(x))
	var fade := 1.0 - SpellCurves.ease_in_cubic(x)
	var rot := Basis.IDENTITY
	var pos := Vector3(0.0, 0.0, -0.3)
	if flat:
		rot = Basis(Vector3.RIGHT, -PI * 0.5)
		pos = Vector3(0.0, -chest_height + 0.06, forward_offset)
	burst.node.transform = Transform3D(rot.scaled(Vector3.ONE * s), pos)
	burst.mat.set_shader_parameter("intensity", burst.peak * fade * brightness)


func _update_light(delta: float) -> void:
	_flash = maxf(_flash - delta * 5.0, 0.0)
	var base := 0.3 + 2.4 * _charge
	if _active and _fizzle:
		base *= maxf(1.0 - _fz * 3.0, 0.0)
	if _f >= 0.0:
		base = 2.5 * SpellCurves.decay_pulse(_f, 2.5)
	_light.light_energy = (base + _flash * 3.0) * brightness
	_light.position.z = -0.4 - (_beam_length * 0.25 * SpellCurves.ease_out_cubic(SpellCurves.segment(_f, 0.0, 0.3)) if _f >= 0.0 else 0.0)


func _check_finished() -> void:
	if _phase != SpellCaster.Phase.IDLE:
		return
	var done := false
	if _fizzle:
		done = _fz > 0.6
	elif _f >= 0.0:
		done = _f > _fade_start + 0.9
	if done and _flash <= 0.0 and not _p_burst.emitting and not _p_embers.emitting:
		_active = false
		visible = false
		set_process(false)
		_light.light_energy = 0.0
