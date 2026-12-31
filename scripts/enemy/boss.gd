class_name Boss
extends CharacterBody3D
## Boss chiến thuật 3D: AI đa lớp (BossAI), kỹ năng hỗ trợ (GUARD/BUFF/SUMMON_HAZARD/REPOSITION),
## nội tại riêng (IRON_COLOSSUS, FROST_DOMAIN, SKY_SERAPH), Poise/Choáng khi húc cột hoặc đỡ đòn,
## và Multi-Hurtbox điểm yếu trên cao cho Boss khổng lồ.
## Vật lý ở _physics_process; FX/Audio/UI nghe signal, boss không biết UI.

signal engaged
signal disengaged
signal phase_changed(phase: int)
## Phát đúng lúc một đòn (có sát thương/đạn) đánh ra; VoidSkills nghe.
signal attack_struck(attack: BossAttack)
signal defeated
signal glow_changed(amount: float)
signal ground_impact(at: Vector3, strength: float)
signal profile_applied(profile: BossProfile)
signal chill_changed(active: bool)
signal guard_changed(active: bool)
signal staggered(active: bool)
signal tactical_cue(cue: StringName)
@warning_ignore("unused_signal")
signal dashed(direction: Vector3, duration: float)  ## phát từ BossDash, mỗi nhịp lướt

enum State { IDLE, CHASE, ATTACK, ROAR, DEAD, GUARD, STAGGERED, AERIAL }

@export var display_name: String = "Boss"
@export var profile: BossProfile
@export var glow_color: Color = Color(1.0, 0.18, 0.08)
@export var health: Health
@export var hurtbox: Hurtbox
@export var hitbox: Hitbox
@export var hitbox_shape: CollisionShape3D
@export var body: Node3D
@export var model: Node3D
@export var pad_scene: PackedScene
@export var pad_bones: Array[StringName] = [&"UpperArm_L", &"UpperArm_R"]
@export var attacks: Array = []

@export_group("Di chuyển")
@export var chase_speed: float = 3.2
@export var retreat_speed: float = 2.6
@export var turn_speed: float = 4.5
@export var acceleration: float = 14.0
@export var detect_radius: float = 28.0
@export var lose_radius: float = 130.0

@export_group("Khoảng cách")
@export var stop_distance: float = 2.1
@export var personal_space: float = 1.6

@export_group("Nhịp đánh")
@export var think_time_min: float = 0.35
@export var think_time_max: float = 0.75
@export var punish_multiplier: float = 1.5

@export_group("Giai đoạn 2")
@export_range(0.0, 1.0) var enrage_fraction: float = 0.5
@export var enraged_speed_multiplier: float = 1.4
@export var enraged_time_scale: float = 1.25
@export var enraged_damage_scale: float = 1.5
@export var roar_duration: float = 2.0

const HIT_FLASH_TIME := 0.12
const LOOPING_CLIPS: Array[StringName] = [
	&"idle", &"walk", &"run", &"strafe_left", &"strafe_right", &"sky_hover", &"sky_idle"
]
const DEFAULT_MODEL_PATH := "res://assets/characters/boss.glb"
const HOVER_ASCEND_SPEED := 6.0
const HOVER_DESCEND_SPEED := 8.0
const STAGGER_DURATION := 2.6
const STEP_UP_HEIGHT := 0.55  ## thềm đá cao 0.48 m
const STEP_UP_REACH := 0.6
const AERIAL_CRUISE_HEIGHT := 4.4
const CRYSTAL_BACKLASH_DMG := 26.0
const CRYSTAL_BACKLASH_POISE := 45.0
const SHATTER_BONUS_DMG := 35.0
const BASE_CAPSULE_RADIUS := 0.56
const BASE_CAPSULE_HEIGHT := 2.9
const BASE_HURT_RADIUS := 0.70
const BASE_HURT_HEIGHT := 3.0

var _state: State = State.IDLE
var _phase: int = 1
var _pending_enrage: bool = false
var ai_enabled: bool = true
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _anim: AnimationPlayer
var _base_scale: Vector3 = Vector3.ONE
var _scale_ratio: float = 1.0
var _pads: Array[BossPad] = []
var _telegraph: Telegraph
var _overlay: StandardMaterial3D
var _flash_overlay: ShaderMaterial
var _chill_overlay: StandardMaterial3D
var _glow_amount: float = 0.0
var base_overlay: Material  ## lớp phủ khi không lóe/không báo đòn (viền của Boss hợp thể)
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
var _guard_left: float = 0.0
var _stagger_left: float = 0.0
var _chill_multiplier: float = 1.0
var _chill_left: float = 0.0
var _last_attack: BossAttack
var _repeat_count: int = 0
var tactics := BossTactics.new()
var sky_grounding := SkyGrounding.new()
var squad: BossSquad  ## null khi đấu 1 Boss
var keep_corpse := false  ## Hỗn Chiến: xác nằm lại chờ hợp thể, không tự tan

