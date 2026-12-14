class_name CinematicCamera
extends Node
## Camera điện ảnh: nghiêng khi lăn, hit-stop ngắn, gầm phase 2, boss gục, đẩy vai khi khóa mục tiêu.
## Chỉ nghe signal rồi gọi hàm công khai của CameraRig (call down); không có _process hay
## _physics_process và không chạm vào logic chuột / khóa mục tiêu.

# ---------------------------------------------------------------- hằng số chỉnh nhanh
const ROLL_TILT_ENABLED := true
const ROLL_TILT_DEGREES := 6.5
const ROLL_TILT_IN := 0.12
const ROLL_TILT_OUT := 0.4

const HIT_STOP_ENABLED := true
const HIT_STOP_MIN_DAMAGE := 15.0  # khi người chơi bị đánh
const HIT_STOP_SCALE := 0.15
const HIT_STOP_TIME := 0.08  # giây thực

const DEAL_STOP_ENABLED := true  # khi người chơi đánh trúng boss
const DEAL_STOP_MIN_DAMAGE := 5.0  # mức hit-stop theo ImpactTier (nhẹ / vừa / nặng)

const SPELL_RECOIL_ENABLED := true  # camera giật ra (FOV rộng) khi bắn phép
const SPELL_RECOIL_FOV := 7.0  # nhân với cấp phép (1..3)/3 + 0.4
const SPELL_RECOIL_IN := 0.05
const SPELL_RECOIL_OUT := 0.5

const ROAR_ENABLED := true
const ROAR_ZOOM_FOV := -10.0
const ROAR_ZOOM_IN := 0.5
const ROAR_ZOOM_HOLD := 1.2
const ROAR_ZOOM_OUT := 0.6
const ROAR_SHAKE := Vector2(0.05, 0.9)  # (độ lệch m, thời gian s)

const DEATH_ENABLED := true
const DEATH_SLOW_SCALE := 0.3
const DEATH_SLOW_TIME := 1.2  # giây thực
const DEATH_ZOOM_FOV := -8.0
const DEATH_ZOOM_IN := 0.6
const DEATH_ZOOM_OUT := 1.0

const SHOULDER_ENABLED := true
const SHOULDER_METERS := 0.5
const SHOULDER_TIME := 0.4

@export var camera_rig: CameraRig
@export var player: CharacterBody3D
@export var player_health: Health
@export var boss: Boss:
	set(value):
		boss = value
		if is_inside_tree():
			_bind_boss_internal(value)
@export var lock_on: LockOn
@export var spell_caster: SpellCaster

var _slow_token: int = 0
var _bound_boss: Boss


func _ready() -> void:
	if camera_rig == null:
		push_warning("CinematicCamera: chưa gán camera_rig.")
		return
	if player and ROLL_TILT_ENABLED and player.has_signal(&"rolled"):
		player.connect(&"rolled", _on_rolled)
	if player_health and HIT_STOP_ENABLED:
		player_health.damaged.connect(_on_damage_taken)
	if boss:
		bind_boss(boss)
	if spell_caster and SPELL_RECOIL_ENABLED:
		spell_caster.released.connect(_on_spell_released)
	if lock_on and SHOULDER_ENABLED:
		lock_on.target_changed.connect(_on_lock_target_changed)


func bind_boss(new_boss: Boss) -> void:
	boss = new_boss
	if is_inside_tree():
		_bind_boss_internal(new_boss)


func _bind_boss_internal(new_boss: Boss) -> void:
	if _bound_boss == new_boss and is_instance_valid(_bound_boss):
		return
	if is_instance_valid(_bound_boss):
		if _bound_boss.health and _bound_boss.health.damaged.is_connected(_on_boss_hurt):
			_bound_boss.health.damaged.disconnect(_on_boss_hurt)
		if _bound_boss.phase_changed.is_connected(_on_boss_phase_changed):
			_bound_boss.phase_changed.disconnect(_on_boss_phase_changed)
		if _bound_boss.defeated.is_connected(_on_boss_defeated):
			_bound_boss.defeated.disconnect(_on_boss_defeated)
	_bound_boss = new_boss
	if not is_instance_valid(_bound_boss):
		return
	if DEAL_STOP_ENABLED and _bound_boss.health:
		_bound_boss.health.damaged.connect(_on_boss_hurt)
	if ROAR_ENABLED:
		_bound_boss.phase_changed.connect(_on_boss_phase_changed)
	if DEATH_ENABLED:
		_bound_boss.defeated.connect(_on_boss_defeated)


