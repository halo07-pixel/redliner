class_name MotionFx
extends Node
## Hiệu ứng chuyển động của người chơi: vệt gió, ảnh mờ, bụi, rung camera nhẹ, giãn FOV.
## Chỉ nghe signal (Player.rolled / sprint_changed, Health.damaged); không có _process hay
## _physics_process. Hạt và ảnh mờ do node này tự dựng khi chạy, nên scene chỉ cần gán 3 tham chiếu.

# ---------------------------------------------------------------- hằng số chỉnh nhanh
const STREAK_ENABLED := true
const STREAK_COLOR := Color(0.75, 0.88, 1.0, 0.75)
const STREAK_LIFETIME := 0.42
const STREAK_WIDTH := 0.13
## Các dải gió bám theo người khi lăn: vị trí cục bộ so với chân người chơi.
const STREAK_OFFSETS: Array[Vector3] = [
	Vector3(0.0, 1.55, 0.0), Vector3(0.28, 1.1, 0.0), Vector3(-0.28, 0.8, 0.0), Vector3(0.0, 0.4, 0.0)]

const AFTERIMAGE_ENABLED := true
const AFTERIMAGE_COLOR := Color(0.55, 0.75, 1.0, 0.3)
const HEAVY_AFTERIMAGE_COLOR := Color(0.24, 0.22, 0.24, 0.55)
const AFTERIMAGE_COUNT := 5
const AFTERIMAGE_INTERVAL := 0.08
const AFTERIMAGE_FADE := 0.35

const DUST_ENABLED := true
const DUST_COLOR := Color(0.52, 0.48, 0.44, 0.55)
const DUST_PUFF_SIZE := 0.42
const GRAVEL_COUNT := 14
const GRAVEL_LIFETIME := 0.55
const DUST_COUNT := 10
const DUST_LIFETIME := 0.5

const IMPACT_ENABLED := true
const IMPACT_COLOR := Color(0.50, 0.46, 0.43, 0.6)
const IMPACT_PUFF_SIZE := 0.8
const IMPACT_SPARK_COLOR := Color(1.0, 0.75, 0.4, 0.9)
const IMPACT_DUST_COUNT := 24
const IMPACT_SPARK_COUNT := 10
## Chùm hạt dựng sẵn ở mức tối đa; mỗi lần phát chỉnh `amount_ratio` (không tạo lại hạt).
## Đâm tường theo bậc `WallImpactTier`; chạm đất/Boss dùng `IMPACT_*_COUNT` như cũ.
const IMPACT_DUST_MAX := 40
const IMPACT_SPARK_MAX := 16
const IMPACT_LIFETIME := 0.7
const IMPACT_SHAKE := Vector2(0.05, 0.3)  # nhân với strength
const LAND_SHAKE := Vector2(0.01, 0.15)
const LAND_MIN_SPEED := 4.0

const HIT_SPARK_HEIGHT := 1.3  # độ cao tia lửa trên chân boss (m)
const HIT_SPARK_MIN_DAMAGE := 5.0
## Nhiều cú trúng Boss trong cửa sổ này chỉ bắn tia lửa và rung một lần, trừ cú mạnh hơn.
const HIT_FEEDBACK_COALESCE_WINDOW := 0.12  # giây; đặt 0.0 để tắt gom
# Rung khi đánh trúng boss lấy từ ImpactTier (nhẹ / vừa / nặng).

const SHAKE_ENABLED := true
const SHAKE_ROLL := Vector2(0.03, 0.2)  # (độ lệch m, thời gian s)
const SHAKE_HIT := Vector2(0.03, 0.25)
## Bị đánh càng nặng rung càng mạnh (nhân biên độ SHAKE_HIT theo ImpactTier).
const SHAKE_HIT_BY_LEVEL: Array[float] = [1.0, 1.8, 2.8]

