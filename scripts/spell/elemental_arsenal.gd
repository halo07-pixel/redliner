class_name ElementalArsenal
extends Node
## Bộ thực thi 5 phép nguyên tố (NOVA, STRIKE, SLASH, PRISON, SIPHON).
## Quản lý vùng cháy, tia sét phụ, lưỡi kiếm khí bay quét Hurtbox, băng ngục và trận pháp hồi nguyên.
## Giao tiếp ra ngoài bằng signal để FX và âm thanh tự phản ứng.

signal elemental_triggered(kind: int, level: int, origin: Vector3, target_pos: Vector3, skill: SpellSkill)
signal secondary_strike(origin: Vector3, target_pos: Vector3, radius: float, skill: SpellSkill)
signal slash_wave_spawned(origin: Vector3, velocity: Vector3, width: float, roll_rad: float, max_range: float, skill: SpellSkill)
signal zone_ticked(kind: int, origin: Vector3, radius: float, skill: SpellSkill)
signal cleared

const HURTBOX_MASK := 4
const MAX_HITS := 32

const NOVA_DEFAULT_DURATION := 3.0
const NOVA_BURN_INTERVAL := 0.5
const NOVA_BURN_DAMAGE: Array[float] = [6.0, 9.0, 12.0]

const STRIKE_AIM_DISTANCE := 12.0
const STRIKE_SUB_DELAY := 0.15
const STRIKE_SUB_OFFSET := 3.5
const STRIKE_SUB_RADIUS := 2.0
const STRIKE_SUB_DAMAGE := 35.0
const STRIKE_SUB_COUNTS: Array[int] = [0, 2, 4]

const SLASH_SPEED := 18.0
const SLASH_SPAWN_HEIGHT := 1.25
const SLASH_SPAWN_FORWARD := 0.9
const SLASH_BOX_HEIGHT := 1.6
const SLASH_SWEEP_PAD := 0.8
const SLASH_DUAL_DELAY := 0.08
const SLASH_DUAL_ROLL_DEG := 18.0

const PRISON_AIM_DISTANCE := 8.0
const PRISON_CHILL_MULTIPLIER := 0.65

const SIPHON_DEFAULT_RADIUS := 4.5
const SIPHON_DEFAULT_DURATION := 4.0
const SIPHON_TICK_INTERVAL := 0.5
const SIPHON_HEAL_LEVELS: Array[float] = [2.5, 4.0, 6.0]
const SIPHON_STAMINA_LEVELS: Array[float] = [6.0, 9.0, 12.0]

@export var player: Node3D
@export var body: Node3D
@export var lock_on: LockOn
@export var camera_rig: CameraRig
@export var loadout: Loadout
@export var health: Health
@export var stamina: Stamina

var _burn_zones: Array[Dictionary] = []
var _pending_strikes: Array[Dictionary] = []
var _slash_waves: Array[Dictionary] = []
var _pending_slashes: Array[Dictionary] = []
var _siphon_zones: Array[Dictionary] = []
var _sphere_shape := SphereShape3D.new()
var _cylinder_shape := CylinderShape3D.new()
var _box_shape := BoxShape3D.new()


func _physics_process(delta: float) -> void:
	tick(delta)


## Tách khỏi _physics_process để unit test chủ động tiến thời gian.
func tick(delta: float) -> void:
	if delta <= 0.0:
		return
	_tick_burn_zones(delta)
	_tick_pending_strikes(delta)
	_tick_pending_slashes(delta)
	_tick_slash_waves(delta)
	_tick_siphon_zones(delta)


func execute(skill: SpellSkill, level: int, aim_yaw: float, aim_pitch: float) -> void:
	if skill == null:
		return
	var clamped_level := clampi(level, 1, 3)
	match skill.effect_kind:
		SpellSkill.EffectKind.NOVA:
			_cast_nova(skill, clamped_level)
		SpellSkill.EffectKind.STRIKE:
			_cast_strike(skill, clamped_level, aim_yaw, aim_pitch)
		SpellSkill.EffectKind.SLASH:
			_cast_slash(skill, clamped_level, aim_yaw, aim_pitch)
		SpellSkill.EffectKind.PRISON:
			_cast_prison(skill, clamped_level, aim_yaw, aim_pitch)
		SpellSkill.EffectKind.SIPHON:
			_cast_siphon(skill, clamped_level)


