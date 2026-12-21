class_name PhysicsDebris
extends RigidBody3D
## Mảnh đá / khối cột vật lý tương tác (layer 7 PhysicsDebris = 64):
## - Va chạm với công trình (1), xương ragdoll (2), PlayerBody (8), mặt đất (16), Boss (32) và mảnh khác (64);
##   không nằm trong collision_mask mặc định của PlayerBody nên không làm kẹt nhân vật khi chạy/lăn.
## - Hỗ trợ: (1) Khối thân cột đổ đè Boss (`set_slam_payload`), (2) Đạn đá ném/đánh văng (`arm_projectile`),
##   và (3) Nhấc quỹ đạo bởi Từ Lực (`set_kinetic_held`).

signal slammed(world_pos: Vector3, strength: float, is_heavy: bool)
signal hit_enemy(hurtbox: Hurtbox, pos: Vector3, damage: float)

const DEBRIS_LAYER := 64
const GROUP_NO_GRASP := &"no_grasp"  ## Khối quá lớn, Từ Lực (`KineticGrasp`) không nhấc được
const DEBRIS_MASK := 1 | 2 | 8 | 16 | 32 | 64
const ENEMY_HURTBOX_MASK := 4
const RELEASED_LIFE := 6.0  ## Mảnh được thả/ném từ Từ Lực sống thêm chừng này rồi tan
const DEFAULT_FADE_TIME := 0.45
const PROJECTILE_MIN_SPEED := 8.5
const SLAM_MIN_SPEED := 4.5
const _PHI := 1.618033988749895
const _ICO_VERTS: Array[Vector3] = [
	Vector3(-1.0, _PHI, 0.0), Vector3(1.0, _PHI, 0.0), Vector3(-1.0, -_PHI, 0.0), Vector3(1.0, -_PHI, 0.0),
	Vector3(0.0, -1.0, _PHI), Vector3(0.0, 1.0, _PHI), Vector3(0.0, -1.0, -_PHI), Vector3(0.0, 1.0, -_PHI),
	Vector3(_PHI, 0.0, -1.0), Vector3(_PHI, 0.0, 1.0), Vector3(-_PHI, 0.0, -1.0), Vector3(-_PHI, 0.0, 1.0),
]
const _ICO_TRIS: Array[Vector3i] = [
	Vector3i(0, 11, 5), Vector3i(0, 5, 1), Vector3i(0, 1, 7), Vector3i(0, 7, 10), Vector3i(0, 10, 11),
	Vector3i(1, 5, 9), Vector3i(5, 11, 4), Vector3i(11, 10, 2), Vector3i(10, 7, 6), Vector3i(7, 1, 8),
	Vector3i(3, 9, 4), Vector3i(3, 4, 2), Vector3i(3, 2, 6), Vector3i(3, 6, 8), Vector3i(3, 8, 9),
	Vector3i(4, 9, 5), Vector3i(2, 4, 11), Vector3i(6, 2, 10), Vector3i(8, 6, 7), Vector3i(9, 8, 1),
]

var is_heavy_section: bool = false
var armed_damage: float = 0.0
var armed_poise: float = 0.0
var armed_left: float = 0.0
var slam_damage: float = 0.0
var slam_poise: float = 0.0
var attacker: Node3D

var _kinetic_held: bool = false
var _slam_cd: float = 0.0
var _fading: bool = false  ## Chỉ đúng từ lúc mảnh THỰC SỰ bắt đầu tan, không phải lúc hẹn giờ
var _life_left: float = -1.0  ## Giây còn lại trước khi tan; âm = chưa hẹn
var _fade_time: float = DEFAULT_FADE_TIME
var _hit_ids: Dictionary = {}
var _sensor: Area3D
var _sensor_shape: BoxShape3D
var _fade_tween: Tween
var _visual_mesh: MeshInstance3D


func _ready() -> void:
	add_to_group(&"physics_debris")
	collision_layer = DEBRIS_LAYER
	collision_mask = DEBRIS_MASK
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


