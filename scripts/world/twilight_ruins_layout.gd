class_name TwilightRuinsLayout
extends RefCounted
## Bố cục riêng của Map 1 (TWILIGHT_RUINS): thềm đá, công trình, ranh giới vực, trung cảnh và núi xa.
## `ArenaBuilder` gọi các hàm tĩnh ở đây; khối kiến trúc và vật liệu dùng chung vẫn nằm ở builder.
## Thứ tự gọi `arena._rng` quyết định hình dạng map: đổi thứ tự là đổi map.

const CHASM_MIST_SHADER := preload("res://shaders/chasm_mist.gdshader")
## Vòng đại trụ nằm trong lòng chảo (r < 23.5 m), chừa lối bậc thềm 4 hướng và để trống tâm sân.
const TWILIGHT_PILLAR_RING_RADIUS := 19.0
## Tường đá vỡ đặt trên vành đai thềm (y = +0.48 m), tách xa tâm để sân giữa thoáng hơn.
const TWILIGHT_WALL_RING_RADIUS := 33.0

## Vòm sập được trên vành thềm, hướng -Z (trước mặt người chơi lúc vào sân).
const ARCH_RING_RADIUS := 42.0
const ARCH_ANGLE := PI * 1.5
const ARCH_SEED := 160

## Sân rộng (`ArenaTheme.outer_cover_radius`): 3 cụm trụ + 2 tường lấp dải thềm ngoài.
const COVER_ANGLES: Array[float] = [PI * 0.5, PI * 7.0 / 6.0, PI * 11.0 / 6.0]
const COVER_WALL_OFFSET := 6.0  ## tường cách trụ theo phương tiếp tuyến (m)
const COVER_WALL_INSET := 3.0  ## tường lùi vào phía tâm (m)
const COVER_SEED := 170

## Brazier lấp dải thềm trống giữa tường vỡ (r = 33 m) và lan can; lệch 22,5° để tránh lối bậc thềm và cổng vòm.
const BRAZIER_COUNT := 8
const BRAZIER_RING_RADIUS := 44.0
const BRAZIER_ANGLE_OFFSET := PI / 8.0
const BRAZIER_STEM_RADIUS := Vector2(0.22, 0.38)  ## (đỉnh, chân)
const BRAZIER_STEM_HEIGHT := 1.15
const BRAZIER_BOWL_RADIUS := Vector2(0.7, 0.34)  ## (miệng, đáy)
const BRAZIER_BOWL_HEIGHT := 0.45
const BRAZIER_COAL_RADIUS := 0.55
const BRAZIER_COAL_HEIGHT := 0.08
const BRAZIER_FLAME_AMOUNT := 20
const BRAZIER_FLAME_LIFETIME := 0.8
const BRAZIER_FLAME_SIZE := 0.7
const BRAZIER_FLAME_SPEED := 1.5
const BRAZIER_FLAME_ALPHA := 0.55  ## Hạt cộng sáng chồng nhau, đục hơn thì lõi cháy trắng
const BRAZIER_EMBER_AMOUNT := 10
const BRAZIER_EMBER_LIFETIME := 1.7
const BRAZIER_EMBER_SIZE := 0.08
const BRAZIER_EMBER_SPEED := 2.2
const BRAZIER_EMBER_SPREAD := 25.0
const BRAZIER_LIGHT_LIFT := 0.45
const BRAZIER_LIGHT_RANGE := 12.0
const BRAZIER_LIGHT_ENERGY := Vector2(1.7, 2.4)  ## (đáy, đỉnh) của nhịp chập chờn
const BRAZIER_FLICKER_TIME := 0.22
const BRAZIER_FLICKER_STEP := 0.013  ## Mỗi brazier lệch nhịp một chút, không dùng arena._rng


