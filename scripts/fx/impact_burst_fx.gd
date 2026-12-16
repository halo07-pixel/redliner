class_name ImpactBurstFx
extends Node3D
## Hiệu ứng nổ va chạm 3D theo quy chuẩn redliner-vfx (tham chiếu 1.mp4):
## - Starburst 3D gai sắc nét nở bật (ease_out_back) ở điểm va chạm
## - Blast Shock Disc mở rộng theo pháp tuyến va chạm
## - Smoke Plume dày màu xám ấm (BLEND_MODE_MIX, không cháy bloom) ôm mặt sàn
## Chỉ nghe signal hoặc nhận lệnh hiển thị, không can thiệp logic gameplay.

const RING_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.9, 0.5, 1.0);
uniform float alpha = 1.0;
uniform float progress = 0.0;
void fragment() {
	vec2 c = UV - vec2(0.5);
	float r = length(c) * 2.0;
	float ang = atan(c.y, c.x);
	float wobble = 0.04 * sin(ang * 12.0 + progress * 8.0);
	float ring = smoothstep(0.54 + wobble, 0.80 + wobble, r) * (1.0 - smoothstep(0.88 + wobble, 1.0, r));
	ALBEDO = tint.rgb * ring * alpha * 1.9;
	ALPHA = 1.0;
}
"""

const MAX_ACTIVE_BURSTS := 24

var _ring_shader: Shader
var _star_mesh_cache: Dictionary = {}
var _bursts: Array[Dictionary] = []
var _smoke_pool: Array[GPUParticles3D] = []
var _smoke_idx: int = 0


func _ready() -> void:
	top_level = true
	add_to_group(&"impact_burst_fx")
	_ring_shader = Shader.new()
	_ring_shader.code = RING_SHADER_CODE
	_build_smoke_pool()
	set_process(false)


func _build_smoke_pool() -> void:
	for i in 6:
		var p := GPUParticles3D.new()
		p.top_level = true
		p.local_coords = false
		p.one_shot = true
		p.explosiveness = 0.92
		p.emitting = false
		p.amount = 28
		p.lifetime = 0.95
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.visibility_aabb = AABB(Vector3(-12.0, -2.0, -12.0), Vector3(24.0, 10.0, 24.0))

		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_radius = 1.2
		pm.emission_ring_inner_radius = 0.2
		pm.emission_ring_height = 0.2
		pm.direction = Vector3.UP
		pm.spread = 78.0
		pm.initial_velocity_min = 1.6
		pm.initial_velocity_max = 4.2
		pm.gravity = Vector3(0.0, 0.45, 0.0)
		pm.damping_min = 2.4
		pm.damping_max = 4.2
		pm.scale_min = 0.75
		pm.scale_max = 1.85
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.18, 1.0])
		grad.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.58), Color(1, 1, 1, 0)])
		var ramp := GradientTexture1D.new()
		ramp.gradient = grad
		pm.color_ramp = ramp
		p.process_material = pm

		var soft := Gradient.new()
		soft.offsets = PackedFloat32Array([0.0, 0.65, 1.0])
		soft.colors = PackedColorArray([Color(0.75, 0.73, 0.71, 0.65), Color(0.60, 0.58, 0.57, 0.35), Color(0.5, 0.5, 0.5, 0.0)])
		var tex := GradientTexture2D.new()
		tex.gradient = soft
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 48
		tex.height = 48
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.albedo_texture = tex
		mat.vertex_color_use_as_albedo = true
		var quad := QuadMesh.new()
		quad.size = Vector2(1.15, 1.15)
		quad.material = mat
		p.draw_pass_1 = quad
		add_child(p)
		_smoke_pool.append(p)


func spawn_starburst(pos: Vector3, color_main: Color, color_accent: Color,
		scale_size: float = 2.2, seed_val: int = 1) -> void:
	if not is_inside_tree():
		return
	_enforce_cap()
	var root_node := Node3D.new()
	root_node.top_level = true
	add_child(root_node)
	root_node.global_position = pos
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	if cam and is_instance_valid(cam):
		var look_dir := cam.global_position - pos
		if look_dir.length_squared() > 0.001:
			root_node.look_at(cam.global_position, Vector3.UP)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val + 17
	root_node.rotate_object_local(Vector3.FORWARD, rng.randf() * TAU)

	var blades := MeshInstance3D.new()
	blades.mesh = _get_star_mesh(seed_val % 4)
	blades.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var blade_mat := StandardMaterial3D.new()
	blade_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blade_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	blade_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	blade_mat.albedo_color = Color(color_main.r * 1.1, color_main.g * 1.1, color_main.b * 1.1, 0.95)
	blade_mat.emission_enabled = true
	blade_mat.emission = color_accent
	blade_mat.emission_energy_multiplier = 1.85
	blades.material_override = blade_mat
	root_node.add_child(blades)

	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.28
	sm.height = 0.56
	sm.radial_segments = 10
	sm.rings = 6
	core.mesh = sm
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	core_mat.albedo_color = Color(color_accent.r, color_accent.g, color_accent.b, 0.95)
	core_mat.emission_enabled = true
	core_mat.emission = color_accent
	core_mat.emission_energy_multiplier = 2.2
	core.material_override = core_mat
	root_node.add_child(core)

	root_node.scale = Vector3.ONE * 0.15
	_bursts.append({
		"kind": &"star",
		"node": root_node,
		"mats": [blade_mat, core_mat],
		"target_scale": maxf(scale_size, 0.6),
		"age": 0.0,
		"duration": 0.22,
	})
	set_process(true)


func spawn_shock_disc(pos: Vector3, normal: Vector3, radius: float, color: Color) -> void:
	if not is_inside_tree():
		return
	_enforce_cap()
	var mat := ShaderMaterial.new()
	mat.shader = _ring_shader
	mat.set_shader_parameter(&"tint", color)
	mat.set_shader_parameter(&"alpha", 1.0)
	mat.set_shader_parameter(&"progress", 0.0)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	add_child(mi)

	var n := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	var basis := Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.RIGHT, -PI * 0.5)
	mi.global_transform = Transform3D(basis.scaled(Vector3.ONE * 0.4), pos + n * 0.08)

	_bursts.append({
		"kind": &"disc",
		"node": mi,
		"mat": mat,
		"basis": basis,
		"pos": pos + n * 0.08,
		"target_scale": maxf(radius * 2.0, 1.5),
		"age": 0.0,
		"duration": 0.34,
	})
	set_process(true)


func spawn_ground_smoke(pos: Vector3, radius: float = 2.4, tint: Color = Color(0.68, 0.66, 0.64, 0.62)) -> void:
	if _smoke_pool.is_empty() or not is_inside_tree():
		return
	var p := _smoke_pool[_smoke_idx]
	_smoke_idx = (_smoke_idx + 1) % _smoke_pool.size()
	p.global_position = pos + Vector3.UP * 0.18
	var pm := p.process_material as ParticleProcessMaterial
	if pm:
		pm.emission_ring_radius = maxf(radius * 0.55, 0.5)
		pm.initial_velocity_max = clampf(radius * 1.4, 2.5, 6.5)
	var qm := p.draw_pass_1 as QuadMesh
	if qm and qm.material is StandardMaterial3D:
		(qm.material as StandardMaterial3D).albedo_color = tint
	p.restart()
	p.emitting = true


func clear_active() -> void:
	for b in _bursts:
		var node := b.get("node") as Node
		if is_instance_valid(node):
			node.queue_free()
	_bursts.clear()
	for p in _smoke_pool:
		if is_instance_valid(p):
			p.emitting = false
	set_process(false)


func active_count() -> int:
	return _bursts.size()


func _process(delta: float) -> void:
	for i in range(_bursts.size() - 1, -1, -1):
		var b: Dictionary = _bursts[i]
		b["age"] = float(b["age"]) + delta
		var age: float = b["age"]
		var dur: float = b["duration"]
		var node := b["node"] as Node3D
		if age >= dur or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_bursts.remove_at(i)
			continue
		var t := clampf(age / dur, 0.0, 1.0)
		if b["kind"] == &"star":
			var pop_t := clampf(age / 0.055, 0.0, 1.0)
			var out_t := clampf((age - 0.055) / maxf(dur - 0.055, 0.05), 0.0, 1.0)
			var scl := lerpf(0.2, float(b["target_scale"]), SpellCurves.ease_out_back(pop_t, 1.25)) * (1.0 - 0.35 * out_t)
			node.scale = Vector3.ONE * maxf(scl, 0.05)
			var alpha := 1.0 - pow(out_t, 1.6)
			for m: StandardMaterial3D in b["mats"]:
				m.albedo_color.a = alpha
		else:
			var scl := lerpf(0.4, float(b["target_scale"]), SpellCurves.ease_out_cubic(t))
			var basis: Basis = b["basis"]
			node.global_transform = Transform3D(basis.scaled(Vector3.ONE * scl), b["pos"])
			var mat := b["mat"] as ShaderMaterial
			mat.set_shader_parameter(&"alpha", 1.0 - pow(t, 1.5))
			mat.set_shader_parameter(&"progress", t)
	if _bursts.is_empty():
		set_process(false)


func _enforce_cap() -> void:
	while _bursts.size() >= MAX_ACTIVE_BURSTS:
		var oldest: Dictionary = _bursts[0]
		var node := oldest.get("node") as Node
		if is_instance_valid(node):
			node.queue_free()
		_bursts.remove_at(0)


func _get_star_mesh(variant: int) -> ArrayMesh:
	if _star_mesh_cache.has(variant):
		return _star_mesh_cache[variant] as ArrayMesh
	var rng := RandomNumberGenerator.new()
	rng.seed = 400 + variant * 31
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spikes := 10
	for i in spikes:
		var ang := TAU * float(i) / float(spikes) + rng.randf_range(-0.14, 0.14)
		var len_spike := rng.randf_range(0.85, 1.45) if i % 2 == 0 else rng.randf_range(0.55, 0.95)
		var half_w := rng.randf_range(0.055, 0.11)
		var z_tilt := rng.randf_range(-0.22, 0.22)
		var dir := Vector3(cos(ang), sin(ang), z_tilt).normalized()
		var side := Vector3(-sin(ang), cos(ang), 0.0).normalized() * half_w
		var tip := dir * len_spike
		var mid := dir * (len_spike * 0.22)
		var base := dir * 0.05
		st.add_vertex(base)
		st.add_vertex(mid + side)
		st.add_vertex(tip)
		st.add_vertex(base)
		st.add_vertex(tip)
		st.add_vertex(mid - side)
	st.generate_normals()
	var mesh := st.commit()
	_star_mesh_cache[variant] = mesh
	return mesh
