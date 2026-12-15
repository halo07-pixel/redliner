class_name Boss
extends CharacterBody3D
## Boss kiểu "đọc chiêu rồi né": đứng yên -> thấy người chơi thì đuổi -> chọn một chiêu (BossAttack) theo
## khoảng cách -> gồng (có vùng cảnh báo dưới sàn + người đỏ dần) -> ra đòn -> hồi chiêu (dễ bị đánh).
## Dưới `enrage_fraction` máu: gầm (bất tử ngắn), rớt giáp vai, mở thêm chiêu, nhanh và mạnh hơn.
## Vật lý ở _physics_process; UI nghe signal, boss không biết UI.
##
## Chống "ôm boss": boss dừng cách người chơi `stop_distance` và không đi tiếp vào người; áp sát
## dưới `personal_space` thì boss lùi lại (cả lúc đang đánh); đòn trúng thì đẩy người chơi ra xa.

signal engaged
signal disengaged
signal phase_changed(phase: int)
signal defeated
## Độ sáng báo đòn 0..1 (thân boss đỏ lên); hiệu ứng ánh sáng nghe signal này.
signal glow_changed(amount: float)
## Đòn chạm đất: boss đáp xuống (strength 1.0) hoặc đòn trúng (0.5). Hiệu ứng nghe signal này.
signal ground_impact(at: Vector3, strength: float)
signal profile_applied(profile: BossProfile)
signal chill_changed(active: bool)

enum State { IDLE, CHASE, ATTACK, ROAR, DEAD }

@export var display_name: String = "Boss"
@export var profile: BossProfile
@export var glow_color: Color = Color(1.0, 0.18, 0.08)
@export var health: Health
@export var hurtbox: Hurtbox
@export var hitbox: Hitbox
@export var hitbox_shape: CollisionShape3D
## Node xoay mặt (chứa Model và Hitbox).
@export var body: Node3D
@export var model: Node3D
@export var pad_scene: PackedScene
@export var pad_bones: Array[StringName] = [&"UpperArm_L", &"UpperArm_R"]
## Các chiêu (BossAttack).
@export var attacks: Array = []

@export_group("Di chuyển")
@export var chase_speed: float = 3.2
@export var retreat_speed: float = 2.4
@export var turn_speed: float = 4.0
@export var acceleration: float = 12.0
@export var detect_radius: float = 14.0
@export var lose_radius: float = 24.0

@export_group("Khoảng cách")
@export var stop_distance: float = 1.9
@export var personal_space: float = 1.5

@export_group("Nhịp đánh")
## Nghỉ giữa hai chiêu (giây, ngẫu nhiên trong khoảng này).
@export var think_time_min: float = 0.5
@export var think_time_max: float = 1.1
## Khi hồi chiêu, boss nhận sát thương nhân hệ số này.
@export var punish_multiplier: float = 1.5

@export_group("Giai đoạn 2")
@export_range(0.0, 1.0) var enrage_fraction: float = 0.5
@export var enraged_speed_multiplier: float = 1.4
## Chiêu và animation chạy nhanh hơn từng này lần.
@export var enraged_time_scale: float = 1.25
@export var enraged_damage_scale: float = 1.5
@export var roar_duration: float = 2.0

const HIT_FLASH_TIME := 0.12  # giây
const LOOPING_CLIPS: Array[StringName] = [&"idle", &"walk", &"run", &"sky_hover"]
const DEFAULT_MODEL_PATH := "res://assets/characters/boss.glb"
const HOVER_ASCEND_SPEED := 6.0
const HOVER_DESCEND_SPEED := 8.0

var _state: State = State.IDLE
var _phase: int = 1
var _pending_enrage: bool = false
var ai_enabled: bool = true
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _anim: AnimationPlayer
var _base_scale: Vector3 = Vector3.ONE
var _pads: Array[BossPad] = []
var _telegraph: Telegraph
var _overlay: StandardMaterial3D
var _flash_overlay: StandardMaterial3D
var _chill_overlay: StandardMaterial3D
var _glow_amount: float = 0.0
## Độ chớp trắng khi bị đánh (0..1); chớp ưu tiên hơn ánh sáng báo đòn trong lúc còn sáng.
var flash_amount: float = 0.0:
	set(value):
		flash_amount = value
		_refresh_overlay()
