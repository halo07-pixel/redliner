class_name BossProjectile
extends Area3D
## Đạn tầm xa do Boss bắn: quét đoạn mỗi bước vật lý để chống xuyên khiên/người chơi ở tốc độ cao,
## truyền `self` làm `source` khi gọi `Hurtbox.hit` để `Barrier` tính chuẩn cung chắn ±70°.

const HURTBOX_MASK := 2
const ENEMY_HURTBOX_MASK := 4
const ENVIRONMENT_MASK := 1 | 16
const SHADER := preload("res://shaders/boss_projectile.gdshader")
## Dải màu suy ra từ một màu hệ: tối = màu hệ làm tối, lõi = màu hệ làm sáng.
const PALETTE_DARK := 0.55
const PALETTE_CORE := 0.4
const CORE_INTENSITY := 1.25
const AURA_INTENSITY := 1.5
const TAIL_INTENSITY := 3.0
enum Part { CORE, AURA, TAIL }
## Kiểu đạn theo Boss: ORB = mặc định, SHARD = Băng Vệ (tinh thể), EMBER = Thiên Khôi (than hồng),
## STREAK = Thiên Sứ (vệt sáng dài mảnh). Đặt `style` TRƯỚC `launch()`.
enum Style { ORB, SHARD, EMBER, STREAK }
## Mỗi kiểu: số bậc viền, nhịp / độ sâu đốm sáng đuôi, độ nhấp nháy, độ dài và độ rộng đuôi (nhân với radius).
const STYLE_PARAMS := {
	Style.ORB: {"facets": 0, "spark_freq": 30.0, "spark_depth": 0.2, "flicker": 0.18, "tail_stretch": 1.0, "tail_width": 1.0},
	Style.SHARD: {"facets": 4, "spark_freq": 12.0, "spark_depth": 0.5, "flicker": 0.05, "tail_stretch": 1.3, "tail_width": 0.7},
	Style.EMBER: {"facets": 0, "spark_freq": 9.0, "spark_depth": 0.6, "flicker": 0.35, "tail_stretch": 0.9, "tail_width": 1.3},
	Style.STREAK: {"facets": 0, "spark_freq": 40.0, "spark_depth": 0.1, "flicker": 0.04, "tail_stretch": 2.0, "tail_width": 0.45},
}
## Nón đuôi cao 3.2 (nửa chiều cao 1.6); đầu nhọn chồng vào thân đạn một đoạn nhỏ để không hở.
const TAIL_HALF_HEIGHT := 1.6
const TAIL_TIP_OVERLAP := 0.1

@export var speed: float = 16.0
@export var damage: float = 20.0
@export var knockback: float = 5.0
@export var radius: float = 0.35
@export var lifetime: float = 4.0
@export var turn_rate: float = 0.0
@export var color: Color = Color(0.4, 0.85, 1.0)
var style: Style = Style.ORB

var velocity: Vector3 = Vector3.ZERO
var source: Node3D
var target: Node3D

var _age: float = 0.0
var _hit_done: bool = false
var _reflected: bool = false
var _shape: SphereShape3D
var _core_mesh: MeshInstance3D
var _aura_mesh: MeshInstance3D
var _tail_mesh: MeshInstance3D
var _core_mat: ShaderMaterial
var _aura_mat: ShaderMaterial
var _tail_mat: ShaderMaterial


func _ready() -> void:
	add_to_group(&"boss_projectile")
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
		var scan_mask := ENEMY_HURTBOX_MASK if _reflected else HURTBOX_MASK
		var hurt_query := PhysicsRayQueryParameters3D.create(prev_pos, next_pos, scan_mask)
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
			var col_obj := env_hit.get("collider") as Object
			var hit_pos := env_hit.get("position", next_pos) as Vector3
			var hit_nrm := env_hit.get("normal", Vector3.UP) as Vector3
			if col_obj is DestructibleProp and (col_obj as DestructibleProp).is_intact():
				(col_obj as DestructibleProp).apply_impact(damage * 0.9, prev_pos, speed * 0.55, color)
			_emit_env_fx(hit_pos, hit_nrm)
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
	if _reflected and (hurtbox.collision_layer & ENEMY_HURTBOX_MASK) == 0:
		return
	if not _reflected and (hurtbox.collision_layer & HURTBOX_MASK) == 0:
		return
	if not _reflected and hurtbox.sword_guard and hurtbox.sword_guard.is_guarding() and hurtbox.sword_guard.in_parry_window():
		var to_proj := global_position - hurtbox.global_position
		if WardModel.arc_blocks(to_proj, hurtbox.sword_guard.facing_direction()):
			_reflect_from(hurtbox.sword_guard, hurtbox)
			return
	if not _reflected and hurtbox.barrier and hurtbox.barrier.is_up() and hurtbox.barrier.in_parry_window():
		var to_proj := global_position - hurtbox.global_position
		if WardModel.arc_blocks(to_proj, hurtbox.barrier.facing_direction()):
			_reflect_from(hurtbox.barrier, hurtbox)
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


