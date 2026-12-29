class_name LookAtModifier
extends SkeletonModifier3D
## Procedural Look-At, banking khi chạy vòng cung và độ trễ cổ tay khi dừng đột ngột.
## Chạy SAU AnimationTree (con của Skeleton3D); tự hạ trọng số về 0 khi lăn/ngã/ra đòn để không lệch hướng chém.

const MAX_HEAD_YAW_DEG := 28.0
const MAX_TARGET_YAW_DEG := 100.0
const MAX_NECK_YAW_DEG := 14.0
const MAX_CHEST_YAW_DEG := 10.0
const MAX_HEAD_PITCH_DEG := 20.0
const MAX_NECK_PITCH_DEG := 10.0
const MAX_CHEST_PITCH_DEG := 6.0
const LOOK_SMOOTH := 10.0
const WEIGHT_BLEND_IN := 8.0
const WEIGHT_BLEND_OUT := 14.0
const BANK_MAX_DEG := 8.0
const BANK_YAW_RATE_REF := 4.0
const BANK_SPEED_REF := 4.5
const BANK_SMOOTH := 8.0
const WRIST_LAG_MAX_DEG := 10.0
const WRIST_LAG_ACCEL_REF := 24.0
const WRIST_LAG_DECAY := 10.0
const MIN_WEIGHT := 0.002

var character: CharacterBody3D
var pivot: Node3D
var lock_on: LockOn
var combat: PlayerCombat

var _suppressed: bool = false
var _flying: bool = false
var _look_weight: float = 0.0
var _look_yaw_rad: float = 0.0
var _look_pitch_rad: float = 0.0
var _bank_rad: float = 0.0
var _wrist_lag_rad: float = 0.0
var _prev_yaw: float = 0.0
var _prev_speed: float = 0.0

var _head_idx: int = -1
var _neck_idx: int = -1
var _chest_idx: int = -1
var _spine_idx: int = -1
var _hand_r_idx: int = -1
var _bones_cached: bool = false


func _ready() -> void:
	active = true


## Nối nhân vật, pivot hướng mặt, LockOn và PlayerCombat; gọi một lần sau add_child.
func setup(p_character: CharacterBody3D, p_pivot: Node3D, p_lock_on: LockOn, p_combat: PlayerCombat) -> void:
	character = p_character
	pivot = p_pivot
	lock_on = p_lock_on
	combat = p_combat
	if pivot:
		_prev_yaw = pivot.rotation.y
	if character:
		character.connect(&"knocked_down", _on_down)
		character.connect(&"ragdoll_started", _on_ragdoll)
		character.connect(&"recovered", _on_recovered)
		if character.has_signal(&"flight_changed"):
			character.connect(&"flight_changed", _on_flight_changed)
		if character.has_signal(&"hard_stopped"):
			character.connect(&"hard_stopped", _on_hard_stopped)


func get_look_weight() -> float:
	return _look_weight


func get_head_yaw_deg() -> float:
	var max_rad := deg_to_rad(MAX_HEAD_YAW_DEG)
	return rad_to_deg(clampf(_look_yaw_rad, -max_rad, max_rad) * _look_weight)


func get_bank_deg() -> float:
	return rad_to_deg(_bank_rad)


func get_wrist_lag_deg() -> float:
	return rad_to_deg(_wrist_lag_rad)


func _on_down() -> void:
	_suppressed = true


func _on_ragdoll(_velocity: Vector3) -> void:
	_suppressed = true
	_look_weight = 0.0
	_bank_rad = 0.0
	_wrist_lag_rad = 0.0


func _on_recovered() -> void:
	_suppressed = false


func _on_flight_changed(flying: bool) -> void:
	_flying = flying


func _on_hard_stopped(_pos: Vector3, _dir: Vector3, speed: float) -> void:
	var strength := clampf(speed / 8.0, 0.4, 1.0)
	_wrist_lag_rad = maxf(_wrist_lag_rad, deg_to_rad(WRIST_LAG_MAX_DEG) * strength)


