class_name Boss
extends CharacterBody3D
## Boss: đứng yên -> thấy người chơi thì đuổi -> tới tầm thì đánh (gồng - vung - hồi). Dưới ngưỡng máu
## `enrage_fraction` thì vào giai đoạn 2: rớt giáp vai, đi nhanh hơn, đòn mạnh và hồi nhanh hơn.
## Vật lý ở _physics_process; thanh máu/UI nghe signal, boss không biết UI.
##
## Chống "ôm boss": boss dừng cách người chơi `stop_distance`, KHÔNG đi tiếp vào người; nếu người chơi
## áp sát hơn `personal_space` thì boss lùi lại; trong lúc đánh cũng lùi nếu bị áp sát; đòn trúng thì
## đẩy người chơi ra xa. Khoảng cách tính theo mặt phẳng ngang, tâm tới tâm.

signal engaged
signal disengaged
signal phase_changed(phase: int)
signal defeated

enum State { IDLE, CHASE, ATTACK, DEAD }
enum Step { WINDUP, STRIKE, RECOVER }

@export var display_name: String = "Boss"
@export var health: Health
@export var hurtbox: Hurtbox
@export var hitbox: Hitbox
## Node xoay mặt và nghiêng người khi đánh (chứa Model và Hitbox).
@export var body: Node3D
@export var model: Node3D
@export var pad_scene: PackedScene
@export var pad_bones: Array[StringName] = [&"UpperArm_L", &"UpperArm_R"]

@export_group("Di chuyển")
@export var chase_speed: float = 3.2
@export var retreat_speed: float = 2.4
@export var turn_speed: float = 4.0
@export var acceleration: float = 12.0
@export var detect_radius: float = 14.0
@export var lose_radius: float = 24.0

@export_group("Khoảng cách")
@export var attack_range: float = 2.4
@export var stop_distance: float = 1.9
@export var personal_space: float = 1.5

@export_group("Đòn đánh")
@export var damage: float = 20.0
@export var knockback: float = 7.0
@export var windup: float = 0.55
@export var strike: float = 0.2
@export var recover: float = 0.8

@export_group("Giai đoạn 2")
@export_range(0.0, 1.0) var enrage_fraction: float = 0.5
@export var enraged_speed_multiplier: float = 1.4
@export var enraged_damage: float = 30.0
@export var enraged_windup: float = 0.3
@export var enraged_recover: float = 0.35

const LOOPING_CLIPS: Array[StringName] = [&"idle", &"walk", &"run"]

var _state: State = State.IDLE
var _step: Step = Step.WINDUP
var _step_time: float = 0.0
var _enraged: bool = false
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _anim: AnimationPlayer
var _base_scale: Vector3 = Vector3.ONE
var _pads: Array[BossPad] = []


func _ready() -> void:
	add_to_group(&"enemy")
	add_to_group(&"lock_target")
	if model:
		_base_scale = model.scale
		_anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim:
		for clip in _anim.get_animation_list():
			_anim.get_animation(clip).loop_mode = \
				Animation.LOOP_LINEAR if clip in LOOPING_CLIPS else Animation.LOOP_NONE
	health.changed.connect(_on_health_changed)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	hitbox.damage = damage
	hitbox.knockback = knockback
	hitbox.source = self
	_attach_pads()
	_play(&"idle")


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	if _state == State.DEAD:
		_apply_move(Vector3.ZERO, delta)
		move_and_slide()
		return

	var target := _find_target()
	var flat := Vector3.ZERO
	var dist := INF
	if target:
		flat = target.global_position - global_position
		flat.y = 0.0
		dist = flat.length()

	match _state:
		State.IDLE:
			_tick_idle(delta, target, dist)
		State.CHASE:
			_tick_chase(delta, target, flat, dist)
		State.ATTACK:
			_tick_attack(delta, target, flat, dist)
	_update_lean(delta)
	move_and_slide()


func _tick_idle(delta: float, target: Node3D, dist: float) -> void:
	_apply_move(Vector3.ZERO, delta)
	_play(&"idle")
	if target and dist <= detect_radius:
		_state = State.CHASE
		engaged.emit()


func _tick_chase(delta: float, target: Node3D, flat: Vector3, dist: float) -> void:
	if target == null or dist > lose_radius:
		_state = State.IDLE
		disengaged.emit()
		return
	_face(flat, delta)
	var move := Vector3.ZERO
	if dist > stop_distance:
		move = flat.normalized() * _speed()
	elif dist < personal_space:
		move = -flat.normalized() * retreat_speed
	_apply_move(move, delta)
	if move.length_squared() > 0.01:
		_play(&"run" if _enraged else &"walk", 1.0 if _enraged else 1.1)
	else:
		_play(&"idle")
	if dist <= attack_range and _is_facing(flat):
		_state = State.ATTACK
		_step = Step.WINDUP
		_step_time = enraged_windup if _enraged else windup
		_play(&"idle")