const FOV_ENABLED := true
const FOV_SPRINT := 8.0
const FOV_ROLL := 10.0
## Cú lướt trên không: vệt gió rộng hơn từng này lần. FOV khi bay do FlightFx lo theo tốc độ thật.
const DASH_STREAK_SCALE := 2.2
## Mỗi cú lướt: số ảnh mờ, khoảng cách giữa chúng (s) và rung camera nhẹ (độ lệch m, thời gian s).
const DASH_AFTERIMAGES := 4
const DASH_AFTERIMAGE_INTERVAL := 0.06
const DASH_SHAKE := Vector2(0.04, 0.2)
## Đại kiếm: lướt bứt và chạy bứt (không rung liên tục khi chạy, tránh chóng mặt).
const BOOST_FOV := 12.0
const BOOST_SHAKE := Vector2(0.05, 0.15)
const BOOST_KICK := 0.8  # camera tụt lại (m)
const BOOST_KICK_TIME := 0.3
const FOV_RUSH := 10.0
const FOV_CHARGE_COMPRESS := -4.0
const FOV_CHARGE_RELEASE := 6.0
const RUSH_CAMERA_DROP := 0.25  # camera hạ thấp (m) khi chạy bứt
const RUSH_DROP_TIME := 0.25
const BRAKE_SHAKE := Vector2(0.02, 0.15)
const HARD_STOP_SHAKE_SCALE := 0.8
const HEAVY_LAND_DUST_RATIO := 0.55
const HEAVY_LAND_DUST_SCALE := 1.15
const HEAVY_LAND_SHAKE := Vector2(0.045, 0.25)
const CHAIN_AFTERIMAGES := 3
const CHAIN_AFTERIMAGE_INTERVAL := 0.045
const CHAIN_SHAKE_SCALE := 0.85
const CHAIN_FOV_BONUS := 2.0
const CHAIN_FOV_HOLD := 0.42
const CHAIN_TRAIL_HOLD := 0.55
const FOV_IN_TIME := 0.2
const FOV_OUT_TIME := 0.35

@export var player: CharacterBody3D
@export var camera_rig: CameraRig
@export var health: Health

var _streaks: Array[RibbonTrail] = []
var _roll_dust: GPUParticles3D
var _skeleton: Skeleton3D
var _dust: GPUParticles3D
var _step_dust: GPUParticles3D
var _gravel: GPUParticles3D
var _impact_dust: GPUParticles3D
var _impact_sparks: GPUParticles3D
## Gom tia lửa + rung khi trúng Boss dồn dập; công khai để test đếm `accepted` / `dropped`.
var hit_gate := FeedbackGate.new(HIT_FEEDBACK_COALESCE_WINDOW)
var _ghost_material: StandardMaterial3D
var _heavy_ghost_material: StandardMaterial3D
var _sprinting: bool = false
var _rushing: bool = false
var _kick_tween: Tween
var _flight_level: int = 0
var _fov_token: int = 0
var _tilt_token: int = 0
var _trail_token: int = 0
var _last_brake_frame: int = -1


func _ready() -> void:
	if player == null:
		push_warning("MotionFx: chưa gán player.")
		return
	_build_streaks()
	_build_dust()
	_build_ghost()
	_build_impact()
	if player.has_signal(&"rolled"):
		player.connect(&"rolled", _on_rolled)
	if player.has_signal(&"chain_dashed"):
		player.connect(&"chain_dashed", _on_chain_dashed)
	if player.has_signal(&"roll_ended"):
		player.connect(&"roll_ended", _on_roll_ended)
	if player.has_signal(&"sprint_changed"):
		player.connect(&"sprint_changed", _on_sprint_changed)
	if player.has_signal(&"rush_changed"):
		player.connect(&"rush_changed", _on_rush_changed)
		player.connect(&"rush_braked", _on_rush_braked)
	if player.has_signal(&"slide_braked"):
		player.connect(&"slide_braked", _on_slide_braked)
	if player.has_signal(&"hard_stopped"):
		player.connect(&"hard_stopped", _on_hard_stopped)
	if player.has_signal(&"pivoted_180"):
		player.connect(&"pivoted_180", _on_pivoted_180)
	var combat := player.get_node_or_null(^"Combat")
	if combat and combat.has_signal(&"greatsword_charge_changed"):
		combat.connect(&"greatsword_charge_changed", _on_gs_charge_changed)
	if combat and combat.has_signal(&"greatsword_swung"):
		combat.connect(&"greatsword_swung", _on_gs_swung)
	var skills := player.get_node_or_null(^"GreatswordSkills")
	if skills:
		if skills.has_signal(&"skill_used"):
			skills.connect(&"skill_used", _on_gs_skill_used)
		if skills.has_signal(&"black_asta_activated"):
			skills.connect(&"black_asta_activated", _on_black_asta_activated)
	if player.has_signal(&"jump_slash_started"):
		player.connect(&"jump_slash_started", _on_jump_slash_started)
	if player.has_signal(&"flight_speed_changed"):
		player.connect(&"flight_speed_changed", _on_flight_speed_changed)
	if player.has_signal(&"landed"):
		player.connect(&"landed", _on_landed)
	if player.has_signal(&"heavy_landed"):
		player.connect(&"heavy_landed", _on_heavy_landed)
	if player.has_signal(&"flight_wall_impacted"):
		player.connect(&"flight_wall_impacted", _on_flight_wall_impacted)
	var anim := player.get_node_or_null(^"Animator")
	if anim:
		if anim.has_signal(&"foot_planted"):
			anim.connect(&"foot_planted", _on_foot_planted)
		if anim.has_signal(&"weapon_scraped"):
			anim.connect(&"weapon_scraped", _on_weapon_scraped)
	if health:
		health.damaged.connect(_on_damaged)
	else:
		push_warning("MotionFx: chưa gán health, bỏ qua rung khi bị đánh.")