var _flash_tween: Tween
var _meshes: Array[MeshInstance3D] = []
var _sphere_shape: SphereShape3D
var _box_shape: BoxShape3D
var _rng := RandomNumberGenerator.new()

var _think_left: float = 0.8
var _roar_left: float = 0.0
var _chill_multiplier: float = 1.0
var _chill_left: float = 0.0
var _last_attack: BossAttack
var _repeat_count: int = 0

# Trạng thái của chiêu đang đánh.
var _attack: BossAttack
var _time_scale: float = 1.0
var _attack_time: float = 0.0
var _hit_base: float = 0.0
var _hits_enabled: bool = true
var _next_hit: int = 0
var _hit_left: float = 0.0
var _launched: bool = false
var _landed: bool = false
var _jump_point: Vector3 = Vector3.ZERO
var _jump_velocity_xz: Vector3 = Vector3.ZERO
var _hover_base_y: float = 0.0
var _current_model_path: String = ""
var _hit_stop := LocalHitStop.new()


func _ready() -> void:
	_rng.randomize()
	add_to_group(&"enemy")
	add_to_group(&"lock_target")
	_overlay = StandardMaterial3D.new()
	_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay.albedo_color = Color(glow_color.r, glow_color.g, glow_color.b, 0.0)
	_flash_overlay = StandardMaterial3D.new()
	_flash_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_overlay.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	_chill_overlay = StandardMaterial3D.new()
	_chill_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_chill_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_chill_overlay.albedo_color = Color(0.45, 0.88, 1.0, 0.28)
	_telegraph = Telegraph.new()
	add_child(_telegraph)
	_telegraph.set_color(glow_color)
	_sphere_shape = SphereShape3D.new()
	_box_shape = BoxShape3D.new()
	_bind_model()
	health.changed.connect(_on_health_changed)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	hitbox.source = self
	if profile != null:
		apply_profile(profile)
	_play(&"idle")


func apply_profile(p: BossProfile) -> void:
	if p == null:
		return
	profile = p
	if not is_inside_tree():
		return
	display_name = p.display_name
	chase_speed = p.chase_speed
	enraged_speed_multiplier = p.enraged_speed_multiplier
	enrage_fraction = p.enrage_fraction
	glow_color = p.glow_color
	attacks = p.attacks.duplicate()
	_phase = 1
	_pending_enrage = false
	_last_attack = null
	_repeat_count = 0
	_clear_chill()
	if health:
		health.max_health = p.max_health
		health.set_invulnerable(false)
		health.damage_multiplier = 1.0
		health.reset()
	if _overlay:
		_overlay.albedo_color = Color(glow_color.r, glow_color.g, glow_color.b, _overlay.albedo_color.a)
	if _telegraph:
		_telegraph.set_color(glow_color)
	var target_scene: PackedScene = p.model_scene
	var target_path := target_scene.resource_path if target_scene != null else DEFAULT_MODEL_PATH
	if target_scene == null and _current_model_path != "" and _current_model_path != DEFAULT_MODEL_PATH:
		target_scene = load(DEFAULT_MODEL_PATH) as PackedScene
	if target_scene != null and _current_model_path != target_path and body != null:
		_swap_model(target_scene)
	if model:
		model.scale = Vector3.ONE * p.model_scale
		_base_scale = model.scale
	if p.override_colors:
		_apply_material_colors(p)
	_play(&"idle")
	profile_applied.emit(p)


func _physics_process(delta: float) -> void:
	var was_stopped := _hit_stop.left > 0.0
	var step_delta := _hit_stop.step(delta, model)
	if was_stopped:
		_sync_hit_stop_anim()
	if _chill_left > 0.0 and _state != State.DEAD:
		_chill_left = maxf(_chill_left - step_delta, 0.0)
		if _chill_left <= 0.0:
			_clear_chill()
	if not is_on_floor() and not _is_hovering():
		velocity.y -= _gravity * step_delta
	if _state == State.DEAD or not ai_enabled:
		_apply_move(Vector3.ZERO, step_delta)
		_move_with_hit_stop()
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
			_tick_idle(step_delta, target, dist)
		State.CHASE:
			_tick_chase(step_delta, target, flat, dist)
		State.ATTACK:
			_tick_attack(step_delta, target, flat, dist)
		State.ROAR:
			_tick_roar(step_delta)
	_move_with_hit_stop()


