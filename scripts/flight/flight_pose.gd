class_name FlightPose
extends SkeletonModifier3D
## Tư thế bay của nhân vật, chạy SAU AnimationTree (SkeletonModifier3D) nên không cần sửa player.glb
## hay chạy Blender. Tư thế liên tục theo vận tốc cục bộ, gia tốc, tăng tốc, lướt, cất cánh và thi
## triển khi bay; toàn bộ phần toán nằm ở FlightPoseMath (có test). Node này chỉ gom đặc trưng
## chuyển động, làm mượt, rồi áp góc lên xương.
##
## Thân dưới (hông, chân) luôn theo tư thế bay. Thân trên (cột sống, cổ, đầu, tay) nhường cho lớp
## phép của AnimationTree khi đang thi triển: chỉ cộng thêm giật vai, run, gập theo hướng ngắm.
## Tạo bởi FlightPoseRig (phải là con trực tiếp của Skeleton3D).

# ---------------------------------------------------------------- hằng số chỉnh nhanh
## Vận tốc cục bộ (m/s) ứng với tư thế bay đầy đủ: bay ngang 9 m/s là "bay tới" trọn vẹn.
const FWD_FULL_SPEED := 9.0
const SIDE_FULL_SPEED := 9.0
const VERT_FULL_SPEED := 6.0
## Gia tốc tiến (m/s^2) ứng với phanh/đạp ga hết cỡ.
const ACCEL_FULL := 18.0
## Tốc độ bám (1/s) của từng đặc trưng; càng lớn càng nhạy.
const SMOOTH_MOTION := 8.0
const SMOOTH_ACCEL := 6.0
const SMOOTH_BOOST := 7.0
const SMOOTH_CAST := 9.0
const SMOOTH_CHARGE := 6.0
const SMOOTH_AIM := 10.0
## Tốc độ ra/vào tư thế bay (1/s) khi cất cánh và hạ cánh.
const FLY_BLEND_IN := 14.0
const FLY_BLEND_OUT := 10.0
## Xung giật vai / giật lùi / hụt xuống tắt dần: đơn vị mỗi giây.
const BEAT_DECAY := 6.0
const RECOIL_DECAY := 4.0
const STUMBLE_DECAY := 3.5
const MIN_WEIGHT := 0.002

var character: CharacterBody3D
var pivot: Node3D
var caster: SpellCaster

var _flying: bool = false
var _suppressed: bool = false  # ngã / ragdoll: không đụng vào xương
var _fly_w: float = 0.0
var _clock: float = 0.0
var _fwd: float = 0.0
var _side: float = 0.0
var _vert: float = 0.0
var _accel: float = 0.0
var _boost: float = 0.0
var _boost_target: float = 0.0
var _prev_fwd_speed: float = 0.0
var _dash_t: float = -1.0
var _takeoff_t: float = -1.0
var _time_left: float = 99.0
var _cast: float = 0.0
var _charge: float = 0.0
var _charge_progress: float = 0.0
var _aim: float = 0.0
var _beat: float = 0.0
var _recoil: float = 0.0
var _stumble: float = 0.0
var _pose: FlightPoseMath.Pose
var _index: Dictionary = {}
var _hips: int = -1


func _ready() -> void:
	active = false


## Nối nhân vật, hướng mặt, bộ thi triển và bộ điều khiển bay; gọi một lần ngay sau add_child.
func setup(p_character: CharacterBody3D, p_pivot: Node3D, p_caster: SpellCaster, p_flight: FlightController) -> void:
	character = p_character
	pivot = p_pivot
	caster = p_caster
	character.connect(&"flight_changed", on_flight_changed)
	character.connect(&"flight_speed_changed", on_speed_level)
	character.connect(&"knocked_down", _on_down)
	character.connect(&"ragdoll_started", _on_ragdoll)
	character.connect(&"recovered", _on_recovered)
	if p_flight:
		p_flight.dashed.connect(on_dashed)
		p_flight.time_changed.connect(_on_time_changed)
	if caster:
		caster.beat.connect(func() -> void: _beat = 1.0)
		caster.released.connect(func(_level: int, _yaw: float) -> void: _recoil = 1.0 if _flying else 0.0)
		caster.fizzled.connect(func() -> void: _stumble = 1.0 if _flying else 0.0)
		caster.charge_updated.connect(func(progress: float, _level: int) -> void: _charge_progress = progress)


# ---------------------------------------------------------------- signal
func on_flight_changed(flying: bool) -> void:
	_flying = flying
	_boost_target = 0.0
	_dash_t = -1.0
	_time_left = 99.0
	_takeoff_t = 0.0 if flying else -1.0
	if not flying:
		_beat = 0.0
		_recoil = 0.0
		_stumble = 0.0


func on_speed_level(level: int) -> void:
	_boost_target = 1.0 if level == FlightFx.BOOST_LEVEL else 0.0


func on_dashed() -> void:
	_dash_t = 0.0


func _on_time_changed(left: float, _total: float) -> void:
	_time_left = left


func _on_down() -> void:
	_suppressed = true


func _on_ragdoll(_velocity: Vector3) -> void:
	_suppressed = true


func _on_recovered() -> void:
	_suppressed = false


# ---------------------------------------------------------------- đặc trưng chuyển động
func _physics_process(delta: float) -> void:
	if character == null or pivot == null:
		return
	var target := 1.0 if _flying and not _suppressed else 0.0
	_fly_w = FlightFeel.follow(_fly_w, target, FLY_BLEND_IN, FLY_BLEND_OUT, delta)
	if target == 0.0 and _fly_w < MIN_WEIGHT:
		_fly_w = 0.0
		active = false
		return
	active = true
	_clock += delta
	_update_motion(delta)
	_update_cast(delta)
	_advance_timers(delta)
	_pose = FlightPoseMath.solve(_make_state())