static func build_ruins(arena: ArenaBuilder, radius: float) -> void:
	# Vành đai thềm đá ngoài (y = +0.48 m) bao quanh lòng chảo đấu trường (r = 23.5 m).
	# Tính bề rộng theo outer_r * tan(PI / sectors) để khép kín hoàn toàn các khe tam giác ở rìa ngoài.
	var sectors := 16
	var inner_r := ArenaBuilder.TWILIGHT_INNER_RADIUS + 1.9
	var outer_r := radius
	var slab_depth := outer_r - inner_r
	var mid_r := inner_r + slab_depth * 0.5
	var arc_w := 2.0 * outer_r * tan(PI / float(sectors)) + 0.55
	for i in sectors:
		var ang := TAU * float(i) / float(sectors)
		var pos := arena.center + Vector3(cos(ang) * mid_r, 0.0, sin(ang) * mid_r)
		var vis_h := ArenaBuilder.TWILIGHT_TERRACE_HEIGHT - (0.002 if i % 2 == 1 else 0.0)
		arena._add_terrace_slab(pos, Vector3(arc_w, ArenaBuilder.TWILIGHT_TERRACE_HEIGHT, slab_depth), vis_h, -ang + PI * 0.5, arena._stone_material)

	# 4 lối bậc thềm 0.16 m nối lòng chảo lên vành đai (giữ bậc +Z tại z ~ 17.5 khớp mannequin_physics_test).
	for dir_ang: float in [0.0, PI * 0.5, PI, PI * 1.5]:
		_build_cardinal_stairs(arena, dir_ang, ArenaBuilder.TWILIGHT_INNER_RADIUS, 7.6)

	# 6 Đại trụ cổ ngữ phá hủy được (vòng r = TWILIGHT_PILLAR_RING_RADIUS, chừa hành lang ±Z thông thoáng).
	var pillar_angles := [0.0, deg_to_rad(36.0), deg_to_rad(144.0), PI, deg_to_rad(216.0), deg_to_rad(324.0)]
	for idx in pillar_angles.size():
		var ang: float = pillar_angles[idx]
		var pos := arena.center + Vector3(cos(ang) * TWILIGHT_PILLAR_RING_RADIUS, 0.0, sin(ang) * TWILIGHT_PILLAR_RING_RADIUS)
		arena._add_destructible_prop(pos, Vector3(2.2, 7.4, 2.2), DestructibleProp.VisualKind.RUNE_PILLAR,
			85.0, arena._active_theme.stone_color, arena._active_theme.rune_glow_color, 100 + idx)

	# 4 Tường đá tàn tích phá hủy được ở 4 góc chéo, trên vành đai thềm (chặn tia Boss & vỡ khi lao/bay đâm).
	for idx in 4:
		var ang := deg_to_rad(45.0 + float(idx) * 90.0)
		var pos := arena.center + Vector3(cos(ang) * TWILIGHT_WALL_RING_RADIUS, ArenaBuilder.TWILIGHT_TERRACE_HEIGHT, sin(ang) * TWILIGHT_WALL_RING_RADIUS)
		arena._add_destructible_prop(pos, Vector3(5.2, 2.5, 1.05), DestructibleProp.VisualKind.RUIN_WALL,
			42.0, arena._active_theme.stone_color, arena._active_theme.rune_glow_color, 150 + idx, -ang + PI * 0.5)

	# 4 Cổng vòm cổ đại đổ nát cao 17–21 m ở 4 góc chéo rìa ngoài.
	for idx in 4:
		var ang := deg_to_rad(45.0 + float(idx) * 90.0)
		var pos := arena.center + Vector3(cos(ang) * (radius - 4.0), ArenaBuilder.TWILIGHT_TERRACE_HEIGHT, sin(ang) * (radius - 4.0))
		arena._add_grand_arch(pos, -ang + PI * 0.5, 10.5, 17.5 + float(idx % 2) * 3.0)

	# Hàng cột đá rìa ngoài gắn sát lan can (r = radius - 1.35, góc bội 30° thoáng khỏi 4 cổng vòm 45°) + đuốc lửa lớn.
	var outer_pillars := 12
	for i in outer_pillars:
		var ang := TAU * float(i) / float(outer_pillars)
		var at := arena.center + Vector3(cos(ang) * (radius - 1.35), ArenaBuilder.TWILIGHT_TERRACE_HEIGHT, sin(ang) * (radius - 1.35))
		var broken := i % 3 == 1
		var h := arena._rng.randf_range(5.5, 9.0) if broken else arena._rng.randf_range(12.0, 16.5)
		var tilt := Vector2(arena._rng.randf_range(-0.14, 0.14), arena._rng.randf_range(-0.14, 0.14)) if broken else Vector2.ZERO
		var inward := Vector3(-cos(ang), 0.0, -sin(ang))
		arena._add_pillar(at, 1.35, h, ang, tilt)
		if broken:
			arena._add_rubble(at + inward * 1.9, ang, 4)
		if i % 2 == 0:
			arena._add_torch(at + inward * 1.53, 3.2)

	# Lan can đá tàn tích bao quanh rìa ngoài thềm (collision layer 1, tránh đi ra lưới vô tận).
	_build_outer_parapet(arena, radius - 0.45, ArenaBuilder.TWILIGHT_TERRACE_HEIGHT, 24)

	_build_braziers(arena)
	_build_collapsible_arch(arena)
	if arena._active_theme.outer_cover_radius > 0.0:
		_build_outer_cover(arena, arena._active_theme.outer_cover_radius)


