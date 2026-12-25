class_name BossFX
extends Node
## Hiệu ứng thể hiện trạng thái của boss: tàn lửa và khói bốc ra khi máu thấp, sóng xung kích
## khi chạm đất, sóng áp lực + tia lửa vỡ giáp vai + đèn đỏ khi vào Phase 2, vòng sáng thu hẹp + bùng hạt khi chết.
## Chỉ nghe signal của Boss và Health (nối trong world.tscn), không điều khiển logic boss.

const LEAK_POINT := Vector3(0.0, 2.1, 0.15)
const LEAK_START := 0.25
const EMBER_COLOR := Color(1.0, 0.45, 0.15)
const SMOKE_COLOR := Color(0.12, 0.1, 0.1, 0.55)
const RING_COLOR := Color(1.0, 0.3, 0.12)
const PHASE2_SPARK_COLOR := Color(1.0, 0.72, 0.25)
const DEFEAT_RING_COLOR := Color(1.0, 0.82, 0.45)
const RING_TIME := 0.55
const ROAR_RING_SCALE := 16.0
const ROAR_LIGHT_ENERGY := 6.0
const ROAR_LIGHT_TIME := 0.9
const DEATH_EMBERS := 160
## Cú lướt: vòng phép đệm ở chỗ bật đi và vài bóng mờ, giống cú Q của người chơi.
const DASH_RING_TIME := 0.35
const DASH_RING_SCALES: Array[float] = [3.2, 1.8]
const DASH_GHOSTS := 3
const DASH_GHOST_INTERVAL := 0.07
const DASH_GHOST_FADE := 0.3
const DASH_GHOST_ALPHA := 0.45
const PHASE2_SPARKS := 80
const PHASE2_EMBER_FLOOR := 0.75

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
var _phase_sparks: GPUParticles3D
var _death_embers: GPUParticles3D
var _roar_light: OmniLight3D
var _guard_ring: MeshInstance3D
var _stagger_ring: MeshInstance3D
var _ring_shader: Shader
var _phase: int = 1
var _attached_boss: Node3D
var _accent_color: Color = RING_COLOR


func _ready() -> void:
	_ring_shader = Shader.new()
	_ring_shader.code = RING_SHADER_CODE
	if boss:
		bind_boss(boss)


func bind_boss(new_boss: Node3D) -> void:
	_disconnect_boss_signals()
	_clear_attachments()
	boss = new_boss
	_attached_boss = new_boss
	_phase = 1
	_accent_color = new_boss.glow_color if new_boss != null and "glow_color" in new_boss else RING_COLOR
	if boss == null:
		return
	_embers = _make_particles(85, 1.4, 0.08, _accent_color.lightened(0.25), true, Vector3(0.0, 1.6, 0.0))
	_smoke = _make_particles(40, 2.2, 0.35, SMOKE_COLOR, false, Vector3(0.0, 0.9, 0.0))
	_phase_sparks = _make_particles(PHASE2_SPARKS, 0.85, 0.09, _accent_color.lightened(0.45), true, Vector3.UP)
	var ppm := _phase_sparks.process_material as ParticleProcessMaterial
	ppm.spread = 180.0
	ppm.initial_velocity_min = 4.0
	ppm.initial_velocity_max = 10.0
	ppm.gravity = Vector3(0.0, -5.0, 0.0)
	_phase_sparks.one_shot = true
	_phase_sparks.explosiveness = 1.0
	_death_embers = _make_particles(DEATH_EMBERS, 1.8, 0.09, _accent_color.lightened(0.25), true, Vector3(0.0, 2.2, 0.0))
	var dpm := _death_embers.process_material as ParticleProcessMaterial
	dpm.spread = 180.0
	dpm.initial_velocity_min = 3.5
	dpm.initial_velocity_max = 10.5
	_death_embers.one_shot = true
	_death_embers.explosiveness = 1.0
	_roar_light = OmniLight3D.new()
	_roar_light.light_color = _accent_color
	_roar_light.omni_range = 18.0
	_roar_light.light_energy = 0.0
	_roar_light.shadow_enabled = false
	_roar_light.position = Vector3(0.0, 2.0, 0.0)
	boss.add_child(_roar_light)
	_guard_ring = _make_aura_ring(Color(0.95, 0.78, 0.32), 2.1, Vector3(0.0, 1.8, -0.4), true)
	_stagger_ring = _make_aura_ring(Color(1.0, 0.9, 0.35), 1.0, Vector3(0.0, 3.6, 0.0), false)
	boss.add_child(_guard_ring)
	boss.add_child(_stagger_ring)
	for system in [_embers, _smoke, _phase_sparks, _death_embers]:
		system.position = LEAK_POINT
		boss.add_child(system)
	_connect_boss_signals()


