extends CharacterBody3D
## Di chuyển nhân vật. Chỉ chứa logic vật lý và trạng thái; camera ở CameraRig,
## animation ở player_animation.gd (hai phía nhận thông tin qua signal).

signal crouch_changed(is_crouching: bool)
signal aim_changed(is_aiming: bool)
signal knocked_down
## face_down: nằm sấp (đứng dậy bằng clip get_up) hay nằm ngửa (get_up_back).
signal getting_up(face_down: bool)
signal recovered
## Báo animator tắt AnimationTree để xương do vật lý điều khiển.
signal ragdoll_started(velocity: Vector3)
signal rolled
## Phát khi cú lăn kết thúc (để hiệu ứng dừng vệt và bụi).
signal roll_ended
## Đang chạy nước rút thật sự (đang đi và giữ phím sprint). Chỉ phát khi trạng thái đổi.
signal sprint_changed(is_sprinting: bool)
## Vừa chạm đất sau khi rơi nhanh hơn `landing_min_speed` (m/s).
signal landed(fall_speed: float)
## Bật/tắt khung né của lăn (nối tới Health.set_invulnerable).
signal invulnerable_changed(is_invulnerable: bool)

@export var walk_speed: float = 5.0
@export var sprint_speed: float = 8.0
@export var crouch_speed: float = 2.5
## Tốc độ khi giữ chuột phải (ngắm): nhân vật luôn quay mặt theo hướng camera.
@export var aim_speed: float = 3.0
@export var jump_velocity: float = 4.5
## Thể lực: nước rút tốn mỗi giây, lăn tốn mỗi lần.
@export var sprint_stamina_per_second: float = 10.0
@export var roll_stamina_cost: float = 25.0
## Lăn né: thời gian, tốc độ (giảm dần), và đoạn thời gian (tỉ lệ 0-1) có khung bất tử.
@export var roll_duration: float = 0.55
@export var roll_speed: float = 7.0
@export_range(0.0, 1.0) var roll_invulnerable_start: float = 0.05
@export_range(0.0, 1.0) var roll_invulnerable_end: float = 0.6
@export var acceleration: float = 14.0
@export var air_acceleration: float = 5.0
@export var turn_speed: float = 12.0
## Tốc độ rơi tối thiểu để tính là "tiếp đất" (bước xuống bậc thấp không tính).
@export var landing_min_speed: float = 4.0
@export var aim_turn_speed: float = 14.0
@export var stand_height: float = 1.8
@export var crouch_height: float = 1.2
@export var crouch_camera_height: float = 1.05
@export var standing_camera_height: float = 1.5
## Thời gian nằm sau khi bị đánh ngã (tự đứng dậy), và thời gian đứng dậy (khớp clip ~0.9 s).
@export var down_duration: float = 1.3
## Phím C: nằm xuống và giữ nguyên; tối thiểu phải nằm từng này giây (cho clip ngã chạy xong).
@export var min_lying_time: float = 1.0
@export var get_up_duration: float = 0.9
## Ragdoll: nằm tối thiểu, tối đa bao lâu; hông chậm hơn ngưỡng này (m/s) thì coi là đã yên.
@export var ragdoll_min_time: float = 1.0
@export var ragdoll_max_time: float = 6.0
@export var ragdoll_settle_speed: float = 0.25

enum State { NORMAL, DOWN, GETTING_UP, RAGDOLL, ROLL }

@onready var _body: Node3D = $Body
@onready var _camera_rig: Node3D = $CameraRig
@onready var _collision: CollisionShape3D = $Collision
@onready var _ragdoll := get_node_or_null("Ragdoll") as RagdollController
@onready var _stamina := get_node_or_null("Stamina") as Stamina

