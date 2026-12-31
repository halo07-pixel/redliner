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
signal chain_dashed(dir: Vector3, step_index: int)
## Phát khi cú lăn kết thúc (để hiệu ứng dừng vệt và bụi).
signal roll_ended
signal slide_braked(pos: Vector3, dir: Vector3)
signal run_started(dir: Vector3)
signal hard_stopped(pos: Vector3, dir: Vector3, speed: float)
signal pivoted_180(new_dir: Vector3)
signal heavy_landed(world_pos: Vector3, fall_speed: float)
signal exhausted_changed(is_exhausted: bool)
## Đang chạy nước rút thật sự (đang đi và giữ phím sprint). Chỉ phát khi trạng thái đổi.
signal sprint_changed(is_sprinting: bool)
## Vừa chạm đất sau khi rơi nhanh hơn `landing_min_speed` (m/s).
signal landed(fall_speed: float)
## Bật/tắt khung né của lăn (nối tới Health.set_invulnerable).
signal invulnerable_changed(is_invulnerable: bool)
## Bắt đầu / kết thúc bay (animator đổi tư thế, PlayerCombat khóa đòn đánh).
signal flight_changed(is_flying: bool)
## Mức hiệu ứng tốc độ khi bay: 0 = thường, 1 = bay nhanh, 2 = đang lướt, 3 = tăng tốc (giữ Q sau cú lướt).
signal flight_speed_changed(level: int)
## Đại kiếm: chạy bứt (giữ sprint ngay sau cú lướt). `rush_braked` = tự buông khi đang lao nhanh.
signal rush_changed(is_rushing: bool)
signal rush_braked
signal plunge_started
signal plunge_landed(world_pos: Vector3, fall_speed: float)
signal jump_slash_started(target: Node3D)
signal flight_wall_impacted(world_pos: Vector3, normal: Vector3, impact_speed: float)

@export var walk_speed: float = 5.0
@export var sprint_speed: float = 8.0
@export var crouch_speed: float = 2.5
## Tốc độ khi giữ chuột phải (ngắm): nhân vật luôn quay mặt theo hướng camera.
@export var aim_speed: float = 3.0
@export var jump_velocity: float = 4.8
@export var fall_gravity_multiplier: float = 2.2
@export_range(0.1, 1.0) var jump_cut_multiplier: float = 0.45
@export var coyote_time: float = 0.12
@export var jump_buffer_time: float = 0.12
@export var max_step_height: float = 0.22
## Thể lực: nước rút tốn mỗi giây, lăn tốn mỗi lần.
@export var sprint_stamina_per_second: float = 10.0
@export var roll_stamina_cost: float = 25.0
## Lăn né: thời gian, tốc độ (giảm dần), chiều cao capsule khi lăn, và đoạn thời gian (tỉ lệ 0-1) có khung bất tử.
@export var roll_duration: float = 0.55
@export var roll_speed: float = 7.0
@export var roll_height: float = 0.95
@export_range(0.0, 1.0) var roll_invulnerable_start: float = 0.05
@export_range(0.0, 1.0) var roll_invulnerable_end: float = 0.6
## Đại kiếm (không bay được): lướt bứt xa và gắt hơn cú lăn, rồi giữ sprint để chạy bứt.
@export var boost_roll_duration: float = 0.35
@export var boost_roll_speed: float = 16.6  # ~6 m
@export var rush_speed: float = 11.5
@export var rush_acceleration: float = 40.0
@export var rush_stamina_per_second: float = 15.0
## Sau cú lướt còn chừng này giây để bấm sprint mà vào chạy bứt.
@export var rush_window: float = 0.25
@export var acceleration: float = 14.0
@export var deceleration: float = 30.0
@export var air_acceleration: float = 5.0
@export var air_deceleration: float = 4.0
@export var knockback_drag: float = 5.0
@export var knockback_stun_time: float = 0.22
@export var turn_speed: float = 12.0
## Xoay người khi chạy hết tốc (chạy bứt): chậm hơn để có bán kính cua.
@export var run_turn_speed: float = 5.0
## Đáp ứng tốc độ trên sàn (1/s): x khởi hành, y giữ đà, z phanh, w đổi hướng (xem GroundMotion).
@export var ground_response := Vector4(10.0, 8.0, 16.0, 9.0)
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
## Ragdoll: nằm tối thiểu, tối đa bao lâu; toàn bộ xương chậm hơn ngưỡng này (m/s) thì coi là đã yên.
@export var ragdoll_min_time: float = 1.0
@export var ragdoll_max_time: float = 6.0
@export var ragdoll_hit_min_time: float = 0.75
@export var ragdoll_hit_max_time: float = 1.0
@export var ragdoll_settle_speed: float = 0.25
@export var heavy_knockdown_damage: float = 28.0
@export var heavy_knockdown_impulse: float = 9.0
@export var heavy_knockback_lift: float = 3.0
## Bay: vận tốc nhấc lên lúc cất cánh, thời gian pha bật lò xo, thời gian một cú lướt, ngưỡng tính là "bay nhanh".
@export var takeoff_speed: float = 9.0
@export var takeoff_burst_time: float = 0.25
@export var dash_duration: float = 0.25
@export var fast_flight_speed: float = 7.0

enum State { NORMAL, DOWN, GETTING_UP, RAGDOLL, ROLL, FLY }

## Độ cao hông trên chân khi nằm (m): viên nang theo thân đang rơi bằng hông trừ đoạn này.
const LYING_HIP_HEIGHT := 0.2
## Dưới tốc độ ngang này (m/s) thì giữ nguyên hướng mặt khi bay.
const FLIGHT_FACE_MIN_SPEED := 0.5
## Cửa sổ bấm đôi (Space để bay, Ctrl giữa trời để hủy bay).
const DOUBLE_TAP_WINDOW := 0.25
const PLUNGE_FALL_SPEED := 26.0
const PLUNGE_MIN_HEIGHT := 1.35
const JUMP_SLASH_MAX_HORIZ := 14.0
const JUMP_SLASH_MAX_HEIGHT := 9.0
const JUMP_SLASH_MIN_HEIGHT := 1.2
const JUMP_SLASH_DURATION := 0.45
const JUMP_SLASH_STRIKE_AT := 0.32
const JUMP_SLASH_STAMINA := 25.0
const JUMP_SLASH_STANDOFF := 1.5
## Va chạm tường khi bay Phong Thăng (FlightMotion.DASH_SPEED = 18.0 m/s):
## >= 10.5 trượt/nảy + bụi + rung; >= 13.0 bật nảy rõ & phá/mẻ công trình yếu.
const FLIGHT_WALL_IMPACT_MIN := 10.5
const FLIGHT_WALL_BOUNCE_MIN := 13.0
const FLIGHT_WALL_COOLDOWN := 0.25
## Hiệu ứng bắt đầu từ `WallImpactTier.MIN_SPEED` (8.0); khựng cục bộ theo bậc ở `WallImpactTier.TABLE`.
const WALL_HIT_STOP_ANIM_SCALE := 0.05
const FLIGHT_WALL_PROP_MIN_DMG := 18.0
const FLIGHT_WALL_PROP_MAX_DMG := 45.0
const CHAIN_DASH_WINDOW := 0.25
const CHAIN_DASH_STAMINA := 20.0
const CHAIN_DASH_MAX_STEPS := 1
const DOUBLE_DASH_DURATION := 0.34
const SLIDE_BRAKE_DURATION := 0.22
const ROLL_ATTACK_WINDOW := 0.15
const ROLL_BUFFER_TIME := 0.15
const RUN_START_MIN_SPEED := 3.5
const RUN_START_COOLDOWN := 0.55
const HARD_STOP_MIN_SPEED := 4.5
const HARD_STOP_COOLDOWN := 0.45
const PIVOT_MIN_SPEED := 4.5
const PIVOT_MIN_ANGLE_DEG := 135.0
const PIVOT_COOLDOWN := 0.45
const HEAVY_LAND_SPEED := 8.0
const HEAVY_LAND_LOCK := 0.22
const EXHAUSTED_ENTER_RATIO := 0.20
const EXHAUSTED_EXIT_RATIO := 0.30

