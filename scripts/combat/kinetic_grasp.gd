class_name KineticGrasp
extends Node
## Kỹ năng Từ Lực (phím E - lấy cảm hứng Small Magic / Grimoire Showdown):
## - Bấm E lần 1: nhấc tối đa 3 mảnh đá PhysicsDebris lân cận (nếu không có mảnh rời thì rút
##   1 mảnh từ trụ đá DestructibleProp; nếu không có cả hai thì phát Xung Đẩy đánh văng đạn Boss).
## - Bấm E lần 2 (hoặc chuột trái khi chưa chọn phép): phóng toàn bộ đá đang giữ vào tâm ngắm/LockOn.

signal grasped(count: int)
signal launched(count: int, target_pos: Vector3)
signal force_pulsed(origin: Vector3, deflected_count: int)

const MAX_HELD := 3
const PICKUP_RADIUS := 11.5
const PILLAR_EXTRACT_RADIUS := 10.5
const FORCE_PULSE_RADIUS := 8.0
const LAUNCH_SPEED := 34.0
const MANA_COST_GRASP := 8.0
const COOLDOWN := 0.32
const DEBRIS_DAMAGE := 32.0
const DEBRIS_POISE := 28.0

@export var player: Node3D
@export var body: Node3D
@export var camera_rig: Node3D
@export var lock_on: LockOn
@export var mana: Mana
@export var loadout: Loadout

var blocked: bool = false
var held_debris: Array[PhysicsDebris] = []

var _cooldown_left: float = 0.0
var _orbit_time: float = 0.0


func _ready() -> void:
	if loadout:
		loadout.changed.connect(_on_loadout_changed)


func _on_loadout_changed() -> void:
	if _is_heavy_weapon():
		clear_held()


func _is_heavy_weapon() -> bool:
	var item: ItemData = loadout.main_weapon() if loadout else null
	return item != null and item.two_handed_heavy


func _unhandled_input(event: InputEvent) -> void:
	if blocked or _is_heavy_weapon():
		return
	if event.is_action_pressed(&"kinetic"):
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and OS.get_name() != "Headless":
			# Cho phép bấm ngay cả khi không khóa chuột trong test, còn khi chơi bình thường cần chuột khóa.
			if DisplayServer.get_name() != "headless":
				return
		if try_grasp_or_launch():
			get_viewport().set_input_as_handled()


func set_blocked(value: bool) -> void:
	blocked = value


func has_held_debris() -> bool:
	_prune_held()
	return not held_debris.is_empty()


func held_count() -> int:
	_prune_held()
	return held_debris.size()


func clear_held() -> void:
	for d in held_debris:
		if is_instance_valid(d):
			d.set_kinetic_held(false)
			d.fade_and_free(2.5, 0.45)
	held_debris.clear()


func try_grasp_or_launch() -> bool:
	if _is_heavy_weapon():
		return false
	_prune_held()
	if not held_debris.is_empty():
		return launch_all()
	if blocked or _cooldown_left > 0.0 or not is_instance_valid(player):
		return false
	if player.get("_state") != null and int(player.get("_state")) == 3:
		return false
	var origin := player.global_position
	var tree := get_tree() if is_inside_tree() else null
	if tree == null:
		return false

	var candidates: Array[PhysicsDebris] = []
	for node in tree.get_nodes_in_group(&"physics_debris"):
		if not (node is PhysicsDebris) or not is_instance_valid(node):
			continue
		var d := node as PhysicsDebris
		if d.is_kinetic_held() or not d.is_inside_tree() or d.is_in_group(PhysicsDebris.GROUP_NO_GRASP):
			continue
		if d.global_position.distance_to(origin) <= PICKUP_RADIUS:
			candidates.append(d)

	candidates.sort_custom(func(a: PhysicsDebris, b: PhysicsDebris) -> bool:
		return a.global_position.distance_squared_to(origin) < b.global_position.distance_squared_to(origin)
	)

	var picked: Array[PhysicsDebris] = []
	for d in candidates:
		picked.append(d)
		if picked.size() >= MAX_HELD:
			break

	if picked.is_empty():
		var prop := _nearest_intact_prop(tree, origin)
		if prop:
			if mana and not mana.try_use(MANA_COST_GRASP):
				return false
			var chunk := prop.extract_chunk(origin + Vector3.UP * 1.2)
			if chunk:
				picked.append(chunk)
		else:
			return _try_force_pulse(tree, origin)

	if picked.is_empty():
		return false
	if candidates.size() > 0 and mana and not mana.try_use(MANA_COST_GRASP):
		return false

	for d in picked:
		d.set_kinetic_held(true)
		held_debris.append(d)
	_cooldown_left = 0.14
	grasped.emit(held_debris.size())
	return true