var _camera_yaw: float = 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _state: State = State.NORMAL
var _state_timer: float = 0.0
var _auto_recover: bool = true
var _crouching: bool = false
var _sprinting: bool = false
var _was_on_floor: bool = true
var _aiming: bool = false
var _locked: bool = false  # đang khóa mục tiêu: nhân vật luôn quay mặt theo camera (camera nhìn về mục tiêu)
var _roll_direction: Vector3 = Vector3.ZERO
var _roll_flip: float = 1.0  # +1 lộn tới trước, -1 lộn ra sau (bước lùi)
var _roll_invulnerable: bool = false
var _body_rest_position: Vector3 = Vector3.ZERO
var _build_scale: Vector3 = Vector3.ONE
var _base_radius: float = 0.35
## Tắt khi bảng túi đồ đang mở (UI báo qua signal): nhân vật đứng yên, không nhận phím điều khiển.
var _input_enabled: bool = true
## Đang thi triển / nạp phép (SpellCaster báo qua signal): đi chậm, quay mặt theo camera, không nhảy.
var _casting: bool = false
var _cast_speed: float = 1.5
## Đang bắn (cast_speed = 0): đứng yên và giữ hướng mặt để tia bắn đúng hướng đã chốt.
var _cast_face_lock: bool = false


func _ready() -> void:
	# Signal up: camera báo hướng nhìn, player không gọi ngược lên camera.
	_camera_rig.yaw_changed.connect(_on_camera_yaw_changed)
	var capsule := _collision.shape as CapsuleShape3D
	if capsule:
		_base_radius = capsule.radius
	var variant := get_node_or_null("Variant")
	if variant:
		variant.connect(&"build_changed", _on_build_changed)
	_body_rest_position = _body.position
	_apply_crouch_shape()


## Nối với signal `opened` của InventoryUI.
func set_inventory_open(is_open: bool) -> void:
	_input_enabled = not is_open


## Nối với signal `casting_changed` của SpellCaster.
func set_casting(active: bool, speed: float = 1.5) -> void:
	_casting = active
	_cast_speed = speed
	_cast_face_lock = active and speed <= 0.0


func _action_pressed(action: StringName) -> bool:
	return _input_enabled and Input.is_action_pressed(action)


func _action_just_pressed(action: StringName) -> bool:
	return _input_enabled and Input.is_action_just_pressed(action)


func _physics_process(delta: float) -> void:
	if _state == State.RAGDOLL:
		_process_ragdoll(delta)
		return

	if not is_on_floor():
		velocity.y -= _gravity * delta

	match _state:
		State.NORMAL:
			_process_normal(delta)
		State.DOWN, State.GETTING_UP:
			_process_down(delta)
		State.ROLL:
			_process_roll(delta)
	var fall_speed := -velocity.y
	move_and_slide()
	_track_landing(fall_speed)


## Ngã sấp. auto_recover = true (bị đánh ngã): tự đứng dậy sau down_duration.
## auto_recover = false (phím C): nằm yên cho tới khi bấm C lần nữa.
func knock_down(auto_recover: bool = true) -> void:
	if _state != State.NORMAL:
		return
	_set_crouching(false)
	_set_aiming(false)
	_set_sprinting(false)
	_state = State.DOWN
	_auto_recover = auto_recover
	_state_timer = down_duration if auto_recover else min_lying_time
	knocked_down.emit()


## Mềm người ra và ngã theo vật lý (phím R, hoặc gọi từ ngoài khi trúng đòn/nổ).
func ragdoll(impulse_velocity: Vector3 = Vector3.ZERO) -> void:
	if _state != State.NORMAL or _ragdoll == null:
		return
	_set_crouching(false)
	_set_aiming(false)
	_set_sprinting(false)
	var start_velocity := velocity + impulse_velocity
	if not _ragdoll.start(start_velocity):
		return
	_state = State.RAGDOLL
	_state_timer = 0.0
	_collision.disabled = true
	velocity = Vector3.ZERO
	ragdoll_started.emit(start_velocity)


