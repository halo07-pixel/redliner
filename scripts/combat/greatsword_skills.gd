class_name GreatswordSkills
extends Node
## 2 kỹ năng Nộ của đại kiếm (phím 1: Chém Xoay, phím 2: Lao Đâm).

enum SkillId { WHIRLWIND = 0, THRUST = 1 }

signal skill_used(skill_id: int)
signal skill_cancelled
signal black_hurricane_deflected(origin: Vector3, count: int)
signal black_asta_changed(active: bool)
signal black_asta_activated(origin: Vector3)

const SKILL_COUNT := 2
const BLACK_ASTA_MIN_RAGE := 40.0
const BLACK_ASTA_DRAIN_PER_SEC := 8.0
const BLACK_ASTA_DAMAGE_MULT := 1.25
const BLACK_ASTA_SPEED_MULT := 1.15
const BLACK_ASTA_BURST_RADIUS := 4.0
const RAGE_COSTS: Array[float] = [40.0, 50.0]
const STAMINA_COSTS: Array[float] = [25.0, 30.0]
const COOLDOWNS: Array[float] = [4.0, 5.0]
const SKILL_NAMES: Array[String] = ["Chém Xoay", "Lao Đâm"]

const WHIRLWIND_DURATION := 0.65
const WHIRLWIND_HITS: Array[float] = [0.20, 0.45]
const WHIRLWIND_RADIUS := 2.8
const WHIRLWIND_PROJ_RADIUS := 3.4
const WHIRLWIND_PROJ_RAGE := 4.0
const ANTI_MAGIC_COLOR := Color(0.88, 0.10, 0.22)
const WHIRLWIND_MULT := 1.35
const WHIRLWIND_POISE := 16.0
const WHIRLWIND_KNOCKBACK := 6.0

const THRUST_WINDUP := 0.14
const THRUST_DURATION := 0.46
const THRUST_HIT_AT := 0.18
const THRUST_ACTIVE := 0.20
const THRUST_SPEED := 26.0
const THRUST_DRAG := 42.0
const THRUST_MULT := 2.6
const THRUST_POISE := 45.0
const THRUST_KNOCKBACK := 14.0

@export var player: Node3D
@export var body: Node3D
@export var loadout: Loadout
@export var rage: Rage
@export var stamina: Stamina
@export var health: Health
@export var hitbox: Hitbox
@export var camera_rig: Node
@export var lock_on: LockOn
@export var combat: PlayerCombat
@export var sword_guard: SwordGuard

var blocked: bool = false

var _cooldowns: Array[float] = [0.0, 0.0]
var _active_skill: int = -1
var _time: float = 0.0
var _step_idx: int = 0
var _thrust_launched: bool = false
var _thrust_hit_on: bool = false
var _yaw: float = 0.0
var _black_asta: bool = false


func is_black_asta() -> bool:
	return _black_asta


func try_toggle_black_asta() -> bool:
	if blocked or not _is_heavy_weapon() or (health and health.is_dead):
		return false
	if _black_asta:
		_set_black_asta(false)
		return true
	if rage == null or rage.current < BLACK_ASTA_MIN_RAGE:
		return false
	_set_black_asta(true)
	var origin := player.global_position + Vector3.UP * 1.1 if player else Vector3.ZERO
	_slash_projectiles_in_radius(origin, BLACK_ASTA_BURST_RADIUS)
	black_asta_activated.emit(origin)
	return true


func _set_black_asta(active: bool) -> void:
	if _black_asta == active:
		return
	_black_asta = active
	if player and player.has_method(&"set_black_asta_boost"):
		player.call(&"set_black_asta_boost", active)
	black_asta_changed.emit(active)


func _ready() -> void:
	if camera_rig and camera_rig.has_signal(&"yaw_changed"):
		camera_rig.connect(&"yaw_changed", func(y: float) -> void: _yaw = y)
	if loadout:
		loadout.changed.connect(_on_loadout_changed)


