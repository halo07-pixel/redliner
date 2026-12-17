class_name DestructibleProp
extends StaticBody3D
## Công trình kiến trúc có thể bị phá hủy (trụ đá cổ ngữ, khối tinh thể băng...):
## - Thuộc collision_layer = 1 (World) để cản đạn/nhân vật/camera.
## - Chứa Health + Hurtbox (layer 4 EnemyHurtbox) NHƯNG không vào nhóm `lock_target` để AimAssist/LockOn không khóa nhầm.
## - Khi vỡ: ẩn khối tĩnh, tắt va chạm, sinh mảnh vỡ RigidBody3D (Jolt Physics) văng ra rồi tự dọn sạch.

signal shattered(prop: DestructibleProp, impact_origin: Vector3)
signal chipped(prop: DestructibleProp, impact_pos: Vector3, color: Color)
signal cleaved(prop: DestructibleProp, cut_pos: Vector3, cut_normal: Vector3, top_chunk: RigidBody3D)
signal debris_slammed(impact_pos: Vector3, strength: float)

enum VisualKind { RUNE_PILLAR, FROST_CRYSTAL, RUIN_WALL }

const DEBRIS_LIFE := 8.0
const TOP_CHUNK_LIFE := 10.0
const EXTRACTED_CHUNK_LIFE := 9.0
const RUBBLE_LIFE := 2.4
const CHIP_RUBBLE_COUNT := 3
const CHIP_RUBBLE_LIFE := 1.6
const CHIP_RUBBLE_FADE := 0.35
const DEBRIS_FADE := 0.55
const DEBRIS_LAYER := 0
const DEBRIS_MASK := 1 | 8 | 16
const INTERACTIVE_SHARD_COUNT := 4
const MAX_ACTIVE_DEBRIS := 48
const GROUP_PROP_DEBRIS := &"prop_debris"
const PILLAR_SEAM_SCALE := 1.03  # tấm sáng ở mặt cắt gốc trụ rộng hơn thân 3% để thấy viền sáng
const PILLAR_CRACK_SCALE := 1.04  # tấm nứt bát giác rộng hơn thân 4% để lộ vạch sáng quanh thân
const PILLAR_CRACK_HEIGHT := 0.09

@export var max_health: float = 70.0
@export var prop_size: Vector3 = Vector3(2.1, 6.8, 2.1)
@export var visual_kind: VisualKind = VisualKind.RUNE_PILLAR
@export var shard_count: int = 8
@export var shard_color: Color = Color(0.48, 0.50, 0.58)
@export var accent_color: Color = Color(0.38, 0.74, 1.0)
@export var seed_value: int = 1

var health: Health
var hurtbox: Hurtbox

var _col_shape: CollisionShape3D
var _visual_root: Node3D
var _body_mat: StandardMaterial3D
var _glow_mat: StandardMaterial3D
var _base_body_color: Color
var _shattered: bool = false
var _last_source_pos: Vector3 = Vector3.INF
var _last_impact_force: float = 11.0
var _last_hit_color: Color = Color.TRANSPARENT
var _rng := RandomNumberGenerator.new()
var _flash_tween: Tween
var _debris: Array[RigidBody3D] = []
var _extra_nodes: Array[Node] = []
var _crack_count: int = 0


func _ready() -> void:
	add_to_group(&"destructible_prop")
	collision_layer = 1
	collision_mask = 0
	_rng.seed = seed_value
	_base_body_color = shard_color
	_build_physics_and_visuals()


func is_intact() -> bool:
	return not _shattered


func apply_impact(damage: float, impact_origin: Vector3, force: float = 11.0,
		hit_color: Color = Color.TRANSPARENT) -> void:
	if _shattered or damage <= 0.0:
		return
	_last_source_pos = impact_origin
	_last_impact_force = force
	if hit_color.a > 0.01:
		_last_hit_color = hit_color
	if health:
		health.take_damage(damage, null)
		if health.is_dead and not _shattered:
			shatter(impact_origin, force)