func _tick_attack(delta: float, target: Node3D, flat: Vector3, dist: float) -> void:
	_step_time -= delta
	var move := Vector3.ZERO
	if target and dist < personal_space:  # bị áp sát thì lùi, không đứng yên cho người chơi ôm
		move = -flat.normalized() * retreat_speed
	_apply_move(move, delta)
	match _step:
		Step.WINDUP:
			if target:
				_face(flat, delta)
			if _step_time <= 0.0:
				_step = Step.STRIKE
				_step_time = strike
				hitbox.activate()
		Step.STRIKE:
			if _step_time <= 0.0:
				hitbox.deactivate()
				_step = Step.RECOVER
				_step_time = enraged_recover if _enraged else recover
		Step.RECOVER:
			if _step_time <= 0.0:
				_state = State.CHASE


## Điểm camera nhắm khi người chơi khóa mục tiêu (ngang ngực boss).
func get_lock_point() -> Vector3:
	return global_position + Vector3.UP * 1.9


func _find_target() -> Node3D:
	return get_tree().get_first_node_in_group(&"player") as Node3D


func _speed() -> float:
	return chase_speed * (enraged_speed_multiplier if _enraged else 1.0)


func _apply_move(move: Vector3, delta: float) -> void:
	velocity.x = move_toward(velocity.x, move.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, move.z, acceleration * delta)


func _face(flat: Vector3, delta: float) -> void:
	if flat.length_squared() < 0.0001:
		return
	var angle := atan2(-flat.x, -flat.z)
	body.rotation.y = lerp_angle(body.rotation.y, angle, 1.0 - exp(-turn_speed * delta))


func _is_facing(flat: Vector3) -> bool:
	var angle := atan2(-flat.x, -flat.z)
	return absf(angle_difference(body.rotation.y, angle)) < 0.5


## Nghiêng người ra sau lúc gồng, chồm tới lúc vung: để người chơi đọc được đòn.
func _update_lean(delta: float) -> void:
	var target_lean := 0.0
	if _state == State.ATTACK:
		if _step == Step.WINDUP:
			target_lean = -0.35
		elif _step == Step.STRIKE:
			target_lean = 0.5
	body.rotation.x = lerpf(body.rotation.x, target_lean, 1.0 - exp(-14.0 * delta))


func _play(clip: StringName, speed: float = 1.0) -> void:
	if _anim == null or not _anim.has_animation(clip):
		return
	_anim.speed_scale = speed
	if _anim.current_animation != clip:
		_anim.play(clip, 0.25)


func _attach_pads() -> void:
	if pad_scene == null or model == null:
		return
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skeleton := skeletons[0] as Skeleton3D
	for bone in pad_bones:
		if skeleton.find_bone(bone) < 0:
			continue
		var attachment := BoneAttachment3D.new()
		attachment.name = "Pad_%s" % bone
		skeleton.add_child(attachment)
		attachment.bone_name = bone
		var pad := pad_scene.instantiate() as BossPad
		attachment.add_child(pad)
		_pads.append(pad)


func _on_health_changed(current: float, maximum: float) -> void:
	if _enraged or health.is_dead or maximum <= 0.0:
		return
	if current / maximum < enrage_fraction:
		_enrage()


func _enrage() -> void:
	_enraged = true
	hitbox.damage = enraged_damage
	for pad in _pads:
		if is_instance_valid(pad):
			var outward := pad.global_position - global_position
			outward.y = 0.0
			pad.drop(outward.normalized() * 2.5 + Vector3.UP * 3.0)
	_pads.clear()
	phase_changed.emit(2)


func _on_damaged(_amount: float, _source: Node) -> void:
	if model == null or health.is_dead:
		return
	model.scale = _base_scale * 1.06  # giật nhẹ khi trúng đòn
	create_tween().tween_property(model, "scale", _base_scale, 0.12)


func _on_died() -> void:
	_state = State.DEAD
	remove_from_group(&"lock_target")
	hitbox.deactivate()
	if hurtbox:
		hurtbox.set_deferred("monitorable", false)
	_play(&"fall")
	defeated.emit()
	var tween := create_tween()
	tween.tween_interval(3.0)
	tween.tween_property(model, "scale", Vector3.ZERO, 0.6)
	tween.tween_callback(queue_free)
