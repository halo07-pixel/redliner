class_name BossFX
extends Node
## Hiệu ứng thể hiện trạng thái của boss: tàn lửa và khói bốc ra khi máu thấp, sóng xung kích
## khi chạm đất, sóng áp lực + đèn đỏ khi gầm ở giai đoạn 2, bùng tàn lửa khi chết.
## Chỉ nghe signal của Boss và Health (nối trong world.tscn), không điều khiển logic boss.

## Thân trên của boss (cục bộ): nơi tàn lửa và khói bốc ra.
const LEAK_POINT := Vector3(0.0, 2.1, 0.15)
## Bắt đầu rò tàn lửa khi mất quá tỉ lệ máu này; đạt tối đa khi máu cạn.
const LEAK_START := 0.25
const EMBER_COLOR := Color(1.0, 0.45, 0.15)
const SMOKE_COLOR := Color(0.12, 0.1, 0.1, 0.55)
const RING_COLOR := Color(1.0, 0.3, 0.12)
const RING_TIME := 0.55
const ROAR_RING_SCALE := 16.0
const ROAR_LIGHT_ENERGY := 6.0
const ROAR_LIGHT_TIME := 0.9
const DEATH_EMBERS := 160

const RING_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.3, 0.1, 1.0);
uniform float alpha = 1.0;
void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float ring = smoothstep(0.62, 0.86, r) * (1.0 - smoothstep(0.9, 1.0, r));
	ALBEDO = tint.rgb * ring * alpha * 2.0;
	ALPHA = 1.0;
}
"""

@export var boss: Node3D

var _embers: GPUParticles3D
var _smoke: GPUParticles3D
var _death_embers: GPUParticles3D
var _roar_light: OmniLight3D
var _ring_shader: Shader


func _ready() -> void:
	if boss == null:
		return
	_ring_shader = Shader.new()
	_ring_shader.code = RING_SHADER_CODE
	_embers = _make_particles(70, 1.4, 0.07, EMBER_COLOR, true, Vector3(0.0, 1.6, 0.0))
	_smoke = _make_particles(40, 2.2, 0.35, SMOKE_COLOR, false, Vector3(0.0, 0.9, 0.0))
	_death_embers = _make_particles(DEATH_EMBERS, 1.8, 0.09, EMBER_COLOR, true, Vector3(0.0, 2.2, 0.0))
	var pm := _death_embers.process_material as ParticleProcessMaterial
	pm.spread = 180.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 9.0
	_death_embers.one_shot = true
	_death_embers.explosiveness = 1.0
	_roar_light = OmniLight3D.new()
	_roar_light.light_color = RING_COLOR
	_roar_light.omni_range = 18.0
	_roar_light.light_energy = 0.0
	_roar_light.shadow_enabled = false
	_roar_light.position = Vector3(0.0, 2.0, 0.0)
	boss.add_child(_roar_light)
	for system in [_embers, _smoke, _death_embers]:
		system.position = LEAK_POINT
		boss.add_child(system)


## Nối với `changed` của Health của Boss.
func on_health_changed(current: float, maximum: float) -> void:
	if _embers == null or maximum <= 0.0:
		return
	var lost := 1.0 - clampf(current / maximum, 0.0, 1.0)
	var level := clampf((lost - LEAK_START) / (1.0 - LEAK_START), 0.0, 1.0)
	var leaking := level > 0.0 and current > 0.0
	_embers.emitting = leaking
	_smoke.emitting = leaking
	_embers.amount_ratio = 0.25 + 0.75 * level
	_smoke.amount_ratio = 0.2 + 0.8 * level


## Nối với `ground_impact` của Boss: sóng xung kích trên mặt đất, to theo sức đòn.
func on_ground_impact(at: Vector3, strength: float) -> void:
	_spawn_ring(at + Vector3.UP * 0.06, 3.0 + 6.0 * strength, RING_TIME, true)


## Nối với `phase_changed` của Boss: giai đoạn 2 thì bùng sóng áp lực và đèn đỏ.
func on_phase_changed(phase: int) -> void:
	if phase < 2 or boss == null:
		return
	_spawn_ring(boss.global_position + Vector3.UP * 0.08, ROAR_RING_SCALE, 0.9, true)
	_spawn_ring(boss.global_position + Vector3.UP * 1.6, ROAR_RING_SCALE * 0.6, 0.7, true)
	if _roar_light:
		_roar_light.light_energy = ROAR_LIGHT_ENERGY
		create_tween().tween_property(_roar_light, "light_energy", 0.0, ROAR_LIGHT_TIME)
	_embers.amount_ratio = 1.0


## Nối với `defeated` của Boss: bùng tàn lửa rồi ngừng rò.
func on_defeated() -> void:
	if _death_embers == null:
		return
	_embers.emitting = false
	_smoke.emitting = false
	_death_embers.restart()
	_death_embers.emitting = true


func _spawn_ring(at: Vector3, end_scale: float, time: float, flat: bool) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = _ring_shader
	mat.set_shader_parameter("tint", RING_COLOR)
	mat.set_shader_parameter("alpha", 1.0)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mesh := MeshInstance3D.new()
	mesh.mesh = quad
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.top_level = true
	add_child(mesh)
	mesh.global_position = at
	mesh.rotation = Vector3(-PI * 0.5, 0.0, 0.0) if flat else Vector3.ZERO
	mesh.scale = Vector3.ONE * 0.5
	var tween := create_tween().set_parallel(true)
	tween.tween_property(mesh, "scale", Vector3.ONE * end_scale, time).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(v: float) -> void: mat.set_shader_parameter("alpha", v), 1.0, 0.0, time)
	tween.chain().tween_callback(mesh.queue_free)


func _make_particles(amount: int, lifetime: float, size: float, color: Color,
		additive: bool, velocity_dir: Vector3) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = lifetime
	particles.emitting = false
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-6.0, -2.0, -6.0), Vector3(12.0, 10.0, 12.0))
	var pm := ParticleProcessMaterial.new()
	pm.direction = velocity_dir.normalized() if velocity_dir != Vector3.ZERO else Vector3.UP
	pm.spread = 55.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 2.4
	pm.gravity = Vector3(0.0, 0.8 if additive else 0.4, 0.0)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.45
	pm.scale_min = 0.6
	pm.scale_max = 1.5
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = gradient
	pm.color_ramp = ramp
	particles.process_material = pm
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
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.albedo_texture = texture
	mat.albedo_color = color
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = mat
	particles.draw_pass_1 = quad
	return particles