# Chiến thuật, nội tại & Poise.
var _clock: float = 0.0
var _poise: float = 0.0
var _armor_hp: float = 0.0
var _blocked_streak: int = 0
var _guard_cd: float = 0.0
var _reposition_cd: float = 0.0
var _support_cd: float = 0.0
var _evade_cd: float = 0.0
var _heat_tick_acc: float = 0.0
var _aerial_mode: bool = false
var _aerial_land_left: float = 0.0
var _core_hurtbox: Hurtbox
var _core_attach: BoneAttachment3D
var _active_hazards: Array[BossHazard] = []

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
	_flash_overlay = ShaderMaterial.new()
	_flash_overlay.shader = preload("res://shaders/hit_flash.gdshader")
	_chill_overlay = StandardMaterial3D.new()
	_chill_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_chill_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_chill_overlay.albedo_color = Color(0.45, 0.88, 1.0, 0.28)
	_telegraph = Telegraph.new()
	add_child(_telegraph)
	_telegraph.set_color(danger_color())
	_sphere_shape = SphereShape3D.new()
	_box_shape = BoxShape3D.new()
	_bind_model()
	health.changed.connect(_on_health_changed)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	hitbox.source = self
	if not hitbox.hit_landed.is_connected(_on_hitbox_landed):
		hitbox.hit_landed.connect(_on_hitbox_landed)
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
	_poise = 0.0
	_armor_hp = 0.0
	_blocked_streak = 0
	_guard_cd = 0.0
	_reposition_cd = 0.0
	_support_cd = 0.0
	_evade_cd = 0.0
	tactics.reset()
	sky_grounding.reset()
	_aerial_mode = false
	sky_grounding.reset()
	_aerial_land_left = 0.0
	_clear_chill()
	_clear_boss_hazards()
	if health:
		health.max_health = p.max_health
		health.set_invulnerable(false)
		health.damage_multiplier = 1.0
		health.reset()
	if _overlay:
		_overlay.albedo_color = Color(glow_color.r, glow_color.g, glow_color.b, _overlay.albedo_color.a)
	if _telegraph:
		_telegraph.set_color(danger_color())
	var target_scene: PackedScene = p.model_scene
	var target_path := target_scene.resource_path if target_scene != null else DEFAULT_MODEL_PATH
	if target_scene == null and _current_model_path != "" and _current_model_path != DEFAULT_MODEL_PATH:
		target_scene = load(DEFAULT_MODEL_PATH) as PackedScene
	if target_scene != null and _current_model_path != target_path and body != null:
		_swap_model(target_scene)
	if model:
		model.scale = Vector3.ONE * p.model_scale
		_base_scale = model.scale
	_scale_ratio = p.model_scale / 1.6
	_sync_body_proportions()
	_sync_core_hurtbox(p)
	_tint_pads(p.joint_color)
	if p.override_colors:
		_apply_material_colors(p)
	_play(&"idle")
	profile_applied.emit(p)


## Màu của thứ gây sát thương trên sàn (vùng báo, sóng, vùng để lại).
func danger_color() -> Color:
	return profile.telegraph_color if profile and profile.telegraph_color.a > 0.0 else glow_color


func _physics_process(delta: float) -> void:
	var was_stopped := _hit_stop.active()
	var step_delta := _hit_stop.step(delta, model)
	if was_stopped:
		_sync_hit_stop_anim()
	_clock += step_delta
	_guard_cd = maxf(_guard_cd - step_delta, 0.0)
	_reposition_cd = maxf(_reposition_cd - step_delta, 0.0)
	_support_cd = maxf(_support_cd - step_delta, 0.0)
	_evade_cd = maxf(_evade_cd - step_delta, 0.0)
	tactics.tick(step_delta)
	sky_grounding.tick(step_delta)
	if _chill_left > 0.0 and _state != State.DEAD:
		_chill_left = maxf(_chill_left - step_delta, 0.0)
		if _chill_left <= 0.0:
			_clear_chill()
	if not is_on_floor() and not _is_airborne():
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

	_tick_passive_traits(step_delta, target, dist)
	tactics.watch_cover(self, step_delta, target)
	tactics.pulse_crystals(self, target)

	match _state:
		State.IDLE:
			_tick_idle(step_delta, target, dist)
		State.CHASE:
			_tick_chase(step_delta, target, flat, dist)
		State.AERIAL:
			_tick_aerial(step_delta, target, flat, dist)
		State.ATTACK:
			_tick_attack(step_delta, target, flat, dist)
		State.GUARD:
			_tick_guard(step_delta, target, flat)
		State.STAGGERED:
			_tick_staggered(step_delta)
		State.ROAR:
			_tick_roar(step_delta)
	_move_with_hit_stop()


func apply_hit_stop(duration: float, scale: float = 0.05) -> void:
	_hit_stop.trigger(duration, scale)
	_sync_hit_stop_anim()


## Làm chậm Boss một lúc (né hoàn hảo): đòn đang ra, di chuyển và hồi chiêu đều chậm theo.
func apply_slow(duration: float, scale: float) -> void:
	if _state == State.DEAD:
		return
	_hit_stop.slow(duration, scale)
	_sync_hit_stop_anim()


func _sync_hit_stop_anim() -> void:
	if _anim:
		var base_speed := _time_scale * tactics.windup_factor if _state == State.ATTACK else 1.0
		_anim.speed_scale = base_speed * _hit_stop.current_scale()


func _move_with_hit_stop() -> void:
	if not _hit_stop.active():
		var wish := velocity
		move_and_slide()
		if _state == State.CHASE:
			_step_up(wish)
		return
	var saved_vel := velocity
	velocity *= _hit_stop.current_scale()
	move_and_slide()
	velocity = saved_vel


## Đuổi mà bị mép thềm chặn thì bước lên; không có nó Boss kẹt ở góc giữa bậc thang và thềm.
func _step_up(wish: Vector3) -> void:
	var flat := Vector3(wish.x, 0.0, wish.z)
	if not is_on_wall() or not is_on_floor() or flat.length_squared() < 1.0:
		return
	var up := Vector3.UP * STEP_UP_HEIGHT
	var ahead := flat.normalized() * STEP_UP_REACH
	var raised := global_transform.translated(up)
	if test_move(global_transform, up) or test_move(raised, ahead):
		return
	var landing := KinematicCollision3D.new()
	if test_move(raised.translated(ahead), -up, landing) and landing.get_normal().y > 0.7:
		global_position += up + ahead + landing.get_travel()