static func _build_outer_cover(arena: ArenaBuilder, ring: float) -> void:
	var stone := arena._active_theme.stone_color
	var glow := arena._active_theme.rune_glow_color
	for i in COVER_ANGLES.size():
		var ang := COVER_ANGLES[i]
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var at := arena.center + dir * ring + Vector3(0.0, ArenaBuilder.TWILIGHT_TERRACE_HEIGHT, 0.0)
		arena._add_destructible_prop(at, Vector3(2.2, 7.4, 2.2), DestructibleProp.VisualKind.RUNE_PILLAR,
			85.0, stone, glow, COVER_SEED + i * 3)
		for s in 2:
			var offset := side * COVER_WALL_OFFSET * (-1.0 if s == 0 else 1.0) - dir * COVER_WALL_INSET
			arena._add_destructible_prop(at + offset, Vector3(5.2, 2.5, 1.05), DestructibleProp.VisualKind.RUIN_WALL,
				42.0, stone, glow, COVER_SEED + i * 3 + 1 + s, -ang + PI * 0.5)


static func _build_collapsible_arch(arena: ArenaBuilder) -> void:
	var at := arena.center + Vector3(cos(ARCH_ANGLE) * ARCH_RING_RADIUS,
		ArenaBuilder.TWILIGHT_TERRACE_HEIGHT, sin(ARCH_ANGLE) * ARCH_RING_RADIUS)
	var yaw := -ARCH_ANGLE + PI * 0.5
	var along := Basis(Vector3.UP, yaw).x
	var supports: Array[DestructibleProp] = []
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		supports.append(arena._add_destructible_prop(at + along * side * CollapsibleArch.SUPPORT_HALF_SPAN,
			CollapsibleArch.SUPPORT_SIZE, DestructibleProp.VisualKind.RUNE_PILLAR, CollapsibleArch.SUPPORT_HP,
			arena._active_theme.stone_color, arena._active_theme.rune_glow_color, ARCH_SEED + i, yaw))
	var arch := CollapsibleArch.new()
	arch.name = "CollapsibleArch"
	arch.position = at
	arch.rotation.y = yaw
	arch.setup(supports, arena._stone_material)
	arena._built_root.add_child(arch)


