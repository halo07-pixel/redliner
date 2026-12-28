class_name SwordGuard
extends Node
## Đỡ kiếm bằng đại kiếm (phím F): 0,2 s đầu là parry (chặn 100%, mở cửa sổ riposte),
## giữ tiếp là đỡ thường (chỉ chắn cung ±70° phía trước, lọt 30% sát thương, tốn thể lực).
## Không dùng kết giới, không vòng phép, không tốn mana.

signal guard_changed(active: bool)
signal blocked(damage_taken: float, direction: Vector3)
signal parried(source: Node, damage: float)
signal guard_broken

const PARRY_WINDOW := 0.20
const RIPOSTE_WINDOW := 0.85
const GUARD_ARC_HALF_DEG := 70.0
const BLOCK_DAMAGE_LEAK := 0.30
const GUARD_STAMINA_COST := 15.0
const BLOCK_STAMINA_COST := 13.0
const PARRY_POISE_DAMAGE := 60.0
const GUARD_MOVE_SPEED := 2.5
const ACTION := &"defense"

@export var player: Node3D
@export var body: Node3D
@export var loadout: Loadout
@export var stamina: Stamina
@export var health: Health
@export var rage: Rage
@export var combat: PlayerCombat

var riposte_left: float = 0.0

var _guarding: bool = false
var _parry_left: float = 0.0
var _last_blocked: bool = false
var _last_parried: bool = false
var _down: bool = false
var _blocked: bool = false
var _facing: Vector3 = Vector3.ZERO


func _ready() -> void:
	if loadout:
		loadout.changed.connect(_on_loadout_changed)
	if health:
		health.died.connect(stop_guard)


func _physics_process(delta: float) -> void:
	tick(delta)
	if not _is_heavy_weapon() or _blocked or _down or (health and health.is_dead):
		if _guarding:
			stop_guard()
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless"
	if InputMap.has_action(ACTION) and captured:
		if Input.is_action_just_pressed(ACTION) and not _guarding:
			try_start_guard()
		elif _guarding and not Input.is_action_pressed(ACTION):
			stop_guard()


## Tách khỏi _physics_process để test dễ dàng không cần vòng lặp scene đầy đủ.
func tick(delta: float) -> void:
	_parry_left = maxf(_parry_left - delta, 0.0)
	riposte_left = maxf(riposte_left - delta, 0.0)


func is_guarding() -> bool:
	return _guarding


func in_parry_window() -> bool:
	return _guarding and _parry_left > 0.0


func was_parried() -> bool:
	return _last_parried


func knockback_blocked() -> bool:
	return _last_blocked


func has_riposte_window() -> bool:
	return riposte_left > 0.0


func consume_riposte() -> bool:
	if riposte_left <= 0.0:
		return false
	riposte_left = 0.0
	return true


func try_start_guard() -> bool:
	if _guarding or not _can_guard():
		return false
	if stamina and not stamina.try_use(GUARD_STAMINA_COST):
		return false
	if combat and combat.is_swinging():
		combat.cancel_swing()
	_guarding = true
	_parry_left = PARRY_WINDOW
	_last_blocked = false
	_last_parried = false
	guard_changed.emit(true)
	return true


func stop_guard() -> void:
	if not _guarding:
		return
	_guarding = false
	_parry_left = 0.0
	guard_changed.emit(false)


func set_facing(direction: Vector3) -> void:
	var flat := Vector3(direction.x, 0.0, direction.z)
	_facing = flat.normalized() if flat.length() > WardModel.EPSILON else Vector3.ZERO


func facing_direction() -> Vector3:
	if _facing != Vector3.ZERO:
		return _facing
	if body and body.is_inside_tree():
		var flat := -body.global_basis.z
		flat.y = 0.0
		if flat.length() > WardModel.EPSILON:
			return flat.normalized()
	if player and player.is_inside_tree():
		var flat := -player.global_basis.z
		flat.y = 0.0
		if flat.length() > WardModel.EPSILON:
			return flat.normalized()
	return Vector3.FORWARD


func intercept(damage: float, from_position: Vector3 = Vector3.INF, facing: Vector3 = Vector3.ZERO,
		impulse: Vector3 = Vector3.ZERO, source: Node = null) -> float:
	_last_blocked = false
	_last_parried = false
	if not _guarding or damage <= 0.0:
		return damage
	var to_source := _direction_to_source(from_position, impulse)
	var hit_dir := to_source.normalized() if to_source != Vector3.ZERO else Vector3.ZERO
	if in_parry_window():
		_last_blocked = true
		_last_parried = true
		riposte_left = RIPOSTE_WINDOW
		if rage:
			rage.add(20.0)
		parried.emit(source, damage)
		return 0.0
	var front := facing if facing != Vector3.ZERO else facing_direction()
	if not WardModel.arc_blocks(to_source, front):
		return damage
	_last_blocked = true
	var leaked := damage * BLOCK_DAMAGE_LEAK
	if stamina and not stamina.try_use(BLOCK_STAMINA_COST):
		if stamina.current > 0.0:
			stamina.try_use(stamina.current)
		stop_guard()
		guard_broken.emit()
	if rage:
		rage.add(10.0)
	blocked.emit(leaked, hit_dir)
	return leaked


func notify_parried_projectile(proj: Node, dmg: float) -> void:
	_last_blocked = true
	_last_parried = true
	riposte_left = RIPOSTE_WINDOW
	if rage:
		rage.add(20.0)
	parried.emit(proj, dmg)


func set_blocked(value: bool) -> void:
	_blocked = value
	if value:
		stop_guard()


func on_rolled() -> void:
	stop_guard()


func on_knocked_down() -> void:
	_down = true
	stop_guard()


func on_ragdoll(_velocity: Vector3) -> void:
	_down = true
	stop_guard()


func on_recovered() -> void:
	_down = false


func _on_loadout_changed() -> void:
	if not _is_heavy_weapon():
		riposte_left = 0.0
		stop_guard()


func _is_heavy_weapon() -> bool:
	var item: ItemData = loadout.main_weapon() if loadout else null
	return item != null and item.two_handed_heavy


func _can_guard() -> bool:
	if not _is_heavy_weapon() or _blocked or _down:
		return false
	if health and health.is_dead:
		return false
	if player and player.has_method(&"is_flying") and bool(player.call(&"is_flying")):
		return false
	if player and player.get("_state") != null and int(player.get("_state")) != 0:
		return false
	return true


func _direction_to_source(from_position: Vector3, impulse: Vector3) -> Vector3:
	if from_position.is_finite():
		var origin := player.global_position if player and player.is_inside_tree() else Vector3.ZERO
		return from_position - origin
	if impulse != Vector3.ZERO:
		return -impulse
	return Vector3.ZERO