# ------------------------------------------------------------ trạng thái & AI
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
	if _aerial_mode and _aerial_land_left <= 0.0 and _chill_left <= 0.0:
		_state = State.AERIAL
		return
	if _aerial_land_left > 0.0:
		_aerial_land_left = maxf(_aerial_land_left - delta, 0.0)

	if tactics.hunt_cover(self, delta, target):
		return
	var ctx := _build_ai_context(target, dist)
	var kiting := tactics.track_kite(delta, dist)
	if tactics.dodge(self, delta, ctx, flat):
		return
	var move := Vector3.ZERO
	var strafe := tactics.orbit(self, delta, get_instance_id() & 255)
	if dist > stop_distance * _scale_ratio * 1.15:
		var desired := flat.normalized()
		if dist < 9.0:
			var tangent := Vector3(-desired.z, 0.0, desired.x) * strafe
			desired = (desired * 0.78 + tangent * 0.45).normalized()
		var steered := BossAI.steer_around_obstacles(global_position, desired, _space_state(), [get_rid()])
		move = steered * (tactics.kite_speed(_speed()) if kiting else _speed())
		_play(&"run" if _phase > 1 else &"walk", 1.0 if _phase > 1 else 1.1)
	elif dist < personal_space * _scale_ratio:
		move = -flat.normalized() * retreat_speed
		_play(&"walk_back" if _has_clip(&"walk_back") else &"walk", 1.0)
	else:
		var tangent := Vector3(-flat.z, 0.0, flat.x).normalized() * strafe
		var steered := BossAI.steer_around_obstacles(global_position, tangent, _space_state(), [get_rid()])
		move = steered * (_speed() * 0.58)
		var strafe_clip := &"strafe_right" if strafe > 0.0 else &"strafe_left"
		_play(strafe_clip if _has_clip(strafe_clip) else &"idle", 1.0)
	if not has_turn():
		move = squad.flank_velocity(self, target, _speed())
		if move.is_zero_approx():
			_play(&"idle")
		else:
			move = BossAI.steer_around_obstacles(global_position, move.normalized(), _space_state(), [get_rid()]) * move.length()
			_play(&"run" if _phase > 1 else &"walk", 1.0 if _phase > 1 else 1.1)
	_apply_move(move, delta)

	_think_left -= delta
	if BossAI.should_reposition(ctx):
		var repo := _find_attack_of_kind(BossAttack.SkillKind.REPOSITION)
		if repo:
			_start_attack(repo, target, flat)
			return
	if tactics.try_punish_cast(self, delta, ctx, target, flat):
		return
	if kiting and _is_facing(flat, 0.55) and tactics.try_gap_close(self, ctx, target, flat):
		return
	if _think_left <= 0.0 and has_turn() and _is_facing(flat, 0.55):
		var chosen := BossAI.choose_skill(attacks, ctx, _last_attack, _repeat_count, _rng.randf())
		if chosen:
			_start_attack(chosen, target, flat)
			if tactics.can_delay(chosen) and _rng.randf() < BossTactics.DELAY_CHANCE:
				_delay_windup()


func _tick_aerial(delta: float, target: Node3D, flat: Vector3, dist: float) -> void:
	if target == null or dist > lose_radius:
		_aerial_mode = false
		sky_grounding.reset()
		_state = State.IDLE
		disengaged.emit()
		return
	if _chill_left > 0.0:
		# Băng Ngục ép Thiên Khôi hạ độ cao.
		_aerial_mode = false
		sky_grounding.reset()
		_aerial_land_left = 2.8
		_state = State.CHASE
		return
	_set_vulnerable(false)
	_set_glow(0.0)
	_face(flat, delta)
	var strafe := tactics.orbit(self, delta, 7)
	var desired_y := maxf(target.global_position.y + 1.8, AERIAL_CRUISE_HEIGHT) + tactics.orbit_height
	velocity.y = clampf((desired_y - global_position.y) * 4.5, -6.0, 6.0)
	var dir := flat.normalized() if dist > 0.1 else Vector3.FORWARD
	var tangent := Vector3(-dir.z, 0.0, dir.x) * strafe
	var orbit_dir := tangent
	if dist > 14.0:
		orbit_dir = (dir * 0.75 + tangent * 0.55).normalized()
	elif dist < 6.5:
		orbit_dir = (-dir * 0.7 + tangent * 0.6).normalized()
	var move := orbit_dir * (_speed() * 1.15)
	if tactics.air_kiting(delta, dist):
		move = dir * (BossTactics.AIR_KITE_SPEED * _chill_multiplier)
	var ctx := _build_ai_context(target, dist)
	_think_left -= delta
	if tactics.dodge(self, delta, ctx, flat):
		return
	if not has_turn():
		move = squad.flank_velocity(self, target, _speed() * 1.15)
	_apply_move(move, delta)
	_play(&"sky_idle" if _has_clip(&"sky_idle") else &"sky_hover", 1.0)
	if tactics.try_punish_cast(self, delta, ctx, target, flat):
		return
	if _think_left <= 0.0 and has_turn() and _is_facing(flat, 0.65):
		var chosen := BossAI.choose_skill(attacks, ctx, _last_attack, _repeat_count, _rng.randf())
		if chosen:
			_start_attack(chosen, target, flat)


func _tick_guard(delta: float, target: Node3D, flat: Vector3) -> void:
	_apply_move(Vector3.ZERO, delta)
	if target:
		_face(flat, delta * 0.65)
	_guard_left -= delta
	if _guard_left <= 0.0:
		guard_changed.emit(false)
		_state = State.CHASE
		_think_left = 0.35


func _tick_staggered(delta: float) -> void:
	_apply_move(Vector3.ZERO, delta)
	_set_vulnerable(true)
	_set_glow(0.0)
	_stagger_left -= delta
	if _stagger_left <= 0.0:
		_poise = 0.0
		_set_vulnerable(false)
		staggered.emit(false)
		_state = State.CHASE
		_think_left = 0.45


func _tick_roar(delta: float) -> void:
	_apply_move(Vector3.ZERO, delta)
	_roar_left -= delta
	_set_glow(0.6 + 0.4 * sin(_roar_left * 14.0))
	if _roar_left <= 0.0:
		health.set_invulnerable(false)
		_set_glow(0.0)
		_set_vulnerable(false)
		if profile and profile.aerial_phase2:
			_aerial_mode = true
			_state = State.AERIAL
		else:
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
		guard_changed.emit(false)
		staggered.emit(false)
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


## Hỗn Chiến "báo thù": gầm vào giai đoạn 2 ở lần đuổi kế tiếp, giữ nguyên máu.
func enrage() -> void:
	if _phase > 1 or health.is_dead:
		return
	_pending_enrage = true