@onready var _body: Node3D = $Body
@onready var _camera_rig: Node3D = $CameraRig
@onready var _collision: CollisionShape3D = $Collision
@onready var _hurtbox_shape := get_node_or_null("Hurtbox/Shape") as CollisionShape3D
@onready var _ragdoll := get_node_or_null("Ragdoll") as RagdollController
@onready var _health := get_node_or_null("Health") as Health
@onready var _stamina := get_node_or_null("Stamina") as Stamina
@onready var _flight := get_node_or_null("Flight") as FlightController
@onready var _barrier := get_node_or_null("Barrier") as Barrier
@onready var _sword_guard := get_node_or_null("SwordGuard") as SwordGuard
@onready var _lock_on := get_node_or_null("LockOn") as LockOn
@onready var _combat := get_node_or_null("Combat") as Node

var _camera_yaw: float = 0.0
var _camera_pitch: float = FlightMotion.REST_PITCH
var _dash_left: float = 0.0
var _takeoff_left: float = 0.0
var _jump_tap_left: float = 0.0
var _crouch_tap_left: float = 0.0
## Đã lướt và còn giữ Q: sau cú lướt chuyển sang tăng tốc.
var _boost_armed: bool = false
var _flight_speed_level: int = 0
var _flight_wall_cd: float = 0.0
## Khựng cục bộ khi đâm tường: giữ vận tốc 0 rồi trả `_wall_hold_velocity` (không chạm Engine.time_scale).
var _wall_hold_left: float = 0.0
var _wall_hold_velocity: Vector3 = Vector3.ZERO
var _floor_snap: float = 0.0
## Ngã khi đang ở trên không: viên nang phải theo cả độ cao của thân.
var _ragdoll_airborne: bool = false
var _ragdoll_min_override: float = -1.0
var _ragdoll_max_override: float = -1.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _state: State = State.NORMAL
var _state_timer: float = 0.0
var _auto_recover: bool = true
var _crouching: bool = false
var _stand_forced_crouch: bool = false
var _sprinting: bool = false
var _rushing: bool = false
var _rush_window_left: float = 0.0
var _roll_time: float = 0.55
var _roll_base_speed: float = 7.0
var _was_on_floor: bool = true
var _coyote_left: float = 0.0
var _jump_buffer_left: float = 0.0
var _roll_buffer_left: float = 0.0
var _knockback_stun_left: float = 0.0
var _aiming: bool = false
var _locked: bool = false  # đang khóa mục tiêu: nhân vật luôn quay mặt theo camera (camera nhìn về mục tiêu)
var _heavy_weapon: bool = false  # đang cầm đại kiếm
var _gs_charging: bool = false
var _black_asta_boost: bool = false
var _melee_lock_left: float = 0.0
var _melee_step_left: float = 0.0
var _melee_step_speed: float = 0.0
var _melee_drag: float = -1.0
var _roll_direction: Vector3 = Vector3.ZERO
var _roll_flip: float = 1.0  # +1 lăn tới trước, -1 né lùi
var _last_roll_flip: float = 0.0
var _roll_invulnerable: bool = false
var _chain_dash_count: int = 0
var _is_chain_dashing: bool = false
var _slide_brake_left: float = 0.0
var _slide_brake_speed: float = 0.0
var _slide_brake_dir: Vector3 = Vector3.ZERO
var _roll_attack_window_left: float = 0.0
var _was_idle_for_start: bool = true
var _run_start_cd: float = 0.0
var _hard_stop_cd: float = 0.0
var _peak_horiz_speed: float = 0.0
var _pivot_cd: float = 0.0
var _heavy_land_lock_left: float = 0.0
var _exhausted: bool = false
var _body_rest_position: Vector3 = Vector3.ZERO
var _build_scale: Vector3 = Vector3.ONE
var _base_radius: float = 0.35
var _base_hurt_radius: float = 0.4
## Tắt khi bảng túi đồ đang mở (UI báo qua signal): nhân vật đứng yên, không nhận phím điều khiển.
var _input_enabled: bool = true
## Đang thi triển / nạp phép (SpellCaster báo qua signal): đi chậm, quay mặt theo camera, không nhảy.
var _casting: bool = false
var _cast_speed: float = 1.5
## Đang bắn (cast_speed = 0): đứng yên và giữ hướng mặt để tia bắn đúng hướng đã chốt.
var _cast_face_lock: bool = false
var _plunging: bool = false
var _guarding: bool = false
var _jump_slash_left: float = 0.0
var _jump_slash_used: bool = false
var _jump_slash_struck: bool = false
var _jump_slash_vel: Vector3 = Vector3.ZERO
var _jump_slash_target: Node3D = null


func _ready() -> void:
	# Signal up: camera báo hướng nhìn, player không gọi ngược lên camera.
	_camera_rig.yaw_changed.connect(_on_camera_yaw_changed)
	_camera_rig.pitch_changed.connect(_on_camera_pitch_changed)
	var capsule := _collision.shape as CapsuleShape3D
	if capsule:
		_base_radius = capsule.radius
	if _hurtbox_shape and _hurtbox_shape.shape is CapsuleShape3D:
		_base_hurt_radius = (_hurtbox_shape.shape as CapsuleShape3D).radius
	var variant := get_node_or_null("Variant")
	if variant:
		variant.connect(&"build_changed", _on_build_changed)
	_body_rest_position = _body.position
	var ward_rig := get_node_or_null("WardRig") as WardRig
	if ward_rig and _barrier:
		ward_rig.bind(_barrier)
	if _stamina:
		_stamina.changed.connect(_on_stamina_changed)
		_on_stamina_changed(_stamina.current, _stamina.max_stamina)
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


func _move_input() -> Vector2:
	if not _input_enabled:
		return Vector2.ZERO
	return Input.get_vector("move_left", "move_right", "move_forward", "move_back")


func has_move_input() -> bool:
	return _move_input().length_squared() >= 0.01


func is_chain_dashing() -> bool:
	return _state == State.ROLL and _is_chain_dashing


func is_slide_braking() -> bool:
	return _state == State.NORMAL and _slide_brake_left > 0.0


func is_exhausted() -> bool:
	return _exhausted


func is_rolling() -> bool:
	return _state == State.ROLL


func in_roll_attack_window() -> bool:
	if _state == State.ROLL:
		return _state_timer <= ROLL_ATTACK_WINDOW
	return _state == State.NORMAL and _roll_attack_window_left > 0.0


func roll_attack_kind() -> int:
	if not in_roll_attack_window():
		return 0
	var flip := _roll_flip if _state == State.ROLL else _last_roll_flip
	if flip < 0.0:
		return 2
	if flip > 0.0:
		return 1
	return 0


func consume_roll_attack() -> int:
	var kind := roll_attack_kind()
	if kind == 0:
		return 0
	_roll_attack_window_left = 0.0
	_last_roll_flip = 0.0
	_cancel_slide_brake()
	if _state == State.ROLL:
		_exit_roll_state()
	return kind