func _connect_boss_signals() -> void:
	if not is_instance_valid(_attached_boss):
		return
	if _attached_boss.has_signal(&"ground_impact") and not _attached_boss.is_connected(&"ground_impact", on_ground_impact):
		_attached_boss.connect(&"ground_impact", on_ground_impact)
	if _attached_boss.has_signal(&"phase_changed") and not _attached_boss.is_connected(&"phase_changed", on_phase_changed):
		_attached_boss.connect(&"phase_changed", on_phase_changed)
	if _attached_boss.has_signal(&"defeated") and not _attached_boss.is_connected(&"defeated", on_defeated):
		_attached_boss.connect(&"defeated", on_defeated)
	if _attached_boss.has_signal(&"profile_applied") and not _attached_boss.is_connected(&"profile_applied", _on_profile_applied):
		_attached_boss.connect(&"profile_applied", _on_profile_applied)
	if _attached_boss.has_signal(&"guard_changed") and not _attached_boss.is_connected(&"guard_changed", _on_guard_changed):
		_attached_boss.connect(&"guard_changed", _on_guard_changed)
	if _attached_boss.has_signal(&"staggered") and not _attached_boss.is_connected(&"staggered", _on_staggered):
		_attached_boss.connect(&"staggered", _on_staggered)
	if _attached_boss.has_signal(&"dashed") and not _attached_boss.is_connected(&"dashed", _on_dashed):
		_attached_boss.connect(&"dashed", _on_dashed)
	var h := _attached_boss.get_node_or_null("Health") as Health
	if h and not h.changed.is_connected(on_health_changed):
		h.changed.connect(on_health_changed)


func _disconnect_boss_signals() -> void:
	if not is_instance_valid(_attached_boss):
		return
	if _attached_boss.has_signal(&"ground_impact") and _attached_boss.is_connected(&"ground_impact", on_ground_impact):
		_attached_boss.disconnect(&"ground_impact", on_ground_impact)
	if _attached_boss.has_signal(&"phase_changed") and _attached_boss.is_connected(&"phase_changed", on_phase_changed):
		_attached_boss.disconnect(&"phase_changed", on_phase_changed)
	if _attached_boss.has_signal(&"defeated") and _attached_boss.is_connected(&"defeated", on_defeated):
		_attached_boss.disconnect(&"defeated", on_defeated)
	if _attached_boss.has_signal(&"profile_applied") and _attached_boss.is_connected(&"profile_applied", _on_profile_applied):
		_attached_boss.disconnect(&"profile_applied", _on_profile_applied)
	if _attached_boss.has_signal(&"guard_changed") and _attached_boss.is_connected(&"guard_changed", _on_guard_changed):
		_attached_boss.disconnect(&"guard_changed", _on_guard_changed)
	if _attached_boss.has_signal(&"staggered") and _attached_boss.is_connected(&"staggered", _on_staggered):
		_attached_boss.disconnect(&"staggered", _on_staggered)
	if _attached_boss.has_signal(&"dashed") and _attached_boss.is_connected(&"dashed", _on_dashed):
		_attached_boss.disconnect(&"dashed", _on_dashed)
	var h := _attached_boss.get_node_or_null("Health") as Health
	if h and h.changed.is_connected(on_health_changed):
		h.changed.disconnect(on_health_changed)