func _start_roar() -> void:
	_pending_enrage = false
	_phase = 2
	_state = State.ROAR
	tactics.dash.cancel()
	_roar_left = roar_duration
	health.set_invulnerable(true)
	_telegraph.clear()
	hitbox.deactivate()
	guard_changed.emit(false)
	_play_clip(&"roar", 1.0)
	phase_changed.emit(2)
	_drop_pads()


func trigger_stagger(duration: float = STAGGER_DURATION) -> void:
	if _state == State.DEAD or _state == State.ROAR:
		return
	hitbox.deactivate()
	_telegraph.clear()
	_set_glow(0.0)
	guard_changed.emit(false)
	_state = State.STAGGERED
	tactics.dash.cancel()
	_stagger_left = duration
	_poise = 0.0
	_set_vulnerable(true)
	staggered.emit(true)
	if _has_clip(&"stagger"):
		_play_clip(&"stagger", 1.0)
	else:
		_play_clip(&"hit_react", 0.7)


func add_poise_damage(amount: float) -> void:
	if not ai_enabled or profile == null or profile.poise_max <= 0.0 or _state == State.STAGGERED or _state == State.ROAR:
		return
	_poise += maxf(amount, 0.0)
	if _poise >= profile.poise_max:
		trigger_stagger(STAGGER_DURATION)


# ------------------------------------------------------------ chiêu đánh & hỗ trợ
func _start_attack(attack: BossAttack, target: Node3D, flat: Vector3) -> void:
	_repeat_count = _repeat_count + 1 if attack == _last_attack else 1
	_last_attack = attack
	_attack = attack
	tactics.begin_attack()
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
	if attack.skill_kind == BossAttack.SkillKind.REPOSITION:
		_reposition_cd = 4.2
	elif attack.skill_kind == BossAttack.SkillKind.SUMMON_HAZARD or attack.skill_kind == BossAttack.SkillKind.BUFF:
		_support_cd = 6.5
	elif attack.skill_kind == BossAttack.SkillKind.GUARD:
		_guard_cd = 8.0
	if attack.melee_enabled:
		_configure_hitbox(attack)
	elif hitbox:
		hitbox.deactivate()
	_jump_point = _jump_target(attack, tactics.jump_aim(attack, target, flat))
	if _has_clip(attack.clip):
		_play_clip(attack.clip, _time_scale)
	else:
		_play_clip(&"slam", _time_scale)


func _delay_windup() -> void:
	tactics.windup_factor = BossTactics.DELAY_FACTOR
	if _anim:
		_anim.speed_scale = _time_scale * tactics.windup_factor


func _tick_attack(delta: float, target: Node3D, flat: Vector3, dist: float) -> void:
	var a := _attack
	if tactics.end_delay(_attack_time, a.hit_times[0]) and _anim:
		_anim.speed_scale = _time_scale
	_attack_time += delta * _time_scale * tactics.windup_factor
	var first_hit := _expected_first_hit(a)
	var last_hit := _hit_base + a.hit_times[a.hit_times.size() - 1] + a.active

	if target and _attack_time < a.turn_until and not _launched:
		_face(flat, delta)
		if a.is_jump():
			_jump_point = _jump_target(a, tactics.jump_aim(a, target, flat))

	_update_movement(a, delta, target, flat, dist, last_hit)
	_update_hits(a, delta, target)
	_update_attack_visuals(a, first_hit, last_hit)
	if _state != State.ATTACK:
		return

	if _attack_time >= last_hit + a.recover and _hit_left <= 0.0 and _hits_enabled:
		_finish_attack(target, flat, dist)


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
		else:
			_apply_move(Vector3.ZERO, delta)
		return
	if a.reposition_velocity != Vector3.ZERO:
		if _attack_time >= a.hit_times[0] * 0.5 and _attack_time <= last_hit:
			var world_v := body.global_basis * a.reposition_velocity
			velocity.x = world_v.x
			velocity.z = world_v.z
		else:
			_apply_move(Vector3.ZERO, delta)
		return
	if a.dash_speed > 0.0 and _attack_time >= a.hit_times[0] and _attack_time <= last_hit:
		var forward := -body.global_basis.z
		forward.y = 0.0
		forward = forward.normalized()
		velocity.x = forward.x * a.dash_speed
		velocity.z = forward.z * a.dash_speed
		if _check_pillar_ram(forward):
			return
		return
	if a.hover_height > 0.0:
		var target_y := _hover_base_y + a.hover_height if _attack_time <= last_hit + a.recover * 0.35 else _hover_base_y
		velocity.y = clampf((target_y - global_position.y) * HOVER_ASCEND_SPEED, -HOVER_DESCEND_SPEED, HOVER_ASCEND_SPEED)
	elif _aerial_mode and target:
		var target_y := maxf(target.global_position.y + 1.8, AERIAL_CRUISE_HEIGHT)
		velocity.y = clampf((target_y - global_position.y) * 4.0, -5.0, 5.0)
	var move := Vector3.ZERO
	if target and dist < personal_space * _scale_ratio:
		move = -flat.normalized() * retreat_speed
	_apply_move(move, delta)


func _check_pillar_ram(forward: Vector3) -> bool:
	for i in get_slide_collision_count():
		var col := get_slide_collision(i).get_collider()
		if col is DestructibleProp and (col as DestructibleProp).is_intact():
			(col as DestructibleProp).shatter(global_position, 15.0)
			ground_impact.emit(global_position, 1.0)
			trigger_stagger(2.8)
			return true
	var space := _space_state()
	if space == null:
		return false
	var from := global_position + Vector3.UP * 1.4
	var query := PhysicsRayQueryParameters3D.create(from, from + forward * (1.85 * _scale_ratio), 1)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return false
	var collider: Object = hit.get("collider")
	if collider is DestructibleProp and (collider as DestructibleProp).is_intact():
		(collider as DestructibleProp).shatter(global_position, 15.0)
		ground_impact.emit(global_position, 1.0)
		trigger_stagger(2.8)
		return true
	return false