func _process_ragdoll(delta: float) -> void:
	_state_timer += delta
	# Viên nang đi theo hông để camera bám theo thân đang lăn (chỉ x, z; y giữ nguyên).
	var hips := _ragdoll.get_hips_position()
	global_position = Vector3(hips.x, global_position.y, hips.z)
	var settled := _state_timer >= ragdoll_min_time and _ragdoll.get_speed() < ragdoll_settle_speed
	var skip := _state_timer >= ragdoll_min_time and _action_just_pressed("ragdoll")
	if settled or skip or _state_timer >= ragdoll_max_time:
		_end_ragdoll()


func _end_ragdoll() -> void:
	# Lấy tư thế nằm TRƯỚC khi tắt ragdoll.
	var hips := _ragdoll.get_hips_position()
	var face_down := _ragdoll.is_face_down()
	_body.rotation.y = _ragdoll.get_lying_yaw()
	_ragdoll.stop(0.25)
	# y giữ nguyên (gốc player nằm ở chân, đang trên sàn); chỉ dời ngang về chỗ hông.
	global_position = Vector3(hips.x, global_position.y, hips.z)
	_collision.disabled = false
	_state = State.GETTING_UP
	_state_timer = get_up_duration
	getting_up.emit(face_down)


func _process_normal(delta: float) -> void:
	if _action_just_pressed("ragdoll") and is_on_floor():
		ragdoll()
		return
	if _action_just_pressed("fall") and is_on_floor():
		knock_down(false)
		return

	if _action_just_pressed("roll") and is_on_floor() and _try_roll():
		return

	_set_crouching(_action_pressed("crouch") and is_on_floor())
	_set_aiming(_action_pressed("aim") and not _crouching)

	if is_on_floor() and not _crouching and not _casting and _action_just_pressed("jump"):
		velocity.y = jump_velocity

	var input := Vector2.ZERO
	if _input_enabled:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, _camera_yaw)
	var speed := walk_speed
	if _crouching:
		speed = crouch_speed
	elif _casting:
		speed = _cast_speed
	elif _aiming:
		speed = aim_speed
	elif _action_pressed("sprint") and (_stamina == null or _stamina.current > 0.0):
		speed = sprint_speed
		if _stamina and direction.length_squared() > 0.0001:
			_stamina.drain(sprint_stamina_per_second * delta)
	_set_sprinting(speed == sprint_speed and direction.length_squared() > 0.0001)
	var target := direction * speed

	var accel := acceleration if is_on_floor() else air_acceleration
	velocity.x = move_toward(velocity.x, target.x, accel * delta)
	velocity.z = move_toward(velocity.z, target.z, accel * delta)

	if _cast_face_lock:
		pass  # đang bắn phép: giữ nguyên hướng mặt
	elif _aiming or _locked or _casting:
		# Ngắm / khóa mục tiêu / nạp phép: luôn quay mặt theo camera, nên có thể đi ngang/lùi (strafe).
		_body.rotation.y = lerp_angle(_body.rotation.y, _camera_yaw, 1.0 - exp(-aim_turn_speed * delta))
	elif direction.length_squared() > 0.0001:
		var target_angle := atan2(-direction.x, -direction.z)
		_body.rotation.y = lerp_angle(_body.rotation.y, target_angle, 1.0 - exp(-turn_speed * delta))


