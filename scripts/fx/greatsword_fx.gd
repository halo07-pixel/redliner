class_name GreatswordFX
extends Node
## Hiệu ứng đại kiếm: vệt chém dựng theo lưỡi kiếm thật (xương socket tay phải), thời điểm tiếng vung,
## khựng thêm khi đòn kết trúng. Chỉ nghe signal, không đụng logic đánh.

## Đến lúc phát tiếng vung của đòn `step` (ngay trước khi lưỡi kiếm quét tới).
signal whoosh(step: int)

const SOCKET := &"Socket_HandRight"
const BLADE_BASE := 0.35  # m tính từ socket, dọc lưỡi (khớp scenes/items/greatsword.tscn)
const BLADE_TIP := 1.75  # vệt dài hơn lưỡi thật một chút để nối vào cung chém
const TRAIL_LEAD := 0.07  # vệt bắt đầu trước lúc chạm
const TRAIL_END: Array[float] = [0.46, 0.46, 0.60, 0.55, 0.48, 0.46, 0.45]  # thôi nhả vệt (s từ lúc bấm)
const TRAIL_LIFE: Array[float] = [0.16, 0.16, 0.22, 0.22, 0.2, 0.2, 0.18]
const BRAKE_SPARK_COUNT := 20
const BRAKE_SPARK_LIFE := 0.30
const BRAKE_DUST_COUNT := 10
const BRAKE_DUST_LIFE := 0.38
const BRAKE_DRAG_SIDE := 0.45
const BRAKE_DRAG_BACK := 0.35
const BRAKE_DRAG_HEIGHT := 0.06
const BRAKE_CLEANUP_TIME := 0.6
const BRAKE_SPARK_COLOR := Color(0.96, 0.16, 0.28, 0.92)
const BRAKE_DUST_COLOR := Color(0.46, 0.41, 0.38, 0.55)
const BRAKE_PUFF_SIZE := 0.45
## Lết kiếm: mũi lưỡi (m dọc lưỡi) sát sàn dưới `DRAG_MAX_HEIGHT` khi chạy bứt / phanh trượt.
const DRAG_TIP := 1.6
const DRAG_MAX_HEIGHT := 0.35
const DRAG_MIN_SPEED := 2.0
const DRAG_MARK_STEP := 0.3
const DRAG_MARK_MAX_GAP := 2.0
const WAVE_DISTANCE := 14.0
const WAVE_DURATION := 0.35
const WHOOSH_LEAD := 0.05
const SUBDIVISIONS := 5  # đoạn nội suy giữa hai khung, để cung không bị gãy góc
const FINISHER_STEP := 2
const FINISHER_STOP_TIME := 0.14
const FINISHER_STOP_SCALE := 0.08
const LIGHT_STOP_TIME := 0.045
const LIGHT_STOP_SCALE := 0.12
const TRAIL_SHADER := preload("res://shaders/greatsword_trail.gdshader")
const WAVE_SHADER := preload("res://shaders/black_divider_shell.gdshader")

@export var combat: PlayerCombat
@export var sword_guard: SwordGuard
@export var skills: GreatswordSkills
@export var animator: Node
@export var hitbox: Hitbox
## Node chứa Skeleton3D của nhân vật.
@export var model: Node3D

var _skeleton: Skeleton3D
var _bone: int = -1
var _mesh := ImmediateMesh.new()
var _points: Array[Dictionary] = []  # {base, dir, age, life, start}
var _step: int = 0
var _time: float = -1.0  # đồng hồ theo animation: đứng lại khi khựng
var _whooshed: bool = false
var _new_strip: bool = true
var _charge_aura: MeshInstance3D
var _charge_sparks: GPUParticles3D
var _drag_emitters: Array[GPUParticles3D] = []
var _drag_last := Vector3.INF