# Không được gọi arena._rng ở đây: sẽ làm lệch hình của mọi thứ dựng sau (tháp trung cảnh, núi xa).
static func _build_braziers(arena: ArenaBuilder) -> void:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = ArenaBuilder.TORCH_POST_COLOR
	metal.metallic = 0.6
	metal.roughness = 0.5
	var coal_mat := arena._make_glow_material(arena._active_theme.torch_color, 1.6)

	var stem := _make_cylinder(BRAZIER_STEM_RADIUS, BRAZIER_STEM_HEIGHT, arena._stone_material)
	var bowl := _make_cylinder(BRAZIER_BOWL_RADIUS, BRAZIER_BOWL_HEIGHT, metal)
	var coal := _make_cylinder(Vector2(BRAZIER_COAL_RADIUS, BRAZIER_COAL_RADIUS), BRAZIER_COAL_HEIGHT, coal_mat)
	var top := BRAZIER_STEM_HEIGHT + BRAZIER_BOWL_HEIGHT
	var shape := CylinderShape3D.new()
	shape.radius = BRAZIER_BOWL_RADIUS.x
	shape.height = top

	for i in BRAZIER_COUNT:
		var ang := BRAZIER_ANGLE_OFFSET + TAU * float(i) / float(BRAZIER_COUNT)
		var body := StaticBody3D.new()
		body.name = "Brazier_%d" % i
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = arena.center + Vector3(cos(ang) * BRAZIER_RING_RADIUS,
			ArenaBuilder.TWILIGHT_TERRACE_HEIGHT, sin(ang) * BRAZIER_RING_RADIUS)

		_add_mesh(body, stem, BRAZIER_STEM_HEIGHT * 0.5)
		_add_mesh(body, bowl, BRAZIER_STEM_HEIGHT + BRAZIER_BOWL_HEIGHT * 0.5)
		_add_mesh(body, coal, top)
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position.y = top * 0.5
		body.add_child(col)
		arena._built_root.add_child(body, true)
		_add_brazier_fire(arena, body, top, i)


static func _add_brazier_fire(arena: ArenaBuilder, body: Node3D, top: float, index: int) -> void:
	var color := arena._active_theme.torch_color
	var flame := arena._make_fire_particles(BRAZIER_FLAME_AMOUNT, BRAZIER_FLAME_LIFETIME,
		BRAZIER_FLAME_SIZE, Color(color, BRAZIER_FLAME_ALPHA), BRAZIER_FLAME_SPEED, 0.0)
	flame.position.y = top + 0.1
	body.add_child(flame)
	var embers := arena._make_fire_particles(BRAZIER_EMBER_AMOUNT, BRAZIER_EMBER_LIFETIME,
		BRAZIER_EMBER_SIZE, color.lerp(Color.WHITE, 0.35), BRAZIER_EMBER_SPEED, BRAZIER_EMBER_SPREAD)
	embers.position.y = top + 0.15
	body.add_child(embers)

	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = BRAZIER_LIGHT_RANGE
	light.light_energy = BRAZIER_LIGHT_ENERGY.x
	light.shadow_enabled = false
	light.position.y = top + BRAZIER_LIGHT_LIFT
	body.add_child(light)
	var half := BRAZIER_FLICKER_TIME + BRAZIER_FLICKER_STEP * float(index)
	var tween := arena.create_tween().set_loops()
	tween.tween_property(light, "light_energy", BRAZIER_LIGHT_ENERGY.y, half)
	tween.tween_property(light, "light_energy", BRAZIER_LIGHT_ENERGY.x, half)
	arena._torch_tweens.append(tween)


static func _make_cylinder(radius: Vector2, height: float, mat: Material) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius.x
	mesh.bottom_radius = radius.y
	mesh.height = height
	mesh.radial_segments = 12
	mesh.material = mat
	return mesh


static func _add_mesh(parent: Node3D, mesh: Mesh, y: float) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position.y = y
	parent.add_child(instance)


static func _build_cardinal_stairs(arena: ArenaBuilder, dir_ang: float, start_r: float, width: float) -> void:
	var dir := Vector3(cos(dir_ang), 0.0, sin(dir_ang))
	var yaw := atan2(-dir.x, -dir.z)
	for s in 3:
		var h := 0.16
		var d := 1.15
		var w := width - float(s) * 0.6
		var step_pos := arena.center + dir * (start_r - 0.5 + float(s) * 0.95)
		arena._add_static_box(step_pos + Vector3(0.0, float(s) * h, 0.0), Vector3(w, h, d), yaw, arena._stone_material)