static func build_faceted_rock(size: Vector3, seed_val: int = 1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_val)
	var half := size * 0.5
	var norm_inv := 1.0 / sqrt(1.0 + _PHI * _PHI)
	var pts := PackedVector3Array()
	pts.resize(_ICO_VERTS.size())
	for i in _ICO_VERTS.size():
		# Bounded radial perturbation keeps icosahedron strictly convex across all faces.
		var r_mul := rng.randf_range(0.88, 1.02)
		var u := _ICO_VERTS[i] * norm_inv * r_mul
		pts[i] = Vector3(u.x * half.x, u.y * half.y, u.z * half.z)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tri in _ICO_TRIS:
		var va := pts[tri.x]
		var vb := pts[tri.y]
		var vc := pts[tri.z]
		var centroid := (va + vb + vc) / 3.0
		if (vc - va).cross(vb - va).dot(centroid) < 0.0:
			var tmp := vb
			vb = vc
			vc = tmp
		st.add_vertex(va)
		st.add_vertex(vb)
		st.add_vertex(vc)
	st.generate_normals()
	return {"mesh": st.commit(), "points": pts}


func configure_shape(size: Vector3, mat: Material, p_mass: float = 18.0, heavy_section: bool = false,
		faceted: bool = false, shape_seed: int = 0) -> void:
	is_heavy_section = heavy_section
	mass = maxf(p_mass, 1.0)
	linear_damp = 0.35
	angular_damp = 0.45
	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = 0.75
	phys_mat.bounce = 0.14
	physics_material_override = phys_mat

	var col := CollisionShape3D.new()
	var mi := MeshInstance3D.new()
	if faceted or not heavy_section:
		var use_seed := shape_seed if shape_seed != 0 else int(absf(size.x * 131.0 + size.y * 257.0 + size.z * 521.0)) + get_instance_id()
		var rock := build_faceted_rock(size, use_seed)
		var conv := ConvexPolygonShape3D.new()
		conv.points = rock["points"] as PackedVector3Array
		col.shape = conv
		mi.mesh = rock["mesh"] as ArrayMesh
	else:
		var bs := BoxShape3D.new()
		bs.size = size
		col.shape = bs
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm

	add_child(col)
	mi.material_override = mat
	add_child(mi)
	_visual_mesh = mi

	_ensure_sensor(size + Vector3(0.32, 0.32, 0.32))


## Thay mô hình nhìn thấy (vd. lát trụ cổ ngữ khi `DestructibleProp.cleave`); va chạm giữ nguyên.
## Mesh phải tự mang vật liệu theo surface vì `material_override` của `configure_shape` bị gỡ.
func set_visual_mesh(mesh: Mesh) -> void:
	if _visual_mesh == null or mesh == null:
		return
	_visual_mesh.mesh = mesh
	_visual_mesh.material_override = null


func _ensure_sensor(sensor_size: Vector3) -> void:
	if _sensor == null:
		_sensor = Area3D.new()
		_sensor.name = "ImpactSensor"
		_sensor.collision_layer = 0
		_sensor.collision_mask = ENEMY_HURTBOX_MASK
		_sensor.monitoring = false
		_sensor.monitorable = false
		_sensor_shape = BoxShape3D.new()
		var col := CollisionShape3D.new()
		col.shape = _sensor_shape
		_sensor.add_child(col)
		add_child(_sensor)
		_sensor.area_entered.connect(_on_sensor_area_entered)
	_sensor_shape.size = sensor_size


func arm_projectile(dmg: float, poise: float, p_attacker: Node3D = null, duration: float = 2.4) -> void:
	armed_damage = maxf(dmg, 0.0)
	armed_poise = maxf(poise, 0.0)
	attacker = p_attacker
	armed_left = maxf(duration, 0.1)
	_hit_ids.clear()
	if _sensor:
		_sensor.set_deferred(&"monitoring", true)


func set_slam_payload(dmg: float, poise: float) -> void:
	slam_damage = maxf(dmg, 0.0)
	slam_poise = maxf(poise, 0.0)
	is_heavy_section = true
	if _sensor:
		_sensor.set_deferred(&"monitoring", true)


func set_kinetic_held(held: bool) -> void:
	var was_held := _kinetic_held
	_kinetic_held = held
	if _fading:
		return
	if held:
		gravity_scale = 0.0
		linear_damp = 5.5
		angular_damp = 4.0
		collision_layer = 0
		collision_mask = 0
		sleeping = false
		_life_left = -1.0  # đang cầm thì không hết hạn
		scale = Vector3.ONE
		if _visual_mesh:
			_visual_mesh.scale = Vector3.ONE
		freeze = false
	else:
		gravity_scale = 1.0
		linear_damp = 0.35
		angular_damp = 0.45
		collision_layer = DEBRIS_LAYER
		collision_mask = DEBRIS_MASK
		if was_held:
			fade_and_free(RELEASED_LIFE, _fade_time)