func _ready() -> void:
	process_priority = 100  # lấy tư thế sau khi animation đã cập nhật
	if model:
		var found := model.find_children("*", "Skeleton3D", true, false)
		if not found.is_empty():
			_skeleton = found[0]
			_bone = _skeleton.find_bone(SOCKET)
	var material := ShaderMaterial.new()
	material.shader = TRAIL_SHADER
	var node := MeshInstance3D.new()
	node.name = "Trail"
	node.top_level = true
	node.mesh = _mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_build_charge_aura()
	_build_drag()
	if combat:
		combat.greatsword_swung.connect(_on_swung)
		combat.swing_cancelled.connect(func() -> void: _time = -1.0)
		combat.greatsword_charge_changed.connect(_on_charge_changed)
		if combat.has_signal(&"greatsword_wave_launched"):
			combat.connect(&"greatsword_wave_launched", _on_wave_launched)
	if skills:
		skills.skill_used.connect(_on_skill_used)
		skills.skill_cancelled.connect(func() -> void: _time = -1.0)
		if skills.has_signal(&"black_hurricane_deflected"):
			skills.connect(&"black_hurricane_deflected", _on_hurricane_deflected)
	if hitbox:
		hitbox.hit_landed.connect(_on_hit_landed)
	if sword_guard:
		sword_guard.parried.connect(func(_src: Node, _dmg: float) -> void: _spawn_guard_sparks(true))
		sword_guard.blocked.connect(func(_dmg: float, _dir: Vector3) -> void: _spawn_guard_sparks(false))
	var player_node: Node = combat.player if (combat and combat.player) else get_parent()
	if player_node and player_node.has_signal(&"slide_braked"):
		player_node.connect(&"slide_braked", _on_slide_braked)


func trail_point_count() -> int:
	return _points.size()


func _spawn_guard_sparks(is_parry: bool) -> void:
	if _skeleton == null or _bone < 0 or not is_inside_tree():
		return
	var pos := (_skeleton.global_transform * _skeleton.get_bone_global_pose(_bone)).origin
	var sparks := GPUParticles3D.new()
	sparks.top_level = true
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.amount = 18 if is_parry else 10
	sparks.lifetime = 0.28 if is_parry else 0.20
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 0.4, -1.0)
	pm.spread = 70.0
	pm.initial_velocity_min = 4.5 if is_parry else 2.5
	pm.initial_velocity_max = 8.5 if is_parry else 5.0
	pm.gravity = Vector3(0.0, -9.8, 0.0)
	pm.scale_min = 0.04
	pm.scale_max = 0.09
	sparks.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.08, 0.08)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.98, 0.16, 0.28) if is_parry else Color(0.88, 0.24, 0.20)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = mat
	sparks.draw_pass_1 = quad
	add_child(sparks)
	sparks.global_position = pos
	sparks.emitting = true
	get_tree().create_timer(0.5).timeout.connect(sparks.queue_free)


func _on_slide_braked(pos: Vector3, dir: Vector3) -> void:
	if not is_inside_tree():
		return
	var fwd := Vector3(dir.x, 0.0, dir.z)
	fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
	var right := fwd.cross(Vector3.UP).normalized()
	var drag_pos := pos + right * BRAKE_DRAG_SIDE - fwd * BRAKE_DRAG_BACK + Vector3.UP * BRAKE_DRAG_HEIGHT
	var seed_val := int(absf(pos.x * 37.0 + pos.z * 53.0 + pos.y * 17.0)) + 701

	var spark_pm := ParticleProcessMaterial.new()
	spark_pm.direction = (-fwd + Vector3(0.0, 0.38, 0.0)).normalized()
	spark_pm.spread = 32.0
	spark_pm.initial_velocity_min = 4.2
	spark_pm.initial_velocity_max = 8.4
	spark_pm.gravity = Vector3(0.0, -11.0, 0.0)
	spark_pm.damping_min = 1.5
	spark_pm.damping_max = 3.0
	spark_pm.scale_min = 0.65
	spark_pm.scale_max = 1.15
	spark_pm.particle_flag_align_y = true
	spark_pm.color_ramp = _alpha_ramp(1.0, 0.0)
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.012, 0.28, 0.012)
	spark_mesh.material = _particle_material(BRAKE_SPARK_COLOR, true)
	_spawn_brake_particles(drag_pos, BRAKE_SPARK_COUNT, BRAKE_SPARK_LIFE, 0.82, seed_val, spark_pm, spark_mesh)

	var dust_pm := ParticleProcessMaterial.new()
	dust_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	dust_pm.emission_sphere_radius = 0.22
	dust_pm.direction = (-fwd + Vector3(0.0, 0.55, 0.0)).normalized()
	dust_pm.spread = 48.0
	dust_pm.initial_velocity_min = 0.8
	dust_pm.initial_velocity_max = 2.1
	dust_pm.gravity = Vector3(0.0, -0.8, 0.0)
	dust_pm.damping_min = 1.5
	dust_pm.damping_max = 2.8
	dust_pm.scale_min = 0.7
	dust_pm.scale_max = 1.3
	dust_pm.color_ramp = _alpha_ramp(0.85, 0.0)
	var dust_mesh := DustFx.soft_mesh(BRAKE_PUFF_SIZE, BRAKE_DUST_COLOR)
	_spawn_brake_particles(drag_pos, BRAKE_DUST_COUNT, BRAKE_DUST_LIFE, 0.85, seed_val + 17, dust_pm, dust_mesh)


