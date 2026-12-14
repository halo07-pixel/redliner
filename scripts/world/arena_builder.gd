class_name ArenaBuilder
extends Node3D
## Dựng đấu trường theo `ArenaTheme`: nền đá tròn có viền, vòng cổ ngữ phát sáng quanh rìa sân,
## bậc thềm, cột đá (cột gãy nghiêng) và mảnh vỡ, núi xa, đuốc, đèn viền và hạt khí quyển.
## Toàn bộ node sinh ra nằm trong `_built_root` để `apply_theme` dựng lại sạch sẽ không rò rỉ.

@export var center: Vector3 = Vector3(0.0, 0.0, -6.0)
@export_range(10.0, 40.0, 0.5) var arena_radius: float = 24.0
@export_range(0, 20) var pillar_count: int = 10
@export_range(14.0, 40.0, 0.5) var pillar_ring_radius: float = 21.0
@export_range(0, 24) var mountain_count: int = 16
@export var mountain_ring_radius: Vector2 = Vector2(170.0, 260.0)
@export var seed_value: int = 7
@export var theme: ArenaTheme

const RIM_ENERGY := 0.5
## Đá: normal map + độ nhám biến thiên sinh từ noise (không cần asset ngoài).
const STONE_NORMAL_STRENGTH := 0.9
const STONE_BUMP := 7.0
const STONE_ROUGH_MIN := 0.62
const STONE_ROUGH_MAX := 1.0
## Đuốc: cột sắt + lửa hạt cộng tàn lửa.
const TORCH_POST_COLOR := Color(0.09, 0.08, 0.08)
const FLAME_PARTICLES := 22
const EMBER_PARTICLES := 8
const RUNE_MARKERS := 24
const AMBIENT_PARTICLE_COUNT := 90

var _rng := RandomNumberGenerator.new()
var _stone_material: StandardMaterial3D
var _torch_tweens: Array[Tween] = []
var _built_root: Node3D
var _active_theme: ArenaTheme


func _ready() -> void:
	apply_theme(theme)


func apply_theme(new_theme: ArenaTheme) -> void:
	theme = new_theme
	_active_theme = new_theme if new_theme != null else ArenaTheme.new()
	_clear_built()
	_rng.seed = seed_value
	_stone_material = _make_stone_material(_active_theme.stone_color)
	_built_root = Node3D.new()
	_built_root.name = "BuiltArena"
	add_child(_built_root)
	_build_floor()
	_build_rune_ring()
	_build_steps()
	_build_pillars()
	_build_mountains()
	_build_ambient_particles()
	_build_rim_light()


func _clear_built() -> void:
	for tween in _torch_tweens:
		if tween and tween.is_valid():
			tween.kill()
	_torch_tweens.clear()
	if _built_root and is_instance_valid(_built_root):
		remove_child(_built_root)
		_built_root.queue_free()
		_built_root = null


func _make_stone_material(color: Color) -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.04
	var texture := NoiseTexture2D.new()
	texture.noise = noise
	texture.seamless = true
	texture.width = 256
	texture.height = 256
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = texture
	var bump_noise := FastNoiseLite.new()
	bump_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	bump_noise.frequency = 0.09
	bump_noise.fractal_octaves = 4
	bump_noise.seed = 11
	var normal_texture := NoiseTexture2D.new()
	normal_texture.noise = bump_noise
	normal_texture.seamless = true
	normal_texture.as_normal_map = true
	normal_texture.bump_strength = STONE_BUMP
	normal_texture.width = 512
	normal_texture.height = 512
	mat.normal_enabled = true
	mat.normal_texture = normal_texture
	mat.normal_scale = STONE_NORMAL_STRENGTH
	var rough_noise := FastNoiseLite.new()
	rough_noise.frequency = 0.05
	rough_noise.seed = 23
	var rough_ramp := Gradient.new()
	rough_ramp.offsets = PackedFloat32Array([0.0, 1.0])
	rough_ramp.colors = PackedColorArray([Color(STONE_ROUGH_MIN, 0, 0), Color(STONE_ROUGH_MAX, 0, 0)])
	var rough_texture := NoiseTexture2D.new()
	rough_texture.noise = rough_noise
	rough_texture.color_ramp = rough_ramp
	rough_texture.seamless = true
	rough_texture.width = 256
	rough_texture.height = 256
	mat.roughness = 1.0
	mat.roughness_texture = rough_texture
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.35, 0.35, 0.35)
	return mat


