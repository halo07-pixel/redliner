class_name MotionFx
extends Node
## Hiệu ứng chuyển động của người chơi: vệt gió, ảnh mờ, bụi, rung camera nhẹ, giãn FOV.
## Chỉ nghe signal (Player.rolled / sprint_changed, Health.damaged); không có _process hay
## _physics_process. Hạt và ảnh mờ do node này tự dựng khi chạy, nên scene chỉ cần gán 3 tham chiếu.

# ---------------------------------------------------------------- hằng số chỉnh nhanh
const STREAK_ENABLED := true
const STREAK_COLOR := Color(0.75, 0.88, 1.0, 0.8)
const STREAK_COUNT := 22
const STREAK_LIFETIME := 0.5
const STREAK_SPEED := 9.0

const AFTERIMAGE_ENABLED := true
const AFTERIMAGE_COLOR := Color(0.55, 0.75, 1.0, 0.5)
const AFTERIMAGE_COUNT := 6
const AFTERIMAGE_INTERVAL := 0.07
const AFTERIMAGE_FADE := 0.3

const DUST_ENABLED := true
const DUST_COLOR := Color(0.7, 0.72, 0.78, 0.5)
const DUST_COUNT := 10
const DUST_LIFETIME := 0.5

const IMPACT_ENABLED := true
const IMPACT_COLOR := Color(0.65, 0.67, 0.74, 0.55)
const IMPACT_SPARK_COLOR := Color(1.0, 0.75, 0.4, 0.9)
const IMPACT_DUST_COUNT := 24
const IMPACT_SPARK_COUNT := 10
const IMPACT_LIFETIME := 0.7
const IMPACT_SHAKE := Vector2(0.05, 0.3)  # nhân với strength
const LAND_SHAKE := Vector2(0.01, 0.15)
const LAND_MIN_SPEED := 4.0

const HIT_SPARK_HEIGHT := 1.3  # độ cao tia lửa trên chân boss (m)
const HIT_SPARK_MIN_DAMAGE := 5.0
const HIT_SHAKE := Vector2(0.015, 0.15)  # nhân với hệ số theo sát thương

const SHAKE_ENABLED := true
const SHAKE_ROLL := Vector2(0.03, 0.2)  # (độ lệch m, thời gian s)
const SHAKE_HIT := Vector2(0.03, 0.25)

const FOV_ENABLED := true
const FOV_SPRINT := 8.0
const FOV_ROLL := 10.0
const FOV_IN_TIME := 0.2
const FOV_OUT_TIME := 0.35

@export var player: CharacterBody3D
@export var camera_rig: CameraRig
@export var health: Health

var _streaks: GPUParticles3D
var _dust: GPUParticles3D
var _impact_dust: GPUParticles3D
var _impact_sparks: GPUParticles3D
var _ghost_mesh: CapsuleMesh
var _ghost_material: StandardMaterial3D
var _sprinting: bool = false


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
	if player.has_signal(&"sprint_changed"):
		player.connect(&"sprint_changed", _on_sprint_changed)
	if player.has_signal(&"landed"):
		player.connect(&"landed", _on_landed)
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
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.6, 0.8, 0.3)
	pm.direction = Vector3(0.0, 0.0, 1.0)  # +Z cục bộ; node được xoay để +Z hướng ngược chiều lăn
	pm.spread = 4.0
	pm.initial_velocity_min = STREAK_SPEED * 0.7
	pm.initial_velocity_max = STREAK_SPEED
	pm.gravity = Vector3.ZERO
	pm.particle_flag_align_y = true
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.015, 0.9, 0.015)
	mesh.material = _unshaded_material(STREAK_COLOR)
	_streaks = GPUParticles3D.new()
	_streaks.top_level = true
	_streaks.local_coords = false
	_streaks.one_shot = true
	_streaks.emitting = false
	_streaks.amount = STREAK_COUNT
	_streaks.lifetime = STREAK_LIFETIME
	_streaks.explosiveness = 1.0
	_streaks.process_material = pm
	_streaks.draw_pass_1 = mesh
	add_child(_streaks)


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
	var mesh := SphereMesh.new()
	mesh.radius = 0.07
	mesh.height = 0.14
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = _unshaded_material(DUST_COLOR)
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
	var dust_mesh := SphereMesh.new()
	dust_mesh.radius = 0.14
	dust_mesh.height = 0.28
	dust_mesh.radial_segments = 6
	dust_mesh.rings = 3
	dust_mesh.material = _unshaded_material(IMPACT_COLOR)
	_impact_dust = _make_burst(dust_pm, dust_mesh, IMPACT_DUST_COUNT, IMPACT_LIFETIME)
	var spark_pm := ParticleProcessMaterial.new()
	spark_pm.direction = Vector3.UP
	spark_pm.spread = 60.0
	spark_pm.initial_velocity_min = 3.0
	spark_pm.initial_velocity_max = 7.0
	spark_pm.gravity = Vector3(0.0, -12.0, 0.0)
	spark_pm.particle_flag_align_y = true
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.02, 0.18, 0.02)
	spark_mesh.material = _unshaded_material(IMPACT_SPARK_COLOR)
	_impact_sparks = _make_burst(spark_pm, spark_mesh, IMPACT_SPARK_COUNT, IMPACT_LIFETIME * 0.7)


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
	_ghost_mesh = CapsuleMesh.new()
	_ghost_mesh.radius = 0.3
	_ghost_mesh.height = 1.7
	_ghost_material = _unshaded_material(AFTERIMAGE_COLOR)


