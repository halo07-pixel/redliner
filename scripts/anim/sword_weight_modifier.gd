class_name SwordWeightModifier
extends SkeletonModifier3D
## Bản thử "Kiếm dẫn, người theo": mô phỏng quán tính mũi đại kiếm trong không gian thế giới
## (chạy kéo kiếm bám đất, quay người văng trễ, phanh trôi tới, nhấc vai chùng hông, cạn thể lực lê đất)
## và kéo thân trên / vai / hai tay theo bằng IK 2 khớp. Tắt dần về 0 khi ra đòn/lướt/đỡ/tụ lực.

signal blade_scraped(hit_pos: Vector3, prev_pos: Vector3, normal: Vector3)
signal toggled(is_enabled: bool)

const BLADE_LEN := 1.45
const GRIP_GAP := 0.17
const SPRING_OMEGA_NORMAL := 15.0
const SPRING_OMEGA_EXHAUSTED := 8.5
const SPRING_OMEGA_LIFT := 9.0
const SPRING_OMEGA_RECOVERY := 11.5
const DRAG_SPEED_MIN := 3.2
const WEIGHT_IN := 10.0
const WEIGHT_RECOVERY_IN := 14.0
const WEIGHT_OUT := 18.0
const RECOVERY_WEIGHT := 0.45
const SWING_VEL_CARRY := 0.55
const MIN_WEIGHT := 0.002
const TORSO_RADIUS := 0.30
const TIP_GROUND_OFFSET := 0.045
const SCRAPE_HEIGHT_TOL := 0.09
const SCRAPE_SPEED_MIN := 1.8
const SCRAPE_DEBOUNCE := 0.06
const LIFT_LAG_TIME := 0.18
const LIFT_HIPS_DIP := 0.055
const MAX_PULL_YAW_RAD := 0.24
const MAX_PULL_PITCH_RAD := 0.18
const MAX_CLAVICLE_RAD := 0.22
const GROUND_MASK := 1 | 16

@export var enabled: bool = true

var character: CharacterBody3D
var pivot: Node3D
var combat: PlayerCombat

var _suppressed: bool = false
var _flying: bool = false
var _weight: float = 0.0
var _tip_world: Vector3 = Vector3.ZERO
var _tip_vel: Vector3 = Vector3.ZERO
var _tip_init: bool = false
var _was_dragging: bool = false
var _lift_timer: float = 0.0
var _scrape_cd: float = 0.0
var _prev_scrape_pos: Vector3 = Vector3.INF
var _last_clip_grip_world: Vector3 = Vector3.ZERO
var _last_clip_tip_world: Vector3 = Vector3.ZERO
var _prev_clip_tip_world: Vector3 = Vector3.INF
var _has_clip_sample: bool = false
var _prev_char_vel: Vector3 = Vector3.ZERO
var _two_handed_loco: bool = false
var _in_recovery: bool = false

var _bones_cached: bool = false
var _idx: Dictionary = {}
var _sock_rel_r: Transform3D = Transform3D.IDENTITY


func _ready() -> void:
	active = true
	set_process_unhandled_input(true)


func setup(p_character: CharacterBody3D, p_pivot: Node3D, p_combat: PlayerCombat) -> void:
	character = p_character
	pivot = p_pivot
	combat = p_combat
	if character:
		character.connect(&"knocked_down", func() -> void: _suppressed = true)
		character.connect(&"ragdoll_started", func(_v: Vector3) -> void:
			_suppressed = true
			_weight = 0.0
			_tip_init = false)
		character.connect(&"recovered", func() -> void: _suppressed = false)
		if character.has_signal(&"flight_changed"):
			character.connect(&"flight_changed", func(f: bool) -> void: _flying = f)


func set_enabled(value: bool) -> void:
	if enabled == value:
		return
	enabled = value
	if not enabled:
		_tip_init = false
		_prev_scrape_pos = Vector3.INF
	toggled.emit(enabled)


func is_enabled() -> bool:
	return enabled


func get_weight() -> float:
	return _weight


func get_tip_world() -> Vector3:
	return _tip_world


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F8:
		set_enabled(not enabled)
		var toast := character.get_node_or_null("UI/Toast") if character else null
		if toast and toast.has_method(&"show_message"):
			toast.call(&"show_message", "Trọng lượng kiếm: BẬT (F8)" if enabled else "Trọng lượng kiếm: TẮT (F8)")