## Dọn sạch mọi vùng cháy, tia phụ, kiếm khí và trận pháp đang hoạt động (khi reset trận).
func clear_active() -> void:
	_burn_zones.clear()
	_pending_strikes.clear()
	_slash_waves.clear()
	_pending_slashes.clear()
	_siphon_zones.clear()
	cleared.emit()


func active_count() -> int:
	return _burn_zones.size() + _pending_strikes.size() + _slash_waves.size() \
		+ _pending_slashes.size() + _siphon_zones.size()


# ------------------------------------------------------------ 5 phép nguyên tố
func _cast_nova(skill: SpellSkill, level: int) -> void:
	var origin := _origin_pos()
	var zone_origin := _ground_below(origin) if not _is_grounded() else origin
	var radius := maxf(skill.length_for(level), 1.0)
	var dmg := _scaled_damage(skill.damage_for(level))
	var kb := skill.knockback_for(level)
	var hit_ids: Dictionary = {}
	for hb in _query_sphere(origin + Vector3.UP * 1.0, radius):
		hit_ids[hb.get_instance_id()] = true
		var away := hb.global_position - origin
		away.y = 0.0
		var dir := away.normalized() if away.length_squared() > 0.0001 else Vector3.FORWARD
		hb.hit(dmg, dir * kb, player)
	if not _is_grounded() and origin.distance_to(zone_origin) > 1.5:
		for hb in _query_sphere(zone_origin + Vector3.UP * 1.0, radius):
			if hit_ids.has(hb.get_instance_id()):
				continue
			var away := hb.global_position - zone_origin
			away.y = 0.0
			var dir := away.normalized() if away.length_squared() > 0.0001 else Vector3.FORWARD
			hb.hit(dmg, dir * kb, player)
	var duration := skill.duration_for(level)
	if duration <= 0.0:
		duration = NOVA_DEFAULT_DURATION
	var burn_dmg := _scaled_damage(NOVA_BURN_DAMAGE[level - 1])
	_burn_zones.append({
		"origin": zone_origin,
		"radius": radius,
		"damage": burn_dmg,
		"left": duration,
		"tick_acc": 0.0,
		"skill": skill,
	})
	elemental_triggered.emit(SpellSkill.EffectKind.NOVA, level, zone_origin, zone_origin, skill)


func _cast_strike(skill: SpellSkill, level: int, aim_yaw: float, aim_pitch: float) -> void:
	var origin := _origin_pos()
	var target_pos := _resolve_target_pos(origin, aim_yaw, aim_pitch, STRIKE_AIM_DISTANCE)
	var radius := maxf(skill.width_for(level), 1.0)
	var dmg := _scaled_damage(skill.damage_for(level))
	var kb := skill.knockback_for(level)
	for hb in _query_cylinder(target_pos + Vector3.UP * 1.5, radius, 5.0):
		var away := hb.global_position - target_pos
		away.y = 0.0
		var dir := away.normalized() if away.length_squared() > 0.0001 else Vector3.ZERO
		hb.hit(dmg, dir * kb, player)
	var sub_count: int = STRIKE_SUB_COUNTS[level - 1]
	if sub_count > 0:
		var sub_dmg := _scaled_damage(STRIKE_SUB_DAMAGE)
		for i in sub_count:
			var angle := float(i) * TAU / float(sub_count) + 0.35
			var sub_pos := target_pos + Vector3(cos(angle), 0.0, sin(angle)) * STRIKE_SUB_OFFSET
			_pending_strikes.append({
				"origin": origin,
				"pos": sub_pos,
				"radius": STRIKE_SUB_RADIUS,
				"damage": sub_dmg,
				"delay": STRIKE_SUB_DELAY,
				"skill": skill,
			})
	elemental_triggered.emit(SpellSkill.EffectKind.STRIKE, level, origin, target_pos, skill)