func _physics_process(delta: float) -> void:
	if _state == State.RAGDOLL:
		_process_ragdoll(delta)
		return

	_knockback_stun_left = maxf(_knockback_stun_left - delta, 0.0)
	_flight_wall_cd = maxf(_flight_wall_cd - delta, 0.0)
	_roll_attack_window_left = maxf(_roll_attack_window_left - delta, 0.0)
	_roll_buffer_left = maxf(_roll_buffer_left - delta, 0.0)
	if (_state == State.NORMAL or _state == State.ROLL) and _action_just_pressed("roll"):
		_roll_buffer_left = ROLL_BUFFER_TIME
	_run_start_cd = maxf(_run_start_cd - delta, 0.0)
	_hard_stop_cd = maxf(_hard_stop_cd - delta, 0.0)
	_pivot_cd = maxf(_pivot_cd - delta, 0.0)
	_heavy_land_lock_left = maxf(_heavy_land_lock_left - delta, 0.0)
	if _wall_hold_left > 0.0:
		if _state == State.FLY:
			_wall_hold_left -= delta
			if _wall_hold_left > 0.0:
				velocity = Vector3.ZERO
				return
			velocity = _wall_hold_velocity
		else:
			_wall_hold_left = 0.0
	if is_on_floor() and velocity.y <= 0.05:
		_coyote_left = coyote_time
		_jump_slash_used = false
	else:
		_coyote_left = maxf(_coyote_left - delta, 0.0)

	if _state == State.NORMAL and not _plunging and _action_just_pressed("jump"):
		if _jump_tap_left > 0.0 and not is_on_floor() and _try_double_space_flight():
			_jump_tap_left = 0.0
			_jump_buffer_left = 0.0
		else:
			_jump_tap_left = DOUBLE_TAP_WINDOW
			_jump_buffer_left = jump_buffer_time
	else:
		_jump_tap_left = maxf(_jump_tap_left - delta, 0.0)
		_jump_buffer_left = maxf(_jump_buffer_left - delta, 0.0)

	if _state != State.FLY and _jump_slash_left <= 0.0 and not is_on_floor():
		var grav_mult := fall_gravity_multiplier if velocity.y < 0.0 else 1.0
		velocity.y -= _gravity * grav_mult * delta
	if _plunging:
		velocity.y = minf(velocity.y, -PLUNGE_FALL_SPEED)
	if _state == State.NORMAL and not _plunging and velocity.y > 0.0 and _input_enabled and Input.is_action_just_released("jump"):
		velocity.y *= jump_cut_multiplier

	match _state:
		State.NORMAL:
			_process_normal(delta)
		State.DOWN, State.GETTING_UP:
			_process_down(delta)
		State.ROLL:
			_process_roll(delta)
		State.FLY:
			_process_fly(delta)

	var pre_pos := global_position
	var pre_vel := velocity
	var pre_on_floor := is_on_floor() or _coyote_left > 0.0
	var fall_speed := -velocity.y
	move_and_slide()
	if _state == State.FLY:
		_handle_flight_wall_collisions(pre_vel)
	if (_state == State.NORMAL or _state == State.ROLL) and pre_on_floor and pre_vel.y <= 0.1:
		_try_step_up(pre_pos, pre_vel, delta)
	_track_landing(fall_speed)
	if _barrier:
		_barrier.set_facing(-_body.global_basis.z)
	if _sword_guard:
		_sword_guard.set_facing(-_body.global_basis.z)


## Ngã sấp. auto_recover = true (bị đánh ngã): tự đứng dậy sau down_duration.
## auto_recover = false: nằm yên cho tới khi được gọi đứng dậy (hiện chưa có phím nào gọi; phím C đã bỏ tạm).
func knock_down(auto_recover: bool = true) -> void:
	if _state != State.NORMAL:
		return
	_plunging = false
	_jump_slash_left = 0.0
	_roll_attack_window_left = 0.0
	_last_roll_flip = 0.0
	_heavy_land_lock_left = 0.0
	_was_idle_for_start = false
	_peak_horiz_speed = 0.0
	_cancel_slide_brake()
	_set_crouching(false)
	_set_aiming(false)
	_set_sprinting(false)
	_state = State.DOWN
	_auto_recover = auto_recover
	_state_timer = down_duration if auto_recover else min_lying_time
	knocked_down.emit()


## Mềm người ra và ngã theo vật lý (chết hoặc trúng đòn cực nặng từ Boss).
func ragdoll(impulse_velocity: Vector3 = Vector3.ZERO, hit_position: Vector3 = Vector3.INF,
		duration_range: Vector2 = Vector2(-1.0, -1.0)) -> void:
	_plunging = false
	_jump_slash_left = 0.0
	_roll_attack_window_left = 0.0
	_last_roll_flip = 0.0
	_heavy_land_lock_left = 0.0
	_was_idle_for_start = false
	_peak_horiz_speed = 0.0
	_cancel_slide_brake()
	var was_flying := _state == State.FLY
	if was_flying and _flight:
		_flight.stop(FlightController.Reason.INTERRUPTED)  # tắt bay trước, rồi mới ngã
	if _state == State.ROLL:
		roll_ended.emit()
		_body.rotation.x = 0.0
		_body.position = _body_rest_position
		if _roll_invulnerable:
			_roll_invulnerable = false
			invulnerable_changed.emit(false)
		_state = State.NORMAL
		_chain_dash_count = 0
		_is_chain_dashing = false
	if (_state != State.NORMAL and _state != State.DOWN) or _ragdoll == null:
		return
	_set_crouching(false)
	_stand_forced_crouch = false
	_set_aiming(false)
	_set_sprinting(false)
	var start_velocity := velocity + impulse_velocity
	if not _ragdoll.start(start_velocity, hit_position, impulse_velocity):
		return
	_state = State.RAGDOLL
	_state_timer = 0.0
	_ragdoll_min_override = duration_range.x
	_ragdoll_max_override = duration_range.y
	_ragdoll_airborne = was_flying or not is_on_floor()
	_collision.disabled = true
	velocity = Vector3.ZERO
	ragdoll_started.emit(start_velocity)


func _process_ragdoll(delta: float) -> void:
	_state_timer += delta
	# Viên nang đi theo hông để camera bám theo thân đang lăn.
	_follow_hips(_ragdoll.get_hips_position())
	var min_time := _ragdoll_min_override if _ragdoll_min_override > 0.0 else ragdoll_min_time
	var max_time := _ragdoll_max_override if _ragdoll_max_override > 0.0 else ragdoll_max_time
	var settled := _state_timer >= min_time and _ragdoll.get_speed() < ragdoll_settle_speed
	if settled or _state_timer >= max_time:
		_end_ragdoll()


func _end_ragdoll() -> void:
	# Lấy tư thế nằm TRƯỚC khi tắt ragdoll.
	var hips := _ragdoll.get_hips_position()
	var face_down := _ragdoll.is_face_down()
	_body.rotation.y = _ragdoll.get_lying_yaw()
	_ragdoll.stop(0.28)
	_ragdoll_min_override = -1.0
	_ragdoll_max_override = -1.0
	_follow_hips(hips)
	_apply_capsule_shape(stand_height)
	var safe_pos := _find_safe_stand_position(global_position)
	if not safe_pos.is_equal_approx(global_position):
		global_position = safe_pos
		reset_physics_interpolation()
	_collision.disabled = false
	_state = State.GETTING_UP
	_state_timer = get_up_duration
	getting_up.emit(face_down)


## Ngã trên sàn thì giữ nguyên y (gốc player ở chân); ngã trên không thì rơi theo hông.
func _follow_hips(hips: Vector3) -> void:
	var y := hips.y - LYING_HIP_HEIGHT if _ragdoll_airborne else global_position.y
	global_position = Vector3(hips.x, y, hips.z)