func _unhandled_input(event: InputEvent) -> void:
	if blocked or not _is_heavy_weapon():
		return
	if InputMap.has_action(&"kinetic") and event.is_action_pressed(&"kinetic"):
		try_toggle_black_asta()
		get_viewport().set_input_as_handled()
		return
	for i in SKILL_COUNT:
		var action := StringName("skill_%d" % (i + 1))
		if InputMap.has_action(action) and event.is_action_pressed(action):
			try_use(i)
			get_viewport().set_input_as_handled()
			return


func _physics_process(delta: float) -> void:
	for i in SKILL_COUNT:
		_cooldowns[i] = maxf(_cooldowns[i] - delta, 0.0)
	if _black_asta:
		if not _is_heavy_weapon() or (health and health.is_dead) or rage == null or rage.current <= 0.0:
			_set_black_asta(false)
		else:
			rage.drain(BLACK_ASTA_DRAIN_PER_SEC * delta)
			if rage.current <= 0.0:
				_set_black_asta(false)
	if _active_skill < 0:
		return
	if not _is_heavy_weapon() or (health and health.is_dead):
		cancel()
		return
	_time += delta
	if _active_skill == SkillId.WHIRLWIND:
		_process_whirlwind()
	elif _active_skill == SkillId.THRUST:
		_process_thrust()


func is_busy() -> bool:
	return _active_skill >= 0


func cooldown_left(skill_id: int) -> float:
	if skill_id < 0 or skill_id >= SKILL_COUNT:
		return 0.0
	return _cooldowns[skill_id]


func reset_cooldowns() -> void:
	for i in SKILL_COUNT:
		_cooldowns[i] = 0.0
	_set_black_asta(false)


func set_blocked(value: bool) -> void:
	blocked = value
	if value:
		cancel()


func cancel() -> void:
	if _active_skill < 0:
		return
	_active_skill = -1
	_time = 0.0
	_step_idx = 0
	_thrust_launched = false
	if _thrust_hit_on and hitbox:
		hitbox.deactivate()
	_thrust_hit_on = false
	if player and player.has_method(&"cancel_melee_swing"):
		player.call(&"cancel_melee_swing")
	skill_cancelled.emit()


func try_use(skill_id: int) -> bool:
	if not _can_use(skill_id):
		return false
	if rage and not rage.try_use(RAGE_COSTS[skill_id]):
		return false
	if stamina and not stamina.try_use(STAMINA_COSTS[skill_id]):
		if rage:
			rage.add(RAGE_COSTS[skill_id])
		return false
	if combat and combat.is_swinging():
		combat.cancel_swing()
	if sword_guard and sword_guard.is_guarding():
		sword_guard.stop_guard()
	_active_skill = skill_id
	_time = 0.0
	_step_idx = 0
	_thrust_launched = false
	_thrust_hit_on = false
	_cooldowns[skill_id] = COOLDOWNS[skill_id]
	_face_target_or_camera()
	if player and player.has_method(&"begin_melee_swing"):
		if skill_id == SkillId.WHIRLWIND:
			player.call(&"begin_melee_swing", WHIRLWIND_DURATION, 0.45, 2.2)
		else:
			player.call(&"begin_melee_swing", THRUST_DURATION, 0.0, 0.0)
	skill_used.emit(skill_id)
	return true


func _can_use(skill_id: int) -> bool:
	if skill_id < 0 or skill_id >= SKILL_COUNT:
		return false
	if blocked or _active_skill >= 0 or not _is_heavy_weapon():
		return false
	if _cooldowns[skill_id] > 0.0 or (health and health.is_dead):
		return false
	if player and player.has_method(&"can_melee") and not bool(player.call(&"can_melee")):
		return false
	if combat and combat.is_gs_charging():
		return false
	return true


func _process_whirlwind() -> void:
	while _step_idx < WHIRLWIND_HITS.size() and _time >= WHIRLWIND_HITS[_step_idx]:
		_step_idx += 1
		_hit_whirlwind()
	if _time >= WHIRLWIND_DURATION:
		_active_skill = -1


