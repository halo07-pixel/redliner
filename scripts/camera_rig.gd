class_name CameraRig
extends Node3D
## Camera góc nhìn thứ 3: xoay bằng chuột, zoom bằng con lăn.

signal yaw_changed(yaw: float)
signal pitch_changed(pitch: float)

## Rung kiểu "trauma": trauma 0..1 cộng dồn, tự giảm, độ lệch = MAX_OFFSET * trauma².
const SHAKE_MAX_OFFSET := 0.12  # mét, khi trauma = 1
const SHAKE_FOV_PUNCH := 6.0  # độ FOV giật thêm khi trauma = 1 (cũng theo trauma²)
const SHAKE_FREQUENCY := 32.0  # tốc độ lấy mẫu nhiễu (Hz); nhiễu mượt nên không bị "rè"
## Ngắm chuột phải: kéo camera lại gần, thu FOV nhẹ và đẩy sang vai để tâm ngắm thoáng.
const AIM_ZOOM_OFFSET := -1.8
const AIM_FOV_OFFSET := -10.0
const AIM_SHOULDER_OFFSET := 0.35
const AIM_MIN_DISTANCE := 1.2
const AIM_SMOOTH := 12.0
const HIDE_TARGET_BELOW := 0.75
const SHOW_TARGET_ABOVE := 0.85
## Trễ bám tối đa (m): nhanh cỡ lướt/bay cũng không để nhân vật trôi khỏi khung.
const MAX_LAG_XZ := 0.6
const MAX_LAG_Y := 0.5
## Lệch quá mức này (dịch chuyển tức thời, hồi sinh) thì nhảy thẳng tới.
const SNAP_DISTANCE := 4.0

@export var mouse_sensitivity: float = 0.003
@export var follow_height: float = 1.5
## Tốc độ camera trượt tới độ cao mới (khi ngồi/đứng).
@export var height_smoothing: float = 10.0
## Độ bám theo nhân vật (1/s): càng lớn càng ít trễ.
@export var pos_lag: float = 14.0
@export var pos_lag_vertical: float = 12.0
## Nhìn trước theo hướng chạy: giây vận tốc và trần (m). Tắt khi khóa mục tiêu hoặc ngắm.
@export var look_ahead_time: float = 0.06
@export var look_ahead_max: float = 0.35
@export var look_ahead_smoothing: float = 4.0
@export var min_pitch: float = -1.2
@export var max_pitch: float = 0.3
## Khi bay được ngẩng cao hơn; rời bay thì trượt về `max_pitch` với tốc độ `pitch_return_speed` (rad/s).
@export var fly_max_pitch: float = 0.9
@export var pitch_return_speed: float = 1.5
@export var min_distance: float = 2.0
@export var max_distance: float = 10.0
@export var zoom_step: float = 0.5
## Khi khóa mục tiêu: độ nghiêng cố định và tốc độ xoay theo mục tiêu.
@export var lock_pitch: float = -0.28
@export var lock_turn_speed: float = 8.0
## Hệ số rung (0 = tắt hẳn) cho tùy chọn giảm rung / dễ chịu hơn.
@export_range(0.0, 1.0, 0.05) var shake_scale: float = 1.0

@onready var _arm: SpringArm3D = $SpringArm3D
@onready var _camera: Camera3D = $SpringArm3D/Camera3D