func _cast_slash(skill: SpellSkill, level: int, aim_yaw: float, aim_pitch: float) -> void:
	var origin := _origin_pos()
	var dir := Basis.from_euler(Vector3(aim_pitch, aim_yaw, 0.0)) * Vector3.FORWARD
	var max_range := maxf(skill.length_for(level), 4.0)
	var width := maxf(skill.width_for(level), 1.0)
	var dmg := _scaled_damage(skill.damage_for(level))
	var kb := skill.knockback_for(level)
	var spawn_origin := origin + Vector3.UP * SLASH_SPAWN_HEIGHT + dir * SLASH_SPAWN_FORWARD
	var first_roll := deg_to_rad(-SLASH_DUAL_ROLL_DEG) if level >= 3 else 0.0
	_spawn_slash_wave(spawn_origin, dir, width, max_range, dmg, kb, first_roll, skill)
	if level >= 3:
		_pending_slashes.append({
			"dir": dir,
			"width": width,
			"max_range": max_range,
			"damage": dmg,
			"knockback": kb,
			"roll_rad": deg_to_rad(SLASH_DUAL_ROLL_DEG),
			"delay": SLASH_DUAL_DELAY,
			"skill": skill,
		})
	elemental_triggered.emit(SpellSkill.EffectKind.SLASH, level, spawn_origin, spawn_origin + dir * max_range, skill)


func _cast_prison(skill: SpellSkill, level: int, aim_yaw: float, aim_pitch: float) -> void:
	var origin := _origin_pos()
	var target_pos := _resolve_target_pos(origin, aim_yaw, aim_pitch, PRISON_AIM_DISTANCE)
	var radius := maxf(skill.length_for(level), 1.5)
	var duration := skill.duration_for(level)
	if duration <= 0.0:
		duration = 3.0
	var dmg := _scaled_damage(skill.damage_for(level))
	for hb in _query_cylinder(target_pos + Vector3.UP * 1.5, radius, 5.0):
		hb.hit(dmg, Vector3.ZERO, player)
		var owner_node := hb.get_parent()
		if owner_node and owner_node.has_method(&"apply_chill"):
			owner_node.call(&"apply_chill", PRISON_CHILL_MULTIPLIER, duration)
		elif hb.health and hb.health.get_parent() and hb.health.get_parent().has_method(&"apply_chill"):
			hb.health.get_parent().call(&"apply_chill", PRISON_CHILL_MULTIPLIER, duration)
	elemental_triggered.emit(SpellSkill.EffectKind.PRISON, level, origin, target_pos, skill)


func _cast_siphon(skill: SpellSkill, level: int) -> void:
	var origin := _origin_pos()
	var zone_origin := _ground_below(origin) if not _is_grounded() else origin
	var radius := skill.length_for(level)
	if radius <= 0.0:
		radius = SIPHON_DEFAULT_RADIUS
	var duration := skill.duration_for(level)
	if duration <= 0.0:
		duration = SIPHON_DEFAULT_DURATION
	_siphon_zones.append({
		"origin": zone_origin,
		"radius": radius,
		"heal": SIPHON_HEAL_LEVELS[level - 1],
		"stamina": SIPHON_STAMINA_LEVELS[level - 1],
		"damage": _scaled_damage(skill.damage_for(level)),
		"left": duration,
		"tick_acc": 0.0,
		"skill": skill,
	})
	elemental_triggered.emit(SpellSkill.EffectKind.SIPHON, level, zone_origin, zone_origin, skill)


# ------------------------------------------------------------ cập nhật vùng & đạn
func _tick_burn_zones(delta: float) -> void:
	for i in range(_burn_zones.size() - 1, -1, -1):
		var z: Dictionary = _burn_zones[i]
		z["left"] = float(z["left"]) - delta
		z["tick_acc"] = float(z["tick_acc"]) + delta
		while float(z["tick_acc"]) >= NOVA_BURN_INTERVAL:
			z["tick_acc"] = float(z["tick_acc"]) - NOVA_BURN_INTERVAL
			var origin: Vector3 = z["origin"]
			var radius: float = z["radius"]
			var dmg: float = z["damage"]
			for hb in _query_cylinder(origin + Vector3.UP * 1.5, radius, 4.0):
				hb.hit(dmg, Vector3.ZERO, player)
			zone_ticked.emit(SpellSkill.EffectKind.NOVA, origin, radius, z["skill"])
		if float(z["left"]) <= 0.0:
			_burn_zones.remove_at(i)