## Ba bộ phát liên tục: bụi mịn, sỏi văng hai bên, tia lửa ma sát.
func _build_drag() -> void:
	var dust_pm := ParticleProcessMaterial.new()
	dust_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	dust_pm.emission_sphere_radius = 0.18
	dust_pm.direction = Vector3.UP
	dust_pm.spread = 75.0
	dust_pm.initial_velocity_min = 0.4
	dust_pm.initial_velocity_max = 1.5
	dust_pm.gravity = Vector3(0.0, -0.4, 0.0)
	dust_pm.damping_min = 1.0
	dust_pm.damping_max = 2.0
	dust_pm.scale_min = 0.7
	dust_pm.scale_max = 1.5
	dust_pm.color_ramp = _alpha_ramp(0.9, 0.0)
	var dust := GPUParticles3D.new()
	dust.top_level = true
	dust.local_coords = false
	dust.amount = 28
	dust.lifetime = 0.8
	dust.process_material = dust_pm
	dust.draw_pass_1 = DustFx.soft_mesh(BRAKE_PUFF_SIZE, BRAKE_DUST_COLOR)

	var spark_pm := ParticleProcessMaterial.new()
	spark_pm.direction = Vector3.UP
	spark_pm.spread = 70.0
	spark_pm.initial_velocity_min = 2.5
	spark_pm.initial_velocity_max = 6.0
	spark_pm.gravity = Vector3(0.0, -12.0, 0.0)
	spark_pm.particle_flag_align_y = true
	spark_pm.color_ramp = _alpha_ramp(1.0, 0.0)
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.01, 0.22, 0.01)
	spark_mesh.material = _particle_material(Color(1.0, 0.62, 0.28, 0.95), true)
	var sparks := GPUParticles3D.new()
	sparks.top_level = true
	sparks.local_coords = false
	sparks.amount = 16
	sparks.lifetime = 0.28
	sparks.process_material = spark_pm
	sparks.draw_pass_1 = spark_mesh

	_drag_emitters = [dust, DustFx.gravel(22, 0.45, 1.5, 3.8), sparks]
	for emitter in _drag_emitters:
		emitter.emitting = false
		emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(emitter)


func is_dragging() -> bool:
	return _drag_last.is_finite()


func _update_drag() -> void:
	var player := (combat.player if combat else null) as CharacterBody3D
	var contact := _drag_contact(player)
	for emitter in _drag_emitters:
		emitter.emitting = not contact.is_empty()
	if contact.is_empty():
		_drag_last = Vector3.INF
		return
	var at: Vector3 = contact["position"]
	for emitter in _drag_emitters:
		emitter.global_position = at + Vector3.UP * 0.05
	if not _drag_last.is_finite() or _drag_last.distance_to(at) > DRAG_MARK_MAX_GAP:
		_drag_last = at
	elif _drag_last.distance_to(at) >= DRAG_MARK_STEP:
		var ground := get_tree().get_first_node_in_group(&"ground_physics_fx") as GroundPhysicsFx
		if ground:
			ground.add_drag_mark(_drag_last, at, contact["normal"])
		_drag_last = at


## Điểm sàn dưới mũi kiếm nếu đang lết, rỗng nếu không.
func _drag_contact(player: CharacterBody3D) -> Dictionary:
	if player == null or _skeleton == null or _bone < 0 or not player.has_method(&"is_slide_braking") or not player.call(&"is_heavy_weapon") \
			or not (player.call(&"is_rushing") or player.call(&"is_slide_braking")) \
			or Vector2(player.velocity.x, player.velocity.z).length() < DRAG_MIN_SPEED:
		return {}
	var socket := _skeleton.global_transform * _skeleton.get_bone_global_pose(_bone)
	var tip := socket.origin + socket.basis.y.normalized() * DRAG_TIP
	var query := PhysicsRayQueryParameters3D.create(tip + Vector3.UP * 0.8, tip + Vector3.DOWN * DRAG_MAX_HEIGHT, 1 | 16)
	query.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(query)