func cleave(cut_origin: Vector3, cut_normal: Vector3, impulse: Vector3 = Vector3.ZERO,
		cut_color: Color = Color.TRANSPARENT) -> PhysicsDebris:
	if _shattered or not is_inside_tree():
		return null
	_shattered = true
	if _col_shape:
		_col_shape.set_deferred(&"disabled", true)
	if hurtbox:
		hurtbox.set_deferred(&"monitorable", false)
	if _visual_root:
		_visual_root.visible = false

	var parent := get_parent()
	if parent == null:
		return null
	var local_y := cut_origin.y - global_position.y
	if not cut_origin.is_finite():
		local_y = prop_size.y * 0.45
	var cut_y := clampf(local_y, prop_size.y * 0.25, prop_size.y * 0.72)
	var top_h := maxf(prop_size.y - cut_y, 0.8)
	var seam_col := cut_color if cut_color.a > 0.01 else accent_color

	var stump := _spawn_stump(parent, cut_y, seam_col)
	if stump:
		_extra_nodes.append(stump)

	var top_chunk := PhysicsDebris.new()
	var top_sz := Vector3(prop_size.x * 0.88, top_h, prop_size.z * 0.88)
	top_chunk.configure_shape(top_sz, _body_mat, 55.0, true)
	if visual_kind == VisualKind.RUNE_PILLAR:
		top_chunk.set_visual_mesh(_pillar_slice(cut_y, prop_size.y, true))
	top_chunk.set_slam_payload(34.0, 35.0)
	parent.add_child(top_chunk)
	top_chunk.global_position = global_position + Vector3(0.0, cut_y + top_h * 0.5 + 0.06, 0.0)
	top_chunk.rotation = rotation

	var nrm := cut_normal.normalized() if cut_normal.length_squared() > 0.001 else Vector3(0.25, 0.85, 0.25).normalized()
	var push := impulse if impulse.length_squared() > 0.01 else Vector3(nrm.x, 0.0, nrm.z).normalized() * 8.5
	if push.length_squared() < 0.01:
		push = Vector3.FORWARD * 8.0
	var slide := push.normalized() * clampf(push.length(), 6.5, 16.0) + Vector3.UP * 2.4
	top_chunk.linear_velocity = slide
	var tumble_axis := Vector3.UP.cross(push.normalized())
	if tumble_axis.length_squared() < 0.001:
		tumble_axis = Vector3.RIGHT
	top_chunk.angular_velocity = tumble_axis.normalized() * 3.8
	top_chunk.slammed.connect(func(pos: Vector3, strength: float, _heavy: bool) -> void:
		debris_slammed.emit(pos, strength)
	)
	top_chunk.fade_and_free(TOP_CHUNK_LIFE, DEBRIS_FADE)
	_register_prop_debris(top_chunk)
	_extra_nodes.append(top_chunk)

	var world_cut := global_position + Vector3(0.0, cut_y, 0.0)
	_spawn_chip_rubble(world_cut, push.normalized(), CHIP_RUBBLE_COUNT, seam_col)
	cleaved.emit(self, world_cut, nrm, top_chunk)
	return top_chunk


func extract_chunk(from_pos: Vector3) -> PhysicsDebris:
	if _shattered or not is_inside_tree():
		return null
	apply_impact(18.0, from_pos, 5.0)
	if _shattered:
		for d in _debris:
			if d is PhysicsDebris and is_instance_valid(d):
				return d as PhysicsDebris
		return null
	var parent := get_parent()
	if parent == null:
		return null
	var to_src := from_pos - global_position
	to_src.y = 0.0
	var dir := to_src.normalized() if to_src.length_squared() > 0.001 else Vector3.FORWARD
	var chunk := PhysicsDebris.new()
	var sz := Vector3(0.68, 0.62, 0.68)
	chunk.configure_shape(sz, _body_mat, 16.0, false, true, seed_value + 99)
	parent.add_child(chunk)
	chunk.global_position = global_position + dir * (prop_size.x * 0.55) + Vector3.UP * clampf(prop_size.y * 0.48, 0.8, 2.6)
	chunk.linear_velocity = dir * 4.5 + Vector3.UP * 3.2
	chunk.fade_and_free(EXTRACTED_CHUNK_LIFE, DEBRIS_FADE)
	_register_prop_debris(chunk)
	_extra_nodes.append(chunk)
	return chunk