# ---------------------------------------------------------------- signal
func _on_rolled() -> void:
	# Hướng lăn: đọc vận tốc ngang ở khung vật lý kế tiếp (lúc phát signal, vận tốc chưa được đặt).
	await get_tree().physics_frame
	if not is_instance_valid(player):
		return
	var dir := Vector3(player.velocity.x, 0.0, player.velocity.z)
	if dir.length_squared() > 0.01:
		_play_streaks(dir.normalized())
	_play_dust(player.global_position)
	if AFTERIMAGE_ENABLED:
		_play_afterimages()
	if SHAKE_ENABLED and camera_rig:
		camera_rig.shake(SHAKE_ROLL.x, SHAKE_ROLL.y)
	if FOV_ENABLED and camera_rig:
		camera_rig.boost_fov(FOV_ROLL, FOV_IN_TIME)
		get_tree().create_timer(0.55).timeout.connect(_restore_fov)


func _on_landed(fall_speed: float) -> void:
	_play_dust(player.global_position)
	if SHAKE_ENABLED and camera_rig:
		camera_rig.shake(LAND_SHAKE.x * clampf(fall_speed / LAND_MIN_SPEED, 1.0, 3.0), LAND_SHAKE.y)


## Nối với signal `ground_impact` của Boss (khai báo connection trong world.tscn).
func on_ground_impact(at: Vector3, strength: float) -> void:
	for burst in [_impact_dust, _impact_sparks]:
		if burst == null:
			continue
		burst.global_position = at + Vector3.UP * 0.1
		burst.restart()
		burst.emitting = true
	if SHAKE_ENABLED and camera_rig:
		camera_rig.shake(IMPACT_SHAKE.x * strength, IMPACT_SHAKE.y)


## Nối với signal `damaged` của Health của Boss (khai báo connection trong world.tscn):
## đánh trúng boss thì bắn tia lửa tại thân boss và rung camera nhẹ, mạnh dần theo sát thương.
func on_boss_damaged(amount: float, _source: Node) -> void:
	if amount < HIT_SPARK_MIN_DAMAGE or _impact_sparks == null:
		return
	var boss := get_tree().get_first_node_in_group(&"enemy") as Node3D
	if boss == null:
		return
	_impact_sparks.global_position = boss.global_position + Vector3.UP * HIT_SPARK_HEIGHT
	_impact_sparks.restart()
	_impact_sparks.emitting = true
	if SHAKE_ENABLED and camera_rig:
		camera_rig.shake(HIT_SHAKE.x * clampf(amount / 20.0, 0.6, 3.0), HIT_SHAKE.y)


func _on_sprint_changed(is_sprinting: bool) -> void:
	_sprinting = is_sprinting
	if FOV_ENABLED and camera_rig:
		if is_sprinting:
			camera_rig.boost_fov(FOV_SPRINT, FOV_IN_TIME)
		else:
			camera_rig.boost_fov(0.0, FOV_OUT_TIME)


func _on_damaged(_amount: float, _source: Node) -> void:
	if SHAKE_ENABLED and camera_rig:
		camera_rig.shake(SHAKE_HIT.x, SHAKE_HIT.y)
	_play_dust(player.global_position)


func _restore_fov() -> void:
	if camera_rig == null:
		return
	camera_rig.boost_fov(FOV_SPRINT if _sprinting else 0.0, FOV_OUT_TIME)


# ---------------------------------------------------------------- phát hiệu ứng
func _play_streaks(direction: Vector3) -> void:
	if _streaks == null:
		return
	var at := player.global_position + Vector3.UP * 0.9
	# Xoay để -Z hướng theo chiều lăn: hạt (bay về +Z cục bộ) trôi ngược lại phía sau.
	_streaks.global_transform = Transform3D(Basis.looking_at(direction, Vector3.UP), at)
	_streaks.restart()
	_streaks.emitting = true


func _play_dust(at: Vector3) -> void:
	if _dust == null:
		return
	_dust.global_position = at + Vector3.UP * 0.1
	_dust.restart()
	_dust.emitting = true


func _play_afterimages() -> void:
	for i in AFTERIMAGE_COUNT:
		if i > 0:
			await get_tree().create_timer(AFTERIMAGE_INTERVAL).timeout
		if not is_instance_valid(player):
			return
		_spawn_ghost(player.global_position + Vector3.UP * 0.85)


func _spawn_ghost(at: Vector3) -> void:
	var ghost := MeshInstance3D.new()
	var mat := _ghost_material.duplicate() as StandardMaterial3D
	ghost.mesh = _ghost_mesh
	ghost.material_override = mat
	ghost.top_level = true
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ghost)
	ghost.global_position = at
	var tween := ghost.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, AFTERIMAGE_FADE)
	tween.tween_callback(ghost.queue_free)