func _physics_process(delta: float) -> void:
	_scrape_cd = maxf(_scrape_cd - delta, 0.0)
	_lift_timer = maxf(_lift_timer - delta, 0.0)
	if character == null or pivot == null:
		active = false
		return

	var heavy := character.has_method(&"is_heavy_weapon") and bool(character.call(&"is_heavy_weapon"))
	var swinging := combat != null and (combat.is_swinging() or combat.is_gs_charging())
	var recovery := combat != null and combat.has_method(&"is_gs_recovery") and bool(combat.call(&"is_gs_recovery"))
	var swinging_active := swinging and not recovery
	var rolling := character.has_method(&"is_rolling") and bool(character.call(&"is_rolling"))
	var guarding := character.has_method(&"is_guarding") and bool(character.call(&"is_guarding"))
	var jump_slashing := character.has_method(&"is_jump_slashing") and bool(character.call(&"is_jump_slashing"))
	var plunging := character.has_method(&"is_plunging") and bool(character.call(&"is_plunging"))
	var crouching := character.has_method(&"is_crouching") and bool(character.call(&"is_crouching"))

	var speed := Vector2(character.velocity.x, character.velocity.z).length()
	var exhausted := character.has_method(&"is_exhausted") and bool(character.call(&"is_exhausted"))
	var exhausted_idle := exhausted and speed <= 0.35
	var allow := enabled and heavy and character.is_on_floor() and not _suppressed and not _flying \
		and not swinging_active and not rolling and not guarding and not jump_slashing and not plunging \
		and not crouching and not exhausted_idle

	_in_recovery = recovery and allow
	var target_w := (RECOVERY_WEIGHT if _in_recovery else 1.0) if allow else 0.0
	var rate := (WEIGHT_RECOVERY_IN if _in_recovery else WEIGHT_IN) if target_w > _weight else WEIGHT_OUT
	_weight = move_toward(_weight, target_w, delta * rate)
	active = _weight > MIN_WEIGHT

	if not allow:
		_prev_scrape_pos = Vector3.INF
		_prev_char_vel = character.velocity
		if enabled and heavy and swinging_active and _has_clip_sample:
			if _prev_clip_tip_world != Vector3.INF:
				_tip_vel = ((_last_clip_tip_world - _prev_clip_tip_world) / maxf(delta, 0.001)) * SWING_VEL_CARRY
			_tip_world = _last_clip_tip_world
			_tip_init = true
			_prev_clip_tip_world = _last_clip_tip_world
		else:
			_prev_clip_tip_world = Vector3.INF
			if _weight <= MIN_WEIGHT:
				_tip_init = false
		return

	_prev_clip_tip_world = _last_clip_tip_world if _has_clip_sample else Vector3.INF
	var dragging := not _in_recovery and (exhausted or speed >= DRAG_SPEED_MIN)
	if _was_dragging and not dragging:
		_lift_timer = LIFT_LAG_TIME
	_was_dragging = dragging
	var local_vel := pivot.global_basis.inverse() * character.velocity
	_two_handed_loco = _in_recovery or ((local_vel.z > 0.45) and not dragging and speed > 0.35)

	var fallback_grip := pivot.global_position + Vector3.UP * 1.2 + pivot.global_basis.x * 0.22
	var fallback_tip := fallback_grip - pivot.global_basis.z * 0.5 + Vector3.UP * 0.9
	var grip_world := _last_clip_grip_world if _has_clip_sample else fallback_grip
	var target_tip := _last_clip_tip_world if _has_clip_sample else fallback_tip

	if dragging:
		# Khi chạy kéo kiếm hoặc cạn thể lực: hạ mũi kiếm xuống sát đất và hơi lùi về sau bên phải.
		var back_dir := (pivot.global_basis.z * 0.75 + pivot.global_basis.x * 0.55).normalized()
		var reach_horiz := 1.12 if exhausted else 1.24
		target_tip = Vector3(
			grip_world.x + back_dir.x * reach_horiz,
			character.global_position.y - 0.02,
			grip_world.z + back_dir.z * reach_horiz
		)
	else:
		# Đứng/đi hoặc pha thu hồi đòn đánh: bám theo dáng clip gốc để spring kéo trễ có quán tính.
		var dir := (target_tip - grip_world).normalized()
		if dir.length_squared() > 0.001:
			target_tip = grip_world + dir * BLADE_LEN

	if not _tip_init:
		_tip_init = true
		_tip_world = target_tip
		_tip_vel = character.velocity
		_prev_char_vel = character.velocity
		return

	# Quán tính phanh/đổi tốc độ nhân vật truyền nhẹ vào vận tốc tương đối của mũi kiếm.
	var dv := character.velocity - _prev_char_vel
	_prev_char_vel = character.velocity
	if dv.length_squared() > 0.0001:
		_tip_vel -= dv * 0.15

	var omega := SPRING_OMEGA_RECOVERY if _in_recovery else (SPRING_OMEGA_EXHAUSTED if exhausted else (SPRING_OMEGA_LIFT if _lift_timer > 0.0 else SPRING_OMEGA_NORMAL))
	_step_critically_damped_spring(target_tip, omega, delta)

	# Giữ chiều dài kiếm hợp lý quanh grip_world.
	var to_tip := _tip_world - grip_world
	var dist := to_tip.length()
	if dist > 0.001:
		var clamped_len := clampf(dist, BLADE_LEN * 0.72, BLADE_LEN * 1.25)
		_tip_world = grip_world + (to_tip / dist) * clamped_len

	# Bám mặt đất thật & nảy theo địa hình.
	_resolve_ground_contact(grip_world)
	# Chống xuyên trụ thân nhân vật.
	_push_outside_torso()


