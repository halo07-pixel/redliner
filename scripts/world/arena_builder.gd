class_name ArenaBuilder
extends Node3D

signal prop_spawned(prop: DestructibleProp)
## Dựng 3 đấu trường hoành tráng theo `ArenaTheme.Layout`:
## - TWILIGHT_RUINS (r = 44 m): Đấu trường cổ 2 tầng, 6 đại trụ phá hủy được (`DestructibleProp`), 4 cổng vòm gãy.
## - FROST_SANCTUM (r = 46 m): Hồ băng phản chiếu, 4 bệ băng cao có dốc leo, 6 khối tinh thể băng phá hủy được, tháp băng chọc trời.
## - EMBER_CITADEL (r = 48 m): Pháo đài bazan mạch dung nham, 6 bệ không chiến đa tầng (+3.6 m & +6.4 m) cho Phong Thăng, tường thành & hỏa đài.
## Toàn bộ node sinh ra nằm trong `_built_root` để `apply_theme` dựng lại sạch sẽ không rò rỉ.

@export var center: Vector3 = Vector3(0.0, 0.0, -6.0)
@export_range(10.0, 75.0, 0.5) var arena_radius: float = 44.0
@export_range(0, 24) var mountain_count: int = 18
@export var mountain_ring_radius: Vector2 = Vector2(165.0, 320.0)
@export var seed_value: int = 7
@export var theme: ArenaTheme

const RIM_ENERGY := 0.62
const STONE_NORMAL_STRENGTH := 0.9
const STONE_BUMP := 7.0
const STONE_ROUGH_MIN := 0.60
const STONE_ROUGH_MAX := 1.0
const TORCH_POST_COLOR := Color(0.09, 0.08, 0.08)
const FLAME_PARTICLES := 24
const EMBER_PARTICLES := 10
const RUNE_MARKERS := 32
const AMBIENT_PARTICLE_COUNT := 130
const TWILIGHT_INNER_RADIUS := 23.5
const TWILIGHT_TERRACE_HEIGHT := 0.48

var _rng := RandomNumberGenerator.new()
var _stone_material: StandardMaterial3D
var _floor_material: StandardMaterial3D
var _rune_material: StandardMaterial3D
var _secondary_glow_material: StandardMaterial3D
var _torch_tweens: Array[Tween] = []
var _built_root: Node3D
var _active_theme: ArenaTheme
var _ground_cached: bool = false
var _default_ground_shape: Shape3D
var _default_ground_col_pos: Vector3 = Vector3.ZERO


func _ready() -> void:
	apply_theme(theme)


func active_radius() -> float:
	if _active_theme != null and _active_theme.arena_radius > 0.0:
		return _active_theme.arena_radius
	return arena_radius


func apply_theme(new_theme: ArenaTheme) -> void:
	theme = new_theme
	_active_theme = new_theme if new_theme != null else ArenaTheme.new()
	_clear_built()
	_rng.seed = seed_value
	_stone_material = _make_stone_material(_active_theme.stone_color)
	_floor_material = _make_floor_material()
	_rune_material = _make_glow_material(_active_theme.rune_glow_color, 2.2)
	_secondary_glow_material = _make_glow_material(_active_theme.secondary_glow_color, 2.5)
	_built_root = Node3D.new()
	_built_root.name = "BuiltArena"
	add_child(_built_root)

	var radius := active_radius()
	_sync_theme_ground_and_chasm(radius)
	_build_floor(radius)
	_build_rune_rings(radius)
	match _active_theme.layout:
		ArenaTheme.Layout.FROST_SANCTUM:
			_build_frost_sanctum(radius)
		ArenaTheme.Layout.EMBER_CITADEL:
			_build_ember_citadel(radius)
		_:
			TwilightRuinsLayout.build_ruins(self, radius)
			TwilightRuinsLayout.build_chasm(self, radius)
	_build_horizon_megastructures(radius)
	_build_ambient_particles(radius)
	_build_rim_light()