# ---------------------------------------------------------------- dựng hiệu ứng
func _unshaded_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = color
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _build_streaks() -> void:
	if not STREAK_ENABLED:
		return
	for offset in STREAK_OFFSETS:
		var ribbon := RibbonTrail.new()
		ribbon.target = player
		ribbon.offset = offset
		ribbon.color = STREAK_COLOR
		ribbon.max_width = STREAK_WIDTH
		ribbon.lifetime = STREAK_LIFETIME
		add_child(ribbon)
		_streaks.append(ribbon)


func _build_dust() -> void:
	if not DUST_ENABLED:
		return
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.3
	pm.direction = Vector3.UP
	pm.spread = 70.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.6
	pm.gravity = Vector3(0.0, -1.0, 0.0)
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	var mesh := DustFx.soft_mesh(DUST_PUFF_SIZE, DUST_COLOR)
	_gravel = DustFx.gravel(GRAVEL_COUNT, GRAVEL_LIFETIME, 1.8, 4.2)
	_gravel.one_shot = true
	_gravel.explosiveness = 1.0
	add_child(_gravel)
	_dust = GPUParticles3D.new()
	_dust.top_level = true
	_dust.local_coords = false
	_dust.one_shot = true
	_dust.emitting = false
	_dust.amount = DUST_COUNT
	_dust.lifetime = DUST_LIFETIME
	_dust.explosiveness = 1.0
	_dust.process_material = pm
	_dust.draw_pass_1 = mesh
	add_child(_dust)
	# Bụi kéo thành vệt dọc đường lăn: hạt đứng yên trong thế giới, bộ phát đi theo người chơi.
	var trail_pm := pm.duplicate() as ParticleProcessMaterial
	trail_pm.initial_velocity_min = 0.2
	trail_pm.initial_velocity_max = 0.7
	trail_pm.emission_sphere_radius = 0.15
	_roll_dust = GPUParticles3D.new()
	_roll_dust.local_coords = false
	_roll_dust.emitting = false
	_roll_dust.amount = 18
	_roll_dust.lifetime = 0.55
	_roll_dust.process_material = trail_pm
	_roll_dust.draw_pass_1 = mesh
	_roll_dust.position = Vector3(0.0, 0.1, 0.0)
	add_child(_roll_dust)
	var step_pm := pm.duplicate() as ParticleProcessMaterial
	step_pm.emission_sphere_radius = 0.12
	step_pm.initial_velocity_min = 0.4
	step_pm.initial_velocity_max = 1.1
	step_pm.scale_min = 0.45
	step_pm.scale_max = 0.85
	_step_dust = GPUParticles3D.new()
	_step_dust.top_level = true
	_step_dust.local_coords = false
	_step_dust.one_shot = true
	_step_dust.emitting = false
	_step_dust.amount = 8
	_step_dust.lifetime = 0.35
	_step_dust.explosiveness = 1.0
	_step_dust.process_material = step_pm
	_step_dust.draw_pass_1 = mesh
	add_child(_step_dust)