var _yaw: float = 0.0
var _pitch: float = -0.3
var _target_height: float = 1.5
var _lock_target: Node3D
var _flying: bool = false
var _aiming: bool = false
var _aim_weight: float = 0.0
var _trauma: float = 0.0
var _trauma_decay: float = 0.0  # trauma giảm mỗi giây
var _shake_clock: float = 0.0
var _noise := FastNoiseLite.new()
var _base_fov: float = 75.0
var _fov_tween: Tween
## FOV cộng thêm (độ) cho hiệu ứng tốc độ; đổi qua `boost_fov`, cộng chung với giật FOV của shake.
var fov_boost: float = 0.0
## Giật FOV rất ngắn (impact frame), tách kênh để lúc trả về 0 không hủy zoom điện ảnh đang chạy.
var fov_punch: float = 0.0
var _punch_tween: Tween
## Zoom điện ảnh (độ, âm = zoom vào), tách khỏi fov_boost để hai hiệu ứng không ghi đè nhau.
var fov_zoom: float = 0.0
## Nghiêng camera quanh trục nhìn (độ) và đẩy sang vai (mét); đổi qua `tilt_to` / `shoulder_to`.
var tilt_deg: float = 0.0
var shoulder: float = 0.0
## FOV cộng thêm theo tốc độ bay thật (độ); FlightFx đặt mỗi khung, cộng chung nhưng có trần tổng (FlightFeel.total_fov).
var fov_speed: float = 0.0
## Nghiêng camera theo hướng rẽ khi bay (độ, dương = rẽ phải); FlightFx đặt mỗi khung.
## Tách khỏi `tilt_deg` (CinematicCamera ghi vào đó khi lăn) để hai nơi không giật nhau.
var fly_roll_deg: float = 0.0
## Camera bị bỏ lại: mét lùi thêm, cộng vào độ dài tay đòn nhưng tách khỏi mức zoom của con lăn.
var back_offset: float = 0.0
## Camera hạ thấp thêm (m), dùng khi chạy bứt.
var height_drop: float = 0.0
## Rung nhẹ liên tục 0..1 (không tắt dần như trauma); FlightFx đặt khi tăng tốc.
var rumble: float = 0.0
## Độ dài tay đòn do con lăn chọn; độ dài thật = cái này + back_offset.
var _zoom_length: float = 5.0
var _zoom_tween: Tween
var _tilt_tween: Tween
var _shoulder_tween: Tween
var _target_model: Node3D
var _follow_pos := Vector3.INF
var _last_target_pos := Vector3.ZERO
var _look_ahead := Vector3.ZERO


func _ready() -> void:
	top_level = true # không xoay theo nhân vật
	# CameraRig cập nhật trực tiếp theo khung hình trong _process từ transform đã nội suy của Player.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_target_height = follow_height
	var target := get_parent() as CollisionObject3D
	if target:
		_arm.add_excluded_object(target.get_rid())
		_target_model = target.get_node_or_null("Body/Model") as Node3D
	_arm.rotation.x = _pitch
	_zoom_length = _arm.spring_length
	_base_fov = _camera.fov
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_noise.frequency = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	yaw_changed.emit(_yaw)
	pitch_changed.emit(_pitch)


## Player gọi khi cất cánh / kết thúc bay.
func set_flying(value: bool) -> void:
	_flying = value


## Nối với `aim_changed` của Player: chuột phải giữ để zoom gần và ngắm.
func set_aiming(value: bool) -> void:
	_aiming = value


func is_aiming() -> bool:
	return _aiming


func camera_node() -> Camera3D:
	return _camera


func pitch() -> float:
	return _pitch


## Xoay camera theo độ dời chuột đã nhân độ nhạy (radian).
func look(motion: Vector2) -> void:
	_yaw = wrapf(_yaw - motion.x, -PI, PI)
	# Vừa rời bay còn đang ngẩng quá `max_pitch`: không cho ngẩng thêm nhưng cũng không giật xuống.
	var upper := fly_max_pitch if _flying else maxf(max_pitch, _pitch)
	rotation.y = _yaw
	_set_pitch(clampf(_pitch - motion.y, min_pitch, upper))
	yaw_changed.emit(_yaw)


func _set_pitch(value: float) -> void:
	_pitch = value
	$SpringArm3D.rotation.x = value
	pitch_changed.emit(value)


## Độ nghiêng khi khóa mục tiêu: dưới đất cố định; khi bay ngắm theo độ cao mục tiêu.
func _locked_pitch(to_target: Vector3) -> float:
	if not _flying:
		return lock_pitch
	var elevation := atan2(to_target.y, Vector2(to_target.x, to_target.z).length())
	return clampf(elevation + lock_pitch, min_pitch, fly_max_pitch)