func _step_critically_damped_spring(target: Vector3, omega: float, delta: float) -> void:
	var dt := minf(delta, 0.05)
	var x := _tip_world - target
	var exp_f := exp(-omega * dt)
	var v_new := (_tip_vel - omega * omega * dt * x) * exp_f
	var x_new := (x + (_tip_vel + omega * x) * dt) * exp_f
	_tip_world = target + x_new
	_tip_vel = v_new


func _resolve_ground_contact(grip_world: Vector3) -> void:
	var world := character.get_world_3d()
	if world == null:
		return
	var space := world.direct_space_state
	var from := Vector3(_tip_world.x, maxf(grip_world.y + 0.4, _tip_world.y + 0.6), _tip_world.z)
	var to := Vector3(_tip_world.x, character.global_position.y - 1.2, _tip_world.z)
	var query := PhysicsRayQueryParameters3D.create(from, to, GROUND_MASK, [character.get_rid()])
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return
	var ground_pos: Vector3 = hit["position"]
	var ground_n: Vector3 = hit["normal"]
	var min_y := ground_pos.y + TIP_GROUND_OFFSET
	if _tip_world.y < min_y:
		_tip_world.y = min_y
		if _tip_vel.y < -0.25:
			_tip_vel.y = -_tip_vel.y * 0.28
		elif _tip_vel.y < 0.0:
			_tip_vel.y = 0.0
	var horiz_speed := Vector2(_tip_vel.x, _tip_vel.z).length()
	if _tip_world.y <= ground_pos.y + SCRAPE_HEIGHT_TOL and horiz_speed >= SCRAPE_SPEED_MIN:
		if _scrape_cd <= 0.0:
			_scrape_cd = SCRAPE_DEBOUNCE
			var prev := _prev_scrape_pos if _prev_scrape_pos != Vector3.INF else ground_pos
			blade_scraped.emit(ground_pos, prev, ground_n)
			_prev_scrape_pos = ground_pos
	else:
		_prev_scrape_pos = Vector3.INF