## Khựng cục bộ riêng Boss khi trúng đòn hoặc lúc chết (không chạm Engine.time_scale).
func apply_hit_stop(duration: float, scale: float = 0.05) -> void:
	_hit_stop.trigger(duration, scale)
	_sync_hit_stop_anim()


func _sync_hit_stop_anim() -> void:
	if _anim:
		var base_speed := _time_scale if _state == State.ATTACK else 1.0
		_anim.speed_scale = base_speed * (_hit_stop.scale if _hit_stop.left > 0.0 else 1.0)


func _move_with_hit_stop() -> void:
	if _hit_stop.left <= 0.0:
		move_and_slide()
		return
	var saved_vel := velocity
	velocity *= _hit_stop.scale
	move_and_slide()
	velocity = saved_vel


# ------------------------------------------------------------ trạng thái
func _tick_idle(delta: float, target: Node3D, dist: float) -> void:
	_apply_move(Vector3.ZERO, delta)
	_play(&"idle")
	if target and dist <= detect_radius:
		_state = State.CHASE
		_think_left = _rng.randf_range(think_time_min, think_time_max)
		engaged.emit()


func _tick_chase(delta: float, target: Node3D, flat: Vector3, dist: float) -> void:
	if target == null or dist > lose_radius:
		_state = State.IDLE
		disengaged.emit()
		return
	_set_vulnerable(false)
	_set_glow(0.0)
	_face(flat, delta)
	if _pending_enrage:
		_start_roar()
		return
	var move := Vector3.ZERO
	if dist > stop_distance:
		move = flat.normalized() * _speed()
	elif dist < personal_space:
		move = -flat.normalized() * retreat_speed
	_apply_move(move, delta)
	if move.length_squared() > 0.01:
		_play(&"run" if _phase > 1 else &"walk", 1.0 if _phase > 1 else 1.1)
	else:
		_play(&"idle")
	_think_left -= delta
	if _think_left <= 0.0 and _is_facing(flat, 0.45):
		var attack := BossAttack.choose(attacks, dist, _phase, _last_attack, _repeat_count, _rng.randf())
		if attack:
			_start_attack(attack, target, flat)


func _tick_roar(delta: float) -> void:
	_apply_move(Vector3.ZERO, delta)
	_roar_left -= delta
	_set_glow(0.6 + 0.4 * sin(_roar_left * 14.0))
	if _roar_left <= 0.0:
		health.set_invulnerable(false)
		_set_glow(0.0)
		_set_vulnerable(false)
		_state = State.CHASE
		_think_left = 0.4
		_play(&"run", 1.0)


func set_ai_enabled(enabled: bool) -> void:
	ai_enabled = enabled
	if not enabled:
		velocity = Vector3.ZERO
		if hitbox:
			hitbox.deactivate()
		if _telegraph:
			_telegraph.clear()
		_set_glow(0.0)
		_set_vulnerable(false)
		if _state != State.DEAD:
			_state = State.IDLE
			_play(&"idle")


func force_phase_2() -> void:
	if _phase >= 2 or _state == State.DEAD:
		return
	var target_hp := health.max_health * maxf(enrage_fraction - 0.05, 0.1)
	if health.current > target_hp:
		health.current = target_hp
		health.changed.emit(health.current, health.max_health)
	_pending_enrage = false
	if ai_enabled:
		_start_roar()
	else:
		_phase = 2
		phase_changed.emit(2)
		_drop_pads()
		_play_clip(&"roar", 1.0)


func _start_roar() -> void:
	_pending_enrage = false
	_phase = 2
	_state = State.ROAR
	_roar_left = roar_duration
	health.set_invulnerable(true)  # đang gầm thì không bị đánh
	_telegraph.clear()
	hitbox.deactivate()
	_play_clip(&"roar", 1.0)
	phase_changed.emit(2)
	_drop_pads()