func _sync_theme_ground_and_chasm(radius: float) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var ground := parent.get_node_or_null("Ground") as StaticBody3D
	if ground == null:
		return
	var ground_mesh := ground.get_node_or_null("Mesh") as MeshInstance3D
	var ground_col := ground.get_node_or_null("Collision") as CollisionShape3D
	if not _ground_cached and ground_col:
		_ground_cached = true
		_default_ground_shape = ground_col.shape
		_default_ground_col_pos = ground_col.position
	if _active_theme.layout == ArenaTheme.Layout.TWILIGHT_RUINS:
		if ground_mesh:
			ground_mesh.visible = false
		if ground_col:
			var cyl := CylinderShape3D.new()
			cyl.radius = radius + 0.35
			cyl.height = 1.0
			ground_col.shape = cyl
			ground_col.position = center + Vector3(0.0, -0.5, 0.0)
	else:
		if ground_mesh:
			ground_mesh.visible = true
		if ground_col and _default_ground_shape:
			ground_col.shape = _default_ground_shape
			ground_col.position = _default_ground_col_pos


func _clear_built() -> void:
	for tween in _torch_tweens:
		if tween and tween.is_valid():
			tween.kill()
	_torch_tweens.clear()
	if _built_root and is_instance_valid(_built_root):
		remove_child(_built_root)
		_built_root.queue_free()
		_built_root = null


# ------------------------------------------------------------ vật liệu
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
	mat.uv1_scale = Vector3(0.32, 0.32, 0.32)
	return mat


## Sàn tối hơn đá dựng: dưới nắng chếch vẫn giữ nền trầm cho nhân vật nổi lên.
const FLOOR_DARKEN := 0.5


func _make_floor_material() -> StandardMaterial3D:
	var mat := _make_stone_material(_active_theme.floor_color.darkened(FLOOR_DARKEN))
	# Sàn nhám, ít lóa để bóng đổ đọc rõ (băng ở dưới tự hạ độ nhám).
	mat.roughness = 0.92
	mat.metallic_specular = 0.35
	if _active_theme.layout == ArenaTheme.Layout.FROST_SANCTUM:
		mat.roughness_texture = null
		mat.roughness = 0.65
		mat.metallic = 0.0
	elif _active_theme.layout == ArenaTheme.Layout.EMBER_CITADEL:
		mat.metallic = 0.10
	return mat