func _spawn_brake_particles(at: Vector3, amount: int, lifetime: float, explosiveness: float,
		seed_value: int, pm: ParticleProcessMaterial, mesh: Mesh) -> void:
	var p := GPUParticles3D.new()
	p.top_level = true
	p.local_coords = false
	p.one_shot = true
	p.explosiveness = explosiveness
	p.amount = amount
	p.lifetime = lifetime
	p.use_fixed_seed = true
	p.seed = seed_value
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.process_material = pm
	p.draw_pass_1 = mesh
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(BRAKE_CLEANUP_TIME).timeout.connect(p.queue_free)


func _particle_material(color: Color, additive: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = color
	return mat


func _alpha_ramp(start_alpha: float, end_alpha: float) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, start_alpha), Color(1, 1, 1, start_alpha), Color(1, 1, 1, end_alpha)])
	var tex := GradientTexture1D.new()
	tex.gradient = g
	return tex


var _skill_trail_end: float = -1.0


func _on_swung(step: int) -> void:
	_step = step
	_time = 0.0
	_whooshed = false
	_new_strip = true
	_skill_trail_end = -1.0


func _on_skill_used(skill_id: int) -> void:
	_step = 0 if skill_id == GreatswordSkills.SkillId.WHIRLWIND else 2
	_time = 0.0
	_whooshed = true
	_new_strip = true
	_skill_trail_end = 0.62 if skill_id == GreatswordSkills.SkillId.WHIRLWIND else 0.38
	if skill_id == GreatswordSkills.SkillId.WHIRLWIND:
		_spawn_hurricane_vortex()


func _on_hurricane_deflected(origin: Vector3, count: int) -> void:
	if not is_inside_tree():
		return
	var ring := GPUParticles3D.new()
	ring.top_level = true
	ring.one_shot = true
	ring.explosiveness = 1.0
	ring.amount = mini(12 + count * 6, 32)
	ring.lifetime = 0.32
	ring.transform_align = GPUParticles3D.TRANSFORM_ALIGN_LOCAL_BILLBOARD
	ring.transform_align_axis = RenderingServer.PARTICLES_ALIGN_AXIS_Y
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_radius = 1.8
	pm.emission_ring_inner_radius = 0.8
	pm.emission_ring_height = 0.3
	pm.emission_ring_axis = Vector3.UP
	pm.direction = Vector3(0.0, 0.3, 0.0)
	pm.spread = 180.0
	pm.initial_velocity_min = 4.0
	pm.initial_velocity_max = 8.5
	pm.use_scale_3d = true
	pm.scale_3d_min = Vector3(0.016, 0.08, 0.016)
	pm.scale_3d_max = Vector3(0.032, 0.18, 0.032)
	pm.color_ramp = _alpha_ramp(0.95, 0.0)
	ring.process_material = pm
	var shard := SphereMesh.new()
	shard.radius = 0.5
	shard.height = 1.6
	shard.radial_segments = 4
	shard.rings = 1
	shard.material = _particle_material(Color(0.95, 0.14, 0.28, 0.92), false)
	ring.draw_pass_1 = shard
	add_child(ring)
	ring.global_position = origin
	ring.emitting = true
	get_tree().create_timer(0.5).timeout.connect(ring.queue_free)


func _spawn_hurricane_vortex() -> void:
	if not is_inside_tree():
		return
	var p := combat.player if (combat and combat.player) else get_parent() as Node3D
	if p == null:
		return
	var vortex := GPUParticles3D.new()
	vortex.top_level = true
	vortex.one_shot = true
	vortex.explosiveness = 0.25
	vortex.amount = 36
	vortex.lifetime = 0.48
	vortex.transform_align = GPUParticles3D.TRANSFORM_ALIGN_LOCAL_BILLBOARD
	vortex.transform_align_axis = RenderingServer.PARTICLES_ALIGN_AXIS_Y
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_radius = 2.6
	pm.emission_ring_inner_radius = 1.4
	pm.emission_ring_height = 1.2
	pm.emission_ring_axis = Vector3.UP
	pm.tangential_accel_min = 16.0
	pm.tangential_accel_max = 24.0
	pm.radial_accel_min = -4.0
	pm.radial_accel_max = 2.0
	pm.gravity = Vector3(0.0, 2.2, 0.0)
	pm.use_scale_3d = true
	pm.scale_3d_min = Vector3(0.018, 0.10, 0.018)
	pm.scale_3d_max = Vector3(0.036, 0.22, 0.036)
	pm.color_ramp = _alpha_ramp(0.92, 0.0)
	vortex.process_material = pm
	var shard := SphereMesh.new()
	shard.radius = 0.5
	shard.height = 1.6
	shard.radial_segments = 4
	shard.rings = 1
	shard.material = _particle_material(Color(0.90, 0.12, 0.26, 0.92), false)
	vortex.draw_pass_1 = shard
	add_child(vortex)
	vortex.global_position = p.global_position + Vector3.UP * 0.9
	vortex.emitting = true
	get_tree().create_timer(0.8).timeout.connect(vortex.queue_free)