func shatter(impact_origin: Vector3 = Vector3.INF, force: float = 11.0) -> void:
	if _shattered:
		return
	_shattered = true
	if _col_shape:
		_col_shape.set_deferred(&"disabled", true)
	if hurtbox:
		hurtbox.set_deferred(&"monitorable", false)
	if _visual_root:
		_visual_root.visible = false
	var origin := impact_origin if impact_origin.is_finite() else (global_position - Vector3.FORWARD * 1.5)
	_spawn_debris(origin, force)
	shattered.emit(self, origin)


func _build_physics_and_visuals() -> void:
	_col_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = prop_size
	_col_shape.shape = box
	_col_shape.position = Vector3(0.0, prop_size.y * 0.5, 0.0)
	add_child(_col_shape)

	health = Health.new()
	health.name = "Health"
	health.max_health = max_health
	add_child(health)
	health.reset()
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)

	hurtbox = Hurtbox.new()
	hurtbox.name = "Hurtbox"
	hurtbox.collision_layer = 4
	hurtbox.collision_mask = 0
	hurtbox.monitoring = false
	hurtbox.health = health
	var h_shape := CollisionShape3D.new()
	var h_box := BoxShape3D.new()
	h_box.size = prop_size + Vector3(0.35, 0.2, 0.35)
	h_shape.shape = h_box
	h_shape.position = Vector3(0.0, prop_size.y * 0.5, 0.0)
	hurtbox.add_child(h_shape)
	add_child(hurtbox)

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = shard_color
	_body_mat.roughness = 0.32 if visual_kind == VisualKind.FROST_CRYSTAL else 0.78
	_body_mat.metallic = 0.12 if visual_kind == VisualKind.FROST_CRYSTAL else 0.05
	if visual_kind == VisualKind.RUNE_PILLAR:
		# Mesh trụ mang màu đỉnh (chân tối dần): các mesh khác không có màu đỉnh nên mặc định trắng, không đổi màu.
		_body_mat.vertex_color_use_as_albedo = true

	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = accent_color
	glow_mat.emission_enabled = true
	glow_mat.emission = accent_color
	glow_mat.emission_energy_multiplier = 2.4
	glow_mat.roughness = 0.25
	_glow_mat = glow_mat

	match visual_kind:
		VisualKind.FROST_CRYSTAL:
			_build_crystal_mesh(glow_mat)
		VisualKind.RUIN_WALL:
			_build_ruin_wall_mesh(glow_mat)
		_:
			_build_pillar_mesh()


func _build_pillar_mesh() -> void:
	var pillar := MeshInstance3D.new()
	pillar.name = "RunePillar"
	pillar.mesh = _pillar_slice(0.0, -1.0, false)
	_visual_root.add_child(pillar)


## Lát [y0, y1] của mô hình trụ (y1 < 0 = tới đỉnh) kèm vật liệu; dùng chung cho thân trụ, gốc và khối đổ khi chẻ.
func _pillar_slice(y0: float, y1: float, centered: bool) -> ArrayMesh:
	var mesh := RunePillarMesh.build(prop_size, seed_value, y0, y1, centered)
	RunePillarMesh.assign_materials(mesh, _body_mat, _glow_mat)
	return mesh


func _build_crystal_mesh(glow_mat: StandardMaterial3D) -> void:
	var main := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = prop_size.x * 0.12
	cyl.bottom_radius = prop_size.x * 0.52
	cyl.height = prop_size.y
	cyl.radial_segments = 6
	main.mesh = cyl
	main.material_override = _body_mat
	main.position = Vector3(0.0, prop_size.y * 0.5, 0.0)
	_visual_root.add_child(main)

	for i in 3:
		var ang := TAU * float(i) / 3.0 + 0.4
		var spire := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.04
		sm.bottom_radius = prop_size.x * 0.24
		sm.height = prop_size.y * 0.58
		sm.radial_segments = 5
		spire.mesh = sm
		spire.material_override = glow_mat if i == 0 else _body_mat
		spire.position = Vector3(cos(ang) * prop_size.x * 0.32, sm.height * 0.42, sin(ang) * prop_size.z * 0.32)
		spire.rotation = Vector3(sin(ang) * 0.26, ang, -cos(ang) * 0.26)
		_visual_root.add_child(spire)