func _process_normal(delta: float) -> void:
	if _jump_slash_left > 0.0:
		_was_idle_for_start = false
		_peak_horiz_speed = 0.0
		_process_jump_slash(delta)
		return
	if _roll_buffer_left > 0.0:
		if not is_on_floor() and _try_jump_slash():
			_roll_buffer_left = 0.0
			return
		if (is_on_floor() or _coyote_left > 0.0) and _try_roll():
			_roll_buffer_left = 0.0
			return

	if _melee_lock_left > 0.0:
		_was_idle_for_start = false
		_peak_horiz_speed = 0.0
		_process_melee_swing(delta)
		return

	var want_crouch := _action_pressed("crouch") and is_on_floor() and not _guarding
	if not want_crouch and (_crouching or _stand_forced_crouch) and not _can_stand_up():
		want_crouch = true
	else:
		_stand_forced_crouch = false
	_set_crouching(want_crouch)
	_set_aiming(_action_pressed("aim") and not _crouching and not _heavy_weapon)

	if _jump_buffer_left > 0.0 and _coyote_left > 0.0 and not _crouching and not _casting and not _guarding and not _gs_charging and _can_stand_up():
		_cancel_slide_brake()
		_roll_attack_window_left = 0.0
		_last_roll_flip = 0.0
		_heavy_land_lock_left = 0.0
		_was_idle_for_start = false
		_peak_horiz_speed = 0.0
		velocity.y = jump_velocity
		_jump_buffer_left = 0.0
		_coyote_left = 0.0

	var input := _move_input()
	var has_input := input.length_squared() >= 0.01
	if has_input or _crouching or _guarding or _gs_charging or _casting or not is_on_floor() or not _heavy_weapon or _knockback_stun_left > 0.0:
		_cancel_slide_brake()
	var direction := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, _camera_yaw)
	var speed := walk_speed
	if _heavy_land_lock_left > 0.0 or _gs_charging:
		speed = 0.0
	elif _guarding:
		speed = SwordGuard.GUARD_MOVE_SPEED
	elif _crouching:
		speed = crouch_speed
	elif _casting:
		speed = _cast_speed
	elif _aiming:
		speed = aim_speed
	elif _action_pressed("sprint") and (_stamina == null or _stamina.current > 0.0):
		speed = sprint_speed
		if _stamina and direction.length_squared() > 0.0001:
			_stamina.drain((rush_stamina_per_second if _rushing else sprint_stamina_per_second) * delta)
	var moving_fast := speed == sprint_speed and direction.length_squared() > 0.0001
	_update_rush(moving_fast, delta)
	if _rushing:
		speed = rush_speed
	if _black_asta_boost and _heavy_weapon and speed > 0.0:
		speed *= GreatswordSkills.BLACK_ASTA_SPEED_MULT
	_set_sprinting(moving_fast)
	if _slide_brake_left > 0.0:
		_was_idle_for_start = false
		_peak_horiz_speed = 0.0
		_process_slide_brake(delta)
		return
	_update_locomotion_cues(direction, speed, has_input)
	var target := Vector3.ZERO if _heavy_land_lock_left > 0.0 else direction * speed

	var horiz := Vector2(velocity.x, velocity.z)
	var target_horiz := Vector2(target.x, target.z)
	var strafing := _aiming or _casting or _guarding or _gs_charging or (_locked and not (_heavy_weapon and direction.length_squared() > 0.0001))
	if _knockback_stun_left > 0.0:
		horiz = horiz.move_toward(target_horiz, knockback_drag * delta)
	elif not is_on_floor():
		var air_rate := air_acceleration if target_horiz.length_squared() > 0.0001 else air_deceleration
		horiz = horiz.move_toward(target_horiz, air_rate * delta)
	else:
		var fwd := Vector2.ZERO if strafing else Vector2(-_body.global_basis.z.x, -_body.global_basis.z.z)
		horiz = GroundMotion.ground_velocity(horiz, target_horiz, fwd, walk_speed, rush_speed, ground_response, delta)
	velocity.x = horiz.x
	velocity.z = horiz.y

	if _cast_face_lock:
		pass  # đang bắn phép: giữ nguyên hướng mặt
	elif strafing:
		# Ngắm / khóa mục tiêu / nạp phép: luôn quay mặt theo camera, nên có thể đi ngang/lùi (strafe).
		_body.rotation.y = lerp_angle(_body.rotation.y, _camera_yaw, 1.0 - exp(-aim_turn_speed * delta))
	elif _heavy_land_lock_left <= 0.0 and direction.length_squared() > 0.0001:
		var target_angle := atan2(-direction.x, -direction.z)
		_body.rotation.y = lerp_angle(_body.rotation.y, target_angle, 1.0 - exp(-lerpf(turn_speed, run_turn_speed,
				GroundMotion.run_factor(horiz.length(), walk_speed, rush_speed)) * delta))


func _process_down(delta: float) -> void:
	var horiz := Vector2(velocity.x, velocity.z).move_toward(Vector2.ZERO, deceleration * delta)
	velocity.x = horiz.x
	velocity.z = horiz.y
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


func is_plunging() -> bool:
	return _plunging


func set_guarding(active: bool) -> void:
	_guarding = active
	if active:
		_roll_attack_window_left = 0.0
		_last_roll_flip = 0.0
		_heavy_land_lock_left = 0.0
		_cancel_slide_brake()
		_set_crouching(false)
		_set_sprinting(false)


func set_gs_charging(active: bool) -> void:
	_gs_charging = active
	if active:
		_roll_attack_window_left = 0.0
		_last_roll_flip = 0.0
		_cancel_slide_brake()
		_set_crouching(false)
		_set_sprinting(false)


func set_black_asta_boost(active: bool) -> void:
	_black_asta_boost = active


func is_gs_charging() -> bool:
	return _gs_charging


func is_guarding() -> bool:
	return _guarding


func is_jump_slashing() -> bool:
	return _jump_slash_left > 0.0


func _try_jump_slash() -> bool:
	if not _heavy_weapon or _jump_slash_used or _plunging or _guarding:
		return false
	if _lock_on == null or not is_instance_valid(_lock_on.target):
		return false
	var target_node := _lock_on.target
	var raw_dy := target_node.global_position.y - global_position.y
	if raw_dy < JUMP_SLASH_MIN_HEIGHT:
		return false
	var target_pos := CameraRig.lock_point_of(target_node)
	var flat_delta := Vector3(target_pos.x - global_position.x, 0.0, target_pos.z - global_position.z)
	var dy := target_pos.y - global_position.y
	if flat_delta.length() > JUMP_SLASH_MAX_HORIZ or dy > JUMP_SLASH_MAX_HEIGHT:
		return false
	if _stamina and not _stamina.try_use(JUMP_SLASH_STAMINA):
		return false
	var flat_dir := flat_delta.normalized() if flat_delta.length_squared() > 0.001 else -_body.global_basis.z
	var dest := target_pos - flat_dir * JUMP_SLASH_STANDOFF
	dest.y = maxf(target_pos.y - 0.6, global_position.y + 0.5)
	_jump_slash_vel = (dest - global_position) / JUMP_SLASH_DURATION
	_jump_slash_left = JUMP_SLASH_DURATION
	_jump_slash_used = true
	_jump_slash_struck = false
	_jump_slash_target = target_node
	_jump_tap_left = 0.0
	_jump_buffer_left = 0.0
	_coyote_left = 0.0
	_set_crouching(false)
	_set_sprinting(false)
	if _body:
		_body.rotation.y = atan2(-flat_dir.x, -flat_dir.z)
	velocity = _jump_slash_vel
	jump_slash_started.emit(target_node)
	return true


func _process_jump_slash(delta: float) -> void:
	_jump_slash_left -= delta
	if is_instance_valid(_jump_slash_target):
		var target_pos := CameraRig.lock_point_of(_jump_slash_target)
		var flat_delta := Vector3(target_pos.x - global_position.x, 0.0, target_pos.z - global_position.z)
		var flat_dir := flat_delta.normalized() if flat_delta.length_squared() > 0.001 else (
			-_body.global_basis.z if _body else Vector3.FORWARD)
		var dest := target_pos - flat_dir * JUMP_SLASH_STANDOFF
		dest.y = maxf(target_pos.y - 0.6, global_position.y + 0.5)
		var to_dest := dest - global_position
		var speed := _jump_slash_vel.length()
		if to_dest.length_squared() > 0.001 and speed > 0.001:
			_jump_slash_vel = to_dest.normalized() * speed
		if _body and flat_delta.length_squared() > 0.001:
			_body.rotation.y = atan2(-flat_dir.x, -flat_dir.z)
	velocity = _jump_slash_vel
	var elapsed := JUMP_SLASH_DURATION - _jump_slash_left
	if not _jump_slash_struck and elapsed >= JUMP_SLASH_STRIKE_AT:
		_jump_slash_struck = true
		if _combat and _combat.has_method(&"trigger_jump_slash"):
			_combat.call(&"trigger_jump_slash", _jump_slash_target)
	if _jump_slash_left <= 0.0:
		_jump_slash_left = 0.0
		velocity.x *= 0.25
		velocity.z *= 0.25
		velocity.y = 0.0