# ------------------------------------------------------------ chiêu đánh
func _start_attack(attack: BossAttack, target: Node3D, flat: Vector3) -> void:
	_repeat_count = _repeat_count + 1 if attack == _last_attack else 1
	_last_attack = attack
	_attack = attack
	_state = State.ATTACK
	_time_scale = _base_time_scale() * _chill_multiplier
	_attack_time = 0.0
	_hit_base = 0.0
	_hits_enabled = not attack.is_jump()
	_next_hit = 0
	_hit_left = 0.0
	_launched = false
	_landed = false
	_hover_base_y = global_position.y
	if attack.melee_enabled:
		_configure_hitbox(attack)
	elif hitbox:
		hitbox.deactivate()
	_jump_point = _jump_target(attack, flat)
	_play_clip(attack.clip, _time_scale)


func _tick_attack(delta: float, target: Node3D, flat: Vector3, dist: float) -> void:
	var a := _attack
	_attack_time += delta * _time_scale
	var first_hit := _expected_first_hit(a)
	var last_hit := _hit_base + a.hit_times[a.hit_times.size() - 1] + a.active

	if target and _attack_time < a.turn_until and not _launched:
		_face(flat, delta)
		if a.is_jump():
			_jump_point = _jump_target(a, flat)

	_update_movement(a, delta, target, flat, dist, last_hit)
	_update_hits(a, delta)
	_update_attack_visuals(a, first_hit, last_hit)

	if _attack_time >= last_hit + a.recover and _hit_left <= 0.0 and _hits_enabled:
		_finish_attack()


func _update_movement(a: BossAttack, delta: float, target: Node3D, flat: Vector3, dist: float,
		last_hit: float) -> void:
	if a.is_jump():
		if not _launched and _attack_time >= a.launch_time:
			_launch(a, flat)
		elif _launched and not _landed:
			velocity.x = _jump_velocity_xz.x
			velocity.z = _jump_velocity_xz.z
			if is_on_floor() and _attack_time > a.launch_time + 0.2:
				_land()
		elif _landed:
			_apply_move(Vector3.ZERO, delta)
		else:
			_apply_move(Vector3.ZERO, delta)
		return
	if a.dash_speed > 0.0 and _attack_time >= a.hit_times[0] and _attack_time <= last_hit:
		var forward := -body.global_basis.z
		forward.y = 0.0
		forward = forward.normalized()
		velocity.x = forward.x * a.dash_speed
		velocity.z = forward.z * a.dash_speed
		return
	if a.hover_height > 0.0:
		var target_y := _hover_base_y + a.hover_height if _attack_time <= last_hit + a.recover * 0.35 else _hover_base_y
		velocity.y = clampf((target_y - global_position.y) * HOVER_ASCEND_SPEED, -HOVER_DESCEND_SPEED, HOVER_ASCEND_SPEED)
	var move := Vector3.ZERO
	if target and dist < personal_space:  # bị áp sát thì lùi, không đứng yên cho người chơi ôm
		move = -flat.normalized() * retreat_speed
	_apply_move(move, delta)


func _update_hits(a: BossAttack, delta: float) -> void:
	if _hits_enabled:
		var rel := _attack_time - _hit_base
		if _next_hit < a.hit_times.size() and rel >= a.hit_times[_next_hit]:
			var dmg := a.damage_for_hit(_next_hit) * (enraged_damage_scale if _phase > 1 else 1.0)
			if a.melee_enabled:
				hitbox.damage = dmg
				hitbox.activate()
				ground_impact.emit(Vector3(hitbox.global_position.x, global_position.y, hitbox.global_position.z), 0.5)
			if a.projectile_count > 0:
				_fire_projectiles(a, dmg)
			_hit_left = a.active
			_next_hit += 1
	if _hit_left > 0.0:
		_hit_left -= delta * _time_scale
		if _hit_left <= 0.0:
			hitbox.deactivate()