func _update_hits(a: BossAttack, delta: float, target: Node3D) -> void:
	if _hits_enabled:
		var rel := _attack_time - _hit_base
		if _next_hit < a.hit_times.size() and rel >= a.hit_times[_next_hit]:
			var dmg := a.damage_for_hit(_next_hit) * (enraged_damage_scale if _phase > 1 else 1.0)
			if a.skill_kind == BossAttack.SkillKind.GUARD:
				_activate_guard(a.support_duration)
				return
			if a.skill_kind == BossAttack.SkillKind.BUFF:
				_activate_buff(a, dmg)
			if a.skill_kind == BossAttack.SkillKind.SUMMON_HAZARD:
				_spawn_attack_hazards(a, dmg, target)
			if a.shockwave_speed > 0.0:
				_spawn_shockwave(a.shockwave_speed, dmg * 0.75)
			if a.melee_enabled:
				hitbox.damage = dmg
				hitbox.activate()
				var slam_pt := Vector3(hitbox.global_position.x, global_position.y, hitbox.global_position.z)
				ground_impact.emit(slam_pt, 0.55 if a.knockback >= 8.0 else 0.45)
				if a.knockback >= 8.0:
					_damage_nearby_props(slam_pt, maxf(a.hit_radius, 2.2) * _scale_ratio, dmg * 1.35, 13.0)
			if a.projectile_count > 0:
				_fire_projectiles(a, dmg)
			if a.skill_kind == BossAttack.SkillKind.REPOSITION and profile and profile.trait_kind == BossProfile.TraitKind.FROST_DOMAIN:
				_spawn_chill_field(global_position)
			tactics.resolve_smash(self)
			attack_struck.emit(a)
			_hit_left = a.active
			_next_hit += 1
	if _hit_left > 0.0:
		_hit_left -= delta * _time_scale
		if _hit_left <= 0.0:
			hitbox.deactivate()


func _activate_guard(dur: float) -> void:
	hitbox.deactivate()
	_telegraph.clear()
	_set_glow(0.0)
	_state = State.GUARD
	_guard_left = maxf(dur, 1.5)
	guard_changed.emit(true)
	tactical_cue.emit(&"guard")
	if _has_clip(&"guard"):
		_play_clip(&"guard", 1.0)


func _activate_buff(a: BossAttack, dmg: float) -> void:
	tactical_cue.emit(&"buff")
	if profile and profile.trait_kind == BossProfile.TraitKind.FROST_DOMAIN:
		_armor_hp = 85.0
	if a.hazard_count > 0 and a.hazard_kind == BossHazard.Kind.SOLAR_ORB:
		_spawn_attack_hazards(a, dmg, _find_target())


func _spawn_shockwave(spd: float, dmg: float) -> void:
	var p := get_parent()
	if p == null:
		return
	var hz := BossHazard.new()
	p.add_child(hz)
	hz.setup_shockwave(self, global_position, dmg, spd, 22.0, danger_color())
	_track_hazard(hz)


func _spawn_chill_field(at: Vector3) -> void:
	var p := get_parent()
	if p == null:
		return
	var hz := BossHazard.new()
	p.add_child(hz)
	hz.setup_chill_field(self, at, 5.8, 6.5, danger_color())
	_track_hazard(hz)


func _spawn_attack_hazards(a: BossAttack, dmg: float, target: Node3D) -> void:
	var p := get_parent()
	if p == null:
		return
	tactical_cue.emit(&"summon")
	var count := maxi(a.hazard_count, 1)
	match a.hazard_kind:
		BossHazard.Kind.FROST_CRYSTAL:
			for i in count:
				var ang := _rng.randf() * TAU
				var offset := Vector3(cos(ang), 0.0, sin(ang)) * _rng.randf_range(5.5, 11.0)
				var hz := BossHazard.new()
				p.add_child(hz)
				hz.setup_frost_crystal(self, global_position + offset, 45.0, dmg, 10.5, glow_color)
				hz.crystal_shattered_by_player.connect(_on_crystal_backlash)
				_track_hazard(hz)
		BossHazard.Kind.SOLAR_ORB:
			for i in count:
				var hz := BossHazard.new()
				p.add_child(hz)
				hz.setup_solar_orb(self, TAU * float(i) / float(count), 3.4, dmg, a.support_duration, glow_color)
				_track_hazard(hz)
		BossHazard.Kind.LIGHT_BEAM_SWEEP:
			var yaw := body.rotation.y
			if target:
				var d := target.global_position - global_position
				yaw = atan2(-d.x, -d.z)
			var hz := BossHazard.new()
			p.add_child(hz)
			hz.setup_light_beam(self, Vector3(global_position.x, 0.0, global_position.z), yaw, 24.0, dmg, 2.8, glow_color)
			_track_hazard(hz)
		_:
			_spawn_shockwave(maxf(a.shockwave_speed, 11.0), dmg)


func _on_crystal_backlash(_crystal: BossHazard, _boss_ref: Boss) -> void:
	if _state == State.DEAD or health == null or health.is_dead:
		return
	health.take_damage(CRYSTAL_BACKLASH_DMG, _find_target())
	add_poise_damage(CRYSTAL_BACKLASH_POISE)


func _track_hazard(hz: BossHazard) -> void:
	_active_hazards.append(hz)
	hz.tree_exited.connect(func() -> void: _active_hazards.erase(hz))


func _clear_boss_hazards() -> void:
	for hz in _active_hazards.duplicate():
		if is_instance_valid(hz):
			hz.queue_free()
	_active_hazards.clear()