func can_air_plunge() -> bool:
	if _state == State.RAGDOLL or _state == State.DOWN or _state == State.GETTING_UP or _state == State.ROLL or _plunging or _jump_slash_left > 0.0:
		return false
	if _state == State.FLY:
		return true
	if is_on_floor():
		return false
	var world := get_world_3d()
	if world == null:
		return velocity.y < -1.0
	var q := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 0.25,
		global_position + Vector3.DOWN * PLUNGE_MIN_HEIGHT,
		1 | 16,
		[get_rid()]
	)
	return world.direct_space_state.intersect_ray(q).is_empty()


func start_air_plunge() -> bool:
	if not can_air_plunge():
		return false
	if _state == State.FLY:
		if _flight:
			_flight.stop(FlightController.Reason.INTERRUPTED)
		else:
			end_flight()
	_plunging = true
	_jump_tap_left = 0.0
	_jump_buffer_left = 0.0
	_coyote_left = 0.0
	_crouch_tap_left = 0.0
	_set_crouching(false)
	_set_aiming(false)
	_set_sprinting(false)
	velocity.x *= 0.25
	velocity.z *= 0.25
	velocity.y = -PLUNGE_FALL_SPEED
	if _body:
		_body.rotation.y = _camera_yaw
	plunge_started.emit()
	return true


func _track_landing(fall_speed: float) -> void:
	var on_floor := is_on_floor()
	var was_plunging := _plunging
	if on_floor and _plunging:
		_plunging = false
		plunge_landed.emit(global_position, maxf(fall_speed, PLUNGE_FALL_SPEED))
	if on_floor and not _was_on_floor:
		if not was_plunging and _state == State.NORMAL and fall_speed >= HEAVY_LAND_SPEED:
			velocity.x *= 0.25
			velocity.z *= 0.25
			_heavy_land_lock_left = HEAVY_LAND_LOCK
			_cancel_slide_brake()
			_peak_horiz_speed = 0.0
			heavy_landed.emit(global_position, fall_speed)
		if fall_speed >= landing_min_speed:
			landed.emit(fall_speed)
	_was_on_floor = on_floor


func _update_locomotion_cues(direction: Vector3, speed: float, has_input: bool) -> void:
	var on_floor := is_on_floor()
	var cur_vel := Vector3(velocity.x, 0.0, velocity.z)
	var cur_speed := cur_vel.length()
	var neutral := on_floor and not _crouching and not _guarding and not _gs_charging \
		and not _casting and not _aiming and _melee_lock_left <= 0.0 \
		and _heavy_land_lock_left <= 0.0 and _knockback_stun_left <= 0.0

	if on_floor and cur_speed < 0.6 and not has_input:
		_was_idle_for_start = true
	if _was_idle_for_start and neutral and not _rushing and has_input \
			and speed >= walk_speed and speed >= RUN_START_MIN_SPEED and _run_start_cd <= 0.0:
		_was_idle_for_start = false
		_run_start_cd = RUN_START_COOLDOWN
		run_started.emit(direction.normalized())
	elif not on_floor or cur_speed >= 0.6:
		_was_idle_for_start = false

	if neutral and has_input and (_heavy_weapon or not _locked) and _pivot_cd <= 0.0 \
			and cur_speed >= PIVOT_MIN_SPEED and direction.length_squared() > 0.0001:
		var cur_dir := cur_vel / cur_speed
		var new_dir := direction.normalized()
		if rad_to_deg(cur_dir.angle_to(new_dir)) >= PIVOT_MIN_ANGLE_DEG:
			_pivot_cd = PIVOT_COOLDOWN
			_peak_horiz_speed = 0.0
			pivoted_180.emit(new_dir)

	if not on_floor:
		_peak_horiz_speed = 0.0
	elif has_input:
		_peak_horiz_speed = maxf(_peak_horiz_speed, cur_speed)
	else:
		if neutral and not is_slide_braking() and _hard_stop_cd <= 0.0 \
				and cur_speed >= HARD_STOP_MIN_SPEED and _peak_horiz_speed >= HARD_STOP_MIN_SPEED:
			_hard_stop_cd = HARD_STOP_COOLDOWN
			_peak_horiz_speed = 0.0
			hard_stopped.emit(global_position, cur_vel / cur_speed, cur_speed)
		elif cur_speed < 0.6:
			_peak_horiz_speed = 0.0


func _on_stamina_changed(current: float, maximum: float) -> void:
	if maximum <= 0.0:
		return
	var ratio := current / maximum
	var next := _exhausted
	if not _exhausted and ratio < EXHAUSTED_ENTER_RATIO:
		next = true
	elif _exhausted and ratio >= EXHAUSTED_EXIT_RATIO:
		next = false
	if next != _exhausted:
		_exhausted = next
		exhausted_changed.emit(_exhausted)


func is_heavy_weapon() -> bool:
	return _heavy_weapon


func is_rushing() -> bool:
	return _rushing


func _update_rush(moving_fast: bool, delta: float) -> void:
	var can_start := _heavy_weapon and _rush_window_left > 0.0 and is_on_floor()
	_rush_window_left = maxf(_rush_window_left - delta, 0.0)
	if not moving_fast:
		if _rushing and Vector2(velocity.x, velocity.z).length() > sprint_speed:
			rush_braked.emit()
			if _heavy_weapon and is_on_floor() and not has_move_input() and _melee_lock_left <= 0.0 and not _crouching:
				var cur_speed := Vector2(velocity.x, velocity.z).length()
				_start_slide_brake(cur_speed, Vector3(velocity.x, 0.0, velocity.z))
		_set_rushing(false)
	elif can_start:
		_set_rushing(true)


func _set_rushing(value: bool) -> void:
	if value:
		_roll_attack_window_left = 0.0
		_last_roll_flip = 0.0
		_cancel_slide_brake()
	if value == _rushing:
		return
	_rushing = value
	rush_changed.emit(_rushing)


func _set_sprinting(value: bool) -> void:
	if not value:
		_set_rushing(false)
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
	var target_h := roll_height if _state == State.ROLL else (crouch_height if _crouching else stand_height)
	_apply_capsule_shape(target_h)


func _apply_capsule_shape(base_height: float) -> void:
	# Khung va chạm và camera co giãn theo thân hình (cao/thấp/vạm vỡ) và trạng thái ngồi/lăn.
	var height := base_height * _build_scale.y
	var radial := (_build_scale.x + _build_scale.z) * 0.5
	var capsule := _collision.shape as CapsuleShape3D
	if capsule:
		capsule.radius = _base_radius * radial
		capsule.height = maxf(height, capsule.radius * 2.0)
	_collision.position.y = capsule.height * 0.5 if capsule else height * 0.5
	if _hurtbox_shape and _hurtbox_shape.shape is CapsuleShape3D:
		var hcap := _hurtbox_shape.shape as CapsuleShape3D
		hcap.radius = _base_hurt_radius * radial
		hcap.height = maxf(height, hcap.radius * 2.0)
		_hurtbox_shape.position.y = hcap.height * 0.5
	# Call down: đổi độ cao điểm bám của camera.
	var camera_height := crouch_camera_height if (_crouching or _state == State.ROLL) else standing_camera_height
	_camera_rig.set_follow_height(camera_height * _build_scale.y)


## Nối với `equipment_changed` của Inventory. Cầm đại kiếm thì không ngắm, và khi đang chạy luôn quay theo hướng
## chạy kể cả lúc khóa mục tiêu (bộ dáng chỉ có chạy tới).
func on_equipment_changed(slot: StringName, item: ItemData) -> void:
	if slot == &"hand_right":
		var was_heavy := _heavy_weapon
		_heavy_weapon = item != null and item.two_handed_heavy
		if item == null or was_heavy != _heavy_weapon:
			_roll_attack_window_left = 0.0
			_last_roll_flip = 0.0
		if not _heavy_weapon:
			_rush_window_left = 0.0
			_jump_slash_left = 0.0
			_cancel_slide_brake()
			_set_rushing(false)
		elif _state == State.FLY and _flight:
			_flight.stop(FlightController.Reason.INTERRUPTED)