func _fire_projectiles(a: BossAttack, dmg: float) -> void:
	var world_parent := get_parent() if get_parent() else get_tree().current_scene
	if world_parent == null:
		return
	var spawn_pos := body.to_global(Vector3(0.0, 1.5 if _is_hovering() else 2.0, -1.0))
	var forward := -body.global_basis.z
	forward.y = 0.0
	forward = forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
	var tgt := _find_target()
	var base_dir := forward
	if tgt:
		var aim_pos := tgt.global_position + Vector3.UP * 1.1
		var horiz := maxf(Vector2(aim_pos.x - spawn_pos.x, aim_pos.z - spawn_pos.z).length(), 1.5)
		base_dir = (forward * horiz + Vector3.UP * (aim_pos.y - spawn_pos.y)).normalized()
	var count := maxi(a.projectile_count, 1)
	var half_spread := deg_to_rad(a.projectile_spread_deg) * 0.5
	for i in count:
		var yaw := 0.0 if count == 1 else lerpf(-half_spread, half_spread, float(i) / float(count - 1))
		var proj := BossProjectile.new()
		world_parent.add_child(proj)
		proj.launch(spawn_pos, base_dir.rotated(Vector3.UP, yaw), a.projectile_speed,
			dmg, a.knockback, a.projectile_radius, a.projectile_color, self, tgt)


func _is_hovering() -> bool:
	return _state == State.ATTACK and _attack != null and _attack.hover_height > 0.0


## Cảnh báo dưới sàn, người đỏ dần lúc gồng, và cửa sổ trừng phạt lúc hồi chiêu.
func _update_attack_visuals(a: BossAttack, first_hit: float, last_hit: float) -> void:
	var progress := clampf(_attack_time / maxf(first_hit, 0.01), 0.0, 1.0)
	var before_hit := _next_hit == 0
	if before_hit and a.telegraph != BossAttack.TelegraphShape.NONE:
		_draw_telegraph(a, progress)
	else:
		_telegraph.clear()
	if before_hit:
		_set_glow(progress)
		_set_vulnerable(false)
	elif _attack_time <= last_hit:
		_set_glow(1.0)
		_set_vulnerable(false)
	else:
		_set_glow(0.0)
		_set_vulnerable(true)


func _draw_telegraph(a: BossAttack, progress: float) -> void:
	var floor_y := _hover_base_y if _is_hovering() else global_position.y
	if a.telegraph == BossAttack.TelegraphShape.CIRCLE:
		var center := _jump_point if a.is_jump() else body.to_global(a.telegraph_offset)
		_telegraph.show_circle(Vector3(center.x, floor_y, center.z), a.telegraph_radius, progress)
	else:
		var origin := body.to_global(a.telegraph_offset)
		_telegraph.show_line(Vector3(origin.x, floor_y, origin.z), body.global_rotation.y,
			a.telegraph_length, a.telegraph_width, progress)


func _configure_hitbox(a: BossAttack) -> void:
	hitbox.position = a.hit_offset
	hitbox.knockback = a.knockback
	hitbox.knockback_up = 3.2 if a.knockback >= 8.0 else 0.0
	if a.hit_box_size != Vector3.ZERO:
		_box_shape.size = a.hit_box_size
		hitbox_shape.shape = _box_shape
	else:
		_sphere_shape.radius = a.hit_radius
		hitbox_shape.shape = _sphere_shape


func _finish_attack() -> void:
	hitbox.deactivate()
	_telegraph.clear()
	_set_glow(0.0)
	_set_vulnerable(false)
	_state = State.CHASE
	_think_left = _rng.randf_range(think_time_min, think_time_max) / _time_scale
	_play(&"idle")


# ------------------------------------------------------------ chiêu nhảy
func _expected_first_hit(a: BossAttack) -> float:
	if a.is_jump():
		return a.launch_time + 2.0 * a.launch_velocity / _gravity
	return a.hit_times[0]


func _jump_target(a: BossAttack, flat: Vector3) -> Vector3:
	if not a.is_jump():
		return global_position
	var distance := clampf(flat.length() - stop_distance, 0.0, a.max_jump_distance)
	var direction := flat.normalized() if flat.length_squared() > 0.0001 else Vector3.ZERO
	return global_position + direction * distance