func _fire_projectiles(a: BossAttack, dmg: float) -> void:
	var world_parent := get_parent() if get_parent() else get_tree().current_scene
	if world_parent == null:
		return
	var spawn_y := 1.6 * _scale_ratio
	var spawn_pos := body.to_global(Vector3(0.0, spawn_y, -1.0 * _scale_ratio))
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
	var lead := 0.0
	var body_target := tgt as CharacterBody3D
	if body_target:
		lead = BossAI.lead_yaw(spawn_pos, body_target.global_position, body_target.velocity,
			a.projectile_speed, BossTactics.LEAD_STRENGTH, BossTactics.LEAD_MAX_YAW)
	for i in count:
		var yaw := lead if count == 1 else lead + lerpf(-half_spread, half_spread, float(i) / float(count - 1))
		var proj := BossProjectile.new()
		world_parent.add_child(proj)
		proj.style = BossProjectile.style_for_trait(profile.trait_kind if profile else BossProfile.TraitKind.NONE)
		proj.launch(spawn_pos, base_dir.rotated(Vector3.UP, yaw), a.projectile_speed,
			dmg, a.knockback, a.projectile_radius, a.projectile_color, self, tgt, a.projectile_turn_rate)


func _is_airborne() -> bool:
	if _aerial_mode and _state != State.DEAD and _state != State.STAGGERED:
		if _state == State.ATTACK and _attack != null and _attack.is_jump():
			return false
		return true
	return _state == State.ATTACK and _attack != null and _attack.hover_height > 0.0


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
	var floor_y := _hover_base_y if _is_airborne() else global_position.y
	if a.telegraph == BossAttack.TelegraphShape.CIRCLE:
		var center := _jump_point if a.is_jump() else body.to_global(a.telegraph_offset * _scale_ratio)
		if a.is_jump():
			floor_y = _jump_point.y
		_telegraph.show_circle(Vector3(center.x, floor_y, center.z), a.telegraph_radius * _scale_ratio, progress)
	else:
		var origin := body.to_global(a.telegraph_offset * _scale_ratio)
		_telegraph.show_line(Vector3(origin.x, floor_y, origin.z), body.global_rotation.y,
			a.telegraph_length * _scale_ratio, a.telegraph_width * _scale_ratio, progress)


func _configure_hitbox(a: BossAttack) -> void:
	hitbox.position = a.hit_offset * _scale_ratio
	hitbox.knockback = a.knockback
	hitbox.knockback_up = 3.2 if a.knockback >= 8.0 else 0.0
	if a.hit_box_size != Vector3.ZERO:
		_box_shape.size = a.hit_box_size * _scale_ratio
		hitbox_shape.shape = _box_shape
	else:
		_sphere_shape.radius = a.hit_radius * _scale_ratio
		hitbox_shape.shape = _sphere_shape


func _finish_attack(target: Node3D = null, flat: Vector3 = Vector3.ZERO, dist: float = INF) -> void:
	var finished := _attack
	hitbox.deactivate()
	_telegraph.clear()
	_set_glow(0.0)
	_set_vulnerable(false)
	if tactics.try_chain(self, finished, target, flat, dist):
		return
	if finished and finished.id == &"sky_dive" and _aerial_mode:
		_aerial_land_left = BossTactics.DIVE_REST  # Sau bổ nhào, Thiên Khôi nghỉ ngắn dưới đất để Player đánh cận chiến.
	_state = State.AERIAL if (_aerial_mode and _aerial_land_left <= 0.0 and _chill_left <= 0.0) else State.CHASE
	_think_left = _rng.randf_range(think_time_min, think_time_max) / _time_scale
	_play(&"sky_idle" if _state == State.AERIAL and _has_clip(&"sky_idle") else &"idle")


# ------------------------------------------------------------ nội tại & lọc sát thương
func _tick_passive_traits(delta: float, target: Node3D, dist: float) -> void:
	if profile == null:
		return
	if profile.trait_kind == BossProfile.TraitKind.IRON_COLOSSUS and _phase >= 2 and target:
		_heat_tick_acc += delta
		if _heat_tick_acc >= 0.65:
			_heat_tick_acc = 0.0
			if dist <= 3.1 * _scale_ratio and absf(target.global_position.y - global_position.y) < 2.0:
				var hb := target.get_node_or_null("Hurtbox") as Hurtbox
				if hb:
					hb.hit(3.0, Vector3.ZERO, self)


## Lọc sát thương từ Hurtbox: Băng Giáp, giảm sát thương Trụ Băng, Thế Thủ hướng trước & giáp Khổng Lồ.
func filter_incoming_damage(amount: float, source: Node, from_hurtbox: Hurtbox) -> float:
	var dmg := amount
	if _state == State.GUARD and source is Node3D:
		var to_src := (source as Node3D).global_position - global_position
		var dy := to_src.y
		to_src.y = 0.0
		var front := -body.global_basis.z
		front.y = 0.0
		if to_src.length_squared() > 0.001 and front.length_squared() > 0.001:
			var angle := to_src.normalized().angle_to(front.normalized())
			if angle <= deg_to_rad(75.0) and dy < 3.4:
				dmg *= 0.35
				tactical_cue.emit(&"guard")
	if profile and profile.trait_kind == BossProfile.TraitKind.FROST_DOMAIN:
		var crystals := _count_hazards(BossHazard.Kind.FROST_CRYSTAL)
		dmg *= maxf(1.0 - 0.20 * float(crystals), 0.40)
	if profile and profile.trait_kind == BossProfile.TraitKind.IRON_COLOSSUS:
		if from_hurtbox == _core_hurtbox:
			dmg *= (2.0 if (_phase >= 2 or _state == State.STAGGERED) else 1.5)
	if _armor_hp > 0.0:
		if dmg < _armor_hp:
			_armor_hp -= dmg
			return dmg * 0.25
		dmg -= _armor_hp
		_armor_hp = 0.0
		dmg += SHATTER_BONUS_DMG
		add_poise_damage(45.0)
		tactical_cue.emit(&"stagger")
	return dmg


func _on_hitbox_landed(hurt: Hurtbox) -> void:
	var has_sword_parry := hurt != null and hurt.sword_guard != null and hurt.sword_guard.was_parried()
	var has_sword_block := hurt != null and hurt.sword_guard != null and hurt.sword_guard.knockback_blocked()
	if (hurt and hurt.barrier and hurt.barrier.was_parried()) or has_sword_parry:
		_blocked_streak += 1
		add_poise_damage(SwordGuard.PARRY_POISE_DAMAGE if has_sword_parry else 60.0)
		apply_hit_stop(0.08, 0.05)
	elif (hurt and hurt.barrier and hurt.barrier.knockback_blocked()) or has_sword_block:
		_blocked_streak += 1
	else:
		_blocked_streak = 0


