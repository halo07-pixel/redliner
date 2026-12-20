class_name ElementalFxMaterials
extends RefCounted
## Dựng material, mesh và hạt dùng chung cho ElementalSpellFx. Không giữ state, chỉ trả về node/resource mới.

const CIRCLE_SHADER := preload("res://shaders/spell_circle.gdshader")
const NOVA_SHADER := preload("res://shaders/nova_blast.gdshader")
const SLASH_SHADER := preload("res://shaders/slash_blade.gdshader")
const BLACK_HOLE_SHADER := preload("res://shaders/black_hole.gdshader")
const STRIKE_SHADER := preload("res://shaders/strike_bolt.gdshader")
const ICE_SHADER := preload("res://shaders/ice_pillar.gdshader")
const SIPHON_SHADER := preload("res://shaders/siphon_field.gdshader")

# Giá trị `kind` của shaders/nova_blast.gdshader.
## Hạt dùng chung (`make_particles`): dải màu theo tuổi 0..1 và co nhỏ.
const PARTICLE_FADE_IN := 0.15  # tuổi lúc hạt hiện rõ hẳn
const PARTICLE_COOL_START := 0.45  # từ đây hạt nguội dần
const PARTICLE_HOT_BOOST := 1.25  # HDR lõi sáng lúc mới sinh (chỉ nhẹ, ngưỡng bloom `glow_hdr_threshold = 1.2`)
const PARTICLE_MID_ALPHA := 0.85
const PARTICLE_COOL_END := Color(0.55, 0.5, 0.55, 0.0)
const PARTICLE_END_SCALE := 0.2  # tỉ lệ kích thước lúc hạt tàn
## Đuôi ruy-băng (`make_trail_particles`).
const TRAIL_WIDTH_RATIO := 0.9
const TRAIL_SECTIONS := 4
const TRAIL_SECTION_LENGTH := 0.05
const NOVA_KIND_SHOCK := 0
const NOVA_KIND_FLAME := 1
const NOVA_KIND_DOME := 2

# Giá trị `kind` của shaders/black_hole.gdshader.
const BLACK_HOLE_KIND_RIM := 0
const BLACK_HOLE_KIND_DISC := 1