func _make_glow_material(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.roughness = 0.25
	return mat


# ------------------------------------------------------------ nền chung & cổ ngữ
func _build_floor(radius: float) -> void:
	var disc := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.24
	mesh.radial_segments = 72
	disc.mesh = mesh
	disc.material_override = _floor_material
	disc.position = center + Vector3(0.0, -0.10, 0.0)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_built_root.add_child(disc)

	var rim := MeshInstance3D.new()
	var rim_mesh := CylinderMesh.new()
	rim_mesh.top_radius = radius + 1.4
	rim_mesh.bottom_radius = radius + 2.0
	rim_mesh.height = 0.8
	rim_mesh.radial_segments = 72
	rim.mesh = rim_mesh
	rim.material_override = _stone_material
	# Nắp viền phải nằm dưới mặt đĩa sàn (0,02), nếu không nó che hết vật liệu sàn.
	rim.position = center + Vector3(0.0, -0.39, 0.0)
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_built_root.add_child(rim)


func _build_rune_rings(radius: float) -> void:
	var rings: Array[float] = [radius * 0.27, radius * 0.50, radius - 1.2, radius - 2.3]
	if _active_theme.layout == ArenaTheme.Layout.TWILIGHT_RUINS:
		rings = [12.0, TWILIGHT_INNER_RADIUS - 1.2, TWILIGHT_INNER_RADIUS - 2.3]
	for r in rings:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = r - 0.16
		torus.outer_radius = r + 0.16
		torus.rings = 72
		torus.ring_segments = 12
		ring.mesh = torus
		ring.material_override = _rune_material
		ring.position = center + Vector3(0.0, 0.045, 0.0)
		ring.scale = Vector3(1.0, 0.15, 1.0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_built_root.add_child(ring)

	var marker_radii: Array[float] = [radius * 0.50, radius - 1.75]
	if _active_theme.layout == ArenaTheme.Layout.TWILIGHT_RUINS:
		marker_radii = [TWILIGHT_INNER_RADIUS - 1.75]
	for marker_r: float in marker_radii:
		for i in RUNE_MARKERS:
			var angle := TAU * float(i) / float(RUNE_MARKERS)
			var glyph := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.68 if i % 2 == 0 else 0.34, 0.035, 0.26)
			glyph.mesh = box
			glyph.material_override = _rune_material
			glyph.position = center + Vector3(cos(angle) * marker_r, 0.04, sin(angle) * marker_r)
			glyph.rotation.y = -angle + PI * 0.5
			glyph.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_built_root.add_child(glyph)


# ------------------------------------------------------------ Layout 1: Tàn tích Chạng vạng
# ------------------------------------------------------------ Layout 2: Thánh địa Băng giá
func _build_frost_sanctum(radius: float) -> void:
	var ice_mat := _make_stone_material(_active_theme.stone_color.lightened(0.14))
	ice_mat.roughness_texture = null
	ice_mat.roughness = 0.15
	ice_mat.metallic = 0.18

	# 4 Bệ Đá Băng Cao (+2.2 m & +3.0 m) nối dốc thoải để thoát vùng sương lạnh.
	var plat_angles := [deg_to_rad(40.0), deg_to_rad(140.0), deg_to_rad(220.0), deg_to_rad(320.0)]
	for idx in plat_angles.size():
		var ang: float = plat_angles[idx]
		var elev := 2.2 if idx % 2 == 0 else 2.8
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var yaw := atan2(-dir.x, -dir.z)
		var plat_pos := center + dir * 24.5
		_add_elevated_platform(plat_pos, Vector3(9.6, elev, 8.8), yaw, ice_mat, _secondary_glow_material)
		# Cầu dốc thoai thoải quay vào tâm sân.
		_add_smooth_ramp(plat_pos - dir * 4.4, elev, 4.6, 8.6, yaw, ice_mat)
		_add_torch(plat_pos + Vector3(0.0, elev, 0.0) + side * 3.8, 2.0)

	# 6 Khối Tinh thể Băng phá hủy được làm lá chắn trước quạt tia băng.
	var crystal_angles := [0.0, deg_to_rad(58.0), deg_to_rad(122.0), PI, deg_to_rad(238.0), deg_to_rad(302.0)]
	for idx in crystal_angles.size():
		var ang: float = crystal_angles[idx]
		var pos := center + Vector3(cos(ang) * 14.5, 0.0, sin(ang) * 14.5)
		_add_destructible_prop(pos, Vector3(2.0, 5.8, 2.0), DestructibleProp.VisualKind.FROST_CRYSTAL,
			65.0, _active_theme.stone_color.lightened(0.22), _active_theme.secondary_glow_color, 200 + idx)

	# Vành ngoài: 14 Tháp băng khổng lồ nghiêng vào lòng hồ băng (chỉ lõi cổ ngữ phát sáng nhẹ, không cháy bloom).
	var spire_count := 14
	for i in spire_count:
		var ang := TAU * float(i) / float(spire_count)
		var at := center + Vector3(cos(ang) * (radius - 2.2), 0.0, sin(ang) * (radius - 2.2))
		var h := _rng.randf_range(14.0, 27.0)
		var r_base := _rng.randf_range(1.6, 2.8)
		_add_spire(at, r_base, h, ang, 0.22, ice_mat)
		if i % 3 == 0:
			_add_torch(at + Vector3(-cos(ang), 0.0, -sin(ang)) * 3.0, 2.8)


# ------------------------------------------------------------ Layout 3: Thành trì Tàn tro
func _build_ember_citadel(radius: float) -> void:
	# 8 Mạch dung nham phát sáng chạy tỏa từ tâm ra rìa pháo đài.
	for i in 8:
		var ang := TAU * float(i) / 8.0 + deg_to_rad(22.5)
		var vein := MeshInstance3D.new()
		var vm := BoxMesh.new()
		vm.size = Vector3(0.45, 0.04, radius - 4.0)
		vein.mesh = vm
		vein.material_override = _secondary_glow_material
		vein.position = center + Vector3(cos(ang) * (radius * 0.5), 0.03, sin(ang) * (radius * 0.5))
		vein.rotation.y = -ang + PI * 0.5
		vein.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_built_root.add_child(vein)

	# 4 Bệ Không Chiến Tầng Trung (+3.6 m) có trụ đỡ bên dưới.
	for idx in 4:
		var ang := deg_to_rad(38.0 + float(idx) * 90.0)
		var pos := center + Vector3(cos(ang) * 21.5, 3.6, sin(ang) * 21.5)
		_add_sky_platform(pos, Vector3(7.6, 0.85, 7.6), -ang, true)

	# 2 Pháo đài Bay Tầng Cao (+6.4 m) cho đấu tay đôi trên không với Thiên Khôi.
	for ang: float in [0.0, PI]:
		var pos := center + Vector3(cos(ang) * 26.5, 6.4, sin(ang) * 26.5)
		_add_sky_platform(pos, Vector3(7.2, 0.95, 7.2), -ang, false)

	# 4 Trụ Cổ Ngữ Cháy phá hủy được quanh vòng trong.
	for ang: float in [deg_to_rad(32.0), deg_to_rad(148.0), deg_to_rad(212.0), deg_to_rad(328.0)]:
		var pos := center + Vector3(cos(ang) * 14.8, 0.0, sin(ang) * 14.8)
		_add_destructible_prop(pos, Vector3(1.9, 6.4, 1.9), DestructibleProp.VisualKind.RUNE_PILLAR,
			75.0, _active_theme.stone_color, _active_theme.secondary_glow_color, 300 + int(rad_to_deg(ang)))

	# Tường thành răng cưa pháo đài & 4 Tháp Hỏa Đài cao 22 m.
	var wall_segments := 20
	for i in wall_segments:
		if i % 5 == 0:
			continue  # chừa khe vực đổ nát tạo chiều sâu
		var ang := TAU * float(i) / float(wall_segments)
		var at := center + Vector3(cos(ang) * (radius - 1.2), 0.0, sin(ang) * (radius - 1.2))
		var h := 5.5 if i % 2 == 0 else 8.2
		_add_static_box(at, Vector3(6.8, h, 2.4), -ang + PI * 0.5, _stone_material)

	for idx in 4:
		var ang := deg_to_rad(45.0 + float(idx) * 90.0)
		var at := center + Vector3(cos(ang) * (radius - 3.0), 0.0, sin(ang) * (radius - 3.0))
		_add_pillar(at, 2.2, 22.0, ang, Vector2.ZERO)
		_add_torch(at + Vector3(-cos(ang) * 1.4, 22.0, -sin(ang) * 1.4), 0.8)
		_add_torch(at + Vector3(-cos(ang), 0.0, -sin(ang)) * 3.2, 3.0)


# ------------------------------------------------------------ khối kiến trúc dùng chung
func _add_destructible_prop(at: Vector3, size: Vector3, kind: DestructibleProp.VisualKind,
		hp: float, stone_col: Color, glow_col: Color, p_seed: int, yaw: float = 0.0) -> DestructibleProp:
	var prop := DestructibleProp.new()
	prop.position = at
	prop.rotation.y = yaw
	prop.prop_size = size
	prop.visual_kind = kind
	prop.max_health = hp
	prop.shard_color = stone_col
	prop.accent_color = glow_col
	prop.seed_value = p_seed
	_built_root.add_child(prop)
	prop_spawned.emit(prop)
	return prop


func _add_static_box(at: Vector3, size: Vector3, yaw: float, mat: Material) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = at
	sb.rotation.y = yaw
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position.y = size.y * 0.5
	sb.add_child(mi)
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	col.shape = bs
	col.position.y = size.y * 0.5
	sb.add_child(col)
	_built_root.add_child(sb, true)


func _add_elevated_platform(at: Vector3, size: Vector3, yaw: float, mat: Material, trim_mat: Material) -> void:
	_add_static_box(at, size, yaw, mat)
	var trim := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x + 0.25, 0.16, size.z + 0.25)
	trim.mesh = bm
	trim.material_override = trim_mat
	trim.position = at + Vector3(0.0, size.y - 0.12, 0.0)
	trim.rotation.y = yaw
	trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_built_root.add_child(trim)