func _build_impact() -> void:
	if not IMPACT_ENABLED:
		return
	var dust_pm := ParticleProcessMaterial.new()
	dust_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	dust_pm.emission_ring_axis = Vector3.UP
	dust_pm.emission_ring_radius = 0.8
	dust_pm.emission_ring_inner_radius = 0.2
	dust_pm.emission_ring_height = 0.1
	dust_pm.direction = Vector3.UP
	dust_pm.spread = 80.0
	dust_pm.initial_velocity_min = 1.5
	dust_pm.initial_velocity_max = 4.0
	dust_pm.gravity = Vector3(0.0, -1.5, 0.0)
	dust_pm.damping_min = 1.0
	dust_pm.damping_max = 2.0
	var dust_mesh := DustFx.soft_mesh(IMPACT_PUFF_SIZE, IMPACT_COLOR)
	_impact_dust = _make_burst(dust_pm, dust_mesh, IMPACT_DUST_MAX, IMPACT_LIFETIME)
	var spark_pm := ParticleProcessMaterial.new()
	spark_pm.direction = Vector3.UP
	spark_pm.spread = 60.0
	spark_pm.initial_velocity_min = 3.0
	spark_pm.initial_velocity_max = 7.0
	spark_pm.gravity = Vector3(0.0, -12.0, 0.0)
	spark_pm.particle_flag_align_y = true
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.014, 0.32, 0.014)  # dài theo vận tốc (align_y)
	spark_mesh.material = _unshaded_material(IMPACT_SPARK_COLOR)
	_impact_sparks = _make_burst(spark_pm, spark_mesh, IMPACT_SPARK_MAX, IMPACT_LIFETIME * 0.7)