static func make_circle_quad(art: Texture2D, radius: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(radius * 2.0, radius * 2.0)
	quad.orientation = PlaneMesh.FACE_Y
	var mesh := MeshInstance3D.new()
	mesh.mesh = quad
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = CIRCLE_SHADER
	mat.set_shader_parameter("art", art)
	mat.set_shader_parameter("sweep_strength", 0.25)
	mat.set_shader_parameter("scan_strength", 0.0)
	mesh.material_override = mat
	return mesh


static func tint_circle(mat: ShaderMaterial, main_c: Color, accent_c: Color, intensity: float) -> void:
	mat.set_shader_parameter("tint", main_c)
	mat.set_shader_parameter("accent", accent_c)
	mat.set_shader_parameter("intensity", intensity)
	mat.set_shader_parameter("reveal", 1.0)
	mat.set_shader_parameter("dissolve", 0.0)


static func additive_mat(color: Color, emission_energy: float, alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = emission_energy
	return mat


## Trường hút (SIPHON): vệt xoắn chảy vào tâm + sóng nhịp hút (`pulse`).
static func make_siphon_material(main_c: Color, accent_c: Color, seed_value: float, intensity: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SIPHON_SHADER
	mat.set_shader_parameter("tint", main_c)
	mat.set_shader_parameter("accent", accent_c)
	mat.set_shader_parameter("seed", seed_value)
	mat.set_shader_parameter("intensity", intensity)
	mat.set_shader_parameter("pulse", 0.0)
	mat.set_shader_parameter("fade", 1.0)
	return mat


## Cột băng (PRISON): shader ice_pillar (thủy tinh + viền Fresnel + vết nứt sáng).
static func make_ice_material(main_c: Color, accent_c: Color, seed_value: float, pillar_height: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = ICE_SHADER
	mat.set_shader_parameter("tint", main_c)
	mat.set_shader_parameter("accent", accent_c)
	mat.set_shader_parameter("seed", seed_value)
	mat.set_shader_parameter("pillar_height", pillar_height)
	mat.set_shader_parameter("intensity", 1.0)
	mat.set_shader_parameter("fade", 1.0)
	return mat


## `radius` ở đầu `a` (phía trên), `radius_b` ở đầu `b` (phía dưới); mặc định (< 0) bằng `radius`.
static func make_segment(a: Vector3, b: Vector3, radius: float, mat: Material, radius_b: float = -1.0) -> MeshInstance3D:
	var diff := b - a
	var length := maxf(diff.length(), 0.05)
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius_b if radius_b >= 0.0 else radius
	cyl.height = length
	cyl.radial_segments = 8
	var mesh := MeshInstance3D.new()
	mesh.mesh = cyl
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mid := (a + b) * 0.5
	var dir := diff.normalized()
	var basis := Basis.looking_at(dir, Vector3.RIGHT if absf(dir.dot(Vector3.UP)) > 0.98 else Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
	mesh.transform = Transform3D(basis, mid)
	return mesh


static func make_crescent_mesh(width: float, depth: float, thickness: float, height: float = 0.12) -> ArrayMesh:
	var segments := 14
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_w := width * 0.5
	var verts_front_top: Array[Vector3] = []
	var verts_front_bot: Array[Vector3] = []
	var verts_back: Array[Vector3] = []
	for i in segments + 1:
		var t := float(i) / float(segments)
		var u := t * 2.0 - 1.0  # -1..1
		var arch := (1.0 - u * u)
		var x := u * half_w
		var z_front := -arch * depth
		var z_back := z_front + thickness * (0.25 + 0.75 * arch)
		var h := height * arch
		verts_front_top.append(Vector3(x, h, z_front))
		verts_front_bot.append(Vector3(x, -h, z_front))
		verts_back.append(Vector3(x, 0.0, z_back))
	# UV: x chạy dọc lưỡi (0..1), y = 0 ở mép trước sắc, 1 ở mép sau; shader slash_blade đọc theo đó.
	for i in segments:
		var u0 := float(i) / float(segments)
		var u1 := float(i + 1) / float(segments)
		# Mặt trên
		_uv_vertex(st, verts_front_top[i], u0, 0.0)
		_uv_vertex(st, verts_front_top[i + 1], u1, 0.0)
		_uv_vertex(st, verts_back[i + 1], u1, 1.0)
		_uv_vertex(st, verts_front_top[i], u0, 0.0)
		_uv_vertex(st, verts_back[i + 1], u1, 1.0)
		_uv_vertex(st, verts_back[i], u0, 1.0)
		# Mặt dưới
		_uv_vertex(st, verts_front_bot[i], u0, 0.0)
		_uv_vertex(st, verts_back[i + 1], u1, 1.0)
		_uv_vertex(st, verts_front_bot[i + 1], u1, 0.0)
		_uv_vertex(st, verts_front_bot[i], u0, 0.0)
		_uv_vertex(st, verts_back[i], u0, 1.0)
		_uv_vertex(st, verts_back[i + 1], u1, 1.0)
	st.generate_normals()
	return st.commit()


static func _uv_vertex(st: SurfaceTool, v: Vector3, u: float, w: float) -> void:
	st.set_uv(Vector2(u, w))
	st.add_vertex(v)


## Hạt chung: hiện nhanh, co nhỏ dần về `PARTICLE_END_SCALE` và nguội từ lõi sáng sang tối theo tuổi
## (giữ nguyên số hạt, hình học và vật liệu quad; chỉ thêm `scale_curve` và dải màu theo tuổi).
static func make_particles(amount: int, lifetime: float, size: float, color: Color, radius: float, speed_up: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.emitting = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-12, -4, -12), Vector3(24, 16, 24))
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	proc.emission_ring_axis = Vector3.UP
	proc.emission_ring_height = 0.25
	proc.emission_ring_radius = radius
	proc.emission_ring_inner_radius = radius * 0.15
	proc.direction = Vector3.UP
	proc.spread = 35.0
	proc.initial_velocity_min = speed_up * 0.45
	proc.initial_velocity_max = speed_up
	proc.gravity = Vector3.ZERO
	proc.scale_min = 0.6
	proc.scale_max = 1.4
	proc.color = color
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, PARTICLE_FADE_IN, PARTICLE_COOL_START, 1.0])
	grad.colors = PackedColorArray([
		Color(PARTICLE_HOT_BOOST, PARTICLE_HOT_BOOST, PARTICLE_HOT_BOOST, 0.0),
		Color(PARTICLE_HOT_BOOST, PARTICLE_HOT_BOOST, PARTICLE_HOT_BOOST, 1.0),
		Color(1, 1, 1, PARTICLE_MID_ALPHA),
		PARTICLE_COOL_END,
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	ramp.use_hdr = true
	proc.color_ramp = ramp
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, PARTICLE_END_SCALE))
	var shrink_tex := CurveTexture.new()
	shrink_tex.curve = shrink
	proc.scale_curve = shrink_tex
	p.process_material = proc

	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var soft := Gradient.new()
	soft.offsets = PackedFloat32Array([0.0, 1.0])
	soft.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = soft
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	mat.albedo_texture = tex
	quad.material = mat
	p.draw_pass_1 = quad
	return p


## Hạt có đuôi ruy-băng (tia lửa SLASH/STRIKE): như `make_particles` nhưng vẽ bằng `RibbonTrailMesh`.
## `trail_lifetime` là độ dài đuôi tính bằng giây (nhỏ hơn `lifetime`).
static func make_trail_particles(amount: int, lifetime: float, size: float, color: Color, radius: float, speed_up: float, trail_lifetime: float) -> GPUParticles3D:
	var p := make_particles(amount, lifetime, size, color, radius, speed_up)
	p.trail_enabled = true
	p.trail_lifetime = minf(trail_lifetime, lifetime)
	var old_quad := p.draw_pass_1 as QuadMesh
	var mat := old_quad.material as StandardMaterial3D
	mat.use_particle_trails = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = null
	var taper := Curve.new()
	taper.add_point(Vector2(0.0, 1.0))
	taper.add_point(Vector2(1.0, 0.0))
	var ribbon := RibbonTrailMesh.new()
	ribbon.size = size * TRAIL_WIDTH_RATIO
	ribbon.sections = TRAIL_SECTIONS
	ribbon.section_length = TRAIL_SECTION_LENGTH
	ribbon.curve = taper
	ribbon.material = mat
	p.draw_pass_1 = ribbon
	return p


static func make_light(color: Color, energy: float, light_range: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.shadow_enabled = false
	return l


## Vật liệu NOVA theo lớp (`kind` = NOVA_KIND_*); màu suy ra từ cặp màu hệ của SpellSkill.
static func make_nova_material(kind: int, main_c: Color, accent_c: Color, seed_value: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = NOVA_SHADER
	mat.set_shader_parameter("kind", kind)
	mat.set_shader_parameter("tint", main_c)
	mat.set_shader_parameter("accent", accent_c)
	mat.set_shader_parameter("seed", seed_value)
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("intensity", 1.0)
	mat.set_shader_parameter("fade", 1.0)
	return mat


## Quad nằm ngang (FACE_Y) kích thước 2 * radius gắn sẵn material, không đổ bóng.
static func make_flat_quad(radius: float, mat: Material) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(radius * 2.0, radius * 2.0)
	quad.orientation = PlaneMesh.FACE_Y
	var mesh := MeshInstance3D.new()
	mesh.mesh = quad
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.material_override = mat
	return mesh


## Vật liệu lưỡi kiếm khí (SLASH). `heat_scale` 1.0 = lưỡi chính (tới lõi sáng), thấp hơn = quầng ngoài (chỉ tối -> giữa).
static func make_slash_material(main_c: Color, accent_c: Color, seed_value: float, heat_scale: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SLASH_SHADER
	mat.set_shader_parameter("tint", main_c)
	mat.set_shader_parameter("accent", accent_c)
	mat.set_shader_parameter("seed", seed_value)
	mat.set_shader_parameter("heat_scale", heat_scale)
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("intensity", 1.0)
	mat.set_shader_parameter("fade", 1.0)
	return mat


## Vật liệu Hố Đen theo lớp (`kind` = BLACK_HOLE_KIND_*). `inner_radius`: bán kính lõi / bán kính quad đĩa (chỉ lớp DISC dùng).
static func make_black_hole_material(kind: int, main_c: Color, accent_c: Color, seed_value: float, inner_radius: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = BLACK_HOLE_SHADER
	mat.set_shader_parameter("kind", kind)
	mat.set_shader_parameter("tint", main_c)
	mat.set_shader_parameter("accent", accent_c)
	mat.set_shader_parameter("seed", seed_value)
	mat.set_shader_parameter("inner_radius", inner_radius)
	mat.set_shader_parameter("pulse", 0.0)
	mat.set_shader_parameter("intensity", 1.0)
	mat.set_shader_parameter("fade", 1.0)
	return mat


## Vật liệu tia sét (STRIKE). `heat_scale` 1.0 = lõi tia (tới lõi sáng), thấp hơn = quầng ngoài (chỉ tối -> giữa).
static func make_strike_material(main_c: Color, accent_c: Color, seed_value: float, heat_scale: float, intensity: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = STRIKE_SHADER
	mat.set_shader_parameter("tint", main_c)
	mat.set_shader_parameter("accent", accent_c)
	mat.set_shader_parameter("seed", seed_value)
	mat.set_shader_parameter("heat_scale", heat_scale)
	mat.set_shader_parameter("intensity", intensity)
	mat.set_shader_parameter("fade", 1.0)
	return mat