static func build_chasm(arena: ArenaBuilder, radius: float) -> void:
	# Vách đá dốc tụt xuống vực sâu -28 m bao quanh rìa sân (ẩn lưới phẳng vô tận).
	var skirt := MeshInstance3D.new()
	skirt.name = "ChasmCliffSkirt"
	var cm := CylinderMesh.new()
	cm.top_radius = radius + 0.5
	cm.bottom_radius = radius + 8.5
	cm.height = 28.0
	cm.radial_segments = 48
	skirt.mesh = cm
	skirt.material_override = arena._stone_material
	skirt.position = arena.center + Vector3(0.0, -14.25, 0.0)
	arena._built_root.add_child(skirt)

	var buttress_mesh := BoxMesh.new()
	buttress_mesh.size = Vector3(5.2, 29.0, 4.4)
	for i in 16:
		var ang := TAU * float(i) / 16.0 + 0.19
		var b := MeshInstance3D.new()
		b.mesh = buttress_mesh
		b.material_override = arena._stone_material
		b.position = arena.center + Vector3(cos(ang) * (radius + 2.1), -14.2, sin(ang) * (radius + 2.1))
		b.rotation = Vector3(arena._rng.randf_range(-0.06, 0.06), -ang + PI * 0.5, arena._rng.randf_range(-0.05, 0.05))
		arena._built_root.add_child(b)

	# Đáy vực sâu (-28 m) nhận màu sương chìm + sàn chặn dự phòng layer 1.
	var abyss_mat := StandardMaterial3D.new()
	abyss_mat.albedo_color = arena._active_theme.fog_color.darkened(0.74)
	abyss_mat.roughness = 1.0
	var abyss_body := StaticBody3D.new()
	abyss_body.name = "ChasmAbyssFloor"
	abyss_body.collision_layer = 1
	abyss_body.collision_mask = 0
	abyss_body.position = arena.center + Vector3(0.0, -28.0, 0.0)
	var abyss_mi := MeshInstance3D.new()
	var abyss_cm := CylinderMesh.new()
	abyss_cm.top_radius = 360.0
	abyss_cm.bottom_radius = 360.0
	abyss_cm.height = 0.5
	abyss_cm.radial_segments = 48
	abyss_mi.mesh = abyss_cm
	abyss_mi.material_override = abyss_mat
	abyss_mi.position.y = -0.25
	abyss_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	abyss_body.add_child(abyss_mi)
	var abyss_col := CollisionShape3D.new()
	var abyss_shape := CylinderShape3D.new()
	abyss_shape.radius = 360.0
	abyss_shape.height = 1.0
	abyss_col.shape = abyss_shape
	abyss_col.position.y = -0.5
	abyss_body.add_child(abyss_col)
	arena._built_root.add_child(abyss_body)

	# Tường biên vô hình phía trên lan can (y = 2.3..46.0) chặn nhảy cao hoặc bay Phong Thăng rơi xuống vực.
	var segs := 24
	var wall_r := radius - 0.15
	var seg_w := 2.0 * wall_r * tan(PI / float(segs)) + 0.6
	var wall_shape := BoxShape3D.new()
	wall_shape.size = Vector3(seg_w, 43.7, 0.7)
	for i in segs:
		var ang := TAU * float(i) / float(segs)
		var wb := StaticBody3D.new()
		wb.name = "ArenaBoundary_%d" % i
		wb.collision_layer = 1
		wb.collision_mask = 0
		wb.position = arena.center + Vector3(cos(ang) * wall_r, ArenaBuilder.TWILIGHT_TERRACE_HEIGHT + 1.85, sin(ang) * wall_r)
		wb.rotation.y = -ang + PI * 0.5
		var col := CollisionShape3D.new()
		col.shape = wall_shape
		col.position.y = 21.85
		wb.add_child(col)
		arena._built_root.add_child(wb)

	_build_midground(arena, radius)