func _tick_pending_strikes(delta: float) -> void:
	for i in range(_pending_strikes.size() - 1, -1, -1):
		var s: Dictionary = _pending_strikes[i]
		s["delay"] = float(s["delay"]) - delta
		if float(s["delay"]) <= 0.0:
			var pos: Vector3 = s["pos"]
			var radius: float = s["radius"]
			var dmg: float = s["damage"]
			for hb in _query_cylinder(pos + Vector3.UP * 1.5, radius, 5.0):
				hb.hit(dmg, Vector3.ZERO, player)
			secondary_strike.emit(s["origin"], pos, radius, s["skill"])
			_pending_strikes.remove_at(i)


func _tick_pending_slashes(delta: float) -> void:
	for i in range(_pending_slashes.size() - 1, -1, -1):
		var s: Dictionary = _pending_slashes[i]
		s["delay"] = float(s["delay"]) - delta
		if float(s["delay"]) <= 0.0:
			var dir: Vector3 = s["dir"]
			var origin := _origin_pos() + Vector3.UP * SLASH_SPAWN_HEIGHT + dir * SLASH_SPAWN_FORWARD
			_spawn_slash_wave(origin, dir, s["width"], s["max_range"], s["damage"], s["knockback"], s["roll_rad"], s["skill"])
			_pending_slashes.remove_at(i)


func _spawn_slash_wave(origin: Vector3, dir: Vector3, width: float, max_range: float,
		damage: float, knockback: float, roll_rad: float, skill: SpellSkill) -> void:
	var velocity := dir * SLASH_SPEED
	var look_basis := Basis.looking_at(dir, Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT)
	var orient := look_basis * Basis(Vector3.FORWARD, roll_rad)
	_slash_waves.append({
		"pos": origin,
		"dir": dir,
		"velocity": velocity,
		"orient": orient,
		"width": width,
		"max_range": max_range,
		"travelled": 0.0,
		"damage": damage,
		"knockback": knockback,
		"hit_ids": {},
	})
	slash_wave_spawned.emit(origin, velocity, width, roll_rad, max_range, skill)


func _tick_slash_waves(delta: float) -> void:
	for i in range(_slash_waves.size() - 1, -1, -1):
		var w: Dictionary = _slash_waves[i]
		var prev_pos: Vector3 = w["pos"]
		var velocity: Vector3 = w["velocity"]
		var step := velocity * delta
		var next_pos := prev_pos + step
		var step_len := step.length()
		var center := (prev_pos + next_pos) * 0.5
		var orient: Basis = w["orient"]
		var size := Vector3(float(w["width"]), SLASH_BOX_HEIGHT, maxf(step_len + SLASH_SWEEP_PAD, 1.0))
		var hit_ids: Dictionary = w["hit_ids"]
		var flat_dir: Vector3 = w["dir"]
		flat_dir.y = 0.0
		var push_dir := flat_dir.normalized() if flat_dir.length_squared() > 0.0001 else Vector3.FORWARD
		for hb in _query_box(Transform3D(orient, center), size):
			var iid := hb.get_instance_id()
			if hit_ids.has(iid):
				continue
			hit_ids[iid] = true
			hb.hit(float(w["damage"]), push_dir * float(w["knockback"]), player)
		w["pos"] = next_pos
		w["travelled"] = float(w["travelled"]) + step_len
		if float(w["travelled"]) >= float(w["max_range"]):
			_slash_waves.remove_at(i)


func _tick_siphon_zones(delta: float) -> void:
	for i in range(_siphon_zones.size() - 1, -1, -1):
		var z: Dictionary = _siphon_zones[i]
		z["left"] = float(z["left"]) - delta
		z["tick_acc"] = float(z["tick_acc"]) + delta
		while float(z["tick_acc"]) >= SIPHON_TICK_INTERVAL:
			z["tick_acc"] = float(z["tick_acc"]) - SIPHON_TICK_INTERVAL
			var origin: Vector3 = z["origin"]
			var radius: float = z["radius"]
			if _is_player_inside(origin, radius):
				if health:
					health.heal(float(z["heal"]))
				if stamina:
					stamina.restore(float(z["stamina"]))
			var dmg: float = z["damage"]
			for hb in _query_cylinder(origin + Vector3.UP * 1.5, radius, 4.5):
				hb.hit(dmg, Vector3.ZERO, player)
			zone_ticked.emit(SpellSkill.EffectKind.SIPHON, origin, radius, z["skill"])
		if float(z["left"]) <= 0.0:
			_siphon_zones.remove_at(i)


