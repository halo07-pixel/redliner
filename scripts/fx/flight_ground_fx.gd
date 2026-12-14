class_name FlightGroundFx
extends Node
## Bay sát đất: bụi cuốn lên thành rãnh phía sau. Tia thẳng xuống từ chân nhân vật; lượng bụi tính ở
## FlightFeel.ground_dust_rate (có test). Hạt đứng yên trong thế giới, bộ phát đi theo nhân vật nên bụi
## kéo thành vệt. Chỉ chạy khi đang bay.
## Mỗi khung vật lý báo kết quả tia qua `ground_sampled` để bóng đổ và mảnh vỡ (FlightShadowFx, FlightRubbleFx) dùng chung.

## height < 0 = không có mặt đất trong tầm tia (point/normal khi đó vô nghĩa); speed = tốc độ bay (m/s).
signal ground_sampled(height: float, point: Vector3, normal: Vector3, speed: float)

const WORLD_MASK := 1  # lớp vật lý của địa hình (cùng AIM_MASK ở FlightAim)
const RAY_START_UP := 0.5  # bắt đầu tia cao hơn chân bấy nhiêu mét để không kẹt trong nền
const DUST_COLOR := Color(0.7, 0.72, 0.78, 0.5)
const DUST_AMOUNT := 36
const DUST_LIFETIME := 0.8
const DUST_RADIUS := 0.1
const DUST_LIFT := 0.1  # bộ phát nằm trên mặt đất bấy nhiêu mét
const EMIT_RADIUS := 0.35
const DUST_DIRECTION_SPREAD := 55.0

@export var player: CharacterBody3D

var _flying: bool = false
var _dust: GPUParticles3D


func _ready() -> void:
	set_physics_process(false)
	if player == null:
		push_warning("FlightGroundFx: chưa gán player.")
		return
	_dust = _build_dust()
	player.connect(&"flight_changed", _on_flight_changed)


func _build_dust() -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = EMIT_RADIUS
	pm.direction = Vector3.UP
	pm.spread = DUST_DIRECTION_SPREAD
	pm.initial_velocity_min = 0.3
	pm.initial_velocity_max = 1.4
	pm.gravity = Vector3(0.0, -0.8, 0.0)
	pm.damping_min = 0.5
	pm.damping_max = 1.5
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = DUST_COLOR
	var mesh := SphereMesh.new()
	mesh.radius = DUST_RADIUS
	mesh.height = DUST_RADIUS * 2.0
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = material
	var particles := GPUParticles3D.new()
	particles.top_level = true
	particles.local_coords = false
	particles.emitting = false
	particles.amount = DUST_AMOUNT
	particles.lifetime = DUST_LIFETIME
	particles.process_material = pm
	particles.draw_pass_1 = mesh
	add_child(particles)
	return particles


func _on_flight_changed(flying: bool) -> void:
	_flying = flying
	set_physics_process(flying)
	if not flying:
		_dust.emitting = false
		ground_sampled.emit(-1.0, Vector3.ZERO, Vector3.UP, 0.0)


func _physics_process(_delta: float) -> void:
	var from := player.global_position + Vector3.UP * RAY_START_UP
	var to := player.global_position - Vector3.UP * FlightFeel.SHADOW_MAX_HEIGHT
	var query := PhysicsRayQueryParameters3D.create(from, to, WORLD_MASK)
	query.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	var height := -1.0
	var point := Vector3.ZERO
	var normal := Vector3.UP
	if not hit.is_empty():
		point = hit["position"]
		normal = hit["normal"]
		height = player.global_position.y - point.y
		_dust.global_position = point + Vector3.UP * DUST_LIFT
	var speed := player.velocity.length()
	ground_sampled.emit(height, point, normal, speed)
	var rate := FlightFeel.ground_dust_rate(height, speed)
	_dust.emitting = rate > 0.0
	_dust.amount_ratio = clampf(rate, 0.05, 1.0)