func _push_outside_torso() -> void:
	var base := character.global_position
	var hips := base + Vector3.UP * 0.9
	var chest := base + Vector3.UP * 1.45
	var closest := Geometry3D.get_closest_point_to_segment(_tip_world, hips, chest)
	var away := _tip_world - closest
	away.y = 0.0
	var d := away.length()
	if d < TORSO_RADIUS:
		var push_dir := away / d if d > 0.001 else pivot.global_basis.x
		_tip_world.x = closest.x + push_dir.x * TORSO_RADIUS
		_tip_world.z = closest.z + push_dir.z * TORSO_RADIUS


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	if not _bones_cached:
		_cache_bones(skeleton)
	var sock_r_idx: int = _idx.get("Socket_HandRight", -1)
	var hand_r_idx: int = _idx.get("Hand_L", -1)
	if sock_r_idx < 0 or hand_r_idx < 0:
		return

	# Đọc pose clip gốc trước khi chỉnh.
	var sk_xf := skeleton.global_transform
	var sock_model := skeleton.get_bone_global_pose(sock_r_idx)
	var clip_grip_world := sk_xf * sock_model.origin
	var clip_blade_dir_world := (sk_xf.basis * sock_model.basis.y).normalized()
	_last_clip_grip_world = clip_grip_world
	_last_clip_tip_world = clip_grip_world + clip_blade_dir_world * BLADE_LEN
	_has_clip_sample = true

	if not active or _weight <= MIN_WEIGHT or not _tip_init:
		return

	var inv_sk := sk_xf.affine_inverse()
	var tip_model := inv_sk * _tip_world
	var clip_tip_model := sock_model.origin + sock_model.basis.y.normalized() * BLADE_LEN
	var pull_delta := tip_model - clip_tip_model

	# 1) Hông chùng khi nhấc kiếm lên vai.
	var hips_idx: int = _idx.get("Hips", -1)
	if hips_idx >= 0 and _lift_timer > 0.0:
		var dip_t := sin(PI * clampf(_lift_timer / LIFT_LAG_TIME, 0.0, 1.0))
		var hp := skeleton.get_bone_pose_position(hips_idx)
		hp.y -= LIFT_HIPS_DIP * dip_t * _weight
		skeleton.set_bone_pose_position(hips_idx, hp)

	# 2) Thân trên & vai phải nghiêng/xoắn theo độ trễ của mũi kiếm.
	var pull_yaw := clampf(-pull_delta.x * 0.22, -MAX_PULL_YAW_RAD, MAX_PULL_YAW_RAD) * _weight
	var pull_pitch := clampf(-pull_delta.z * 0.16, -MAX_PULL_PITCH_RAD, MAX_PULL_PITCH_RAD) * _weight
	_add_model_euler(skeleton, _idx.get("Spine", -1), pull_pitch * 0.4, pull_yaw * 0.4, 0.0)
	_add_model_euler(skeleton, _idx.get("Chest", -1), pull_pitch * 0.6, pull_yaw * 0.6, -pull_yaw * 0.3)
	_add_model_euler(skeleton, _idx.get("Clavicle_L", -1),
		clampf(pull_delta.y * 0.18, -MAX_CLAVICLE_RAD, MAX_CLAVICLE_RAD) * _weight,
		pull_yaw * 0.7, 0.0)

	# 3) Cập nhật lại grip_r sau khi thân trên vừa xoay, rồi giải IK 2 khớp hai tay theo kiếm.
	var updated_sock := skeleton.get_bone_global_pose(sock_r_idx)
	var grip_r := sock_model.origin.lerp(updated_sock.origin, 0.5)
	var blade_dir := (tip_model - grip_r).normalized()
	if blade_dir.length_squared() < 0.001:
		return

	var target_basis := _align_y_keep_twist(updated_sock.basis.orthonormalized(), blade_dir)
	var blended_basis := updated_sock.basis.orthonormalized().slerp(target_basis, _weight)
	var target_hand_r := Transform3D(blended_basis, grip_r) * _sock_rel_r.affine_inverse()
	var pole_r := Vector3(0.55, -0.35, 0.55)
	_solve_two_bone_ik(skeleton, "UpperArm_L", "LowerArm_L", "Hand_L", target_hand_r.origin, pole_r, _weight)
	_set_global_basis(skeleton, hand_r_idx,
		skeleton.get_bone_global_pose(hand_r_idx).basis.orthonormalized().slerp(target_hand_r.basis.orthonormalized(), _weight))

	# Tay trái chỉ bám điểm phụ phía trên chuôi khi đang đi lùi 2 tay; khi vác vai 1 tay hoặc chạy kéo kiếm
	# thì để tay trái vung giữ thăng bằng tự nhiên theo clip.
	var upper_l_idx: int = _idx.get("UpperArm_R", -1)
	if _two_handed_loco and upper_l_idx >= 0:
		var grip_l := grip_r + blade_dir * GRIP_GAP
		var arm_l_origin := skeleton.get_bone_global_pose(upper_l_idx).origin
		if arm_l_origin.distance_to(grip_l) <= 0.68:
			var pole_l := Vector3(-0.55, -0.35, 0.45)
			_solve_two_bone_ik(skeleton, "UpperArm_R", "LowerArm_R", "Hand_R", grip_l, pole_l, _weight * 0.85)