func is_kinetic_held() -> bool:
	return _kinetic_held


## Hẹn tan sau `delay` giây. Gọi nhiều lần thì hạn SỚM hơn thắng. Cho tới khi bắt đầu tan,
## mảnh vẫn gây sát thương và vẫn nhấc được bằng Từ Lực.
func fade_and_free(delay: float = 0.0, fade_time: float = DEFAULT_FADE_TIME) -> void:
	if _fading or not is_inside_tree():
		return
	var wanted := maxf(delay, 0.0)
	if _life_left < 0.0 or wanted < _life_left:
		_life_left = wanted
		_fade_time = fade_time


func _start_fade() -> void:
	_fading = true
	_life_left = -1.0
	collision_layer = 0
	collision_mask = 0
	if _sensor:
		_sensor.set_deferred(&"monitoring", false)
	var fade_target: Node3D = _visual_mesh if _visual_mesh else self
	var end_scale := Vector3.ZERO if fade_target != self else Vector3.ONE * 0.05
	_fade_tween = create_tween()
	_fade_tween.tween_property(fade_target, "scale", end_scale, maxf(_fade_time, 0.08))
	_fade_tween.tween_callback(queue_free)


func _physics_process(delta: float) -> void:
	if _life_left >= 0.0 and not _fading:
		_life_left -= delta
		if _life_left <= 0.0:
			_start_fade()
	_slam_cd = maxf(_slam_cd - delta, 0.0)
	if armed_left > 0.0:
		armed_left = maxf(armed_left - delta, 0.0)
		if armed_left <= 0.0 and slam_damage <= 0.0 and _sensor:
			_sensor.set_deferred(&"monitoring", false)
	if _sensor and _sensor.monitoring and not _kinetic_held:
		for area in _sensor.get_overlapping_areas():
			if area is Hurtbox:
				_try_hit_hurtbox(area as Hurtbox)


func _on_sensor_area_entered(area: Area3D) -> void:
	if area is Hurtbox and not _kinetic_held:
		_try_hit_hurtbox(area as Hurtbox)


func _try_hit_hurtbox(hb: Hurtbox) -> void:
	if hb == null or _fading or _kinetic_held:
		return
	var speed := linear_velocity.length()
	var use_armed := armed_left > 0.0 and speed >= PROJECTILE_MIN_SPEED
	var use_slam := is_heavy_section and slam_damage > 0.0 and speed >= SLAM_MIN_SPEED
	if not use_armed and not use_slam:
		return
	var key := hb.health.get_instance_id() if hb.health else hb.get_instance_id()
	if _hit_ids.has(key):
		return
	_hit_ids[key] = true

	var dmg := armed_damage if use_armed else slam_damage
	var poise := armed_poise if use_armed else slam_poise
	var push_dir := linear_velocity.normalized() if speed > 0.01 else Vector3.FORWARD
	var impulse := Vector3(push_dir.x, 0.15, push_dir.z).normalized() * clampf(speed * 0.35, 4.0, 11.0)
	hb.hit(dmg, impulse, attacker if is_instance_valid(attacker) else self)
	var owner_node := hb.health.get_parent() if hb.health else hb.get_parent()
	if owner_node and owner_node.has_method(&"add_poise_damage") and poise > 0.0:
		owner_node.call(&"add_poise_damage", poise)
	hit_enemy.emit(hb, global_position, dmg)
	if use_armed:
		armed_left = 0.0
		linear_velocity *= 0.35
		if slam_damage <= 0.0 and _sensor:
			_sensor.set_deferred(&"monitoring", false)


func _on_body_entered(body: Node) -> void:
	if _kinetic_held or _fading or _slam_cd > 0.0:
		return
	var speed := linear_velocity.length()
	if is_heavy_section and speed >= SLAM_MIN_SPEED:
		_slam_cd = 0.42
		slammed.emit(global_position, clampf(speed / 12.0, 0.35, 1.0), true)
	elif armed_left > 0.0 and speed >= PROJECTILE_MIN_SPEED:
		if body is DestructibleProp and (body as DestructibleProp).is_intact():
			(body as DestructibleProp).apply_impact(armed_damage, global_position, speed * 0.55)
			armed_left = 0.0
			if slam_damage <= 0.0 and _sensor:
				_sensor.set_deferred(&"monitoring", false)