func _process_down(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
	velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
	if _state == State.DOWN and not _auto_recover:
		_state_timer = maxf(_state_timer - delta, 0.0)
		if _state_timer == 0.0 and _action_just_pressed("fall"):
			_state = State.GETTING_UP
			_state_timer = get_up_duration
			getting_up.emit(true)
		return
	_state_timer -= delta
	if _state_timer > 0.0:
		return
	if _state == State.DOWN:
		_state = State.GETTING_UP
		_state_timer = get_up_duration
		getting_up.emit(true)
	else:
		_state = State.NORMAL
		recovered.emit()


func _set_crouching(value: bool) -> void:
	if value == _crouching:
		return
	_crouching = value
	_apply_crouch_shape()
	crouch_changed.emit(_crouching)


func _track_landing(fall_speed: float) -> void:
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor and fall_speed >= landing_min_speed:
		landed.emit(fall_speed)
	_was_on_floor = on_floor


func _set_sprinting(value: bool) -> void:
	if value == _sprinting:
		return
	_sprinting = value
	sprint_changed.emit(_sprinting)


func _set_aiming(value: bool) -> void:
	if value == _aiming:
		return
	_aiming = value
	aim_changed.emit(_aiming)


func _apply_crouch_shape() -> void:
	# Khung va chạm và camera co giãn theo thân hình (cao/thấp/vạm vỡ).
	var height := (crouch_height if _crouching else stand_height) * _build_scale.y
	var capsule := _collision.shape as CapsuleShape3D
	if capsule:
		capsule.radius = _base_radius * (_build_scale.x + _build_scale.z) * 0.5
		capsule.height = maxf(height, capsule.radius * 2.0)
	_collision.position.y = height * 0.5
	# Call down: đổi độ cao điểm bám của camera.
	var camera_height := crouch_camera_height if _crouching else standing_camera_height
	_camera_rig.set_follow_height(camera_height * _build_scale.y)


## Nối với signal `target_changed` của LockOn.
func set_lock_target(target: Node3D) -> void:
	_locked = target != null


## Lăn né: theo hướng đang bấm, không bấm thì bước lùi ra sau. Tốn thể lực.
func _try_roll() -> bool:
	var input := Vector2.ZERO
	if _input_enabled:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var backward := input.length_squared() < 0.01
	var direction := _body.global_basis.z if backward \
		else Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, _camera_yaw)
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return false
	if _stamina and not _stamina.try_use(roll_stamina_cost):
		return false
	_set_crouching(false)
	_set_aiming(false)
	_set_sprinting(false)
	_roll_direction = direction.normalized()
	_roll_flip = -1.0 if backward else 1.0
	if not backward:
		_body.rotation.y = atan2(-_roll_direction.x, -_roll_direction.z)
	_state = State.ROLL
	_state_timer = roll_duration
	rolled.emit()
	return true


func _process_roll(delta: float) -> void:
	_state_timer = maxf(_state_timer - delta, 0.0)
	var t := 1.0 - _state_timer / roll_duration
	# Bứt nhanh lúc đầu rồi chậm dần (quãng đường tổng gần như cũ).
	var speed := roll_speed * (1.7 * pow(1.0 - t, 1.5) + 0.35)
	velocity.x = _roll_direction.x * speed
	velocity.z = _roll_direction.z * speed
	# Lộn một vòng quanh tâm người (chưa có clip lăn riêng): xoay Body quanh trục ngang
	# và dời Body để tâm người đứng yên.
	var angle := TAU * t
	_body.rotation.x = -_roll_flip * angle
	var centre := 0.9
	_body.position = _body_rest_position + Basis(Vector3.UP, _body.rotation.y) * \
		Vector3(0.0, centre * (1.0 - cos(angle)), _roll_flip * centre * sin(angle))
	var invulnerable := t >= roll_invulnerable_start and t <= roll_invulnerable_end
	if invulnerable != _roll_invulnerable:
		_roll_invulnerable = invulnerable
		invulnerable_changed.emit(invulnerable)
	if _state_timer <= 0.0:
		_end_roll()


func _end_roll() -> void:
	roll_ended.emit()
	_body.rotation.x = 0.0
	_body.position = _body_rest_position
	if _roll_invulnerable:
		_roll_invulnerable = false
		invulnerable_changed.emit(false)
	_state = State.NORMAL


## Nối với signal `hit_received` của Hurtbox: bị đánh thì bị đẩy lùi (chỉ khi đang đứng bình thường).
func apply_hit(_damage: float, impulse: Vector3, _source: Node) -> void:
	if _state != State.NORMAL:
		return
	velocity.x += impulse.x
	velocity.z += impulse.z


func _on_camera_yaw_changed(yaw: float) -> void:
	_camera_yaw = yaw


func _on_build_changed(model_scale: Vector3) -> void:
	_build_scale = model_scale
	_apply_crouch_shape()