func _build_ruin_wall_mesh(glow_mat: StandardMaterial3D) -> void:
	var plinth := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(prop_size.x * 1.06, 0.28, prop_size.z * 1.16)
	plinth.mesh = pm
	plinth.material_override = _body_mat
	plinth.position = Vector3(0.0, 0.14, 0.0)
	_visual_root.add_child(plinth)

	# 4 đoạn tường đá nham nhở nối tiếp + trụ gờ hai đầu để dễ đọc hình dáng tường đổ.
	var seg_heights := [0.96, 0.72, 0.86, 1.0]
	var seg_w := prop_size.x / float(seg_heights.size())
	for i in seg_heights.size():
		var h := prop_size.y * float(seg_heights[i])
		var block := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(seg_w * 0.96, h, prop_size.z * (0.94 if i % 2 == 0 else 1.02))
		block.mesh = bm
		block.material_override = _body_mat
		var lx := -prop_size.x * 0.5 + seg_w * (float(i) + 0.5)
		block.position = Vector3(lx, h * 0.5, 0.0)
		_visual_root.add_child(block)

	for end_sign: float in [-1.0, 1.0]:
		var pier := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(prop_size.z * 1.15, prop_size.y * 1.04, prop_size.z * 1.24)
		pier.mesh = cm
		pier.material_override = _body_mat
		pier.position = Vector3(end_sign * (prop_size.x * 0.46), prop_size.y * 0.52, 0.0)
		_visual_root.add_child(pier)

	var seam := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(prop_size.x * 0.92, 0.09, prop_size.z * 1.06)
	seam.mesh = sm
	var dim_glow := glow_mat.duplicate() as StandardMaterial3D
	dim_glow.emission_energy_multiplier = 1.0
	seam.material_override = dim_glow
	seam.position = Vector3(0.0, prop_size.y * 0.42, 0.0)
	seam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(seam)


func _spawn_debris(impact_origin: Vector3, force: float) -> void:
	var debris_parent := get_parent()
	if debris_parent == null or not is_inside_tree():
		return
	var away_base := global_position - impact_origin
	away_base.y = 0.0
	away_base = away_base.normalized() if away_base.length_squared() > 0.001 else Vector3.FORWARD

	for i in shard_count:
		var is_interactive := i < INTERACTIVE_SHARD_COUNT
		var size := Vector3(
			_rng.randf_range(0.62, 1.05) if is_interactive else _rng.randf_range(0.32, 0.62),
			_rng.randf_range(0.58, 1.08) if is_interactive else _rng.randf_range(0.32, 0.68),
			_rng.randf_range(0.62, 1.05) if is_interactive else _rng.randf_range(0.32, 0.62)
		)
		var chunk: RigidBody3D
		if is_interactive:
			var pchunk := PhysicsDebris.new()
			pchunk.configure_shape(size, _body_mat, 22.0, false, true, seed_value + i * 37)
			chunk = pchunk
		else:
			chunk = _build_rubble_body(size, 12.0, 0.55, 0.75, seed_value + i * 53, RUBBLE_LIFE, DEBRIS_FADE)

		debris_parent.add_child(chunk)
		var height_frac := (float(i) + 0.5) / float(maxi(shard_count, 1))
		var local_off := Vector3(
			_rng.randf_range(-prop_size.x * 0.35, prop_size.x * 0.35),
			clampf(height_frac * prop_size.y * 0.85, 0.4, prop_size.y - 0.3),
			_rng.randf_range(-prop_size.z * 0.35, prop_size.z * 0.35)
		)
		var offset := global_basis * local_off
		chunk.global_position = global_position + offset
		chunk.rotation = Vector3(_rng.randf() * TAU, _rng.randf() * TAU, _rng.randf() * TAU)
		var radial := Vector3(offset.x, 0.0, offset.z)
		radial = radial.normalized() if radial.length_squared() > 0.001 else away_base
		var push_dir := (away_base * 0.65 + radial * 0.55).normalized()
		chunk.linear_velocity = push_dir * _rng.randf_range(force * 0.65, force * 1.25) \
			+ Vector3.UP * _rng.randf_range(3.0, 6.8)
		chunk.angular_velocity = Vector3(
			_rng.randf_range(-6.0, 6.0),
			_rng.randf_range(-6.0, 6.0),
			_rng.randf_range(-6.0, 6.0)
		)
		_debris.append(chunk)
		_register_prop_debris(chunk)

		if chunk is PhysicsDebris:
			(chunk as PhysicsDebris).fade_and_free(DEBRIS_LIFE, DEBRIS_FADE)