## Ghi nhận một nhát nhảy chém đại kiếm; đủ số nhát trên không thì ép Thiên Khôi hạ xuống đất.
func register_jump_slash_hit() -> bool:
	var is_sky_air := profile != null and profile.trait_kind == BossProfile.TraitKind.SKY_SERAPH \
		and _aerial_mode and (_state == State.AERIAL or global_position.y >= 2.0)
	var dur := sky_grounding.register_hit(is_sky_air)
	if dur <= 0.0:
		return false
	_aerial_land_left = maxf(_aerial_land_left, dur)
	if _state == State.AERIAL:
		_state = State.CHASE
	velocity.y = minf(velocity.y, -4.0)
	tactical_cue.emit(&"grounded")
	return true


func _build_ai_context(target: Node3D, flat_dist: float) -> BossAI.Context:
	var ctx := BossAI.Context.new()
	ctx.flat_dist = flat_dist
	ctx.height_diff = target.global_position.y - global_position.y
	ctx.player_flying = target.has_method(&"is_flying") and bool(target.call(&"is_flying"))
	var caster := target.get_node_or_null("Spell") as SpellCaster
	ctx.player_casting = caster != null and caster.is_winding_up()
	var barrier := target.get_node_or_null("Barrier") as Barrier
	ctx.player_shield_up = barrier != null and barrier.is_up()
	ctx.in_player_zone = _is_in_player_burn_zone(target)
	ctx.blocked_streak = _blocked_streak
	ctx.guard_cooldown = _guard_cd
	ctx.reposition_cooldown = _reposition_cd
	ctx.support_cooldown = _support_cd
	ctx.aerial_mode = _aerial_mode
	ctx.phase = _phase
	ctx.active_hazards = tactics.hazard_count(self)
	return ctx


func _is_in_player_burn_zone(target: Node3D) -> bool:
	var arsenal := target.get_node_or_null("ElementalArsenal") as ElementalArsenal
	if arsenal == null:
		return false
	for z in arsenal._burn_zones:
		var origin: Vector3 = z.get("origin", Vector3.ZERO)
		var rad: float = float(z.get("radius", 3.0))
		if Vector2(global_position.x - origin.x, global_position.z - origin.z).length() <= rad + 0.8:
			return true
	return false


func _find_attack_of_kind(kind: int) -> BossAttack:
	for entry in attacks:
		var a := entry as BossAttack
		if a and a.skill_kind == kind and a.min_phase <= _phase:
			return a
	return null


func _count_hazards(kind: int) -> int:
	var n := 0
	for hz in _active_hazards:
		if is_instance_valid(hz) and hz.kind == kind:
			n += 1
	return n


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
	var point := global_position + direction * distance
	point.y = _ground_height(point)
	return point


## Độ cao mặt sàn dưới `at`, để vòng báo nằm trên đất kể cả khi Boss đang bay.
func _ground_height(at: Vector3) -> float:
	var space := _space_state()
	if space == null:
		return at.y
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 30.0, 1 | 16)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	return (hit["position"] as Vector3).y if hit else at.y


func _launch(a: BossAttack, _flat: Vector3) -> void:
	_launched = true
	# Bổ nhào từ trên không rơi lâu hơn nhảy từ đất: tính theo độ cao để đáp đúng vòng báo.
	var height := maxf(global_position.y - _jump_point.y, 0.0)
	var air_time := (a.launch_velocity + sqrt(a.launch_velocity * a.launch_velocity + 2.0 * _gravity * height)) / _gravity
	var offset := _jump_point - global_position
	offset.y = 0.0
	_jump_velocity_xz = offset / air_time
	velocity.y = a.launch_velocity


func _land() -> void:
	_landed = true
	_velocity_stop()
	ground_impact.emit(global_position, 1.0)
	_damage_nearby_props(global_position, 4.4 * _scale_ratio, 50.0, 14.5)
	_hit_base = _attack_time
	_hits_enabled = true


func _damage_nearby_props(origin: Vector3, radius: float, dmg: float, force: float) -> void:
	if not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group(&"destructible_prop"):
		var prop := node as DestructibleProp
		if prop == null or not is_instance_valid(prop) or not prop.is_intact():
			continue
		var flat_d := Vector2(prop.global_position.x - origin.x, prop.global_position.z - origin.z).length()
		if flat_d <= radius + prop.prop_size.x * 0.5:
			prop.apply_impact(dmg, origin, force, glow_color)


func _velocity_stop() -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_jump_velocity_xz = Vector3.ZERO


# ------------------------------------------------------------ tỷ lệ & Multi-Hurtbox
func _sync_body_proportions() -> void:
	var body_col := get_node_or_null("Collision") as CollisionShape3D
	if body_col and body_col.shape is CapsuleShape3D:
		var cap := body_col.shape as CapsuleShape3D
		cap.radius = BASE_CAPSULE_RADIUS * _scale_ratio
		cap.height = BASE_CAPSULE_HEIGHT * _scale_ratio
		body_col.position.y = cap.height * 0.5
	if hurtbox:
		var h_col := hurtbox.get_node_or_null("Shape") as CollisionShape3D
		if h_col and h_col.shape is CapsuleShape3D:
			var h_cap := h_col.shape as CapsuleShape3D
			h_cap.radius = BASE_HURT_RADIUS * _scale_ratio
			h_cap.height = BASE_HURT_HEIGHT * _scale_ratio
			h_col.position.y = h_cap.height * 0.5