func _clear_attachments() -> void:
	for n in [_embers, _smoke, _phase_sparks, _death_embers, _roar_light, _guard_ring, _stagger_ring]:
		if is_instance_valid(n):
			n.queue_free()
	_embers = null
	_smoke = null
	_phase_sparks = null
	_death_embers = null
	_roar_light = null
	_guard_ring = null
	_stagger_ring = null
	_attached_boss = null


## Nối với `changed` của Health của Boss.
func on_health_changed(current: float, maximum: float) -> void:
	if _embers == null or maximum <= 0.0:
		return
	var lost := 1.0 - clampf(current / maximum, 0.0, 1.0)
	var level := clampf((lost - LEAK_START) / (1.0 - LEAK_START), 0.0, 1.0)
	var leaking := (level > 0.0 or _phase >= 2) and current > 0.0
	_embers.emitting = leaking
	_smoke.emitting = leaking
	var ember_ratio := 0.25 + 0.75 * level
	if _phase >= 2:
		ember_ratio = maxf(ember_ratio, PHASE2_EMBER_FLOOR)
	_embers.amount_ratio = ember_ratio
	_smoke.amount_ratio = maxf(0.2 + 0.8 * level, 0.55 if _phase >= 2 else 0.0)


## Nối với `ground_impact` của Boss: sóng xung kích trên mặt đất, to theo sức đòn.
func on_ground_impact(at: Vector3, strength: float) -> void:
	_spawn_ring(at + Vector3.UP * 0.06, 0.5, 3.0 + 6.0 * strength, RING_TIME, true, _accent_color)


## Nối với `dashed` của Boss.
func _on_dashed(_direction: Vector3, _duration: float) -> void:
	if not is_instance_valid(boss):
		return
	for i in DASH_RING_SCALES.size():
		_spawn_ring(boss.global_position + Vector3.UP * (0.08 + 0.5 * i), 0.5, DASH_RING_SCALES[i],
			DASH_RING_TIME, true, _accent_color.lightened(0.3 * i))
	for i in DASH_GHOSTS:
		if i > 0:
			await get_tree().create_timer(DASH_GHOST_INTERVAL).timeout
		_spawn_ghost()


## Bản chụp dáng Boss lúc đó (bộ xương đang tạo dáng + lưới), mờ dần rồi tự xoá.
func _spawn_ghost() -> void:
	if not is_instance_valid(boss):
		return
	var skeletons := boss.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skeleton := skeletons[0] as Skeleton3D
	var copy := snapshot_ghost(skeleton, _accent_color, DASH_GHOST_ALPHA)
	var mat := copy.get_meta(&"material") as StandardMaterial3D
	copy.add_to_group(&"boss_dash_ghost")
	add_child(copy)
	copy.global_transform = skeleton.global_transform
	var tween := copy.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, DASH_GHOST_FADE)
	tween.tween_callback(copy.queue_free)