func _exit_tree() -> void:
	Engine.time_scale = 1.0  # không để game kẹt slow-mo nếu node bị gỡ giữa chừng


# ---------------------------------------------------------------- signal
func _on_rolled() -> void:
	# Hướng lăn: đọc vận tốc ở khung vật lý kế tiếp (lúc phát signal, vận tốc chưa được đặt).
	await get_tree().physics_frame
	if not is_instance_valid(player) or not is_instance_valid(camera_rig):
		return
	var side := player.velocity.dot(camera_rig.global_basis.x)
	if absf(side) < 0.1:
		return
	camera_rig.tilt_to(-signf(side) * ROLL_TILT_DEGREES, ROLL_TILT_IN)
	await get_tree().create_timer(ROLL_TILT_IN, true, false, true).timeout
	if is_instance_valid(camera_rig):
		camera_rig.tilt_to(0.0, ROLL_TILT_OUT)


func _on_damage_taken(amount: float, _source: Node) -> void:
	if amount >= HIT_STOP_MIN_DAMAGE:
		_slow_motion(HIT_STOP_SCALE, HIT_STOP_TIME)


func _on_boss_hurt(amount: float, _source: Node) -> void:
	if amount >= DEAL_STOP_MIN_DAMAGE:
		var stop: Vector2 = ImpactTier.for_damage(amount)["hit_stop"]
		_slow_motion(stop.x, stop.y)


func _on_spell_released(level: int, _yaw: float) -> void:
	camera_rig.zoom_fov(SPELL_RECOIL_FOV * (0.4 + float(level) / 3.0), SPELL_RECOIL_IN)
	await get_tree().create_timer(SPELL_RECOIL_IN + 0.05, true, false, true).timeout
	if is_instance_valid(camera_rig):
		camera_rig.zoom_fov(0.0, SPELL_RECOIL_OUT)


func _on_boss_phase_changed(phase: int) -> void:
	if phase < 2:
		return
	camera_rig.zoom_fov(ROAR_ZOOM_FOV, ROAR_ZOOM_IN)
	camera_rig.shake(ROAR_SHAKE.x, ROAR_SHAKE.y)
	await get_tree().create_timer(ROAR_ZOOM_HOLD, true, false, true).timeout
	if is_instance_valid(camera_rig):
		camera_rig.zoom_fov(0.0, ROAR_ZOOM_OUT)


func _on_boss_defeated() -> void:
	_slow_motion(DEATH_SLOW_SCALE, DEATH_SLOW_TIME)
	camera_rig.zoom_fov(DEATH_ZOOM_FOV, DEATH_ZOOM_IN)
	await get_tree().create_timer(DEATH_SLOW_TIME, true, false, true).timeout
	if is_instance_valid(camera_rig):
		camera_rig.zoom_fov(0.0, DEATH_ZOOM_OUT)


func _on_lock_target_changed(target: Node3D) -> void:
	camera_rig.shoulder_to(SHOULDER_METERS if target != null else 0.0, SHOULDER_TIME)


# ---------------------------------------------------------------- slow-mo
## Giảm Engine.time_scale trong `real_seconds` giây THỰC (timer bỏ qua time_scale), rồi trả về 1.0.
## Slow-mo mới ghi đè cái cũ; token đảm bảo timer cũ không trả về sớm.
func _slow_motion(scale: float, real_seconds: float) -> void:
	_slow_token += 1
	var token := _slow_token
	Engine.time_scale = scale
	await get_tree().create_timer(real_seconds, true, false, true).timeout
	if token == _slow_token:
		Engine.time_scale = 1.0