func _make_burst(pm: ParticleProcessMaterial, mesh: Mesh, amount: int, lifetime: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.top_level = true
	p.local_coords = false
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = lifetime
	p.explosiveness = 1.0
	p.process_material = pm
	p.draw_pass_1 = mesh
	add_child(p)
	return p


func _build_ghost() -> void:
	if not AFTERIMAGE_ENABLED:
		return
	_skeleton = player.find_child("Skeleton3D", true, false) as Skeleton3D
	_ghost_material = _unshaded_material(AFTERIMAGE_COLOR)
	_heavy_ghost_material = _unshaded_material(HEAVY_AFTERIMAGE_COLOR)


# ---------------------------------------------------------------- signal
func _on_rolled() -> void:
	# Vệt gió bám theo người nên không cần biết hướng lăn; chờ một khung vật lý để vận tốc đã được đặt.
	await get_tree().physics_frame
	if not is_instance_valid(player):
		return
	_play_streaks()
	_play_dust(player.global_position)
	if _roll_dust:
		_roll_dust.emitting = true
	# Dự phòng: nếu cú lăn bị ngắt giữa chừng (ngã, ragdoll) mà không có roll_ended thì vẫn dừng vệt.
	_schedule_stop_roll_trails(0.8)
	if AFTERIMAGE_ENABLED:
		_play_afterimages()
	var boost: bool = player.has_method(&"is_heavy_weapon") and bool(player.call(&"is_heavy_weapon"))
	if boost:
		_fire_burst(player.global_position + Vector3.UP * 0.15, 0.45, 0.65, 1.1)
	if SHAKE_ENABLED and camera_rig:
		var shake := BOOST_SHAKE if boost else SHAKE_ROLL
		camera_rig.shake(shake.x, shake.y)
	if boost and camera_rig:
		_kick_camera()
	if FOV_ENABLED and camera_rig:
		camera_rig.boost_fov(BOOST_FOV if boost else FOV_ROLL, FOV_IN_TIME)
		_schedule_fov_restore(0.55)


func _on_chain_dashed(_dir: Vector3, _step_index: int) -> void:
	if not is_instance_valid(player):
		return
	_play_streaks()
	_play_dust(player.global_position)
	if _roll_dust:
		_roll_dust.emitting = true
	_schedule_stop_roll_trails(CHAIN_TRAIL_HOLD)
	if AFTERIMAGE_ENABLED:
		_play_afterimages(CHAIN_AFTERIMAGES, CHAIN_AFTERIMAGE_INTERVAL)
	if SHAKE_ENABLED and camera_rig:
		camera_rig.shake(BOOST_SHAKE.x * CHAIN_SHAKE_SCALE, BOOST_SHAKE.y)
	if FOV_ENABLED and camera_rig:
		camera_rig.boost_fov(BOOST_FOV + CHAIN_FOV_BONUS, FOV_IN_TIME)
		_schedule_fov_restore(CHAIN_FOV_HOLD)


## Nối với `dashed` của FlightController: ảnh mờ và rung nhẹ mỗi cú lướt (không phát `rolled` giả).
func on_dashed() -> void:
	if AFTERIMAGE_ENABLED:
		_play_afterimages(DASH_AFTERIMAGES, DASH_AFTERIMAGE_INTERVAL)
	if SHAKE_ENABLED and camera_rig:
		camera_rig.shake(DASH_SHAKE.x, DASH_SHAKE.y)


func _on_roll_ended() -> void:
	_trail_token += 1
	_stop_roll_trails()
	_play_dust(player.global_position)


func _stop_roll_trails() -> void:
	if _flight_level == 0:
		for ribbon in _streaks:
			ribbon.stop()
	if _roll_dust:
		_roll_dust.emitting = false


func _on_landed(fall_speed: float) -> void:
	_play_dust(player.global_position)
	if SHAKE_ENABLED and camera_rig:
		camera_rig.shake(LAND_SHAKE.x * clampf(fall_speed / LAND_MIN_SPEED, 1.0, 3.0), LAND_SHAKE.y)


func _on_heavy_landed(world_pos: Vector3, _fall_speed: float) -> void:
	_fire_burst(world_pos + Vector3.UP * 0.1, HEAVY_LAND_DUST_RATIO, 0.0, HEAVY_LAND_DUST_SCALE)
	if SHAKE_ENABLED and camera_rig:
		camera_rig.shake(HEAVY_LAND_SHAKE.x, HEAVY_LAND_SHAKE.y)


func _on_foot_planted(foot_side: StringName, intensity: float) -> void:
	if _step_dust == null or not is_instance_valid(player):
		return
	var bone_name := &"Foot_R" if foot_side == &"left" else &"Foot_L"
	var at := player.global_position + Vector3.UP * 0.06
	if _skeleton:
		var idx := _skeleton.find_bone(bone_name)
		if idx >= 0:
			at = (_skeleton.global_transform * _skeleton.get_bone_global_pose(idx)).origin
			at.y = player.global_position.y + 0.06
	_step_dust.amount_ratio = clampf(intensity, 0.35, 1.0)
	_step_dust.global_position = at
	_step_dust.restart()
	_step_dust.emitting = true


func _on_weapon_scraped(pos: Vector3) -> void:
	_play_dust(pos)


func on_blade_scraped(pos: Vector3) -> void:
	_fire_burst(pos + Vector3.UP * 0.04, 0.22, 0.42, 0.75)


func _on_gs_swung(step: int) -> void:
	if camera_rig == null:
		return
	if FOV_ENABLED and step == 3:
		camera_rig.boost_fov(FOV_CHARGE_RELEASE + 1.5, 0.14)
		_schedule_fov_restore(0.32)
	if SHAKE_ENABLED:
		if step == 0:
			camera_rig.tilt_to(2.8, 0.11)
			_schedule_tilt_restore(0.28)
		elif step == 1:
			camera_rig.tilt_to(-2.8, 0.11)
			_schedule_tilt_restore(0.28)
		elif step >= 2:
			camera_rig.tilt_to(3.6, 0.12)
			_schedule_tilt_restore(0.34)


func _on_gs_skill_used(skill_id: int) -> void:
	if camera_rig == null:
		return
	if skill_id == GreatswordSkills.SkillId.WHIRLWIND:
		if FOV_ENABLED:
			camera_rig.boost_fov(4.5, 0.16)
			_schedule_fov_restore(0.56)
		if SHAKE_ENABLED:
			camera_rig.tilt_to(-3.8, 0.16)
			_schedule_tilt_restore(0.54)
	elif skill_id == GreatswordSkills.SkillId.THRUST:
		if FOV_ENABLED:
			camera_rig.boost_fov(-3.5, 0.10)
			if is_inside_tree():
				var tk := _fov_token + 1
				_fov_token = tk
				get_tree().create_timer(0.13).timeout.connect(func() -> void:
					if is_instance_valid(camera_rig) and tk == _fov_token:
						camera_rig.boost_fov(7.5, 0.12)
						_schedule_fov_restore(0.28))
		if SHAKE_ENABLED:
			camera_rig.tilt_to(4.6, 0.14)
			_schedule_tilt_restore(0.42)


func _on_black_asta_activated(_origin: Vector3) -> void:
	if camera_rig == null:
		return
	if FOV_ENABLED:
		camera_rig.boost_fov(5.5, 0.12)
		_schedule_fov_restore(0.36)
	if SHAKE_ENABLED:
		camera_rig.tilt_to(-3.4, 0.12)
		_schedule_tilt_restore(0.34)


func _on_jump_slash_started(_target: Node3D) -> void:
	if camera_rig == null:
		return
	if FOV_ENABLED:
		camera_rig.boost_fov(6.0, 0.14)
		_schedule_fov_restore(0.35)
	if SHAKE_ENABLED:
		camera_rig.tilt_to(4.2, 0.13)
		_schedule_tilt_restore(0.35)


func _schedule_tilt_restore(delay: float) -> void:
	_tilt_token += 1
	if not is_inside_tree():
		return
	var token := _tilt_token
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		if token == _tilt_token and is_instance_valid(camera_rig):
			camera_rig.tilt_to(0.0, 0.24))