func _hit_whirlwind() -> void:
	var item: ItemData = loadout.main_weapon() if loadout else null
	if item == null or player == null or not player.is_inside_tree():
		return
	var dmg := loadout.stat(StatModifier.Stat.MELEE_DAMAGE, item.damage) * WHIRLWIND_MULT
	if _black_asta:
		dmg *= BLACK_ASTA_DAMAGE_MULT
	var origin := player.global_position + Vector3.UP * 1.0
	var space := player.get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = WHIRLWIND_RADIUS
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, origin)
	q.collision_mask = 4
	q.collide_with_areas = true
	q.collide_with_bodies = false
	var seen: Dictionary = {}
	for hit in space.intersect_shape(q, 24):
		var hb := hit.get("collider") as Hurtbox
		if hb == null:
			continue
		var key := hb.health.get_instance_id() if hb.health else hb.get_instance_id()
		if seen.has(key):
			continue
		seen[key] = true
		var away := hb.global_position - player.global_position
		away.y = 0.0
		var dir := away.normalized() if away.length_squared() > 0.001 else Vector3.FORWARD
		hb.hit(dmg, dir * WHIRLWIND_KNOCKBACK, player)
		var owner_node := hb.health.get_parent() if hb.health else hb.get_parent()
		if owner_node and owner_node.has_method(&"add_poise_damage"):
			owner_node.call(&"add_poise_damage", WHIRLWIND_POISE)
	_slash_projectiles_in_radius(origin, WHIRLWIND_PROJ_RADIUS)


func _slash_projectiles_in_radius(center: Vector3, radius: float) -> void:
	var tree := player.get_tree() if player and player.is_inside_tree() else null
	if tree == null:
		return
	var count := 0
	for node in tree.get_nodes_in_group(&"boss_projectile"):
		if node is BossProjectile and is_instance_valid(node):
			var p := node as BossProjectile
			if p.global_position.distance_to(center) <= radius:
				p.shatter_by_clash(ANTI_MAGIC_COLOR)
				count += 1
	if count > 0:
		if rage:
			rage.add(WHIRLWIND_PROJ_RAGE * float(count))
		black_hurricane_deflected.emit(center, count)


func _process_thrust() -> void:
	if not _thrust_launched and _time >= THRUST_WINDUP:
		_thrust_launched = true
		_face_target_or_camera()
		if player and player.has_method(&"begin_melee_swing"):
			player.call(&"begin_melee_swing", THRUST_DURATION - _time, 0.28, THRUST_SPEED, THRUST_DRAG)
	if not _thrust_hit_on and _time >= THRUST_HIT_AT and _time < THRUST_HIT_AT + THRUST_ACTIVE:
		_activate_thrust_hitbox()
	elif _thrust_hit_on and _time >= THRUST_HIT_AT + THRUST_ACTIVE:
		_thrust_hit_on = false
		if hitbox:
			hitbox.deactivate()
	if _time >= THRUST_DURATION:
		if _thrust_hit_on and hitbox:
			hitbox.deactivate()
		_thrust_hit_on = false
		_active_skill = -1


func _activate_thrust_hitbox() -> void:
	var item: ItemData = loadout.main_weapon() if loadout else null
	if item == null or hitbox == null:
		return
	_thrust_hit_on = true
	hitbox.damage = loadout.stat(StatModifier.Stat.MELEE_DAMAGE, item.damage) * THRUST_MULT
	if _black_asta:
		hitbox.damage *= BLACK_ASTA_DAMAGE_MULT
	hitbox.knockback = THRUST_KNOCKBACK
	hitbox.knockback_up = 1.5
	hitbox.activate()


func _face_target_or_camera() -> void:
	if body == null:
		return
	if lock_on and is_instance_valid(lock_on.target) and player:
		var flat := lock_on.target.global_position - player.global_position
		flat.y = 0.0
		if flat.length_squared() > 0.01:
			body.rotation.y = atan2(-flat.x, -flat.z)
			return
	body.rotation.y = _yaw


func _on_loadout_changed() -> void:
	if not _is_heavy_weapon():
		_set_black_asta(false)
		cancel()


func _is_heavy_weapon() -> bool:
	var item: ItemData = loadout.main_weapon() if loadout else null
	return item != null and item.two_handed_heavy