## Bản chụp dáng của `skeleton` (chỉ giữ lưới) với vật liệu phát sáng ở meta `material`. Người gọi tự đặt vào cây.
static func snapshot_ghost(skeleton: Skeleton3D, color: Color, alpha: float) -> Skeleton3D:
	var copy := skeleton.duplicate(0) as Skeleton3D
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(color, alpha)
	for child in copy.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).material_override = mat
			(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			copy.remove_child(child)
			child.queue_free()
	copy.top_level = true
	copy.set_meta(&"material", mat)
	return copy


## Nối với `phase_changed` của Boss: giai đoạn 2 thì bùng sóng áp lực, tia lửa vỡ giáp và đèn đỏ.
func on_phase_changed(phase: int) -> void:
	_phase = phase
	if phase < 2 or not is_instance_valid(boss):
		return
	_spawn_ring(boss.global_position + Vector3.UP * 0.08, 0.5, ROAR_RING_SCALE, 0.9, true, _accent_color)
	_spawn_ring(boss.global_position + Vector3.UP * 1.6, 0.5, ROAR_RING_SCALE * 0.65, 0.7, true, _accent_color.lightened(0.45))
	if _roar_light:
		_roar_light.light_energy = ROAR_LIGHT_ENERGY
		create_tween().tween_property(_roar_light, "light_energy", 0.0, ROAR_LIGHT_TIME)
	if _phase_sparks:
		_phase_sparks.restart()
		_phase_sparks.emitting = true
	if _embers:
		_embers.emitting = true
		_embers.amount_ratio = 1.0
	if _smoke:
		_smoke.emitting = true
		_smoke.amount_ratio = 0.75


## Nối với `defeated` của Boss: vòng sáng thu hẹp rồi bùng tàn lửa + sóng tỏa.
func on_defeated() -> void:
	if _death_embers == null or not is_instance_valid(boss):
		return
	_embers.emitting = false
	_smoke.emitting = false
	var center := boss.global_position + Vector3.UP * 1.4
	_spawn_ring(center, 7.5, 0.3, 0.42, true, _accent_color.lightened(0.55), true)
	_spawn_ring(boss.global_position + Vector3.UP * 0.12, 0.6, 14.0, 0.75, true, _accent_color.lightened(0.25))
	_death_embers.restart()
	_death_embers.emitting = true


func _on_profile_applied(p: BossProfile) -> void:
	_accent_color = p.glow_color if p else RING_COLOR
	if _roar_light:
		_roar_light.light_color = _accent_color
	if _guard_ring:
		_guard_ring.visible = false
	if _stagger_ring:
		_stagger_ring.visible = false
		_stagger_ring.position.y = (p.model_scale / 1.6) * 2.9 if p else 2.9
	for system in [_embers, _death_embers]:
		_recolor_particles(system, _accent_color.lightened(0.25))
	_recolor_particles(_phase_sparks, _accent_color.lightened(0.45))


func _on_guard_changed(active: bool) -> void:
	if _guard_ring:
		_guard_ring.visible = active


func _on_staggered(active: bool) -> void:
	if _stagger_ring:
		_stagger_ring.visible = active
	if active and is_instance_valid(boss):
		_spawn_ring(boss.global_position + Vector3.UP * 0.15, 0.8, 9.0, 0.5, true, Color(1.0, 0.88, 0.3))


func _make_aura_ring(tint: Color, radius: float, offset: Vector3, vertical: bool) -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = _ring_shader
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("alpha", 0.9)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * radius * 2.0
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = offset
	mi.rotation = Vector3.ZERO if vertical else Vector3(-PI * 0.5, 0.0, 0.0)
	mi.visible = false
	return mi


func _recolor_particles(system: GPUParticles3D, color: Color) -> void:
	if system and system.draw_pass_1 and system.draw_pass_1.material is StandardMaterial3D:
		(system.draw_pass_1.material as StandardMaterial3D).albedo_color = color


func _spawn_ring(at: Vector3, start_scale: float, end_scale: float, time: float,
		flat: bool, tint: Color, fade_in: bool = false) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = _ring_shader
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("alpha", 0.2 if fade_in else 1.0)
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
	mesh.scale = Vector3.ONE * start_scale
	var tween := create_tween().set_parallel(true)
	tween.tween_property(mesh, "scale", Vector3.ONE * end_scale, time).set_ease(Tween.EASE_OUT)
	if fade_in:
		tween.tween_method(func(v: float) -> void: mat.set_shader_parameter("alpha", v), 0.2, 1.0, time)
	else:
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