## Nối với signal `ground_impact` của Boss (khai báo connection trong world.tscn).
func on_ground_impact(at: Vector3, strength: float) -> void:
	_emit_impact_burst(at + Vector3.UP * 0.1, strength)


func _on_flight_wall_impacted(world_pos: Vector3, normal: Vector3, impact_speed: float) -> void:
	var tier := WallImpactTier.for_speed(impact_speed)
	if tier.is_empty():
		return
	var at := world_pos + normal * 0.12
	_fire_burst(at, float(tier["dust"]), float(tier["sparks"]), float(tier["dust_scale"]))
	if SHAKE_ENABLED and camera_rig:
		var shake: Vector2 = tier["shake"]
		camera_rig.shake(shake.x, shake.y)
	var tint := WallChipSpawner.DEFAULT_TINT
	var seed_value := int(absf(world_pos.x * 19.0 + world_pos.z * 7.0)) + int(tier["level"]) * 101
	if player and player.get_parent():
		WallChipSpawner.spawn(player.get_parent(), world_pos + normal * 0.1, normal,
			int(tier["chips"]), float(tier["power"]), tint, seed_value)


func _emit_impact_burst(at: Vector3, strength: float) -> void:
	_fire_burst(at, float(IMPACT_DUST_COUNT) / float(IMPACT_DUST_MAX),
		float(IMPACT_SPARK_COUNT) / float(IMPACT_SPARK_MAX), 1.0)
	if SHAKE_ENABLED and camera_rig:
		camera_rig.shake(IMPACT_SHAKE.x * strength, IMPACT_SHAKE.y)


## Phát bụi + tia lửa tại `at`: `dust_ratio`/`spark_ratio` là tỉ lệ so với mức tối đa dựng sẵn.
func _fire_burst(at: Vector3, dust_ratio: float, spark_ratio: float, dust_scale: float) -> void:
	if _impact_dust:
		var dust_pm := _impact_dust.process_material as ParticleProcessMaterial
		if dust_pm:
			dust_pm.scale_min = dust_scale
			dust_pm.scale_max = dust_scale
		_impact_dust.amount_ratio = clampf(dust_ratio, 0.0, 1.0)
	if _impact_sparks:
		_impact_sparks.amount_ratio = clampf(spark_ratio, 0.0, 1.0)
	if dust_ratio > 0.0:
		_play_gravel(at, dust_ratio)
	for burst in [_impact_dust, _impact_sparks]:
		if burst == null:
			continue
		burst.global_position = at
		burst.restart()
		burst.emitting = true