static func _build_midground(arena: ArenaBuilder, radius: float) -> void:
	# Lớp sương mù cuộn dưới đáy vực (-11.5 m) tạo phân tách chiều sâu ngoài rìa sân.
	var mist := MeshInstance3D.new()
	mist.name = "ChasmMist"
	var pm := PlaneMesh.new()
	pm.size = Vector2(640.0, 640.0)
	mist.mesh = pm
	var mist_mat := ShaderMaterial.new()
	mist_mat.shader = CHASM_MIST_SHADER
	mist_mat.set_shader_parameter(&"mist_color", arena._active_theme.fog_color.lerp(arena._active_theme.sky_horizon_color, 0.28))
	mist_mat.set_shader_parameter(&"center_xz", Vector2(arena.center.x, arena.center.z))
	mist_mat.set_shader_parameter(&"inner_radius", radius + 2.0)
	mist_mat.set_shader_parameter(&"outer_radius", 290.0)
	mist.material_override = mist_mat
	mist.position = arena.center + Vector3(0.0, -11.5, 0.0)
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena._built_root.add_child(mist)

	# 4 Cầu Đá Cổ Tàn Tích vươn ra vực (30°, 120°, 210°, 300°) + tháp đổ trung cảnh.
	var deck_mesh := BoxMesh.new()
	deck_mesh.size = Vector3(6.8, 1.1, 16.5)
	var pier_mesh := BoxMesh.new()
	pier_mesh.size = Vector3(3.4, 29.0, 3.4)
	var beacon_mesh := BoxMesh.new()
	beacon_mesh.size = Vector3(0.55, 0.9, 0.55)
	var beacon_mat := arena._make_glow_material(arena._active_theme.torch_color, 2.0)

	for i in 4:
		var ang := deg_to_rad(30.0 + float(i) * 90.0)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var yaw := -ang + PI * 0.5
		var span_pos := arena.center + dir * (radius + 11.5)
		var deck := MeshInstance3D.new()
		deck.mesh = deck_mesh
		deck.material_override = arena._stone_material
		deck.position = span_pos + Vector3(0.0, -0.35, 0.0)
		deck.rotation = Vector3(-0.07, yaw, 0.03 if i % 2 == 0 else -0.03)
		deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arena._built_root.add_child(deck)

		var pier := MeshInstance3D.new()
		pier.mesh = pier_mesh
		pier.material_override = arena._stone_material
		pier.position = arena.center + dir * (radius + 17.5) + Vector3(0.0, -14.8, 0.0)
		pier.rotation.y = yaw
		pier.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arena._built_root.add_child(pier)

		var beacon := MeshInstance3D.new()
		beacon.mesh = beacon_mesh
		beacon.material_override = beacon_mat
		beacon.position = arena.center + dir * (radius + 17.5) + Vector3(0.0, 0.65, 0.0)
		beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arena._built_root.add_child(beacon)

	var mid_col := arena._active_theme.stone_color.darkened(0.32)
	var mid_mat := StandardMaterial3D.new()
	mid_mat.albedo_color = mid_col
	mid_mat.roughness = 0.92
	var tower_mesh := BoxMesh.new()
	tower_mesh.size = Vector3(5.2, 54.0, 5.2)
	for i in 8:
		var ang := TAU * float(i) / 8.0 + 0.38
		var dist := radius + arena._rng.randf_range(34.0, 68.0)
		var tower := MeshInstance3D.new()
		tower.mesh = tower_mesh
		tower.material_override = mid_mat
		tower.position = arena.center + Vector3(cos(ang) * dist, arena._rng.randf_range(-6.0, 6.0), sin(ang) * dist)
		tower.rotation = Vector3(arena._rng.randf_range(-0.08, 0.08), -ang, arena._rng.randf_range(-0.08, 0.08))
		tower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arena._built_root.add_child(tower)


static func _build_outer_parapet(arena: ArenaBuilder, ring_r: float, base_y: float, segments: int) -> void:
	var seg_w := 2.0 * ring_r * sin(PI / float(segments)) + 0.45
	var col_shape := BoxShape3D.new()
	col_shape.size = Vector3(seg_w, 1.85, 0.72)
	var low_mesh := BoxMesh.new()
	low_mesh.size = Vector3(seg_w, 0.92, 0.68)
	var high_mesh := BoxMesh.new()
	high_mesh.size = Vector3(seg_w * 0.76, 0.24, 0.78)
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.98, 1.34, 0.98)

	for i in segments:
		var ang := TAU * float(i) / float(segments)
		var yaw := -ang + PI * 0.5
		var pos := arena.center + Vector3(cos(ang) * ring_r, base_y, sin(ang) * ring_r)
		var sb := StaticBody3D.new()
		sb.name = "OuterParapet_%d" % i
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.position = pos
		sb.rotation.y = yaw

		var wall := MeshInstance3D.new()
		wall.mesh = low_mesh
		wall.material_override = arena._stone_material
		wall.position.y = 0.46
		sb.add_child(wall)

		if i % 3 != 1:
			var cap := MeshInstance3D.new()
			cap.mesh = high_mesh
			cap.material_override = arena._stone_material
			cap.position.y = 1.04
			sb.add_child(cap)

		var post_ang := ang + PI / float(segments)
		var post_world := arena.center + Vector3(cos(post_ang) * ring_r, base_y + 0.67, sin(post_ang) * ring_r)
		var post := MeshInstance3D.new()
		post.mesh = post_mesh
		post.material_override = arena._stone_material
		post.position = Basis(Vector3.UP, -yaw) * (post_world - pos)
		post.rotation.y = -PI / float(segments)
		sb.add_child(post)

		var col := CollisionShape3D.new()
		col.shape = col_shape
		col.position.y = 0.925
		sb.add_child(col)
		arena._built_root.add_child(sb, true)