## Đại kiếm chỉ vung được khi đang đứng trên mặt đất ở trạng thái thường.
func can_melee() -> bool:
	return _state == State.NORMAL and (is_on_floor() or _coyote_left > 0.0) and not _plunging


## Khóa chân trong lúc vung (không đi, nhảy, ngồi, xoay), bước tới theo hướng mặt `step_time` giây. Vẫn lăn được.
## Nếu `drag >= 0.0` thì trượt giảm dần từ `step_speed` (dùng cho Chém đà).
func begin_melee_swing(lock_time: float, step_time: float, step_speed: float, drag: float = -1.0) -> void:
	_cancel_slide_brake()
	_melee_lock_left = lock_time
	_melee_step_left = step_time
	_melee_step_speed = step_speed
	_melee_drag = drag
	if drag >= 0.0 and _body:
		var fwd := -_body.global_basis.z
		fwd.y = 0.0
		if fwd.length_squared() > 0.001:
			fwd = fwd.normalized()
			velocity.x = fwd.x * step_speed
			velocity.z = fwd.z * step_speed
	_set_crouching(false)
	_set_sprinting(false)


func cancel_melee_swing() -> void:
	_melee_lock_left = 0.0
	_melee_drag = -1.0


func _process_melee_swing(delta: float) -> void:
	_melee_lock_left -= delta
	_melee_step_left -= delta
	if _melee_drag >= 0.0:
		var rate := knockback_drag if _knockback_stun_left > 0.0 else _melee_drag
		var horiz := Vector2(velocity.x, velocity.z).move_toward(Vector2.ZERO, rate * delta)
		velocity.x = horiz.x
		velocity.z = horiz.y
		return
	var forward := -_body.global_basis.z
	var target := Vector2(forward.x, forward.z).normalized() * (_melee_step_speed if _melee_step_left > 0.0 else 0.0)
	var rate := knockback_drag if _knockback_stun_left > 0.0 else deceleration
	var horiz := Vector2(velocity.x, velocity.z).move_toward(target, rate * delta)
	velocity.x = horiz.x
	velocity.z = horiz.y


## Nối với signal `target_changed` của LockOn.
func set_lock_target(target: Node3D) -> void:
	_locked = target != null


## Lăn né: theo hướng đang bấm, không bấm thì bước lùi ra sau. Thu gọn capsule và dùng clip `roll`.
func _try_roll() -> bool:
	var input := _move_input()
	var backward := input.length_squared() < 0.01
	var direction := _body.global_basis.z if backward \
		else Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, _camera_yaw)
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return false
	if _stamina and not _stamina.try_use(roll_stamina_cost):
		return false
	_cancel_slide_brake()
	_roll_attack_window_left = 0.0
	_heavy_land_lock_left = 0.0
	_was_idle_for_start = false
	_peak_horiz_speed = 0.0
	_chain_dash_count = 0
	_is_chain_dashing = false
	_set_crouching(false)
	_stand_forced_crouch = false
	_set_aiming(false)
	_set_sprinting(false)
	_roll_direction = direction.normalized()
	_roll_flip = -1.0 if backward else 1.0
	_last_roll_flip = _roll_flip
	if not backward:
		_body.rotation.y = atan2(-_roll_direction.x, -_roll_direction.z)
	_state = State.ROLL
	_roll_time = boost_roll_duration if _heavy_weapon else roll_duration
	_roll_base_speed = boost_roll_speed if _heavy_weapon else roll_speed
	_state_timer = _roll_time
	_apply_capsule_shape(roll_height)
	rolled.emit()
	return true


func _try_chain_dash() -> bool:
	if _roll_buffer_left <= 0.0 or _state_timer > CHAIN_DASH_WINDOW:
		return false
	if _chain_dash_count >= CHAIN_DASH_MAX_STEPS or _plunging:
		return false
	if _stamina and not _stamina.try_use(CHAIN_DASH_STAMINA):
		return false
	_roll_buffer_left = 0.0
	_chain_dash_count += 1
	_is_chain_dashing = true
	_roll_time = DOUBLE_DASH_DURATION
	_roll_base_speed = boost_roll_speed * 1.05 if _heavy_weapon else roll_speed * 1.1
	_state_timer = _roll_time
	_roll_attack_window_left = 0.0
	_cancel_slide_brake()
	if _roll_invulnerable:
		_roll_invulnerable = false
		invulnerable_changed.emit(false)
	var input := _move_input()
	if input.length_squared() >= 0.01:
		var dir := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, _camera_yaw)
		dir.y = 0.0
		if dir.length_squared() >= 0.0001:
			_roll_direction = dir.normalized()
			_roll_flip = 1.0
			_body.rotation.y = atan2(-_roll_direction.x, -_roll_direction.z)
	elif _roll_flip > 0.0:
		_body.rotation.y = atan2(-_roll_direction.x, -_roll_direction.z)
	_last_roll_flip = _roll_flip
	chain_dashed.emit(_roll_direction, _chain_dash_count)
	return true


func _process_roll(delta: float) -> void:
	_state_timer = maxf(_state_timer - delta, 0.0)
	_try_chain_dash()
	var t := 1.0 - _state_timer / _roll_time
	# Bứt nhanh lúc đầu rồi chậm dần (quãng đường tổng gần như cũ).
	var speed := _roll_base_speed * (1.7 * pow(1.0 - t, 1.5) + 0.35)
	velocity.x = _roll_direction.x * speed
	velocity.z = _roll_direction.z * speed
	# khung né tính bằng giây theo cú lăn thường, nên lướt bứt ngắn hơn vẫn né được lâu như cũ
	var age := (_roll_time - _state_timer) / roll_duration
	var invulnerable := age >= roll_invulnerable_start and age <= roll_invulnerable_end
	if invulnerable != _roll_invulnerable:
		_roll_invulnerable = invulnerable
		invulnerable_changed.emit(invulnerable)
	if _state_timer <= 0.0:
		_end_roll()


func _exit_roll_state() -> void:
	roll_ended.emit()
	_body.rotation.x = 0.0
	_body.position = _body_rest_position
	if _roll_invulnerable:
		_roll_invulnerable = false
		invulnerable_changed.emit(false)
	_state = State.NORMAL
	_chain_dash_count = 0
	_is_chain_dashing = false
	if not _can_stand_up():
		_stand_forced_crouch = true
		_set_crouching(true)
	else:
		_stand_forced_crouch = false
		_apply_capsule_shape(stand_height)


func _end_roll() -> void:
	_exit_roll_state()
	_rush_window_left = rush_window if _heavy_weapon else 0.0
	_roll_attack_window_left = ROLL_ATTACK_WINDOW
	if _heavy_weapon and _roll_flip > 0.0 and not _action_pressed("sprint") and not _rushing \
			and not has_move_input() and is_on_floor() and not _crouching:
		var cur_speed := Vector2(velocity.x, velocity.z).length()
		_start_slide_brake(cur_speed, _roll_direction)


func _start_slide_brake(cur_speed: float, dir: Vector3) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001 and _body:
		flat = -_body.global_basis.z
		flat.y = 0.0
	if flat.length_squared() < 0.0001:
		return
	_slide_brake_dir = flat.normalized()
	_slide_brake_speed = clampf(cur_speed, 4.5, 8.5)
	_slide_brake_left = SLIDE_BRAKE_DURATION
	velocity.x = _slide_brake_dir.x * _slide_brake_speed
	velocity.z = _slide_brake_dir.z * _slide_brake_speed
	slide_braked.emit(global_position, _slide_brake_dir)