## Nối với signal `damaged` của Health của Boss (khai báo connection trong world.tscn):
## đánh trúng boss thì bắn tia lửa tại thân boss và rung camera nhẹ, mạnh dần theo sát thương.
func on_boss_damaged(amount: float, _source: Node) -> void:
	if amount < HIT_SPARK_MIN_DAMAGE or _impact_sparks == null:
		return
	var boss := get_tree().get_first_node_in_group(&"enemy") as Node3D
	if boss == null:
		return
	var boss_health := (boss as Boss).health if boss is Boss else null
	if boss_health and boss_health.last_damage_is_tick:
		return  # nhịp sát thương lặp không bắn tia lửa/rung như một cú đánh (và không ăn cửa sổ gom)
	if not hit_gate.allow(FeedbackGate.now_seconds(), amount):
		return
	_impact_sparks.amount_ratio = float(IMPACT_SPARK_COUNT) / float(IMPACT_SPARK_MAX)
	_impact_sparks.global_position = boss.global_position + Vector3.UP * HIT_SPARK_HEIGHT
	_impact_sparks.restart()
	_impact_sparks.emitting = true
	if SHAKE_ENABLED and camera_rig:
		var tier_shake: Vector2 = ImpactTier.for_damage(amount)["shake"]
		camera_rig.shake(tier_shake.x, tier_shake.y)


func _on_sprint_changed(is_sprinting: bool) -> void:
	_sprinting = is_sprinting
	if FOV_ENABLED and camera_rig:
		_fov_token += 1
		camera_rig.boost_fov(_motion_fov(), FOV_IN_TIME if is_sprinting else FOV_OUT_TIME)


## 0 = bay thường, 1 = bay nhanh, 2 = đang lướt (vệt gió đậm hơn), 3 = tăng tốc (giữ Q sau cú lướt).
func _on_flight_speed_changed(level: int) -> void:
	var was_dashing := _flight_level == 2
	_flight_level = level
	if level == 2 or was_dashing:
		var dashing := level == 2
		for ribbon in _streaks:
			ribbon.max_width = STREAK_WIDTH * (DASH_STREAK_SCALE if dashing else 1.0)
	if level == 0:
		_stop_roll_trails()
	elif level == 2 or not was_dashing:
		_play_streaks()
	if FOV_ENABLED and camera_rig:
		_fov_token += 1
		camera_rig.boost_fov(_motion_fov(), FOV_OUT_TIME if level == 0 else FOV_IN_TIME)


## FOV cộng thêm đúng với trạng thái đang di chuyển.
func _motion_fov() -> float:
	if _rushing:
		return FOV_RUSH
	return FOV_SPRINT if _sprinting else 0.0


