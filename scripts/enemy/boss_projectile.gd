class_name BossProjectile
extends Area3D
## Đạn tầm xa do Boss bắn: quét đoạn mỗi bước vật lý để chống xuyên khiên/người chơi ở tốc độ cao,
## truyền `self` làm `source` khi gọi `Hurtbox.hit` để `Barrier` tính chuẩn cung chắn ±70°.

const HURTBOX_MASK := 2
const ENVIRONMENT_MASK := 1 | 16

@export var speed: float = 16.0
@export var damage: float = 20.0
@export var knockback: float = 5.0
@export var radius: float = 0.35
@export var lifetime: float = 4.0
@export var turn_rate: float = 0.0
@export var color: Color = Color(0.4, 0.85, 1.0)

var velocity: Vector3 = Vector3.ZERO
var source: Node3D
var target: Node3D

var _age: float = 0.0
var _hit_done: bool = false
var _shape: SphereShape3D
var _core_mesh: MeshInstance3D
var _aura_mesh: MeshInstance3D
var _tail_mesh: MeshInstance3D
var _core_mat: StandardMaterial3D
var _aura_mat: StandardMaterial3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = HURTBOX_MASK
	monitoring = true
	monitorable = false
	_ensure_nodes()
	_sync_visuals()
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)


func launch(origin: Vector3, direction: Vector3, p_speed: float, p_damage: float,
		p_knockback: float, p_radius: float, p_color: Color,
		p_source: Node3D = null, p_target: Node3D = null, p_turn_rate: float = 0.0) -> void:
	speed = p_speed
	damage = p_damage
	knockback = p_knockback
	radius = maxf(p_radius, 0.05)
	color = p_color
	source = p_source
	target = p_target
	turn_rate = p_turn_rate
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	velocity = dir * speed
	global_position = origin
	_orient_along(dir)
	_ensure_nodes()
	_sync_visuals()


func _physics_process(delta: float) -> void:
	if _hit_done:
		return
	_age += delta
	if _age >= lifetime:
		queue_free()
		return
	if turn_rate > 0.0 and is_instance_valid(target):
		var aim := (target.global_position + Vector3.UP - global_position).normalized()
		if aim.length_squared() > 0.0001:
			var cur := velocity.normalized() if velocity.length_squared() > 0.0001 else aim
			var steered := cur.slerp(aim, clampf(turn_rate * delta, 0.0, 1.0)).normalized()
			velocity = steered * speed
			_orient_along(steered)

	var prev_pos := global_position
	var next_pos := prev_pos + velocity * delta
	var space := get_world_3d().direct_space_state if get_world_3d() else null
	if space:
		var hurt_query := PhysicsRayQueryParameters3D.create(prev_pos, next_pos, HURTBOX_MASK)
		hurt_query.collide_with_areas = true
		hurt_query.collide_with_bodies = false
		var hurt_hit := space.intersect_ray(hurt_query)
		if not hurt_hit.is_empty():
			var hit_hurtbox := hurt_hit.get("collider") as Hurtbox
			if hit_hurtbox:
				_apply_hit(hit_hurtbox, hurt_hit.get("position", next_pos))
				return

		var env_query := PhysicsRayQueryParameters3D.create(prev_pos, next_pos, ENVIRONMENT_MASK)
		env_query.collide_with_areas = false
		env_query.collide_with_bodies = true
		if source is CollisionObject3D:
			env_query.exclude = [(source as CollisionObject3D).get_rid()]
		var env_hit := space.intersect_ray(env_query)
		if not env_hit.is_empty() and env_hit.get("collider") is StaticBody3D:
			_despawn()
			return

	global_position = next_pos
	for area in get_overlapping_areas():
		if area is Hurtbox:
			_apply_hit(area as Hurtbox, global_position)
			return


func _on_area_entered(area: Area3D) -> void:
	if _hit_done:
		return
	var hurtbox := area as Hurtbox
	if hurtbox:
		_apply_hit(hurtbox, global_position)


func _apply_hit(hurtbox: Hurtbox, impact_pos: Vector3) -> void:
	if _hit_done:
		return
	_hit_done = true
	var dir := velocity.normalized() if velocity.length_squared() > 0.0001 else Vector3.FORWARD
	var flat_offset := Vector3(impact_pos.x - hurtbox.global_position.x, 0.0, impact_pos.z - hurtbox.global_position.z)
	if flat_offset.length_squared() < 0.01:
		var back := Vector3(dir.x, 0.0, dir.z)
		back = back.normalized() if back.length_squared() > 0.0001 else Vector3.FORWARD
		global_position = hurtbox.global_position - back * maxf(radius, 0.5)
	else:
		global_position = impact_pos
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	var push_dir := flat_dir.normalized() if flat_dir.length_squared() > 0.0001 else dir
	hurtbox.hit(damage, push_dir * knockback, self)
	_despawn()


func _despawn() -> void:
	set_physics_process(false)
	set_deferred("monitoring", false)
	queue_free()


func _orient_along(dir: Vector3) -> void:
	if dir.length_squared() < 0.0001:
		return
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.FORWARD
	global_basis = Basis.looking_at(dir, up)


func _ensure_nodes() -> void:
	if _shape == null:
		_shape = SphereShape3D.new()
		var col := CollisionShape3D.new()
		col.name = "Shape"
		col.shape = _shape
		add_child(col)
	if _core_mesh == null:
		_core_mat = StandardMaterial3D.new()
		_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_core_mesh = MeshInstance3D.new()
		var core := SphereMesh.new()
		core.radius = 1.0
		core.height = 2.0
		core.radial_segments = 12
		core.rings = 8
		_core_mesh.mesh = core
		_core_mesh.material_override = _core_mat
		_core_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_core_mesh)

		_aura_mat = StandardMaterial3D.new()
		_aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_aura_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_aura_mesh = MeshInstance3D.new()
		_aura_mesh.mesh = core
		_aura_mesh.material_override = _aura_mat
		_aura_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_aura_mesh)

		_tail_mesh = MeshInstance3D.new()
		var tail := CylinderMesh.new()
		tail.top_radius = 0.0
		tail.bottom_radius = 0.75
		tail.height = 3.2
		tail.radial_segments = 10
		_tail_mesh.mesh = tail
		_tail_mesh.material_override = _aura_mat
		_tail_mesh.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		_tail_mesh.position = Vector3(0.0, 0.0, 1.5)
		_tail_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_tail_mesh)


func _sync_visuals() -> void:
	if _shape:
		_shape.radius = radius
	if _core_mat:
		_core_mat.albedo_color = color.lightened(0.35) * 2.5
	if _aura_mat:
		_aura_mat.albedo_color = Color(color.r, color.g, color.b, 0.72)
	if _core_mesh:
		_core_mesh.scale = Vector3(radius * 0.65, radius * 0.65, radius * 1.15)
	if _aura_mesh:
		_aura_mesh.scale = Vector3(radius * 1.1, radius * 1.1, radius * 1.7)
	if _tail_mesh:
		_tail_mesh.scale = Vector3.ONE * radius
		_tail_mesh.position = Vector3(0.0, 0.0, radius * 1.5)