func _reflect_from(guard_node: Node, player_hurtbox: Hurtbox) -> void:
	_reflected = true
	_age = 0.0
	collision_mask = ENEMY_HURTBOX_MASK
	speed *= 1.6
	damage *= 2.0
	color = Color(0.98, 0.90, 0.35)
	var reflect_dir := -velocity.normalized()
	var origin_boss := source
	if is_instance_valid(origin_boss):
		var aim_pt := origin_boss.global_position + Vector3.UP * 1.6
		if origin_boss.has_method(&"get_lock_point"):
			aim_pt = origin_boss.call(&"get_lock_point")
		var to_boss := aim_pt - global_position
		if to_boss.length_squared() > 0.001:
			reflect_dir = to_boss.normalized()
		target = origin_boss
	source = player_hurtbox.get_parent() as Node3D if player_hurtbox else null
	velocity = reflect_dir * speed
	_orient_along(reflect_dir)
	_sync_visuals()
	if guard_node and guard_node.has_method(&"notify_parried_projectile"):
		guard_node.call(&"notify_parried_projectile", self, damage)


func _emit_env_fx(pos: Vector3, normal: Vector3) -> void:
	if not is_inside_tree():
		return
	var burst := get_tree().get_first_node_in_group(&"impact_burst_fx")
	if burst and burst.has_method(&"spawn_starburst"):
		burst.call(&"spawn_starburst", pos, color, Color.WHITE, clampf(radius * 3.2, 0.9, 1.8), get_instance_id() & 255)
		burst.call(&"spawn_ground_smoke", pos, 1.1)
	if normal.y > 0.65:
		var gp := get_tree().get_first_node_in_group(&"ground_physics_fx")
		if gp and gp.has_method(&"spawn_crater"):
			gp.call(&"spawn_crater", pos, 1.6, 0.35, color, get_instance_id() & 255)


func shatter_by_clash(burst_color: Color = Color.TRANSPARENT) -> void:
	if _hit_done:
		return
	_hit_done = true
	if is_inside_tree():
		var col := burst_color if burst_color.a > 0.01 else color
		var burst := get_tree().get_first_node_in_group(&"impact_burst_fx")
		if burst and burst.has_method(&"spawn_starburst"):
			burst.call(&"spawn_starburst", global_position, col, Color.WHITE, clampf(radius * 3.8, 1.2, 2.2), get_instance_id() & 255)
	_despawn()


func deflect_toward(new_dir: Vector3, attacker_node: Node3D, speed_mult: float = 1.45) -> void:
	if _hit_done:
		return
	_reflected = true
	_age = 0.0
	collision_mask = ENEMY_HURTBOX_MASK
	speed *= clampf(speed_mult, 1.0, 2.2)
	damage *= 1.65
	color = Color(0.95, 0.88, 0.35)
	var d := new_dir.normalized() if new_dir.length_squared() > 0.0001 else -velocity.normalized()
	if is_instance_valid(source) and source.has_method(&"get_lock_point") and new_dir.length_squared() <= 0.0001:
		var aim_pt: Vector3 = source.call(&"get_lock_point")
		d = (aim_pt - global_position).normalized()
		target = source
	else:
		target = source if is_instance_valid(source) else null
	source = attacker_node
	velocity = d * speed
	_orient_along(d)
	_sync_visuals()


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
		_core_mat = _make_part_material(Part.CORE, CORE_INTENSITY)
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

		_aura_mat = _make_part_material(Part.AURA, AURA_INTENSITY)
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
		_tail_mat = _make_part_material(Part.TAIL, TAIL_INTENSITY)
		_tail_mesh.material_override = _tail_mat
		_tail_mesh.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		_tail_mesh.position = Vector3(0.0, 0.0, 1.5)
		_tail_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_tail_mesh)


func _make_part_material(part: int, intensity: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter(&"part", part)
	mat.set_shader_parameter(&"intensity", intensity)
	# Pha nhấp nháy cố định theo viên đạn, tái lập được (không dùng randf).
	mat.set_shader_parameter(&"seed", float(get_instance_id() & 255) / 255.0)
	return mat


static func style_for_trait(trait_kind: int) -> Style:
	match trait_kind:
		BossProfile.TraitKind.FROST_DOMAIN:
			return Style.SHARD
		BossProfile.TraitKind.IRON_COLOSSUS:
			return Style.EMBER
		BossProfile.TraitKind.SKY_SERAPH:
			return Style.STREAK
	return Style.ORB


func _apply_style(mat: ShaderMaterial) -> void:
	var params: Dictionary = STYLE_PARAMS[style]
	for key in ["facets", "spark_freq", "spark_depth", "flicker"]:
		mat.set_shader_parameter(StringName(key), params[key])


func _apply_palette(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter(&"dark_color", color.darkened(PALETTE_DARK))
	mat.set_shader_parameter(&"mid_color", color)
	mat.set_shader_parameter(&"core_color", color.lightened(PALETTE_CORE))


func _sync_visuals() -> void:
	if _shape:
		_shape.radius = radius
	for mat in [_core_mat, _aura_mat, _tail_mat]:
		if mat:
			_apply_palette(mat)
			_apply_style(mat)
	if _core_mesh:
		_core_mesh.scale = Vector3(radius * 0.65, radius * 0.65, radius * 1.15)
	if _aura_mesh:
		_aura_mesh.scale = Vector3(radius * 1.1, radius * 1.1, radius * 1.7)
	if _tail_mesh:
		var tail: Dictionary = STYLE_PARAMS[style]
		# Mesh nón xoay -90° quanh X nên trục cao của mesh là trục Y cục bộ (scale.y).
		_tail_mesh.scale = Vector3(tail["tail_width"], tail["tail_stretch"], tail["tail_width"]) * radius
		_tail_mesh.position = Vector3(0.0, 0.0, radius * (TAIL_HALF_HEIGHT * tail["tail_stretch"] - TAIL_TIP_OVERLAP))