func _launch(a: BossAttack, flat: Vector3) -> void:
	_launched = true
	var air_time := 2.0 * a.launch_velocity / _gravity
	var offset := _jump_point - global_position
	offset.y = 0.0
	_jump_velocity_xz = offset / air_time
	velocity.y = a.launch_velocity


func _land() -> void:
	_landed = true
	_velocity_stop()
	ground_impact.emit(global_position, 1.0)
	_hit_base = _attack_time
	_hits_enabled = true


func _velocity_stop() -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_jump_velocity_xz = Vector3.ZERO


# ------------------------------------------------------------ tiện ích
func get_lock_point() -> Vector3:
	return global_position + Vector3.UP * 1.9


func _find_target() -> Node3D:
	return get_tree().get_first_node_in_group(&"player") as Node3D


func _speed() -> float:
	return chase_speed * (enraged_speed_multiplier if _phase > 1 else 1.0) * _chill_multiplier


func apply_chill(multiplier: float, duration: float) -> void:
	if _state == State.DEAD or duration <= 0.0:
		return
	var clamped := clampf(multiplier, 0.1, 1.0)
	var was_chilled := _chill_left > 0.0
	_chill_multiplier = minf(_chill_multiplier, clamped) if was_chilled else clamped
	_chill_left = maxf(_chill_left, duration)
	_time_scale = _base_time_scale() * _chill_multiplier
	if _anim and _state == State.ATTACK:
		_anim.speed_scale = _time_scale
	_refresh_overlay()
	if not was_chilled:
		chill_changed.emit(true)


func _clear_chill() -> void:
	var was_chilled := _chill_left > 0.0 or _chill_multiplier < 0.999
	_chill_left = 0.0
	_chill_multiplier = 1.0
	_time_scale = _base_time_scale()
	if _anim and _state == State.ATTACK:
		_anim.speed_scale = _time_scale
	_refresh_overlay()
	if was_chilled:
		chill_changed.emit(false)


func _base_time_scale() -> float:
	return enraged_time_scale if _phase > 1 else 1.0


func _apply_move(move: Vector3, delta: float) -> void:
	velocity.x = move_toward(velocity.x, move.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, move.z, acceleration * delta)


func _face(flat: Vector3, delta: float) -> void:
	if flat.length_squared() < 0.0001:
		return
	var angle := atan2(-flat.x, -flat.z)
	body.rotation.y = lerp_angle(body.rotation.y, angle, 1.0 - exp(-turn_speed * delta))


func _is_facing(flat: Vector3, tolerance: float) -> bool:
	var angle := atan2(-flat.x, -flat.z)
	return absf(angle_difference(body.rotation.y, angle)) < tolerance


func _play(clip: StringName, speed: float = 1.0) -> void:
	if _anim == null or not _anim.has_animation(clip):
		push_warning("Boss: thiếu clip animation '%s'" % clip)
		return
	_anim.speed_scale = speed
	if _anim.current_animation != clip:
		_anim.play(clip, 0.25)


## Phát một clip đòn từ đầu (không hòa với clip đang chạy để mốc thời gian khớp).
func _play_clip(clip: StringName, speed: float) -> void:
	if _anim == null or not _anim.has_animation(clip):
		push_warning("Boss: thiếu clip animation '%s'" % clip)
		return
	_anim.speed_scale = speed
	_anim.play(clip, 0.12)
	_anim.seek(0.0, true)


func _set_glow(amount: float) -> void:
	glow_changed.emit(amount)
	_glow_amount = amount
	_overlay.albedo_color.a = 0.4 * clampf(amount, 0.0, 1.0)
	_refresh_overlay()


## Chọn lớp phủ cho thân boss: chớp trắng (bị đánh) > đỏ báo đòn > sương băng > không có.
func _refresh_overlay() -> void:
	var overlay: Material = null
	if flash_amount > 0.02 and _flash_overlay:
		_flash_overlay.albedo_color.a = 0.65 * clampf(flash_amount, 0.0, 1.0)
		overlay = _flash_overlay
	elif _glow_amount > 0.02:
		overlay = _overlay
	elif _chill_left > 0.0 and _chill_overlay:
		overlay = _chill_overlay
	for mesh in _meshes:
		mesh.material_overlay = overlay