## Rung camera (độ lệch đỉnh tính bằng mét, thời gian tính bằng giây) kèm giật FOV nhẹ.
## Các lần rung CỘNG DỒN trauma (không đặt lại), nên đánh liên tiếp thì rung mạnh dần rồi tắt hẳn
## sau `duration` giây. Một cú rung đơn có độ lệch đỉnh đúng bằng `strength` (giữ nguyên cảm giác cũ).
func shake(strength: float, duration: float) -> void:
	if strength <= 0.0:
		return
	var remaining := _trauma / _trauma_decay if _trauma_decay > 0.0 and _trauma > 0.0 else 0.0
	_trauma = minf(_trauma + sqrt(minf(strength / SHAKE_MAX_OFFSET, 1.0)), 1.0)
	_trauma_decay = _trauma / maxf(maxf(remaining, duration), 0.01)


## Trauma hiện tại (0..1); dùng cho test và hiệu ứng khác muốn bám theo mức rung.
func get_trauma() -> float:
	return _trauma


## Giãn FOV thêm `amount` độ trong `time` giây (0 = trả về bình thường).
func boost_fov(amount: float, time: float) -> void:
	if _fov_tween:
		_fov_tween.kill()
	_fov_tween = create_tween()
	_fov_tween.tween_property(self, "fov_boost", amount, time)


## Zoom điện ảnh thêm `amount` độ (âm = zoom vào) trong `time` giây; 0 = trả về bình thường.
func zoom_fov(amount: float, time: float) -> void:
	if _zoom_tween:
		_zoom_tween.kill()
	_zoom_tween = create_tween()
	_zoom_tween.tween_property(self, "fov_zoom", amount, time)


## Giật FOV thêm `amount` độ trong `time` giây; 0 = trả về.
func punch_fov(amount: float, time: float) -> void:
	if _punch_tween:
		_punch_tween.kill()
	_punch_tween = create_tween()
	_punch_tween.tween_property(self, "fov_punch", amount, time)


## Nghiêng camera `degrees` độ trong `time` giây; 0 = thẳng lại.
func tilt_to(degrees: float, time: float) -> void:
	if _tilt_tween:
		_tilt_tween.kill()
	_tilt_tween = create_tween()
	_tilt_tween.tween_property(self, "tilt_deg", degrees, time).set_trans(Tween.TRANS_SINE)


## Đẩy camera sang vai `meters` mét (dương = sang phải) trong `time` giây; 0 = giữa.
func shoulder_to(meters: float, time: float) -> void:
	if _shoulder_tween:
		_shoulder_tween.kill()
	_shoulder_tween = create_tween()
	_shoulder_tween.tween_property(self, "shoulder", meters, time).set_trans(Tween.TRANS_SINE)


func _update_shake(delta: float) -> void:
	var power := 0.0
	if _trauma > 0.0 or rumble > 0.0:
		_trauma = maxf(_trauma - _trauma_decay * delta, 0.0)
		_shake_clock += delta * SHAKE_FREQUENCY
		power = maxf(_trauma * _trauma, rumble * rumble) * shake_scale
	var x := _noise.get_noise_2d(_shake_clock, 0.0) if power > 0.0 else 0.0
	var y := _noise.get_noise_2d(0.0, _shake_clock + 100.0) if power > 0.0 else 0.0
	_camera.h_offset = shoulder + AIM_SHOULDER_OFFSET * _aim_weight + x * SHAKE_MAX_OFFSET * power * 2.0
	_camera.v_offset = y * SHAKE_MAX_OFFSET * power * 2.0
	# Rẽ phải = camera nghiêng theo chiều kim đồng hồ nhìn từ sau = xoay z âm; hướng/dấu chưa kiểm chứng trong Godot.
	_camera.rotation.z = deg_to_rad(tilt_deg - fly_roll_deg)
	_camera.fov = FlightFeel.total_fov(_base_fov, fov_boost, fov_zoom + fov_punch + AIM_FOV_OFFSET * _aim_weight, fov_speed, SHAKE_FOV_PUNCH * power)


## Thanh chỉnh độ rung trong menu Tab (0 = tắt rung).
func set_shake_scale(value: float) -> void:
	shake_scale = clampf(value, 0.0, 1.0)


func set_sensitivity(value: float) -> void:
	mouse_sensitivity = value