func _sync_core_hurtbox(p: BossProfile) -> void:
	if is_instance_valid(_core_attach):
		_core_attach.queue_free()
		_core_attach = null
		_core_hurtbox = null
	if p.core_height <= 0.0 or model == null:
		return
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skel := skeletons[0] as Skeleton3D
	if skel.find_bone(&"Chest") < 0:
		return
	_core_attach = BoneAttachment3D.new()
	_core_attach.name = "CoreAttachment"
	_core_attach.bone_name = &"Chest"
	skel.add_child(_core_attach)
	_core_hurtbox = Hurtbox.new()
	_core_hurtbox.name = "CoreHurtbox"
	_core_hurtbox.collision_layer = 4
	_core_hurtbox.collision_mask = 0
	_core_hurtbox.monitoring = false
	_core_hurtbox.health = health
	var col := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 0.24
	col.shape = sp
	_core_hurtbox.add_child(col)
	_core_hurtbox.position = Vector3(0.0, 0.04, 0.16)
	_core_attach.add_child(_core_hurtbox)


# ------------------------------------------------------------ tiện ích
func get_lock_point() -> Vector3:
	return global_position + Vector3.UP * (1.9 * _scale_ratio)


func _find_target() -> Node3D:
	return get_tree().get_first_node_in_group(&"player") as Node3D


func _space_state() -> PhysicsDirectSpaceState3D:
	return get_world_3d().direct_space_state if get_world_3d() else null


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
		_anim.speed_scale = _time_scale * tactics.windup_factor
	_refresh_overlay()
	if not was_chilled:
		chill_changed.emit(true)


func _clear_chill() -> void:
	var was_chilled := _chill_left > 0.0 or _chill_multiplier < 0.999
	_chill_left = 0.0
	_chill_multiplier = 1.0
	_time_scale = _base_time_scale()
	if _anim and _state == State.ATTACK:
		_anim.speed_scale = _time_scale * tactics.windup_factor
	_refresh_overlay()
	if was_chilled:
		chill_changed.emit(false)


func _base_time_scale() -> float:
	return enraged_time_scale if _phase > 1 else 1.0


## Hỗn Chiến: chỉ BossSquad.MAX_ATTACKERS Boss được ra đòn cùng lúc.
func has_turn() -> bool:
	return squad == null or squad.has_turn(self)


func _apply_move(move: Vector3, delta: float) -> void:
	if squad and _state != State.ATTACK:
		move += squad.separation(self)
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


func _has_clip(clip: StringName) -> bool:
	return _anim != null and _anim.has_animation(clip)


func _play(clip: StringName, speed: float = 1.0) -> void:
	if _anim == null or not _anim.has_animation(clip):
		push_warning("Boss: thiếu clip animation '%s'" % clip)
		return
	_anim.speed_scale = speed
	if _anim.current_animation != clip:
		_anim.play(clip, 0.25)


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


func _refresh_overlay() -> void:
	var overlay: Material = null
	if flash_amount > 0.02 and _flash_overlay:
		_flash_overlay.set_shader_parameter(&"amount", clampf(flash_amount, 0.0, 1.0))
		overlay = _flash_overlay
	elif _glow_amount > 0.02:
		overlay = _overlay
	elif _chill_left > 0.0 and _chill_overlay:
		overlay = _chill_overlay
	else:
		overlay = base_overlay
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


const BODY_RIM := 0.35
const BODY_RIM_TINT := 0.6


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
			if surface < 2:  # viền sáng nhẹ để thân Boss tách khỏi nền tối (mắt giữ nguyên phát sáng)
				mat.rim_enabled = true
				mat.rim = BODY_RIM
				mat.rim_tint = BODY_RIM_TINT
			if surface == 2 and mat.emission_enabled:
				mat.emission = p.eye_color
			mesh.set_surface_override_material(surface, mat)


func _tint_pads(tint: Color) -> void:
	for pad in _pads:
		if not is_instance_valid(pad):
			continue
		for m in pad.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			var mat := StandardMaterial3D.new()
			mat.albedo_color = tint
			mat.metallic = 0.55
			mat.roughness = 0.35
			mat.rim_enabled = true
			mat.rim = 0.55
			mat.rim_tint = 0.5
			mi.material_override = mat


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
		_pending_enrage = true


func _on_damaged(amount: float, source: Node) -> void:
	if model == null or health.is_dead:
		return
	model.scale = _base_scale * 1.05
	create_tween().tween_property(model, "scale", _base_scale, 0.12)
	var tier := ImpactTier.for_damage(amount)
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	flash_amount = tier["flash"]
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "flash_amount", 0.0, HIT_FLASH_TIME)
	add_poise_damage(amount * 0.85)
	if profile and profile.trait_kind == BossProfile.TraitKind.SKY_SERAPH and _aerial_mode and _evade_cd <= 0.0 and _state == State.AERIAL:
		_evade_cd = 4.5
		var side := (-body.global_basis.x if _rng.randf() < 0.5 else body.global_basis.x).normalized()
		velocity += side * 12.0
		if _has_clip(&"sky_dash"):
			_play_clip(&"sky_dash", 1.2)
	var has_super_armor := profile != null and profile.trait_kind == BossProfile.TraitKind.IRON_COLOSSUS
	if _state == State.CHASE and not has_super_armor and source is Node3D:
		var away: Vector3 = global_position - (source as Node3D).global_position
		away.y = 0.0
		if away.length_squared() > 0.0001:
			var push := away.normalized() * float(tier["knockback"])
			velocity.x += push.x
			velocity.z += push.z


func _on_died() -> void:
	_state = State.DEAD
	_aerial_mode = false
	sky_grounding.reset()
	_clear_chill()
	_clear_boss_hazards()
	guard_changed.emit(false)
	staggered.emit(false)
	remove_from_group(&"lock_target")
	hitbox.deactivate()
	_telegraph.clear()
	_set_glow(0.0)
	if hurtbox:
		hurtbox.set_deferred("monitorable", false)
	if _core_hurtbox:
		_core_hurtbox.set_deferred("monitorable", false)
	_play(&"fall")
	defeated.emit()
	if keep_corpse:
		return
	var tween := create_tween()
	tween.tween_interval(3.0)
	tween.tween_property(model, "scale", Vector3.ZERO, 0.6)
	tween.tween_callback(queue_free)