func _solve_two_bone_ik(skeleton: Skeleton3D, a_name: String, b_name: String, c_name: String,
		target: Vector3, pole: Vector3, weight: float) -> void:
	var ia: int = _idx.get(a_name, -1)
	var ib: int = _idx.get(b_name, -1)
	var ic: int = _idx.get(c_name, -1)
	if ia < 0 or ib < 0 or ic < 0 or weight <= 0.001:
		return
	var pa := skeleton.get_bone_global_pose(ia).origin
	var pb := skeleton.get_bone_global_pose(ib).origin
	var pc := skeleton.get_bone_global_pose(ic).origin
	var blended_target := pc.lerp(target, weight)
	var l1 := (pb - pa).length()
	var l2 := (pc - pb).length()
	var to := blended_target - pa
	var d := clampf(to.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.001)
	var u := to.normalized()
	var v := pole - u * pole.dot(u)
	if v.length_squared() < 0.0001:
		v = Vector3.BACK
	else:
		v = v.normalized()
	var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var mid := pa + u * x + v * sqrt(maxf(l1 * l1 - x * x, 0.0))

	_aim_bone(skeleton, ia, ib, mid - pa)
	var pb_new := skeleton.get_bone_global_pose(ib).origin
	_aim_bone(skeleton, ib, ic, blended_target - pb_new)


func _aim_bone(skeleton: Skeleton3D, idx: int, child_idx: int, dir: Vector3) -> void:
	if dir.length_squared() < 0.0001:
		return
	var cur := (skeleton.get_bone_global_pose(child_idx).origin - skeleton.get_bone_global_pose(idx).origin)
	if cur.length_squared() < 0.0001:
		return
	var q := Quaternion(cur.normalized(), dir.normalized())
	_set_global_basis(skeleton, idx, (Basis(q) * skeleton.get_bone_global_pose(idx).basis).orthonormalized())


func _set_global_basis(skeleton: Skeleton3D, idx: int, b: Basis) -> void:
	var p := skeleton.get_bone_parent(idx)
	var pb := skeleton.get_bone_global_pose(p).basis if p >= 0 else Basis.IDENTITY
	skeleton.set_bone_pose_rotation(idx, (pb.inverse() * b).orthonormalized().get_rotation_quaternion())


func _add_model_euler(skeleton: Skeleton3D, idx: int, pitch: float, yaw: float, roll: float) -> void:
	if idx < 0:
		return
	var delta_model := Basis.from_euler(Vector3(pitch, yaw, roll))
	var bg := skeleton.get_bone_global_pose(idx).basis.orthonormalized()
	var local_delta := (bg.inverse() * delta_model * bg).orthonormalized().get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(idx, skeleton.get_bone_pose_rotation(idx) * local_delta)


static func _align_y_keep_twist(b: Basis, target_y: Vector3) -> Basis:
	var cur_y := b.y.normalized()
	var q := Quaternion(cur_y, target_y.normalized())
	return (Basis(q) * b).orthonormalized()


func _cache_bones(skeleton: Skeleton3D) -> void:
	_bones_cached = true
	for bname: String in [
		"Hips", "Spine", "Chest", "Clavicle_L",
		"UpperArm_L", "LowerArm_L", "Hand_L", "Socket_HandRight",
		"UpperArm_R", "LowerArm_R", "Hand_R",
	]:
		_idx[bname] = skeleton.find_bone(bname)
	var hand_r: int = _idx.get("Hand_L", -1)
	var sock_r: int = _idx.get("Socket_HandRight", -1)
	if hand_r >= 0 and sock_r >= 0:
		_sock_rel_r = skeleton.get_bone_global_rest(hand_r).affine_inverse() * skeleton.get_bone_global_rest(sock_r)