## Điểm ngắm của một mục tiêu: node có `get_lock_point()` thì dùng, không thì cao 1,5 m trên gốc.
static func lock_point_of(node: Node3D) -> Vector3:
	if node.has_method(&"get_lock_point"):
		return node.call(&"get_lock_point")
	return node.global_position + Vector3.UP * 1.5


## null = nhả khóa, camera lại xoay theo chuột.
func set_lock_target(target: Node3D) -> void:
	_lock_target = target


func _is_locked() -> bool:
	return _lock_target != null and is_instance_valid(_lock_target)


func set_follow_height(height: float) -> void:
	_target_height = height


## Điểm bám có trễ nhẹ (XZ và Y tách riêng), cộng phần nhìn trước.
func _follow(target_pos: Vector3, delta: float) -> Vector3:
	if not _follow_pos.is_finite() or _follow_pos.distance_to(target_pos) > SNAP_DISTANCE:
		_follow_pos = target_pos
		_last_target_pos = target_pos
		_look_ahead = Vector3.ZERO
	var velocity := (target_pos - _last_target_pos) / maxf(delta, 0.0001)
	_last_target_pos = target_pos
	var keep := exp(-pos_lag * delta)
	var lag := Vector2(_follow_pos.x - target_pos.x, _follow_pos.z - target_pos.z) * keep
	lag = lag.limit_length(MAX_LAG_XZ)
	var lag_y := clampf((_follow_pos.y - target_pos.y) * exp(-pos_lag_vertical * delta), -MAX_LAG_Y, MAX_LAG_Y)
	_follow_pos = target_pos + Vector3(lag.x, lag_y, lag.y)
	var ahead := Vector3.ZERO
	if not _is_locked() and not _aiming and not _flying:
		ahead = (Vector3(velocity.x, 0.0, velocity.z) * look_ahead_time).limit_length(look_ahead_max)
	_look_ahead = _look_ahead.lerp(ahead, 1.0 - exp(-look_ahead_smoothing * delta))
	return _follow_pos + _look_ahead


func _process(delta: float) -> void:
	follow_height = lerpf(follow_height, _target_height, 1.0 - exp(-height_smoothing * delta))
	var target := get_parent() as Node3D
	if target:
		var target_pos := target.get_global_transform_interpolated().origin if target.is_inside_tree() else target.global_position
		global_position = _follow(target_pos, delta) + Vector3(0.0, follow_height - height_drop, 0.0)
	if _is_locked():
		var lock_pos := lock_point_of(_lock_target)
		if _lock_target.is_inside_tree():
			lock_pos += _lock_target.get_global_transform_interpolated().origin - _lock_target.global_position
		var to := lock_pos - global_position
		var weight := 1.0 - exp(-lock_turn_speed * delta)
		_yaw = wrapf(lerp_angle(_yaw, atan2(-to.x, -to.z), weight), -PI, PI)
		rotation.y = _yaw
		_set_pitch(lerpf(_pitch, _locked_pitch(to), weight))
		yaw_changed.emit(_yaw)
	elif not _flying and _pitch > max_pitch:
		_set_pitch(move_toward(_pitch, max_pitch, pitch_return_speed * delta))
	_aim_weight = lerpf(_aim_weight, 1.0 if _aiming else 0.0, 1.0 - exp(-AIM_SMOOTH * delta))
	var base_length := _zoom_length + back_offset
	_arm.spring_length = maxf(base_length + AIM_ZOOM_OFFSET * _aim_weight, minf(AIM_MIN_DISTANCE, base_length))
	if _target_model:
		var hit_len := _arm.get_hit_length()
		if _target_model.visible and hit_len < HIDE_TARGET_BELOW:
			_target_model.visible = false
		elif not _target_model.visible and hit_len >= SHOW_TARGET_ABOVE:
			_target_model.visible = true
	_update_shake(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if not _is_locked():  # đang khóa mục tiêu thì bỏ qua chuột
			look(event.relative * mouse_sensitivity)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_length = maxf(_zoom_length - zoom_step, min_distance)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_length = minf(_zoom_length + zoom_step, max_distance)
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