func _physics_process(delta: float) -> void:
	if character == null or pivot == null:
		active = false
		return
	var swinging := combat != null and (combat.is_swinging() or combat.is_gs_charging())
	var rolling := character.has_method(&"is_rolling") and bool(character.call(&"is_rolling"))
	var guarding := character.has_method(&"is_guarding") and bool(character.call(&"is_guarding"))
	var jump_slashing := character.has_method(&"is_jump_slashing") and bool(character.call(&"is_jump_slashing"))
	var plunging := character.has_method(&"is_plunging") and bool(character.call(&"is_plunging"))
	var has_target := lock_on != null and is_instance_valid(lock_on.target)
	var allow_look := has_target and not _suppressed and not _flying and not swinging \
		and not rolling and not guarding and not jump_slashing and not plunging

	var raw_yaw := 0.0
	var raw_pitch := 0.0
	var has_dir := false
	if allow_look:
		var target_pos := CameraRig.lock_point_of(lock_on.target)
		var eye_pos := pivot.global_position + Vector3.UP * 1.55
		var world_dir := target_pos - eye_pos
		if world_dir.length_squared() > 0.001:
			var local_dir := (pivot.global_basis.inverse() * world_dir).normalized()
			raw_yaw = atan2(-local_dir.x, -local_dir.z)
			raw_pitch = asin(clampf(local_dir.y, -0.95, 0.95))
			has_dir = true
			if absf(raw_yaw) > deg_to_rad(MAX_TARGET_YAW_DEG):
				allow_look = false

	var target_w := 1.0 if allow_look else 0.0
	var rate := WEIGHT_BLEND_IN if target_w > _look_weight else WEIGHT_BLEND_OUT
	_look_weight = move_toward(_look_weight, target_w, delta * rate)

	if allow_look and has_dir:
		var sm := 1.0 - exp(-LOOK_SMOOTH * delta)
		_look_yaw_rad = wrapf(lerp_angle(_look_yaw_rad, raw_yaw, sm), -PI, PI)
		_look_pitch_rad = lerpf(_look_pitch_rad, raw_pitch, sm)
	elif _look_weight <= MIN_WEIGHT:
		_look_yaw_rad = 0.0
		_look_pitch_rad = 0.0

	var speed := Vector2(character.velocity.x, character.velocity.z).length()
	var yaw := pivot.rotation.y
	var yaw_rate := angle_difference(_prev_yaw, yaw) / maxf(delta, 0.0001)
	_prev_yaw = yaw
	var on_floor := character.is_on_floor() and not _suppressed and not _flying and not rolling and not swinging
	var bank_target := 0.0
	if on_floor and speed >= 2.0:
		bank_target = clampf((yaw_rate / BANK_YAW_RATE_REF) * minf(speed / BANK_SPEED_REF, 1.25), -1.0, 1.0) \
			* deg_to_rad(BANK_MAX_DEG)
	_bank_rad = lerpf(_bank_rad, bank_target, 1.0 - exp(-BANK_SMOOTH * delta))

	var accel := (speed - _prev_speed) / maxf(delta, 0.0001)
	_prev_speed = speed
	if on_floor and accel < -5.0 and not swinging:
		var lag_target := clampf(-accel / WRIST_LAG_ACCEL_REF, 0.0, 1.0) * deg_to_rad(WRIST_LAG_MAX_DEG)
		_wrist_lag_rad = maxf(_wrist_lag_rad, lag_target)
	_wrist_lag_rad = move_toward(_wrist_lag_rad, 0.0, deg_to_rad(WRIST_LAG_MAX_DEG) * WRIST_LAG_DECAY * delta)

	active = _look_weight > MIN_WEIGHT or absf(_bank_rad) > MIN_WEIGHT or absf(_wrist_lag_rad) > MIN_WEIGHT


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or not active:
		return
	if not _bones_cached:
		_cache_bones(skeleton)
	if _look_weight > MIN_WEIGHT:
		_apply_model_euler(skeleton, _chest_idx,
			clampf(_look_pitch_rad, -deg_to_rad(MAX_CHEST_PITCH_DEG), deg_to_rad(MAX_CHEST_PITCH_DEG)) * _look_weight,
			clampf(_look_yaw_rad, -deg_to_rad(MAX_CHEST_YAW_DEG), deg_to_rad(MAX_CHEST_YAW_DEG)) * _look_weight,
			0.0)
		_apply_model_euler(skeleton, _neck_idx,
			clampf(_look_pitch_rad, -deg_to_rad(MAX_NECK_PITCH_DEG), deg_to_rad(MAX_NECK_PITCH_DEG)) * _look_weight,
			clampf(_look_yaw_rad, -deg_to_rad(MAX_NECK_YAW_DEG), deg_to_rad(MAX_NECK_YAW_DEG)) * _look_weight,
			0.0)
		_apply_model_euler(skeleton, _head_idx,
			clampf(_look_pitch_rad, -deg_to_rad(MAX_HEAD_PITCH_DEG), deg_to_rad(MAX_HEAD_PITCH_DEG)) * _look_weight,
			clampf(_look_yaw_rad, -deg_to_rad(MAX_HEAD_YAW_DEG), deg_to_rad(MAX_HEAD_YAW_DEG)) * _look_weight,
			0.0)
	if absf(_bank_rad) > MIN_WEIGHT:
		_apply_model_euler(skeleton, _spine_idx, 0.0, 0.0, -_bank_rad * 0.45)
		_apply_model_euler(skeleton, _chest_idx, 0.0, 0.0, -_bank_rad * 0.55)
	var swinging := combat != null and (combat.is_swinging() or combat.is_gs_charging())
	if absf(_wrist_lag_rad) > MIN_WEIGHT and not swinging:
		_apply_model_euler(skeleton, _hand_r_idx, -_wrist_lag_rad, 0.0, 0.0)


func _apply_model_euler(skeleton: Skeleton3D, idx: int, pitch: float, yaw: float, roll: float) -> void:
	if idx < 0:
		return
	var delta_model := Basis.from_euler(Vector3(pitch, yaw, roll))
	var bg := skeleton.get_bone_global_pose(idx).basis.orthonormalized()
	var local_delta := (bg.inverse() * delta_model * bg).orthonormalized().get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(idx, skeleton.get_bone_pose_rotation(idx) * local_delta)


func _cache_bones(skeleton: Skeleton3D) -> void:
	_bones_cached = true
	_head_idx = skeleton.find_bone("Head")
	_neck_idx = skeleton.find_bone("Neck")
	_chest_idx = skeleton.find_bone("Chest")
	_spine_idx = skeleton.find_bone("Spine")
	_hand_r_idx = skeleton.find_bone("Hand_L")  # _L là tay phải giải phẫu của nhân vật