func _kick_camera() -> void:
	if _kick_tween:
		_kick_tween.kill()
	camera_rig.back_offset = BOOST_KICK
	_kick_tween = create_tween()
	_kick_tween.tween_property(camera_rig, "back_offset", 0.0, BOOST_KICK_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _on_rush_changed(is_rushing: bool) -> void:
	_rushing = is_rushing
	if camera_rig:
		var tween := create_tween()
		tween.tween_property(camera_rig, "height_drop", RUSH_CAMERA_DROP if is_rushing else 0.0, RUSH_DROP_TIME)
		if FOV_ENABLED:
			_fov_token += 1
			camera_rig.boost_fov(_motion_fov(), FOV_IN_TIME if is_rushing else FOV_OUT_TIME)
	if is_rushing:
		_stop_roll_trails()  # vệt gió của cú lướt không kéo sang chạy bứt: thành vạch che người


func _on_rush_braked() -> void:
	_play_brake_fx(player.global_position)


func _on_slide_braked(pos: Vector3, _dir: Vector3) -> void:
	_play_brake_fx(pos)


func _on_hard_stopped(pos: Vector3, _dir: Vector3, _speed: float) -> void:
	_play_brake_fx(pos, HARD_STOP_SHAKE_SCALE)


func _on_pivoted_180(_new_dir: Vector3) -> void:
	if is_instance_valid(player):
		_play_dust(player.global_position)


func _play_brake_fx(at: Vector3, shake_scale: float = 1.0) -> void:
	_play_dust(at)
	var frame := Engine.get_physics_frames()
	if SHAKE_ENABLED and camera_rig and frame != _last_brake_frame:
		_last_brake_frame = frame
		camera_rig.shake(BRAKE_SHAKE.x * shake_scale, BRAKE_SHAKE.y)


func _on_gs_charge_changed(active: bool) -> void:
	if not FOV_ENABLED or camera_rig == null:
		return
	if active:
		_fov_token += 1
		camera_rig.boost_fov(FOV_CHARGE_COMPRESS, 0.22)
	else:
		camera_rig.boost_fov(FOV_CHARGE_RELEASE, 0.12)
		_schedule_fov_restore(0.26)


func _on_damaged(amount: float, _source: Node) -> void:
	var health := player.get_node_or_null(^"Health") as Health
	if health and health.last_damage_is_tick:
		return
	if SHAKE_ENABLED and camera_rig:
		camera_rig.shake(SHAKE_HIT.x * SHAKE_HIT_BY_LEVEL[ImpactTier.level_for(amount)], SHAKE_HIT.y)
	_play_dust(player.global_position)


func _restore_fov() -> void:
	if camera_rig == null:
		return
	camera_rig.boost_fov(_motion_fov(), FOV_OUT_TIME)


func _schedule_fov_restore(delay: float) -> void:
	_fov_token += 1
	if not is_inside_tree():
		return
	var token := _fov_token
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		if token == _fov_token:
			_restore_fov())


func _schedule_stop_roll_trails(delay: float) -> void:
	_trail_token += 1
	if not is_inside_tree():
		return
	var token := _trail_token
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		if token == _trail_token:
			_stop_roll_trails())


# ---------------------------------------------------------------- phát hiệu ứng
func _play_streaks() -> void:
	for ribbon in _streaks:
		ribbon.start()


func _play_gravel(at: Vector3, ratio: float) -> void:
	if _gravel == null:
		return
	_gravel.global_position = at
	_gravel.amount_ratio = clampf(ratio, 0.2, 1.0)
	_gravel.restart()
	_gravel.emitting = true


func _play_dust(at: Vector3) -> void:
	_play_gravel(at + Vector3.UP * 0.05, 0.6)
	if _dust == null:
		return
	_dust.global_position = at + Vector3.UP * 0.1
	_dust.restart()
	_dust.emitting = true


func _play_afterimages(count: int = AFTERIMAGE_COUNT, interval: float = AFTERIMAGE_INTERVAL) -> void:
	for i in count:
		if i > 0:
			await get_tree().create_timer(interval).timeout
		if not is_instance_valid(player):
			return
		_spawn_ghost(player.global_position + Vector3.UP * 0.85)


## Ảnh mờ là bản chụp đúng dáng người ở khoảnh khắc đó (sao chép bộ xương đang tạo dáng + lưới),
## rồi mờ dần, thay cho viên nhộng đứng yên trước đây.
func _spawn_ghost(_at: Vector3) -> void:
	if _skeleton == null or not is_instance_valid(_skeleton):
		return
	var is_heavy := player != null and player.has_method(&"is_heavy_weapon") and bool(player.call(&"is_heavy_weapon"))
	var base_mat := _heavy_ghost_material if is_heavy and _heavy_ghost_material else _ghost_material
	var copy := _skeleton.duplicate(0) as Skeleton3D
	for child in copy.get_children():
		if not (child is MeshInstance3D or child is BoneAttachment3D):
			copy.remove_child(child)
			child.queue_free()
	var mat := base_mat.duplicate() as StandardMaterial3D
	for mesh_node in copy.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh_node as MeshInstance3D
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	copy.top_level = true
	add_child(copy)
	copy.global_transform = _skeleton.global_transform
	var tween := copy.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, AFTERIMAGE_FADE)
	tween.tween_callback(copy.queue_free)