func _on_hit_landed(hurtbox: Hurtbox) -> void:
	if _time < 0.0 or (combat != null and not combat.is_swinging()):
		return
	var stop_t := FINISHER_STOP_TIME if _step == FINISHER_STEP else LIGHT_STOP_TIME
	var stop_s := FINISHER_STOP_SCALE if _step == FINISHER_STEP else LIGHT_STOP_SCALE
	var target: Node = hurtbox.health.get_parent() if hurtbox.health else hurtbox.get_parent()
	for node: Node in [animator, target]:
		if node and node.has_method(&"apply_hit_stop"):
			node.call(&"apply_hit_stop", stop_t, stop_s)


func _build_charge_aura() -> void:
	_charge_aura = MeshInstance3D.new()
	_charge_aura.name = "ChargeAura"
	_charge_aura.top_level = true
	_charge_aura.mesh = null
	_charge_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_charge_aura.visible = false
	var light := OmniLight3D.new()
	light.light_color = Color(0.95, 0.14, 0.26)
	light.light_energy = 1.6
	light.omni_range = 2.8
	light.shadow_enabled = false
	_charge_aura.add_child(light)
	_charge_sparks = GPUParticles3D.new()
	_charge_sparks.name = "ChargeEmbers"
	_charge_sparks.amount = 20
	_charge_sparks.lifetime = 0.45
	_charge_sparks.emitting = false
	_charge_sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_LOCAL_BILLBOARD
	_charge_sparks.transform_align_axis = RenderingServer.PARTICLES_ALIGN_AXIS_Y
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.32
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 1.3
	pm.gravity = Vector3(0.0, 2.2, 0.0)
	pm.use_scale_3d = true
	pm.scale_3d_min = Vector3(0.03, 0.09, 0.03)
	pm.scale_3d_max = Vector3(0.05, 0.18, 0.05)
	_charge_sparks.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.92, 0.12, 0.24, 0.92)
	quad.material = mat
	_charge_sparks.draw_pass_1 = quad
	_charge_aura.add_child(_charge_sparks)
	add_child(_charge_aura)
	if _skeleton != null and _bone >= 0:
		var attach := BoneAttachment3D.new()
		attach.name = "ChargeAuraAttach"
		attach.bone_name = SOCKET
		_skeleton.add_child(attach)
		var remote := RemoteTransform3D.new()
		remote.name = "ChargeAuraRemote"
		remote.position = Vector3(0.0, 0.25, 0.0)
		remote.update_scale = false
		attach.add_child(remote)
		remote.remote_path = remote.get_path_to(_charge_aura)


func _on_charge_changed(active: bool) -> void:
	if _charge_aura:
		_charge_aura.visible = active
	if _charge_sparks:
		_charge_sparks.emitting = active


func _on_wave_launched(origin: Vector3, dir: Vector3) -> void:
	if not is_inside_tree():
		return
	var fwd := Vector3(dir.x, 0.0, dir.z)
	if fwd.length_squared() < 0.0001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var wave := MeshInstance3D.new()
	wave.name = "GreatswordWave"
	wave.top_level = true
	wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wave.mesh = _build_crescent_mesh()
	var mat := ShaderMaterial.new()
	mat.shader = WAVE_SHADER
	mat.set_shader_parameter(&"intensity", 1.0)
	mat.set_shader_parameter(&"glow_boost", 2.2)
	wave.material_override = mat
	add_child(wave)
	wave.global_position = origin
	wave.look_at(origin + fwd, Vector3.UP)
	wave.rotate_object_local(Vector3.FORWARD, 0.18)
	var tween := wave.create_tween()
	tween.set_parallel(true)
	tween.tween_property(wave, "global_position", origin + fwd * WAVE_DISTANCE, WAVE_DURATION) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(v: float) -> void: mat.set_shader_parameter(&"intensity", v),
		1.0, 0.0, WAVE_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(wave.queue_free)