func _set_vulnerable(value: bool) -> void:
	health.damage_multiplier = punish_multiplier if value else 1.0


func _bind_model() -> void:
	_meshes.clear()
	_anim = null
	_clear_pads()
	if model:
		_hit_stop.bind_visual(model)
		_current_model_path = model.scene_file_path
		_base_scale = model.scale
		_anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		for node in model.find_children("*", "MeshInstance3D", true, false):
			_meshes.append(node as MeshInstance3D)
	if _anim:
		for clip in _anim.get_animation_list():
			_anim.get_animation(clip).loop_mode = \
				Animation.LOOP_LINEAR if clip in LOOPING_CLIPS else Animation.LOOP_NONE
	_attach_pads()


func _swap_model(target_scene: PackedScene) -> void:
	_clear_pads()
	if model:
		var old_parent := model.get_parent()
		if old_parent:
			old_parent.remove_child(model)
		model.queue_free()
		model = null
	var fresh := target_scene.instantiate() as Node3D
	if fresh == null:
		return
	fresh.name = "Model"
	body.add_child(fresh)
	model = fresh
	_bind_model()


func _apply_material_colors(p: BossProfile) -> void:
	var palette := [p.body_color, p.joint_color, p.eye_color]
	for mesh in _meshes:
		if mesh.mesh == null:
			continue
		for surface in mini(mesh.mesh.get_surface_count(), palette.size()):
			var source := mesh.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var mat := source.duplicate() as StandardMaterial3D
			mat.albedo_color = palette[surface]
			if surface == 2 and mat.emission_enabled:
				mat.emission = p.eye_color
			mesh.set_surface_override_material(surface, mat)


func _clear_pads() -> void:
	for pad in _pads:
		if is_instance_valid(pad):
			var att := pad.get_parent()
			if att is BoneAttachment3D:
				att.queue_free()
			else:
				pad.queue_free()
	_pads.clear()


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


func _drop_pads() -> void:
	var dropping := _pads.duplicate()
	_pads.clear()
	for pad in dropping:
		if is_instance_valid(pad):
			var outward: Vector3 = pad.global_position - global_position
			outward.y = 0.0
			pad.drop(outward.normalized() * 2.5 + Vector3.UP * 3.0)


func _on_health_changed(current: float, maximum: float) -> void:
	if _phase > 1 or _pending_enrage or health.is_dead or maximum <= 0.0:
		return
	if current / maximum < enrage_fraction:
		_pending_enrage = true  # gầm ngay khi xong chiêu đang đánh


func _on_damaged(amount: float, source: Node) -> void:
	if model == null or health.is_dead:
		return
	model.scale = _base_scale * 1.06  # giật nhẹ khi trúng đòn
	create_tween().tween_property(model, "scale", _base_scale, 0.12)
	var tier := ImpactTier.for_damage(amount)
	# Chớp trắng ngắn: không đổi trạng thái hay hủy đòn nào, chỉ là lớp phủ hình ảnh.
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	flash_amount = tier["flash"]
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "flash_amount", 0.0, HIT_FLASH_TIME)
	# Giật lùi nhẹ CHỈ khi đang đuổi theo; đang báo hiệu / đánh / gầm thì đứng vững, không lệch đòn.
	if _state == State.CHASE and source is Node3D:
		var away: Vector3 = global_position - (source as Node3D).global_position
		away.y = 0.0
		if away.length_squared() > 0.0001:
			var push := away.normalized() * float(tier["knockback"])
			velocity.x += push.x
			velocity.z += push.z


func _on_died() -> void:
	_state = State.DEAD
	_clear_chill()
	remove_from_group(&"lock_target")
	hitbox.deactivate()
	_telegraph.clear()
	_set_glow(0.0)
	if hurtbox:
		hurtbox.set_deferred("monitorable", false)
	_play(&"fall")
	defeated.emit()
	var tween := create_tween()
	tween.tween_interval(3.0)
	tween.tween_property(model, "scale", Vector3.ZERO, 0.6)
	tween.tween_callback(queue_free)
