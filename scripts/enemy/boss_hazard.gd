class_name BossHazard
extends Node3D
## Thực thể hỗ trợ & nguy hiểm trên đấu trường do Boss triệu hồi:
## - SHOCKWAVE_RING: Sóng chấn động lan mặt sàn (nhảy hoặc bay Phong Thăng để né).
## - FROST_CRYSTAL: Trụ băng cộng hưởng có Health + Hurtbox (layer 4) giảm sát thương Boss; phá vỡ sẽ phản nổ lên Boss!
## - CHILL_FIELD: Vùng sương lạnh mặt sàn gây sát thương nhỏ liên tục cho Player đứng dưới đất.
## - SOLAR_ORB: Cầu vệ tinh bay quanh Thiên Khôi tự bắn đạn vàng xen kẽ.
## - LIGHT_BEAM_SWEEP: Tia quang năng quét ngang tầm thấp buộc Player nhảy/bay hoặc lướt Q.
## Tất cả tự thêm vào group `boss_hazard` để ArenaDirector.reset_encounter() dọn sạch.

enum Kind { SHOCKWAVE_RING, FROST_CRYSTAL, CHILL_FIELD, SOLAR_ORB, LIGHT_BEAM_SWEEP }

signal crystal_shattered_by_player(crystal: BossHazard, boss_ref: Boss)

const HURTBOX_MASK := 2
const PLAYER_GROUND_CLEARANCE := 1.35
const ZONE_SHADER := preload("res://shaders/telegraph.gdshader")
const FIELD_BASE_ALPHA := 0.3
const FIELD_RIM_ALPHA := 0.8
const FIELD_RIM_WIDTH := 0.9
## Vùng sương là nguy hiểm đang hoạt động nên viền giữ sáng ở mức wind-up cao, nhịp thở chậm.
const FIELD_PROGRESS := 0.35

var kind: Kind = Kind.SHOCKWAVE_RING
var owner_boss: Boss
var damage: float = 18.0
var speed: float = 10.0
var max_radius: float = 20.0
var duration: float = 8.0
var color: Color = Color(0.4, 0.85, 1.0)
var orbit_angle: float = 0.0
var orbit_radius: float = 3.2

var _age: float = 0.0
var _radius: float = 0.8
var _hit_player: bool = false
var _tick_acc: float = 0.0
var _mesh: MeshInstance3D
var _mat: StandardMaterial3D
var _health: Health
var _hurtbox: Hurtbox
var _broken: bool = false
var _beam_yaw_start: float = 0.0
var _beam_sweep_rad: float = 2.0


func setup_shockwave(p_boss: Boss, p_origin: Vector3, p_damage: float, p_speed: float,
		p_max_radius: float, p_color: Color) -> void:
	kind = Kind.SHOCKWAVE_RING
	owner_boss = p_boss
	damage = p_damage
	speed = maxf(p_speed, 3.0)
	max_radius = maxf(p_max_radius, 4.0)
	duration = max_radius / speed + 0.1
	color = p_color
	global_position = Vector3(p_origin.x, p_origin.y + 0.08, p_origin.z)
	_build_shockwave_visual()


func setup_frost_crystal(p_boss: Boss, p_pos: Vector3, p_hp: float, p_damage: float,
		p_duration: float, p_color: Color) -> void:
	kind = Kind.FROST_CRYSTAL
	owner_boss = p_boss
	damage = p_damage
	duration = p_duration
	color = p_color
	global_position = p_pos
	_build_crystal_node(p_hp)


func setup_chill_field(p_boss: Boss, p_pos: Vector3, p_radius: float, p_duration: float, p_color: Color) -> void:
	kind = Kind.CHILL_FIELD
	owner_boss = p_boss
	max_radius = p_radius
	duration = p_duration
	color = p_color
	global_position = Vector3(p_pos.x, p_pos.y + 0.05, p_pos.z)
	_build_field_visual()


func setup_solar_orb(p_boss: Boss, p_angle: float, p_radius: float, p_damage: float,
		p_duration: float, p_color: Color) -> void:
	kind = Kind.SOLAR_ORB
	owner_boss = p_boss
	orbit_angle = p_angle
	orbit_radius = p_radius
	damage = p_damage
	duration = p_duration
	color = p_color
	_build_orb_visual()