func _update_motion(delta: float) -> void:
	var local := pivot.global_basis.inverse() * character.velocity
	var forward_speed := -local.z
	_fwd = FlightFeel.follow(_fwd, clampf(forward_speed / FWD_FULL_SPEED, -1.0, 1.0), SMOOTH_MOTION, SMOOTH_MOTION, delta)
	_side = FlightFeel.follow(_side, clampf(local.x / SIDE_FULL_SPEED, -1.0, 1.0), SMOOTH_MOTION, SMOOTH_MOTION, delta)
	_vert = FlightFeel.follow(_vert, clampf(local.y / VERT_FULL_SPEED, -1.0, 1.0), SMOOTH_MOTION, SMOOTH_MOTION, delta)
	var raw_accel := (forward_speed - _prev_fwd_speed) / maxf(delta, 0.0001)
	_prev_fwd_speed = forward_speed
	_accel = FlightFeel.follow(_accel, clampf(raw_accel / ACCEL_FULL, -1.0, 1.0), SMOOTH_ACCEL, SMOOTH_ACCEL, delta)
	_boost = FlightFeel.follow(_boost, _boost_target, SMOOTH_BOOST, SMOOTH_BOOST, delta)


func _update_cast(delta: float) -> void:
	var casting := false
	var charge_target := 0.0
	var aim_target := 0.0
	if caster:
		casting = caster.phase != SpellCaster.Phase.IDLE
		match caster.phase:
			SpellCaster.Phase.CHARGE:
				charge_target = _charge_progress
			SpellCaster.Phase.READY:
				charge_target = 1.0
		if caster.aim_airborne:
			aim_target = caster.aim_pitch
	_cast = FlightFeel.follow(_cast, 1.0 if casting else 0.0, SMOOTH_CAST, SMOOTH_CAST, delta)
	_charge = FlightFeel.follow(_charge, charge_target, SMOOTH_CHARGE, SMOOTH_CHARGE, delta)
	_aim = FlightFeel.follow(_aim, aim_target, SMOOTH_AIM, SMOOTH_AIM, delta)


func _advance_timers(delta: float) -> void:
	if _dash_t >= 0.0:
		_dash_t += delta
		if _dash_t >= FlightPoseMath.DASH_TIME:
			_dash_t = -1.0
	if _takeoff_t >= 0.0:
		_takeoff_t += delta
		if _takeoff_t >= FlightPoseMath.TAKEOFF_TIME:
			_takeoff_t = -1.0
	_beat = maxf(_beat - BEAT_DECAY * delta, 0.0)
	_recoil = maxf(_recoil - RECOIL_DECAY * delta, 0.0)
	_stumble = maxf(_stumble - STUMBLE_DECAY * delta, 0.0)


func _make_state() -> FlightPoseMath.State:
	var s := FlightPoseMath.State.new()
	s.fwd = _fwd
	s.side = _side
	s.vert = _vert
	s.accel = _accel
	s.boost = _boost
	s.dash_t = _dash_t
	s.takeoff_t = _takeoff_t
	s.time = _clock
	s.time_left = _time_left
	s.cast = _cast
	s.charge = _charge
	s.level = caster.level if caster else 0
	s.beat = _beat
	s.recoil = _recoil
	s.stumble = _stumble
	s.aim_pitch = _aim
	return s


# ---------------------------------------------------------------- áp lên xương
func _process_modification() -> void:
	var skeleton := get_skeleton()
	var weight := _fly_w * influence
	if skeleton == null or _pose == null or weight < MIN_WEIGHT:
		return
	if _index.is_empty():
		_cache_bones(skeleton)
	for bone in _pose.euler:
		var idx: int = _index.get(bone, -1)
		var blend := FlightPoseMath.blend_weight(bone, _cast) * weight
		if idx < 0 or blend <= 0.0:
			continue
		var rest := skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()
		var target := rest * Quaternion(FlightPoseMath.bone_basis(bone, _pose.euler[bone]))
		skeleton.set_bone_pose_rotation(idx, skeleton.get_bone_pose_rotation(idx).slerp(target, blend))
	for bone in _pose.add:
		var idx: int = _index.get(bone, -1)
		if idx < 0:
			continue
		var extra := Quaternion(FlightPoseMath.bone_basis(bone, (_pose.add[bone] as Vector3) * weight))
		skeleton.set_bone_pose_rotation(idx, skeleton.get_bone_pose_rotation(idx) * extra)
	_apply_hips_offset(skeleton, weight)


## Độ lệch hông (nhún, nhấp nhô, giật lùi, hụt) tính trong hệ trục mô hình, đổi sang hệ trục xương cha.
func _apply_hips_offset(skeleton: Skeleton3D, weight: float) -> void:
	if _hips < 0 or _pose.offset == Vector3.ZERO:
		return
	var parent := skeleton.get_bone_parent(_hips)
	var parent_basis := Basis.IDENTITY
	if parent >= 0:
		parent_basis = skeleton.get_bone_global_pose(parent).basis.orthonormalized()
	var local := parent_basis.inverse() * _pose.offset * weight
	skeleton.set_bone_pose_position(_hips, skeleton.get_bone_pose_position(_hips) + local)


func _cache_bones(skeleton: Skeleton3D) -> void:
	for bone in FlightPoseMath.BONES:
		var idx := skeleton.find_bone(bone)
		if idx < 0:
			push_warning("FlightPose: thiếu xương %s (bỏ qua)." % bone)
			continue
		_index[bone] = idx
	_hips = _index.get("Hips", -1)