func _add_smooth_ramp(edge_pos: Vector3, height: float, width: float, run_len: float,
		yaw: float, mat: Material) -> void:
	var slope_len := sqrt(height * height + run_len * run_len)
	var slope_angle := atan2(height, run_len)
	var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var mid := edge_pos - dir * (run_len * 0.5) + Vector3(0.0, height * 0.5 - 0.12, 0.0)
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = mid
	sb.rotation = Vector3(-slope_angle, yaw, 0.0)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, 0.3, slope_len)
	mi.mesh = bm
	mi.material_override = mat
	sb.add_child(mi)
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(width, 0.3, slope_len)
	col.shape = bs
	sb.add_child(col)
	_built_root.add_child(sb, true)


func _add_sky_platform(at: Vector3, size: Vector3, yaw: float, with_support: bool) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = at
	sb.rotation.y = yaw
	var deck := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = size
	deck.mesh = dm
	deck.material_override = _stone_material
	deck.position.y = -size.y * 0.5
	sb.add_child(deck)
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	col.shape = bs
	col.position.y = -size.y * 0.5
	sb.add_child(col)

	var rim := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(size.x + 0.3, 0.14, size.z + 0.3)
	rim.mesh = rm
	rim.material_override = _rune_material
	rim.position.y = -0.08
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(rim)
	_built_root.add_child(sb, true)

	if with_support:
		var pillar_h := at.y - size.y
		if pillar_h > 0.4:
			_add_static_box(Vector3(at.x, 0.0, at.z), Vector3(1.6, pillar_h, 1.6), yaw, _stone_material)


