class_name PhysicsDebris
extends RigidBody3D
## Mảnh đá / khối cột vật lý tương tác (layer 7 PhysicsDebris = 64):
## - Va chạm với mặt đất (16), công trình (1), Boss (32) và các mảnh khác (64);
##   không nằm trong collision_mask mặc định của PlayerBody nên không làm kẹt nhân vật khi chạy/lăn.
## - Hỗ trợ: (1) Khối thân cột đổ đè Boss (`set_slam_payload`), (2) Đạn đá ném/đánh văng (`arm_projectile`),
##   và (3) Nhấc quỹ đạo bởi Từ Lực (`set_kinetic_held`).

signal slammed(world_pos: Vector3, strength: float, is_heavy: bool)
signal hit_enemy(hurtbox: Hurtbox, pos: Vector3, damage: float)

const DEBRIS_LAYER := 64
const DEBRIS_MASK := 1 | 16 | 32 | 64
const ENEMY_HURTBOX_MASK := 4
const PROJECTILE_MIN_SPEED := 8.5
const SLAM_MIN_SPEED := 4.5

var is_heavy_section: bool = false
var armed_damage: float = 0.0
var armed_poise: float = 0.0
var armed_left: float = 0.0
var slam_damage: float = 0.0
var slam_poise: float = 0.0
var attacker: Node3D

var _kinetic_held: bool = false
var _slam_cd: float = 0.0
var _fading: bool = false
var _hit_ids: Dictionary = {}
var _sensor: Area3D
var _sensor_shape: BoxShape3D
var _fade_tween: Tween


func _ready() -> void:
	add_to_group(&"physics_debris")
	collision_layer = DEBRIS_LAYER
	collision_mask = DEBRIS_MASK
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


func configure_shape(size: Vector3, mat: Material, p_mass: float = 18.0, heavy_section: bool = false) -> void:
	is_heavy_section = heavy_section
	mass = maxf(p_mass, 1.0)
	linear_damp = 0.35
	angular_damp = 0.45
	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = 0.75
	phys_mat.bounce = 0.14
	physics_material_override = phys_mat

	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	col.shape = bs
	add_child(col)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	add_child(mi)

	_ensure_sensor(size + Vector3(0.32, 0.32, 0.32))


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
		if _fade_tween and _fade_tween.is_valid():
			_fade_tween.kill()
		scale = Vector3.ONE
	else:
		gravity_scale = 1.0
		linear_damp = 0.35
		angular_damp = 0.45
		collision_layer = DEBRIS_LAYER
		collision_mask = DEBRIS_MASK


func is_kinetic_held() -> bool:
	return _kinetic_held


func fade_and_free(delay: float = 0.0, fade_time: float = 0.45) -> void:
	if _fading or not is_inside_tree():
		return
	_fading = true
	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	if delay > 0.0:
		_fade_tween.tween_interval(delay)
	_fade_tween.tween_callback(func() -> void:
		collision_layer = 0
		collision_mask = 0
		if _sensor:
			_sensor.set_deferred(&"monitoring", false)
	)
	_fade_tween.tween_property(self, "scale", Vector3.ONE * 0.01, maxf(fade_time, 0.08))
	_fade_tween.tween_callback(queue_free)


func _physics_process(delta: float) -> void:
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
