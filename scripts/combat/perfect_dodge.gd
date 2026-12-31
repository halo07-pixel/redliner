class_name PerfectDodge
extends Node
## Né hoàn hảo: lăn sát lúc đòn Boss tới thì Boss bị làm chậm một nhịp và người chơi được thêm Nộ.
## Tính là sát khi trong WINDOW giây từ lúc bắt đầu lăn: (1) đòn đi xuyên khung né, hoặc (2) đòn cận
## chiến bật lên đúng chỗ vừa đứng mà người chơi đã lăn thoát ra ngoài.

signal perfect_dodged(slow_time: float)

const WINDOW := 0.3
const COOLDOWN := 1.5
const SLOW_TIME := 0.8
const SLOW_SCALE := 0.3
const RAGE_GAIN := 20.0
const MIN_THREAT_DAMAGE := 8.0  ## nhịp sát thương lặp nhỏ (vùng băng) không tính là đòn cần né
const BODY_RADIUS := 0.4
const BODY_CENTER := 0.9

@export var player: CharacterBody3D
@export var hurtbox: Hurtbox
@export var health: Health
@export var rage: Rage

var _window_left: float = 0.0
var _cooldown: float = 0.0
var _left_from: Vector3 = Vector3.ZERO
var _already_live: Array[Boss] = []  ## đòn đã bật từ trước cú lăn thì không tính


func _ready() -> void:
	player.connect(&"rolled", open_window)
	player.connect(&"chain_dashed", func(_dir: Vector3, _step: int) -> void: open_window())
	hurtbox.evaded.connect(_on_evaded)
	health.damaged.connect(func(_amount: float, _source: Node) -> void: _window_left = 0.0)


func open_window() -> void:
	if _cooldown > 0.0:
		return
	_window_left = WINDOW
	_left_from = _body_center()
	_already_live.clear()
	for boss in _bosses():
		if boss.hitbox.monitoring:
			_already_live.append(boss)


func _physics_process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if _window_left <= 0.0:
		return
	_window_left -= delta
	for boss in _bosses():
		if not boss.hitbox.monitoring or _already_live.has(boss):
			continue
		if _reaches(boss, _left_from) and not _reaches(boss, _body_center()):
			_trigger()
			return


func _on_evaded(damage: float, _source: Node) -> void:
	if _window_left > 0.0 and damage >= MIN_THREAT_DAMAGE:
		_trigger()


func _trigger() -> void:
	_window_left = 0.0
	_cooldown = COOLDOWN
	for boss in _bosses():
		boss.apply_slow(SLOW_TIME, SLOW_SCALE)
	if rage:
		rage.add(RAGE_GAIN)
	perfect_dodged.emit(SLOW_TIME)


func _body_center() -> Vector3:
	return player.global_position + Vector3.UP * BODY_CENTER


func _bosses() -> Array[Boss]:
	var out: Array[Boss] = []
	for node in get_tree().get_nodes_in_group(&"enemy"):
		var boss := node as Boss
		if boss and boss.hitbox and boss.hitbox_shape:
			out.append(boss)
	return out


## Vùng đòn hiện tại của Boss có chạm thân người đứng ở `point` không.
func _reaches(boss: Boss, point: Vector3) -> bool:
	var local := boss.hitbox_shape.global_transform.affine_inverse() * point
	var shape := boss.hitbox_shape.shape
	if shape is SphereShape3D:
		return local.length() <= (shape as SphereShape3D).radius + BODY_RADIUS
	if shape is BoxShape3D:
		var half := (shape as BoxShape3D).size * 0.5 + Vector3.ONE * BODY_RADIUS
		return absf(local.x) <= half.x and absf(local.y) <= half.y and absf(local.z) <= half.z
	return false