func _add_terrace_slab(at: Vector3, col_size: Vector3, vis_height: float, yaw: float, mat: Material) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = at
	sb.rotation.y = yaw
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(col_size.x, vis_height, col_size.z)
	mi.mesh = bm
	mi.material_override = mat
	mi.position.y = vis_height * 0.5
	sb.add_child(mi)
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = col_size
	col.shape = bs
	col.position.y = col_size.y * 0.5
	sb.add_child(col)
	_built_root.add_child(sb, true)


func _add_grand_arch(at: Vector3, yaw: float, span: float, height: float) -> void:
	var half := span * 0.5
	var dir_x := Vector3(cos(yaw), 0.0, -sin(yaw))
	_add_pillar(at - dir_x * half, 1.4, height, yaw, Vector2.ZERO)
	_add_pillar(at + dir_x * half, 1.4, height * 0.92, yaw, Vector2(0.05, 0.0))
	var lintel_size := Vector3(span + 3.2, 2.1, 2.8)
	var lintel_body := StaticBody3D.new()
	lintel_body.name = "ArchLintel"
	lintel_body.collision_layer = 1
	lintel_body.collision_mask = 0
	lintel_body.position = at + Vector3(0.0, height - 0.6, 0.0)
	lintel_body.rotation = Vector3(0.0, yaw, -0.04)

	var lintel := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = lintel_size
	lintel.mesh = bm
	lintel.material_override = _stone_material
	lintel_body.add_child(lintel)

	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = lintel_size
	col.shape = bs
	lintel_body.add_child(col)
	_built_root.add_child(lintel_body, true)


func _add_spire(at: Vector3, base_r: float, height: float, angle: float, tilt_in: float, mat: Material) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = at
	sb.rotation = Vector3(0.0, -angle + PI * 0.5, 0.0)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.2
	cm.bottom_radius = base_r
	cm.height = height
	cm.radial_segments = 6
	mi.mesh = cm
	mi.material_override = mat
	mi.position.y = height * 0.5
	mi.rotation.x = tilt_in
	sb.add_child(mi)
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(base_r * 1.4, height, base_r * 1.4)
	col.shape = bs
	col.position.y = height * 0.5
	sb.add_child(col)
	_built_root.add_child(sb, true)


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
	for y in [0.25, height - 0.25]:
		var cap := MeshInstance3D.new()
		var cap_mesh := BoxMesh.new()
		cap_mesh.size = Vector3(width * 2.5, 0.5, width * 2.5)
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


func _add_rubble(at: Vector3, angle: float, count: int = 3) -> void:
	for k in count:
		var block := StaticBody3D.new()
		block.collision_layer = 1
		var offset := Vector3(_rng.randf_range(-2.8, 2.8), 0.0, _rng.randf_range(-2.8, 2.8))
		block.position = at + offset
		block.rotation = Vector3(0.0, _rng.randf() * TAU + angle, 0.0)
		var size := Vector3(_rng.randf_range(0.7, 1.6), _rng.randf_range(0.45, 1.0), _rng.randf_range(0.7, 1.6))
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


func _add_torch(at: Vector3, height: float) -> void:
	var torch_color := _active_theme.torch_color
	var flame := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.22
	mesh.height = 0.44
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
	light.omni_range = 14.0
	light.light_energy = 2.2
	light.shadow_enabled = false
	flame.add_child(light)
	var tween := create_tween().set_loops()
	tween.tween_property(light, "light_energy", _rng.randf_range(1.6, 2.0), _rng.randf_range(0.18, 0.3))
	tween.tween_property(light, "light_energy", _rng.randf_range(2.3, 2.9), _rng.randf_range(0.18, 0.3))
	_torch_tweens.append(tween)