func launch_all(custom_target: Vector3 = Vector3.INF) -> bool:
	_prune_held()
	if held_debris.is_empty() or not is_instance_valid(player):
		return false
	var target_pos := custom_target if custom_target.is_finite() else _resolve_aim_target()
	var to_target := target_pos - player.global_position
	to_target.y = 0.0
	if body and to_target.length_squared() > 0.01:
		body.rotation.y = atan2(-to_target.x, -to_target.z)

	var count := 0
	for d in held_debris:
		if not is_instance_valid(d):
			continue
		d.set_kinetic_held(false)
		d.arm_projectile(DEBRIS_DAMAGE, DEBRIS_POISE, player, 2.8)
		var delta_vec := target_pos - d.global_position
		var dir := delta_vec.normalized() if delta_vec.length_squared() > 0.001 else _forward_dir()
		d.linear_velocity = dir * LAUNCH_SPEED + Vector3.UP * 1.4
		d.angular_velocity = Vector3(5.0, 7.5, -4.0)
		count += 1

	held_debris.clear()
	_cooldown_left = COOLDOWN
	if count > 0:
		launched.emit(count, target_pos)
	return count > 0


func _try_force_pulse(tree: SceneTree, origin: Vector3) -> bool:
	var pulse_origin := origin + Vector3.UP * 1.2
	var hit_projs: Array[BossProjectile] = []
	for node in tree.get_nodes_in_group(&"boss_projectile"):
		if node is BossProjectile and is_instance_valid(node):
			var p := node as BossProjectile
			if p.global_position.distance_to(pulse_origin) <= FORCE_PULSE_RADIUS:
				hit_projs.append(p)
	if hit_projs.is_empty():
		return false
	if mana and not mana.try_use(MANA_COST_GRASP):
		return false
	var aim_pt := _resolve_aim_target()
	for p in hit_projs:
		var deflect_dir := (aim_pt - p.global_position).normalized()
		if deflect_dir.length_squared() < 0.001:
			deflect_dir = (p.global_position - pulse_origin).normalized()
		p.deflect_toward(deflect_dir, player, 1.55)
	_cooldown_left = COOLDOWN
	force_pulsed.emit(pulse_origin, hit_projs.size())
	return true


func _physics_process(delta: float) -> void:
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	_prune_held()
	if held_debris.is_empty() or not is_instance_valid(player):
		return
	_orbit_time += delta * 2.4
	var fwd := _forward_dir()
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var base := player.global_position
	var side_offsets: Array[float] = [-1.15, 0.0, 1.15]
	var height_offsets: Array[float] = [1.85, 2.35, 1.95]

	for i in held_debris.size():
		var d := held_debris[i]
		var bob := sin(_orbit_time + float(i) * 2.1) * 0.16
		var slot_pos := base + right * side_offsets[i % 3] + Vector3.UP * (height_offsets[i % 3] + bob) + fwd * 0.35
		d.global_position = d.global_position.lerp(slot_pos, clampf(16.0 * delta, 0.0, 1.0))
		d.linear_velocity = Vector3.ZERO
		d.rotate_y(delta * 2.2)


func _prune_held() -> void:
	for i in range(held_debris.size() - 1, -1, -1):
		var d := held_debris[i]
		if not is_instance_valid(d) or not d.is_inside_tree():
			held_debris.remove_at(i)


func _nearest_intact_prop(tree: SceneTree, origin: Vector3) -> DestructibleProp:
	var best: DestructibleProp = null
	var best_d2 := PILLAR_EXTRACT_RADIUS * PILLAR_EXTRACT_RADIUS
	for node in tree.get_nodes_in_group(&"destructible_prop"):
		if node is DestructibleProp and is_instance_valid(node):
			var p := node as DestructibleProp
			if not p.is_intact():
				continue
			var d2 := p.global_position.distance_squared_to(origin)
			if d2 < best_d2:
				best_d2 = d2
				best = p
	return best


func _resolve_aim_target() -> Vector3:
	if lock_on and is_instance_valid(lock_on.target):
		return CameraRig.lock_point_of(lock_on.target)
	var origin := (player.global_position + Vector3.UP * 1.4) if is_instance_valid(player) else Vector3.ZERO
	var ray_orig := origin
	var ray_dir := _forward_dir()
	if camera_rig and camera_rig.has_method(&"camera_node"):
		var cam := camera_rig.call(&"camera_node") as Camera3D
		if cam:
			ray_orig = cam.global_position
			ray_dir = -cam.global_basis.z
	var world := player.get_world_3d() if is_instance_valid(player) else null
	if world:
		var exclude: Array[RID] = []
		if player is CollisionObject3D:
			exclude.append((player as CollisionObject3D).get_rid())
		var q := PhysicsRayQueryParameters3D.create(ray_orig, ray_orig + ray_dir * 42.0, 1 | 4 | 16 | 32, exclude)
		q.collide_with_areas = true
		var hit := world.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			return hit["position"] as Vector3
	return origin + ray_dir * 22.0


func _forward_dir() -> Vector3:
	if camera_rig and camera_rig.has_method(&"camera_node"):
		var cam := camera_rig.call(&"camera_node") as Camera3D
		if cam:
			return -cam.global_basis.z
	if body:
		return -body.global_basis.z
	return Vector3.FORWARD