static func build_mountains(arena: ArenaBuilder, near_col: Color, far_col: Color) -> void:
	var ridges: Array[ArrayMesh] = []
	for k in 3:
		ridges.append(_make_mountain_ridge_mesh(135.0, 96.0 + float(k) * 16.0, 74.0, arena.seed_value + 40 + k * 13))

	var inner_mat := StandardMaterial3D.new()
	inner_mat.albedo_color = near_col.lerp(far_col, 0.28)
	inner_mat.roughness = 0.95
	var outer_mat := StandardMaterial3D.new()
	outer_mat.albedo_color = near_col.lerp(far_col, 0.68)
	outer_mat.roughness = 0.98

	for ring_idx in 2:
		var count := 10 if ring_idx == 0 else 14
		var r_min := 155.0 if ring_idx == 0 else 245.0
		var r_max := 205.0 if ring_idx == 0 else 355.0
		var mat := inner_mat if ring_idx == 0 else outer_mat
		var base_scale := 1.0 if ring_idx == 0 else 1.45
		for i in count:
			var ang := TAU * (float(i) + arena._rng.randf_range(-0.22, 0.22)) / float(count) + float(ring_idx) * 0.21
			var dist := arena._rng.randf_range(r_min, r_max)
			var m := MeshInstance3D.new()
			m.mesh = ridges[(i + ring_idx) % ridges.size()]
			m.material_override = mat
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.position = arena.center + Vector3(cos(ang) * dist, -30.0, sin(ang) * dist)
			m.rotation.y = -ang - PI * 0.5 + arena._rng.randf_range(-0.25, 0.25)
			m.scale = Vector3(arena._rng.randf_range(0.85, 1.25) * base_scale,
				arena._rng.randf_range(0.8, 1.3) * base_scale, base_scale)
			arena._built_root.add_child(m)


static func _make_mountain_ridge_mesh(width: float, height: float, depth: float, m_seed: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = m_seed
	noise.frequency = 0.38
	var cols := 8
	var rows: Array[PackedVector3Array] = []
	for r in 4:
		rows.append(PackedVector3Array())
	for c in cols + 1:
		var u := float(c) / float(cols)
		var x := (u - 0.5) * width
		var env := pow(sin(u * PI), 0.72)
		var n := absf(noise.get_noise_1d(float(c) * 1.9))
		var peak_y := env * height * (0.45 + 0.75 * n)
		var cz := noise.get_noise_1d(float(c) * 2.7 + 19.0) * depth * 0.16
		rows[0].append(Vector3(x, 0.0, depth * 0.5))
		rows[1].append(Vector3(x, peak_y * 0.46, depth * 0.24 + cz * 0.5))
		rows[2].append(Vector3(x, peak_y, cz))
		rows[3].append(Vector3(x, 0.0, -depth * 0.5))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in 3:
		for c in cols:
			var a := rows[r][c]
			var b := rows[r][c + 1]
			var d := rows[r + 1][c]
			var e := rows[r + 1][c + 1]
			st.add_vertex(a); st.add_vertex(d); st.add_vertex(b)
			st.add_vertex(b); st.add_vertex(d); st.add_vertex(e)
	st.generate_normals()
	return st.commit()