func setup_light_beam(p_boss: Boss, p_origin: Vector3, p_yaw: float, p_length: float,
		p_damage: float, p_duration: float, p_color: Color) -> void:
	kind = Kind.LIGHT_BEAM_SWEEP
	owner_boss = p_boss
	max_radius = p_length
	damage = p_damage
	duration = maxf(p_duration, 1.4)
	color = p_color
	_beam_yaw_start = p_yaw - 1.0
	_beam_sweep_rad = 2.0
	global_position = Vector3(p_origin.x, p_origin.y + 1.05, p_origin.z)
	rotation.y = _beam_yaw_start
	_build_beam_visual()


func _ready() -> void:
	add_to_group(&"boss_hazard")


func _physics_process(delta: float) -> void:
	if _broken:
		return
	_age += delta
	if _age >= duration:
		_on_expire()
		return
	match kind:
		Kind.SHOCKWAVE_RING:
			_tick_shockwave(delta)
		Kind.FROST_CRYSTAL:
			_tick_crystal(delta)
		Kind.CHILL_FIELD:
			_tick_chill_field(delta)
		Kind.SOLAR_ORB:
			_tick_solar_orb(delta)
		Kind.LIGHT_BEAM_SWEEP:
			_tick_light_beam(delta)


func _tick_shockwave(delta: float) -> void:
	_radius += speed * delta
	if _mesh:
		_mesh.scale = Vector3(_radius, 1.0, _radius)
	if _mat:
		var fade := clampf(1.0 - _radius / max_radius, 0.0, 1.0)
		_mat.albedo_color = Color(color.r, color.g, color.b, 0.85 * fade)
	if _hit_player:
		return
	var player := _find_player()
	if player == null:
		return
	var flat := Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z).length()
	var dy := player.global_position.y - global_position.y
	if absf(flat - _radius) <= 0.95 and dy >= -0.5 and dy <= PLAYER_GROUND_CLEARANCE:
		var hb := player.get_node_or_null("Hurtbox") as Hurtbox
		if hb:
			_hit_player = true
			var push := (player.global_position - global_position)
			push.y = 0.0
			var dir := push.normalized() if push.length_squared() > 0.001 else Vector3.FORWARD
			hb.hit(damage, dir * 7.5 + Vector3.UP * 2.5, self)


func _tick_crystal(_delta: float) -> void:
	if _mesh:
		_mesh.rotation.y += 0.012
	if _mat:
		var pulse := 0.5 + 0.5 * sin(_age * (4.0 + _age * 0.8))
		_mat.emission_energy_multiplier = 1.6 + pulse * 2.2


func _tick_chill_field(delta: float) -> void:
	_tick_acc += delta
	if _tick_acc < 0.35:
		return
	_tick_acc = 0.0
	var player := _find_player()
	if player == null:
		return
	var flat := Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z).length()
	var dy := player.global_position.y - global_position.y
	if flat <= max_radius and dy <= 1.4:
		var hb := player.get_node_or_null("Hurtbox") as Hurtbox
		if hb:
			hb.hit(3.5, Vector3.ZERO, self)


func _tick_solar_orb(delta: float) -> void:
	if not is_instance_valid(owner_boss) or not owner_boss.is_inside_tree() or owner_boss._state == Boss.State.DEAD:
		queue_free()
		return
	orbit_angle += delta * 2.4
	var center_pos := owner_boss.global_position + Vector3.UP * 2.4
	global_position = center_pos + Vector3(cos(orbit_angle) * orbit_radius, sin(orbit_angle * 2.0) * 0.45, sin(orbit_angle) * orbit_radius)
	_tick_acc += delta
	if _tick_acc >= 1.85:
		_tick_acc = 0.0
		_fire_orb_bolt()


func _fire_orb_bolt() -> void:
	var player := _find_player()
	var parent_node := owner_boss.get_parent() if is_instance_valid(owner_boss) else get_parent()
	if player == null or parent_node == null:
		return
	var dir := (player.global_position + Vector3.UP * 1.1 - global_position).normalized()
	var proj := BossProjectile.new()
	parent_node.add_child(proj)
	proj.style = BossProjectile.Style.SHARD
	proj.launch(global_position, dir, 16.5, damage, 4.5, 0.28, color, owner_boss, player, 0.4)