func _build_crescent_mesh() -> ArrayMesh:
	const SEGMENTS := 18
	const R_OUT := 1.95
	const R_IN := 1.05
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in SEGMENTS + 1:
		var t := float(i) / SEGMENTS
		var ang := lerpf(-PI * 0.40, PI * 0.40, t)
		var r_in := lerpf(R_OUT, R_IN, sin(t * PI))
		st.set_uv(Vector2(1.0, t))
		st.add_vertex(Vector3(sin(ang) * R_OUT, 0.0, -cos(ang) * R_OUT))
		st.set_uv(Vector2(0.15, t))
		st.add_vertex(Vector3(sin(ang) * r_in, 0.0, -cos(ang) * r_in))
	return st.commit()


func _process(delta: float) -> void:
	_update_drag()
	if _time < 0.0 and _points.is_empty():
		return
	var frozen := animator != null and animator.has_method(&"is_hit_stopped") and bool(animator.call(&"is_hit_stopped"))
	if not frozen:
		for p in _points:
			p.age += delta
		_points = _points.filter(func(p: Dictionary) -> bool: return p.age < p.life)
		if _time >= 0.0:
			_advance(delta)
	_rebuild()


func _advance(delta: float) -> void:
	_time += delta * (combat.swing_rate() if combat else 1.0)
	var s_idx := clampi(_step, 0, TRAIL_END.size() - 1)
	var contact: float = combat.gs_contact_time() if combat else 0.30
	if not _whooshed and _time >= contact - WHOOSH_LEAD:
		_whooshed = true
		whoosh.emit(clampi(_step, 0, 2))
	var end_t: float = _skill_trail_end if _skill_trail_end > 0.0 else TRAIL_END[s_idx]
	var start_t: float = 0.05 if _skill_trail_end > 0.0 else (contact - TRAIL_LEAD)
	if _time > end_t:
		_time = -1.0
		_skill_trail_end = -1.0
	elif _time >= start_t and _bone >= 0:
		var socket := _skeleton.global_transform * _skeleton.get_bone_global_pose(_bone)
		_points.append({"base": socket.origin, "dir": socket.basis.y.normalized(), "age": 0.0,
				"life": TRAIL_LIFE[s_idx], "start": _new_strip})
		_new_strip = false


func _rebuild() -> void:
	_mesh.clear_surfaces()
	for i in range(1, _points.size()):
		var a := _points[i - 1]
		var b := _points[i]
		if b.start:
			continue
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var mids: Array = []
		var n_pts := maxf(float(_points.size() - 1), 1.0)
		for s in SUBDIVISIONS + 1:
			var w := float(s) / SUBDIVISIONS
			var u := (float(i - 1) + w) / n_pts
			var base: Vector3 = (a.base as Vector3).lerp(b.base, w)
			var dir: Vector3 = (a.dir as Vector3).slerp(b.dir, w)
			var fade := pow(clampf(1.0 - lerpf(a.age / a.life, b.age / b.life, w), 0.0, 1.0), 1.5)
			mids.append([base + dir * BLADE_BASE, base + dir * lerpf(BLADE_BASE, BLADE_TIP, 0.7), base + dir * BLADE_TIP, fade, u])
		# hai dải (gốc -> giữa -> mũi); hình dáng do shader vẽ theo UV.y, COLOR.a chỉ mang độ mờ theo tuổi
		for m: Array in mids:
			_vertex(m[0], m[3], Vector2(float(m[4]), 0.0))
			_vertex(m[1], m[3], Vector2(float(m[4]), 0.7))
		_mesh.surface_end()
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for m: Array in mids:
			_vertex(m[1], m[3], Vector2(float(m[4]), 0.7))
			_vertex(m[2], m[3], Vector2(float(m[4]), 1.0))
		_mesh.surface_end()


func _vertex(at: Vector3, alpha: float, uv: Vector2) -> void:
	_mesh.surface_set_color(Color(1.0, 1.0, 1.0, alpha))
	_mesh.surface_set_uv(uv)
	_mesh.surface_add_vertex(at)