func _add_torch_post(at: Vector3, height: float) -> void:
	if height <= 0.2:
		return
	var sb := StaticBody3D.new()
	sb.name = "TorchPost"
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = at + Vector3(0.0, height * 0.5 - 0.05, 0.0)

	var post := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.06
	mesh.bottom_radius = 0.10
	mesh.height = height
	post.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = TORCH_POST_COLOR
	mat.metallic = 0.6
	mat.roughness = 0.5
	post.material_override = mat
	sb.add_child(post)

	var col := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = 0.10
	cs.height = height
	col.shape = cs
	sb.add_child(col)
	_built_root.add_child(sb, true)


func _add_flame_particles(flame: Node3D, torch_color: Color) -> void:
	var flame_particles := _make_fire_particles(FLAME_PARTICLES, 0.65, 0.48, torch_color, 1.0, 0.0)
	flame_particles.position = Vector3(0.0, 0.05, 0.0)
	flame.add_child(flame_particles)
	var ember_tint := torch_color.lerp(Color.WHITE, 0.35)
	var embers := _make_fire_particles(EMBER_PARTICLES, 1.5, 0.08, ember_tint, 2.0, 25.0)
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
	pm.emission_sphere_radius = 0.12
	pm.scale_min = 0.6
	pm.scale_max = 1.25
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


func _build_ambient_particles(radius: float) -> void:
	var particles := GPUParticles3D.new()
	particles.name = "AmbientParticles"
	particles.amount = AMBIENT_PARTICLE_COUNT
	particles.lifetime = 5.5
	particles.preprocess = 2.5
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.position = center + Vector3(0.0, 5.0, 0.0)
	particles.visibility_aabb = AABB(
		Vector3(-radius, -5.0, -radius),
		Vector3(radius * 2.0, 16.0, radius * 2.0)
	)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(radius * 0.9, 4.5, radius * 0.9)
	pm.direction = Vector3(0.15, 0.4, 0.05)
	pm.spread = 45.0
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.85
	pm.gravity = Vector3(0.0, 0.06, 0.0)
	pm.scale_min = 0.55
	pm.scale_max = 1.4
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
	quad.size = Vector2(0.16, 0.16)
	quad.material = mat
	particles.draw_pass_1 = quad
	_built_root.add_child(particles)


func _build_horizon_megastructures(radius: float) -> void:
	var near_col := _active_theme.stone_color.darkened(0.62)
	var far_col := _active_theme.fog_color
	if _active_theme.layout == ArenaTheme.Layout.TWILIGHT_RUINS:
		TwilightRuinsLayout.build_mountains(self, near_col, far_col)
		return
	for i in mountain_count:
		var angle := TAU * (float(i) + _rng.randf_range(-0.3, 0.3)) / float(mountain_count)
		var distance := _rng.randf_range(mountain_ring_radius.x, mountain_ring_radius.y)
		var haze := inverse_lerp(mountain_ring_radius.x, mountain_ring_radius.y, distance)
		var mesh := CylinderMesh.new()
		mesh.top_radius = _rng.randf_range(0.0, 8.0)
		mesh.bottom_radius = _rng.randf_range(40.0, 85.0)
		mesh.height = _rng.randf_range(55.0, 120.0)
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

	for i in 6:
		var ang := TAU * float(i) / 6.0 + 0.25
		var dist := radius + 44.0
		var h := _rng.randf_range(34.0, 52.0)
		var mono := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(5.5, h, 5.5)
		mono.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = near_col.lerp(far_col, 0.45)
		mono.material_override = mat
		mono.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mono.position = center + Vector3(cos(ang) * dist, h * 0.35 - 6.0, sin(ang) * dist)
		mono.rotation = Vector3(_rng.randf_range(-0.08, 0.08), -ang, _rng.randf_range(-0.08, 0.08))
		_built_root.add_child(mono)


func _build_rim_light() -> void:
	var rim := DirectionalLight3D.new()
	rim.light_color = _active_theme.sky_horizon_color.lerp(Color.WHITE, 0.45)
	rim.light_energy = RIM_ENERGY
	rim.shadow_enabled = false
	_built_root.add_child(rim)
	rim.look_at_from_position(Vector3.ZERO, Vector3(0.0, -0.35, 1.0), Vector3.UP)