func _process_slide_brake(delta: float) -> void:
	_slide_brake_left = maxf(_slide_brake_left - delta, 0.0)
	var ratio := _slide_brake_left / SLIDE_BRAKE_DURATION
	var speed := _slide_brake_speed * ratio
	velocity.x = _slide_brake_dir.x * speed
	velocity.z = _slide_brake_dir.z * speed


func _cancel_slide_brake() -> void:
	_slide_brake_left = 0.0


# ------------------------------------------------------------ bay
func is_flying() -> bool:
	return _state == State.FLY


func _try_double_space_flight() -> bool:
	if _flight == null or _heavy_weapon or _crouching or _casting or not _can_stand_up():
		return false
	return _flight.try_takeoff()


## Nối với `started` của FlightController.
func begin_flight(_duration: float = 0.0) -> void:
	if _state != State.NORMAL or _heavy_weapon:
		_flight.stop(FlightController.Reason.INTERRUPTED)
		return
	_roll_attack_window_left = 0.0
	_last_roll_flip = 0.0
	_heavy_land_lock_left = 0.0
	_was_idle_for_start = false
	_peak_horiz_speed = 0.0
	_chain_dash_count = 0
	_is_chain_dashing = false
	_cancel_slide_brake()
	_set_crouching(false)
	_set_sprinting(false)
	_state = State.FLY
	_dash_left = 0.0
	_takeoff_left = takeoff_burst_time
	_crouch_tap_left = 0.0
	_boost_armed = false
	_floor_snap = floor_snap_length
	floor_snap_length = 0.0
	velocity.y = takeoff_speed
	_camera_rig.set_flying(true)
	flight_changed.emit(true)


## Nối với `ended` của FlightController. Trọng lực tự kéo xuống từ khung sau.
func end_flight(_reason: int = 0) -> void:
	if _state != State.FLY:
		return
	_state = State.NORMAL
	_takeoff_left = 0.0
	_crouch_tap_left = 0.0
	floor_snap_length = _floor_snap
	_set_flight_speed_level(0)
	_camera_rig.set_flying(false)
	flight_changed.emit(false)


func _process_fly(delta: float) -> void:
	if _action_pressed("crouch") and is_on_floor():
		_flight.stop(FlightController.Reason.LANDED)
		return
	if _action_just_pressed("crouch"):
		if _crouch_tap_left > 0.0:
			_crouch_tap_left = 0.0
			_flight.stop(FlightController.Reason.TOGGLED)
			return
		_crouch_tap_left = DOUBLE_TAP_WINDOW
	else:
		_crouch_tap_left = maxf(_crouch_tap_left - delta, 0.0)
	_set_aiming(_action_pressed("aim"))
	var input := Vector2.ZERO
	if _input_enabled:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var vertical := float(_action_pressed("jump")) - float(_action_pressed("crouch"))
	_move_in_flight(input, vertical, delta)
	_face_in_flight(delta)


## Q: bấm thì lướt, giữ tiếp sau cú lướt thì tăng tốc.
func _move_in_flight(input: Vector2, vertical: float, delta: float) -> void:
	if _action_just_pressed("roll") and _flight.try_dash():
		velocity = FlightMotion.dash_velocity(input, vertical, _camera_yaw, _camera_pitch)
		_dash_left = dash_duration
		_takeoff_left = 0.0
		_boost_armed = true
	_boost_armed = _boost_armed and _action_pressed("roll")
	var dashing := _dash_left > 0.0
	var boosting := _boost_armed and not dashing and not _casting
	_flight.set_boost_held(boosting)
	if dashing:
		# Giữ nguyên vận tốc lướt (đòn trúng vẫn đẩy được), chỉ chặn trần.
		_dash_left -= delta
		velocity = FlightMotion.limit_ceiling(velocity, global_position.y, delta)
	elif _takeoff_left > 0.0:
		# Pha bật lò xo ngắn khi cất cánh: giữ xung lực vọt lên rồi mới phanh êm về lơ lửng.
		_takeoff_left = maxf(_takeoff_left - delta, 0.0)
		var horiz := FlightMotion.step(Vector3(velocity.x, 0.0, velocity.z), input, 0.0,
			_camera_yaw, _camera_pitch, boosting, global_position.y, delta)
		var t := _takeoff_left / maxf(takeoff_burst_time, 0.01)
		var burst_y := takeoff_speed * (0.55 + 0.45 * t)
		velocity = FlightMotion.limit_ceiling(Vector3(horiz.x, maxf(velocity.y, burst_y), horiz.z),
			global_position.y, delta)
	elif _casting:
		velocity = FlightMotion.casting_step(velocity, input, vertical, _camera_yaw, _camera_pitch,
			_cast_speed, global_position.y, delta)
	else:
		velocity = FlightMotion.step(velocity, input, vertical, _camera_yaw, _camera_pitch,
			boosting, global_position.y, delta)
	var fast := boosting or Vector2(velocity.x, velocity.z).length() >= fast_flight_speed
	_set_flight_speed_level(2 if dashing else (3 if boosting else int(fast)))


func _face_in_flight(delta: float) -> void:
	if _cast_face_lock:
		return
	if _aiming or _locked or _casting:
		_body.rotation.y = lerp_angle(_body.rotation.y, _camera_yaw, 1.0 - exp(-aim_turn_speed * delta))
	elif Vector2(velocity.x, velocity.z).length() > FLIGHT_FACE_MIN_SPEED:
		var target_angle := atan2(-velocity.x, -velocity.z)
		_body.rotation.y = lerp_angle(_body.rotation.y, target_angle, 1.0 - exp(-turn_speed * delta))


func _set_flight_speed_level(level: int) -> void:
	if level == _flight_speed_level:
		return
	_flight_speed_level = level
	flight_speed_changed.emit(level)


func _handle_flight_wall_collisions(pre_vel: Vector3) -> void:
	if _flight_wall_cd > 0.0:
		return
	var best_speed := 0.0
	var best_col: KinematicCollision3D = null
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var n := col.get_normal()
		if absf(n.y) >= 0.72:
			continue
		var speed_into := -pre_vel.dot(n)
		if speed_into > best_speed:
			best_speed = speed_into
			best_col = col
	if best_col == null or best_speed < WallImpactTier.MIN_SPEED:
		return
	_flight_wall_cd = FLIGHT_WALL_COOLDOWN
	var normal := best_col.get_normal().normalized()
	var hit_pos := best_col.get_position()
	var tangent := pre_vel.slide(normal)
	# Dưới FLIGHT_WALL_IMPACT_MIN chỉ có hiệu ứng (bậc LIGHT), vật lý trượt gốc của move_and_slide giữ nguyên.
	if best_speed >= FLIGHT_WALL_BOUNCE_MIN:
		_dash_left = 0.0
		velocity = tangent * 0.72 + normal * clampf(best_speed * 0.42, 4.5, 8.2)
	elif best_speed >= FLIGHT_WALL_IMPACT_MIN:
		velocity = tangent * 0.92 + normal * 1.8
	var collider := best_col.get_collider()
	if best_speed >= FLIGHT_WALL_IMPACT_MIN and collider is DestructibleProp \
			and (collider as DestructibleProp).is_intact():
		var dmg := clampf(FLIGHT_WALL_PROP_MIN_DMG + (best_speed - FLIGHT_WALL_IMPACT_MIN) * 3.6,
			FLIGHT_WALL_PROP_MIN_DMG, FLIGHT_WALL_PROP_MAX_DMG)
		(collider as DestructibleProp).apply_impact(dmg, hit_pos, best_speed * 0.85, Color(0.75, 0.88, 1.0))
	flight_wall_impacted.emit(hit_pos, normal, best_speed)
	var hit_stop := float(WallImpactTier.for_speed(best_speed).get("hit_stop", 0.0))
	if hit_stop > 0.0:
		_wall_hold_velocity = velocity
		_wall_hold_left = hit_stop
		velocity = Vector3.ZERO
		var animator := get_node_or_null("Animator")
		if animator and animator.has_method(&"apply_hit_stop"):
			animator.call(&"apply_hit_stop", hit_stop, WALL_HIT_STOP_ANIM_SCALE)