func _build_floor() -> void:
	var disc := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = arena_radius
	mesh.bottom_radius = arena_radius
	mesh.height = 0.2
	mesh.radial_segments = 64
	disc.mesh = mesh
	disc.material_override = _make_stone_material(_active_theme.floor_color)
	disc.position = center + Vector3(0.0, -0.08, 0.0)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_built_root.add_child(disc)
	var rim := MeshInstance3D.new()
	var rim_mesh := CylinderMesh.new()
	rim_mesh.top_radius = arena_radius + 0.8
	rim_mesh.bottom_radius = arena_radius + 0.8
	rim_mesh.height = 0.5
	rim_mesh.radial_segments = 64
	rim.mesh = rim_mesh
	rim.material_override = _stone_material
	rim.position = center + Vector3(0.0, -0.2, 0.0)
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_built_root.add_child(rim)


## Vòng cổ ngữ phát sáng nhẹ quanh sân: vòng trong + vòng rìa và các phiến ký tự quanh chu vi.
func _build_rune_ring() -> void:
	var rune_mat := StandardMaterial3D.new()
	rune_mat.albedo_color = _active_theme.rune_glow_color
	rune_mat.emission_enabled = true
	rune_mat.emission = _active_theme.rune_glow_color
	rune_mat.emission_energy_multiplier = 2.2
	rune_mat.roughness = 0.25

	for r: float in [arena_radius - 0.65, arena_radius - 1.35, arena_radius * 0.54]:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = r - 0.14
		torus.outer_radius = r + 0.14
		torus.rings = 64
		torus.ring_segments = 12
		ring.mesh = torus
		ring.material_override = rune_mat
		ring.position = center + Vector3(0.0, 0.04, 0.0)
		ring.scale = Vector3(1.0, 0.15, 1.0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_built_root.add_child(ring)

	for marker_r: float in [arena_radius - 1.0, arena_radius * 0.54]:
		for i in RUNE_MARKERS:
			var angle := TAU * float(i) / float(RUNE_MARKERS)
			var glyph := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.52 if i % 2 == 0 else 0.26, 0.03, 0.22)
			glyph.mesh = box
			glyph.material_override = rune_mat
			glyph.position = center + Vector3(cos(angle) * marker_r, 0.035, sin(angle) * marker_r)
			glyph.rotation.y = -angle + PI * 0.5
			glyph.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_built_root.add_child(glyph)


## Bậc thềm đá thấp ở hai phía lối vào đấu trường.
func _build_steps() -> void:
	for dir_sign in [-1.0, 1.0]:
		for s in 3:
			var step_body := StaticBody3D.new()
			step_body.collision_layer = 1
			var w := 5.6 - float(s) * 0.8
			var h := 0.16
			var d := 1.1
			var step_pos := center + Vector3(0.0, float(s) * h * 0.5, dir_sign * (arena_radius - 0.5 + float(s) * 0.65))
			step_body.position = step_pos
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(w, h, d)
			mi.mesh = bm
			mi.material_override = _stone_material
			mi.position.y = h * 0.5
			step_body.add_child(mi)
			var col := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(w, h, d)
			col.shape = bs
			col.position.y = h * 0.5
			step_body.add_child(col)
			_built_root.add_child(step_body)