func _spawn_stump(parent: Node, cut_y: float, seam_col: Color) -> StaticBody3D:
	var stump := StaticBody3D.new()
	stump.collision_layer = 1
	stump.collision_mask = 0
	stump.position = position
	stump.rotation = rotation
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(prop_size.x, cut_y, prop_size.z)
	col.shape = bs
	col.position = Vector3(0.0, cut_y * 0.5, 0.0)
	stump.add_child(col)

	var mi := MeshInstance3D.new()
	var seam_w := 0.90
	if visual_kind == VisualKind.RUNE_PILLAR:
		mi.mesh = _pillar_slice(0.0, cut_y, false)
		seam_w = RunePillarMesh.width_at(cut_y / prop_size.y) * PILLAR_SEAM_SCALE
	else:
		var bm := BoxMesh.new()
		bm.size = Vector3(prop_size.x * 0.88, cut_y, prop_size.z * 0.88)
		mi.mesh = bm
		mi.material_override = _body_mat
		mi.position = Vector3(0.0, cut_y * 0.5, 0.0)
	stump.add_child(mi)

	var cap := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(prop_size.x * seam_w, 0.08, prop_size.z * seam_w)
	cap.mesh = cm
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = seam_col
	cap_mat.emission_enabled = true
	cap_mat.emission = seam_col
	cap_mat.emission_energy_multiplier = 2.0
	cap.material_override = cap_mat
	cap.position = Vector3(0.0, cut_y - 0.02, 0.0)
	cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stump.add_child(cap)
	parent.add_child(stump)
	return stump


func _spawn_chip_rubble(at: Vector3, dir: Vector3, count: int, hit_col: Color) -> void:
	var parent := get_parent()
	if parent == null or not is_inside_tree():
		return
	var base_dir := dir if dir.length_squared() > 0.001 else Vector3.FORWARD
	for i in count:
		var sz := Vector3(_rng.randf_range(0.18, 0.36), _rng.randf_range(0.18, 0.36), _rng.randf_range(0.18, 0.36))
		var rchunk := _build_rubble_body(sz, 6.0, 0.35, 0.45, seed_value + i * 71 + _crack_count * 13, CHIP_RUBBLE_LIFE, CHIP_RUBBLE_FADE)
		parent.add_child(rchunk)
		rchunk.global_position = at + Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(-0.2, 0.3), _rng.randf_range(-0.4, 0.4))
		rchunk.linear_velocity = base_dir * _rng.randf_range(4.0, 9.0) + Vector3(
			_rng.randf_range(-3.0, 3.0), _rng.randf_range(2.5, 5.5), _rng.randf_range(-3.0, 3.0))
		rchunk.angular_velocity = Vector3(_rng.randf_range(-8.0, 8.0), _rng.randf_range(-8.0, 8.0), _rng.randf_range(-8.0, 8.0))
		_register_prop_debris(rchunk)
		_extra_nodes.append(rchunk)
	if hit_col.a > 0.01 and _visual_root and _visual_root.visible and _crack_count < 4:
		_add_crack_mark(at, hit_col)


func _register_prop_debris(node: RigidBody3D) -> void:
	if node == null or not is_inside_tree():
		return
	var tree := get_tree()
	var live := tree.get_nodes_in_group(GROUP_PROP_DEBRIS)
	var excess := live.size() - MAX_ACTIVE_DEBRIS + 1
	for idx in maxi(excess, 0):
		var old := live[idx]
		if is_instance_valid(old) and not old.is_queued_for_deletion():
			old.queue_free()
	node.add_to_group(GROUP_PROP_DEBRIS)