## Nối với signal `hit_received` của Hurtbox: đẩy lùi 3D có quán tính, đòn cực nặng từ Boss
## đánh ngã sang RAGDOLL ngắn (~0.8-1.0 s) rồi tự đứng dậy; trừ đòn kết giới đã chặn.
func apply_hit(damage: float, impulse: Vector3, source: Node) -> void:
	if _barrier and _barrier.knockback_blocked():
		return  # kết giới đã chặn đòn này: không bị đẩy lùi
	var sword_blocked := _sword_guard != null and _sword_guard.knockback_blocked()
	if sword_blocked and _sword_guard.was_parried():
		return  # parry kiếm: không bị đẩy lùi
	if _state == State.RAGDOLL:
		return
	var kb := impulse * (0.35 if sword_blocked else 1.0)
	var is_heavy := (not sword_blocked) and (damage >= heavy_knockdown_damage or kb.length() >= heavy_knockdown_impulse)
	if is_heavy and kb.y <= 0.05:
		kb.y = heavy_knockback_lift
	if is_heavy and (_health == null or not _health.is_dead):
		var hit_pos := (source as Node3D).global_position + Vector3.UP * 1.1 if source is Node3D else Vector3.INF
		ragdoll(kb, hit_pos, Vector2(ragdoll_hit_min_time, ragdoll_hit_max_time))
		return
	if _state != State.NORMAL and _state != State.FLY and _state != State.ROLL:
		return
	velocity += kb
	_knockback_stun_left = knockback_stun_time


func reset_to_spawn(spawn_transform: Transform3D) -> void:
	if _state == State.FLY and _flight:
		_flight.stop(FlightController.Reason.INTERRUPTED)
	if _state == State.RAGDOLL and _ragdoll:
		_ragdoll.stop(0.0)
	_ragdoll_min_override = -1.0
	_ragdoll_max_override = -1.0
	_wall_hold_left = 0.0
	_state = State.NORMAL
	_state_timer = 0.0
	_coyote_left = 0.0
	_jump_buffer_left = 0.0
	_jump_tap_left = 0.0
	_crouch_tap_left = 0.0
	_takeoff_left = 0.0
	_knockback_stun_left = 0.0
	_plunging = false
	_jump_slash_left = 0.0
	_jump_slash_used = false
	_guarding = false
	_chain_dash_count = 0
	_is_chain_dashing = false
	_roll_attack_window_left = 0.0
	_last_roll_flip = 0.0
	_heavy_land_lock_left = 0.0
	_was_idle_for_start = true
	_run_start_cd = 0.0
	_hard_stop_cd = 0.0
	_peak_horiz_speed = 0.0
	_pivot_cd = 0.0
	_cancel_slide_brake()
	if _stamina:
		_on_stamina_changed(_stamina.current, _stamina.max_stamina)
	_collision.disabled = false
	_body.rotation.x = 0.0
	_body.position = _body_rest_position
	_stand_forced_crouch = false
	_set_crouching(false)
	_apply_capsule_shape(stand_height)
	_set_aiming(false)
	_set_sprinting(false)
	if _roll_invulnerable:
		_roll_invulnerable = false
		invulnerable_changed.emit(false)
	global_transform = spawn_transform
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	if not is_in_group(&"player"):
		add_to_group(&"player")
	recovered.emit()


func _on_camera_yaw_changed(yaw: float) -> void:
	_camera_yaw = yaw


func _on_camera_pitch_changed(pitch: float) -> void:
	_camera_pitch = pitch


func _on_build_changed(model_scale: Vector3) -> void:
	_build_scale = model_scale
	if _ragdoll:
		_ragdoll.set_body_scale(model_scale)
	_apply_crouch_shape()


## Kiểm tra khoảng hở trên đầu trước khi đứng dậy từ tư thế ngồi/lăn.
func _can_stand_up() -> bool:
	var world := get_world_3d()
	if world == null:
		return true
	var low_h := minf(crouch_height, roll_height) * _build_scale.y
	var full_h := stand_height * _build_scale.y
	var check_h := maxf(full_h - low_h, 0.25)
	var shape := CylinderShape3D.new()
	shape.radius = _base_radius * (_build_scale.x + _build_scale.z) * 0.5 * 0.92
	shape.height = check_h
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * (low_h + check_h * 0.5))
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	return world.direct_space_state.intersect_shape(query, 1).is_empty()


## Dò vị trí đứng không xuyên tường/cột khi kết thúc ragdoll.
func _find_safe_stand_position(origin: Vector3) -> Vector3:
	var world := get_world_3d()
	if world == null:
		return origin
	var space := world.direct_space_state
	var base := origin
	var floor_query := PhysicsRayQueryParameters3D.create(
		origin + Vector3.UP * 0.6, origin + Vector3.DOWN * 1.5, collision_mask, [get_rid()])
	var floor_hit := space.intersect_ray(floor_query)
	if not floor_hit.is_empty():
		base.y = (floor_hit["position"] as Vector3).y

	var stand_r := _base_radius * (_build_scale.x + _build_scale.z) * 0.5 * 0.95
	var stand_h := maxf(stand_height * _build_scale.y - 0.12, stand_r * 2.0)
	var probe := CapsuleShape3D.new()
	probe.radius = stand_r
	probe.height = stand_h
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = probe
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]

	var offsets: Array[Vector3] = [Vector3.ZERO]
	for dist in [0.4, 0.75, 1.15]:
		for i in 8:
			var ang := TAU * float(i) / 8.0
			offsets.append(Vector3(cos(ang) * dist, 0.0, sin(ang) * dist))
	for off in offsets:
		var cand := base + off
		query.transform = Transform3D(Basis.IDENTITY, cand + Vector3.UP * (0.08 + stand_h * 0.5))
		if space.intersect_shape(query, 1).is_empty():
			return cand
	return base


## Leo mượt bậc thềm thấp (0.16 m) khi đi/chạy hoặc lăn chạm mép vuông góc.
func _try_step_up(prev_pos: Vector3, desired_vel: Vector3, delta: float) -> void:
	var horiz_vel := Vector2(desired_vel.x, desired_vel.z)
	if horiz_vel.length() < 0.05:
		return
	var moved_horiz := Vector2(global_position.x - prev_pos.x, global_position.z - prev_pos.z).length()
	if not is_on_wall() and moved_horiz >= horiz_vel.length() * delta * 0.65:
		return
	var start_xf := Transform3D(global_transform.basis, prev_pos)
	var up_col := KinematicCollision3D.new()
	var up_hit := test_move(start_xf, Vector3.UP * max_step_height, up_col)
	var up_dist := up_col.get_travel().y if up_hit else max_step_height
	if up_dist < 0.04:
		return
	var raised_xf := start_xf.translated(Vector3(0.0, up_dist, 0.0))
	var step_vec := Vector3(desired_vel.x, 0.0, desired_vel.z) * delta
	if step_vec.length() < 0.06:
		step_vec = step_vec.normalized() * 0.06
	var fwd_col := KinematicCollision3D.new()
	var fwd_hit := test_move(raised_xf, step_vec, fwd_col)
	var fwd_travel := fwd_col.get_travel() if fwd_hit else step_vec
	if Vector2(fwd_travel.x, fwd_travel.z).length() < 0.015:
		return
	var over_xf := raised_xf.translated(fwd_travel)
	var down_col := KinematicCollision3D.new()
	if not test_move(over_xf, Vector3.DOWN * (up_dist + 0.04), down_col):
		return
	if down_col.get_normal().y < cos(floor_max_angle):
		return
	var landed_y := over_xf.origin.y + down_col.get_travel().y
	var gained := landed_y - prev_pos.y
	if gained <= 0.01 or gained > max_step_height:
		return
	global_position = Vector3(over_xf.origin.x, landed_y, over_xf.origin.z)
	velocity.x = desired_vel.x
	velocity.z = desired_vel.z
	velocity.y = maxf(velocity.y, 0.0)
	apply_floor_snap()