func _build_pillars() -> void:
	for i in pillar_count:
		var angle := TAU * (float(i) + _rng.randf_range(-0.25, 0.25)) / float(pillar_count)
		var radius := pillar_ring_radius + _rng.randf_range(-1.2, 1.5)
		var broken := _rng.randf() < 0.45
		var height := _rng.randf_range(3.0, 5.0) if broken else _rng.randf_range(7.0, 10.0)
		var width := _rng.randf_range(0.8, 1.2)
		var at := center + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		var tilt := Vector2(_rng.randf_range(-0.18, 0.18), _rng.randf_range(-0.18, 0.18)) if broken else Vector2.ZERO
		_add_pillar(at, width, height, angle, tilt)
		if broken:
			_add_rubble(at, angle)
		elif i % 3 == 0:
			_add_torch(at + Vector3(-cos(angle), 0.0, -sin(angle)) * (width + 0.4), 2.4)


func _add_pillar(at: Vector3, width: float, height: float, angle: float, tilt: Vector2) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = at
	body.rotation = Vector3(tilt.x, angle, tilt.y)
	_built_root.add_child(body)
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width * 2.0, height, width * 2.0)
	mesh_instance.mesh = mesh
	mesh_instance.material_override = _stone_material
	mesh_instance.position.y = height * 0.5
	body.add_child(mesh_instance)
	for y in [0.2, height - 0.2]:
		var cap := MeshInstance3D.new()
		var cap_mesh := BoxMesh.new()
		cap_mesh.size = Vector3(width * 2.5, 0.4, width * 2.5)
		cap.mesh = cap_mesh
		cap.material_override = _stone_material
		cap.position.y = y
		body.add_child(cap)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width * 2.0, height, width * 2.0)
	shape.shape = box
	shape.position.y = height * 0.5
	body.add_child(shape)


func _add_rubble(at: Vector3, angle: float) -> void:
	for k in 3:
		var block := StaticBody3D.new()
		block.collision_layer = 1
		var offset := Vector3(_rng.randf_range(-2.5, 2.5), 0.0, _rng.randf_range(-2.5, 2.5))
		block.position = at + offset
		block.rotation = Vector3(0.0, _rng.randf() * TAU + angle, 0.0)
		var size := Vector3(_rng.randf_range(0.6, 1.4), _rng.randf_range(0.4, 0.9), _rng.randf_range(0.6, 1.4))
		var mesh_instance := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh_instance.mesh = mesh
		mesh_instance.material_override = _stone_material
		mesh_instance.position.y = size.y * 0.5
		block.add_child(mesh_instance)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		shape.position.y = size.y * 0.5
		block.add_child(shape)
		_built_root.add_child(block)


## Đuốc: bóng lửa phát sáng cộng đèn ấm nhấp nháy bằng Tween (không dùng _process).
func _add_torch(at: Vector3, height: float) -> void:
	var torch_color := _active_theme.torch_color
	var flame := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.18
	mesh.height = 0.36
	flame.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = torch_color
	flame.material_override = mat
	flame.position = at + Vector3(0.0, height, 0.0)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_built_root.add_child(flame)
	_add_torch_post(at, height)
	_add_flame_particles(flame, torch_color)
	var light := OmniLight3D.new()
	light.light_color = torch_color
	light.omni_range = 11.0
	light.light_energy = 2.0
	light.shadow_enabled = false
	flame.add_child(light)
	var tween := create_tween().set_loops()
	tween.tween_property(light, "light_energy", _rng.randf_range(1.4, 1.8), _rng.randf_range(0.18, 0.3))
	tween.tween_property(light, "light_energy", _rng.randf_range(2.1, 2.6), _rng.randf_range(0.18, 0.3))
	_torch_tweens.append(tween)


## Cột sắt đỡ đuốc, để ngọn lửa không lơ lửng giữa không trung.
func _add_torch_post(at: Vector3, height: float) -> void:
	var post := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.05
	mesh.bottom_radius = 0.08
	mesh.height = height
	post.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = TORCH_POST_COLOR
	mat.metallic = 0.6
	mat.roughness = 0.5
	post.material_override = mat
	post.position = at + Vector3(0.0, height * 0.5 - 0.05, 0.0)
	_built_root.add_child(post)