func _build_rubble_body(sz: Vector3, body_mass: float, lin_damp: float, ang_damp: float,
		rock_seed: int, life_delay: float, fade_dur: float) -> RigidBody3D:
	var rchunk := RigidBody3D.new()
	rchunk.collision_layer = DEBRIS_LAYER
	rchunk.collision_mask = DEBRIS_MASK
	rchunk.mass = body_mass
	rchunk.linear_damp = lin_damp
	rchunk.angular_damp = ang_damp
	rchunk.continuous_cd = true
	var rock := PhysicsDebris.build_faceted_rock(sz, rock_seed)
	var col := CollisionShape3D.new()
	var conv := ConvexPolygonShape3D.new()
	conv.points = rock["points"] as PackedVector3Array
	col.shape = conv
	rchunk.add_child(col)
	var mi := MeshInstance3D.new()
	mi.mesh = rock["mesh"] as ArrayMesh
	mi.material_override = _body_mat
	rchunk.add_child(mi)
	# Scale visual mesh child only; scaling RigidBody3D toward zero triggers Jolt singular basis warnings.
	var tw := rchunk.create_tween()
	tw.tween_interval(life_delay)
	tw.tween_callback(func() -> void:
		rchunk.collision_layer = 0
		rchunk.collision_mask = 0
	)
	tw.tween_property(mi, "scale", Vector3.ZERO, fade_dur)
	tw.tween_callback(rchunk.queue_free)
	return rchunk


func _add_crack_mark(at: Vector3, glow_col: Color) -> void:
	_crack_count += 1
	var mark := MeshInstance3D.new()
	var local_y := clampf(at.y - global_position.y, 0.5, prop_size.y - 0.5)
	# Giữ nguyên thứ tự rút _rng (nghiêng x, xoay y, nghiêng z) để các loại khác không đổi chuỗi ngẫu nhiên.
	var tilt_x := _rng.randf_range(-0.22, 0.22)
	var mark_yaw := _rng.randf() * TAU
	var tilt_z := _rng.randf_range(-0.22, 0.22)
	if visual_kind == VisualKind.RUNE_PILLAR:
		# Tấm bát giác (đỉnh lệch 22.5 do khớp thân) bám theo độ rộng thân tại độ cao này.
		var plate := CylinderMesh.new()
		var radius := RunePillarMesh.width_at(local_y / prop_size.y) * prop_size.x * 0.5 \
			/ RunePillarMesh.FACE_COS * PILLAR_CRACK_SCALE
		plate.top_radius = radius
		plate.bottom_radius = radius
		plate.height = PILLAR_CRACK_HEIGHT
		plate.radial_segments = RunePillarMesh.SIDES
		plate.rings = 1
		mark.mesh = plate
		mark_yaw = RunePillarMesh.HALF_SIDE_ANGLE
	else:
		var bm := BoxMesh.new()
		bm.size = Vector3(prop_size.x * 0.96, 0.09, prop_size.z * 0.96)
		mark.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = glow_col
	m.emission_enabled = true
	m.emission = glow_col
	m.emission_energy_multiplier = 2.0
	mark.material_override = m
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.position = Vector3(0.0, local_y, 0.0)
	mark.rotation = Vector3(tilt_x, mark_yaw, tilt_z)
	_visual_root.add_child(mark)


func _on_damaged(_amount: float, source: Node) -> void:
	if _shattered:
		return
	if source is Node3D:
		_last_source_pos = (source as Node3D).global_position
	var src_pos := _last_source_pos if _last_source_pos.is_finite() else (global_position + Vector3.BACK * 2.0)
	var to_src := src_pos - global_position
	to_src.y = 0.0
	var dir := to_src.normalized() if to_src.length_squared() > 0.001 else Vector3.FORWARD
	var hit_pos := global_position + dir * (prop_size.x * 0.52) + Vector3.UP * clampf(src_pos.y - global_position.y + 0.4, 0.6, prop_size.y * 0.78)
	if health and not health.is_dead:
		var col := _last_hit_color if _last_hit_color.a > 0.01 else accent_color
		_spawn_chip_rubble(hit_pos, dir, 2, col)
		chipped.emit(self, hit_pos, col)
	if _visual_root:
		_visual_root.scale = Vector3(1.06, 0.96, 1.06)
		create_tween().tween_property(_visual_root, "scale", Vector3.ONE, 0.1)
	if _body_mat:
		if _flash_tween and _flash_tween.is_valid():
			_flash_tween.kill()
		_body_mat.albedo_color = _base_body_color.lightened(0.55)
		_flash_tween = create_tween()
		_flash_tween.tween_property(_body_mat, "albedo_color", _base_body_color, 0.14)


func _on_died() -> void:
	shatter(_last_source_pos, _last_impact_force)


func _exit_tree() -> void:
	for n in _extra_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_extra_nodes.clear()