# ------------------------------------------------------------ tiện ích vật lý & mục tiêu
func _origin_pos() -> Vector3:
	return player.global_position if is_instance_valid(player) else Vector3.ZERO


func _resolve_target_pos(origin: Vector3, aim_yaw: float, aim_pitch: float, fallback_dist: float) -> Vector3:
	return resolve_target_pos(origin, aim_yaw, aim_pitch, fallback_dist)


## Tính điểm đích cho phép nguyên tố (hỗ trợ cả khi đang bay: raycast từ tâm ngắm hoặc chiếu xuống đất).
func resolve_target_pos(origin: Vector3, aim_yaw: float, aim_pitch: float, fallback_dist: float) -> Vector3:
	var target := assisted_target()
	if target:
		return target.global_position
	var dir := Basis.from_euler(Vector3(aim_pitch, aim_yaw, 0.0)) * Vector3.FORWARD
	var space := _space()
	if space and (not _is_grounded() or aim_pitch < -0.05):
		var start := origin + Vector3.UP * 1.3
		var q := PhysicsRayQueryParameters3D.create(start, start + dir * 28.0, 1 | HURTBOX_MASK)
		q.collide_with_areas = true
		if player is CollisionObject3D:
			q.exclude = [(player as CollisionObject3D).get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			return hit["position"] as Vector3
	var pos := origin + dir * fallback_dist
	if not _is_grounded():
		return _ground_below(pos)
	pos.y = maxf(pos.y, 0.0)
	return pos


func _is_grounded() -> bool:
	return not (player is CharacterBody3D) or (player as CharacterBody3D).is_on_floor()


func _ground_below(pos: Vector3) -> Vector3:
	var space := _space()
	if space:
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.5, pos + Vector3.DOWN * 50.0, 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			return hit["position"] as Vector3
	return Vector3(pos.x, maxf(0.0, pos.y if _is_grounded() else 0.0), pos.z)


func assisted_target() -> Node3D:
	if lock_on and is_instance_valid(lock_on.target):
		return lock_on.target
	if camera_rig and camera_rig.is_aiming():
		return AimAssist.find_target(camera_rig.camera_node(), get_tree() if is_inside_tree() else null, lock_on)
	return null


func _is_player_inside(origin: Vector3, radius: float) -> bool:
	if not is_instance_valid(player):
		return false
	var p := player.global_position
	return Vector2(p.x - origin.x, p.z - origin.z).length() <= radius


func _scaled_damage(base: float) -> float:
	return loadout.stat(StatModifier.Stat.SPELL_DAMAGE, base) if loadout else base


func _space() -> PhysicsDirectSpaceState3D:
	var world_3d: World3D = player.get_world_3d() if is_instance_valid(player) and player.is_inside_tree() else null
	if world_3d == null and is_inside_tree() and get_viewport():
		world_3d = get_viewport().find_world_3d()
	return world_3d.direct_space_state if world_3d else null


func _query_sphere(center: Vector3, radius: float) -> Array[Hurtbox]:
	_sphere_shape.radius = radius
	return _intersect_hurtboxes(_sphere_shape, Transform3D(Basis.IDENTITY, center))


func _query_cylinder(center: Vector3, radius: float, height: float) -> Array[Hurtbox]:
	_cylinder_shape.radius = radius
	_cylinder_shape.height = height
	return _intersect_hurtboxes(_cylinder_shape, Transform3D(Basis.IDENTITY, center))


func _query_box(xform: Transform3D, size: Vector3) -> Array[Hurtbox]:
	_box_shape.size = size
	return _intersect_hurtboxes(_box_shape, xform)


func _intersect_hurtboxes(shape: Shape3D, xform: Transform3D) -> Array[Hurtbox]:
	var result: Array[Hurtbox] = []
	var space := _space()
	if space == null:
		return result
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = xform
	query.collision_mask = HURTBOX_MASK
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var seen: Dictionary = {}
	for hit in space.intersect_shape(query, MAX_HITS):
		var hb := hit.get("collider") as Hurtbox
		if hb == null:
			continue
		var iid := hb.get_instance_id()
		if not seen.has(iid):
			seen[iid] = true
			result.append(hb)
	return result