## Lửa bằng hạt cộng sáng bay lên + vài tàn lửa; gắn vào bóng lửa nên theo vị trí đuốc.
func _add_flame_particles(flame: Node3D, torch_color: Color) -> void:
	var flame_particles := _make_fire_particles(FLAME_PARTICLES, 0.6, 0.42, torch_color, 0.9, 0.0)
	flame_particles.position = Vector3(0.0, 0.05, 0.0)
	flame.add_child(flame_particles)
	var ember_tint := torch_color.lerp(Color.WHITE, 0.35)
	var embers := _make_fire_particles(EMBER_PARTICLES, 1.4, 0.07, ember_tint, 1.8, 25.0)
	embers.position = Vector3(0.0, 0.1, 0.0)
	flame.add_child(embers)


func _make_fire_particles(amount: int, lifetime: float, size: float, color: Color,
		speed: float, spread: float) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = lifetime
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-2.0, -1.0, -2.0), Vector3(4.0, 5.0, 4.0))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 12.0 + spread
	pm.initial_velocity_min = speed * 0.6
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0.0, 0.4, 0.0)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.1
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 0.35, 0.1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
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
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = texture
	mat.albedo_color = color
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = mat
	particles.draw_pass_1 = quad
	return particles


## Hạt khí quyển bay lơ lửng toàn sân theo màu chủ đề (tro tàn / tuyết / sương).
func _build_ambient_particles() -> void:
	var particles := GPUParticles3D.new()
	particles.name = "AmbientParticles"
	particles.amount = AMBIENT_PARTICLE_COUNT
	particles.lifetime = 5.0
	particles.preprocess = 2.5
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.position = center + Vector3(0.0, 3.5, 0.0)
	particles.visibility_aabb = AABB(
		Vector3(-arena_radius, -4.0, -arena_radius),
		Vector3(arena_radius * 2.0, 12.0, arena_radius * 2.0)
	)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(arena_radius * 0.9, 3.2, arena_radius * 0.9)
	pm.direction = Vector3(0.15, 0.4, 0.05)
	pm.spread = 45.0
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.75
	pm.gravity = Vector3(0.0, 0.06, 0.0)
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	particles.process_material = pm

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
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = tex
	mat.albedo_color = _active_theme.ambient_particle_color
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.14)
	quad.material = mat
	particles.draw_pass_1 = quad
	_built_root.add_child(particles)


func _build_mountains() -> void:
	var near_col := _active_theme.stone_color.darkened(0.65)
	var far_col := _active_theme.fog_color
	for i in mountain_count:
		var angle := TAU * (float(i) + _rng.randf_range(-0.3, 0.3)) / float(mountain_count)
		var distance := _rng.randf_range(mountain_ring_radius.x, mountain_ring_radius.y)
		var haze := inverse_lerp(mountain_ring_radius.x, mountain_ring_radius.y, distance)
		var mesh := CylinderMesh.new()
		mesh.top_radius = _rng.randf_range(0.0, 6.0)
		mesh.bottom_radius = _rng.randf_range(35.0, 70.0)
		mesh.height = _rng.randf_range(45.0, 95.0)
		mesh.radial_segments = 7
		var mountain := MeshInstance3D.new()
		mountain.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = near_col.lerp(far_col, haze * 0.8 + 0.1)
		mountain.material_override = mat
		mountain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mountain.position = center + Vector3(cos(angle) * distance, mesh.height * 0.5 - 2.0, sin(angle) * distance)
		mountain.rotation.y = _rng.randf() * TAU
		_built_root.add_child(mountain)


## Đèn viền chiếu từ phía boss về phía camera: viền sáng quanh hai nhân vật, tách khỏi nền.
func _build_rim_light() -> void:
	var rim := DirectionalLight3D.new()
	rim.light_color = _active_theme.sky_horizon_color.lerp(Color.WHITE, 0.45)
	rim.light_energy = RIM_ENERGY
	rim.shadow_enabled = false
	_built_root.add_child(rim)
	rim.look_at_from_position(Vector3.ZERO, Vector3(0.0, -0.35, 1.0), Vector3.UP)