func _tick_light_beam(delta: float) -> void:
	if _age < 0.65:
		if _mat:
			_mat.albedo_color = Color(color.r, color.g, color.b, 0.25 + 0.3 * (_age / 0.65))
		return
	var sweep_t := clampf((_age - 0.65) / maxf(duration - 0.65, 0.1), 0.0, 1.0)
	rotation.y = _beam_yaw_start + _beam_sweep_rad * sweep_t
	if _mat:
		_mat.albedo_color = Color(color.r, color.g, color.b, 0.95)
	_tick_acc += delta
	if _tick_acc < 0.15:
		return
	_tick_acc = 0.0
	var player := _find_player()
	if player == null:
		return
	var local_p := to_local(player.global_position + Vector3.UP * 1.0)
	if local_p.z <= 0.0 and local_p.z >= -max_radius and absf(local_p.x) <= 0.75 and absf(local_p.y) <= 0.95:
		var hb := player.get_node_or_null("Hurtbox") as Hurtbox
		if hb:
			var push := -global_basis.z
			hb.hit(damage, push * 6.5, self)


func _on_expire() -> void:
	if kind == Kind.FROST_CRYSTAL and not _broken:
		var player := _find_player()
		if player and player.global_position.distance_to(global_position) <= 5.2:
			var hb := player.get_node_or_null("Hurtbox") as Hurtbox
			if hb:
				var away := (player.global_position - global_position).normalized()
				hb.hit(damage, away * 8.0, self)
	_broken = true
	queue_free()


func _find_player() -> Node3D:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group(&"player") as Node3D


# ------------------------------------------------------------ dựng hình
func _build_shockwave_visual() -> void:
	_mesh = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 8
	_mesh.mesh = torus
	_mesh.scale = Vector3(_radius, 1.0, _radius)
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.albedo_color = color
	_mesh.material_override = _mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)


func _build_crystal_node(p_hp: float) -> void:
	add_to_group(&"lock_target")
	_mesh = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.06
	cyl.bottom_radius = 0.75
	cyl.height = 3.2
	cyl.radial_segments = 6
	_mesh.mesh = cyl
	_mesh.position.y = 1.6
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = color
	_mat.emission_enabled = true
	_mat.emission = color
	_mat.emission_energy_multiplier = 2.0
	_mat.roughness = 0.16
	_mesh.material_override = _mat
	add_child(_mesh)

	_health = Health.new()
	_health.max_health = p_hp
	add_child(_health)
	_health.reset()
	_health.died.connect(_on_crystal_broken)

	_hurtbox = Hurtbox.new()
	_hurtbox.collision_layer = 4
	_hurtbox.collision_mask = 0
	_hurtbox.monitoring = false
	_hurtbox.health = _health
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.85
	cap.height = 3.3
	shape.shape = cap
	shape.position.y = 1.65
	_hurtbox.add_child(shape)
	add_child(_hurtbox)


func get_lock_point() -> Vector3:
	return global_position + Vector3.UP * 1.6


func _on_crystal_broken() -> void:
	if _broken:
		return
	_broken = true
	remove_from_group(&"lock_target")
	if _hurtbox:
		_hurtbox.set_deferred(&"monitorable", false)
	crystal_shattered_by_player.emit(self, owner_boss)
	queue_free()


func _build_field_visual() -> void:
	_mesh = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = max_radius
	disc.bottom_radius = max_radius
	disc.height = 0.04
	disc.radial_segments = 40
	_mesh.mesh = disc
	var zone := ShaderMaterial.new()
	zone.shader = ZONE_SHADER
	zone.set_shader_parameter(&"tint", Color(color.r, color.g, color.b))
	zone.set_shader_parameter(&"base_alpha", FIELD_BASE_ALPHA)
	zone.set_shader_parameter(&"rim_alpha", FIELD_RIM_ALPHA)
	zone.set_shader_parameter(&"rim_width", FIELD_RIM_WIDTH)
	zone.set_shader_parameter(&"mesh_radius", max_radius)
	zone.set_shader_parameter(&"progress", FIELD_PROGRESS)
	_mesh.material_override = zone
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)


func _build_orb_visual() -> void:
	_mesh = MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.36
	sp.height = 0.72
	_mesh.mesh = sp
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_color = color.lightened(0.3) * 2.2
	_mesh.material_override = _mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)


func _build_beam_visual() -> void:
	_mesh = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.32, 0.32, max_radius)
	_mesh.mesh = bm
	_mesh.position = Vector3(0.0, 0.0, -max_radius * 0.5)
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.albedo_color = Color(color.r, color.g, color.b, 0.3)
	_mesh.material_override = _mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
