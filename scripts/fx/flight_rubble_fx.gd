class_name FlightRubbleFx
extends Node
## Đá vụn và vòng lõm trên đất khi bay sát đất, để đọc được tốc độ.
## - Dải đá vụn: hạt tối đứng yên trong thế giới, bộ phát đi theo nhân vật nên đá kéo thành vệt phía sau.
##   Lượng tính bằng FlightFeel.ground_dust_rate (cùng điều kiện với bụi).
## - Vòng lõm: quad mờ dần (FlightFeel.dent_alpha), đặt khi lướt sát đất (`FlightController.dashed`)
##   và khi đáp mạnh (`FlightFx.hard_landing`); tối đa FlightFeel.DENT_MAX vòng cùng tồn tại.
## Chỉ vẽ: dữ liệu mặt đất lấy từ `FlightGroundFx.ground_sampled`.

const RUBBLE_AMOUNT := 64  # trần số hạt
const RUBBLE_LIFETIME := 2.0
const RUBBLE_SIZE := 0.09
const RUBBLE_COLOR := Color(0.07, 0.07, 0.08)
const RUBBLE_LIFT := 0.15  # bộ phát nằm trên mặt đất bấy nhiêu mét
const RUBBLE_EMIT_RADIUS := 0.4
const RUBBLE_SPREAD := 50.0
const RUBBLE_SPEED := Vector2(2.0, 5.0)  # (nhỏ nhất, lớn nhất) m/s
const RUBBLE_GRAVITY := 6.0

const DENT_RADIUS := 1.4
const DENT_LIFT := 0.03  # nâng quad khỏi mặt đất để khỏi nhấp nháy z-fighting
const DENT_COLOR := Color(0.0, 0.0, 0.0)

@export var player: CharacterBody3D
@export var ground_fx: FlightGroundFx
@export var flight: FlightController
@export var flight_fx: FlightFx

var _rubble: GPUParticles3D
var _dent_texture: GradientTexture2D
var _dents: Array = []  # mỗi phần tử: {"node": MeshInstance3D, "material": StandardMaterial3D, "age": float}
var _height: float = -1.0
var _point: Vector3 = Vector3.ZERO
var _normal: Vector3 = Vector3.UP


func _ready() -> void:
	set_process(false)
	if player == null or ground_fx == null:
		push_warning("FlightRubbleFx: chưa gán player hoặc ground_fx.")
		return
	_rubble = _build_rubble()
	_dent_texture = _build_dent_texture()
	ground_fx.ground_sampled.connect(_on_ground_sampled)
	if flight:
		flight.dashed.connect(_on_dashed)
	else:
		push_warning("FlightRubbleFx: chưa gán flight, không có vòng lõm khi lướt.")
	if flight_fx:
		flight_fx.hard_landing.connect(_on_hard_landing)
	else:
		push_warning("FlightRubbleFx: chưa gán flight_fx, không có vòng lõm khi đáp mạnh.")


# ---------------------------------------------------------------- dựng
func _build_rubble() -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = RUBBLE_EMIT_RADIUS
	pm.direction = Vector3.UP
	pm.spread = RUBBLE_SPREAD
	pm.initial_velocity_min = RUBBLE_SPEED.x
	pm.initial_velocity_max = RUBBLE_SPEED.y
	pm.gravity = Vector3(0.0, -RUBBLE_GRAVITY, 0.0)
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = RUBBLE_COLOR
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * RUBBLE_SIZE
	mesh.material = material
	var particles := GPUParticles3D.new()
	particles.top_level = true
	particles.local_coords = false
	particles.emitting = false
	particles.amount = RUBBLE_AMOUNT
	particles.lifetime = RUBBLE_LIFETIME
	particles.process_material = pm
	particles.draw_pass_1 = mesh
	add_child(particles)
	return particles


## Đĩa tối mờ ở giữa, viền đậm rồi tan: nhìn như vòng lõm.
func _build_dent_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 0.8, 0.92, 1.0])
	gradient.colors = PackedColorArray([
		Color(DENT_COLOR, 0.25), Color(DENT_COLOR, 0.4), Color(DENT_COLOR, 0.85),
		Color(DENT_COLOR, 0.3), Color(DENT_COLOR, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


# ---------------------------------------------------------------- signal
func _on_ground_sampled(height: float, point: Vector3, normal: Vector3, speed: float) -> void:
	_height = height
	_point = point
	_normal = normal
	var rate := FlightFeel.ground_dust_rate(height, speed)
	_rubble.emitting = rate > 0.0
	_rubble.amount_ratio = clampf(rate, 0.05, 1.0)
	if height >= 0.0:
		_rubble.global_position = point + Vector3.UP * RUBBLE_LIFT


func _on_dashed() -> void:
	if FlightFeel.dent_wanted(_height):
		_spawn_dent(_point, _normal)


func _on_hard_landing(_fall_speed: float) -> void:
	var normal := player.get_floor_normal()
	_spawn_dent(player.global_position, normal if normal.length_squared() > 0.5 else Vector3.UP)


# ---------------------------------------------------------------- vòng lõm
func _spawn_dent(point: Vector3, normal: Vector3) -> void:
	while _dents.size() >= FlightFeel.DENT_MAX:
		_remove_dent(_dents[0])
	var up := normal.normalized()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = _dent_texture
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.top_level = true
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up)).scaled(Vector3.ONE * DENT_RADIUS * 2.0), point + up * DENT_LIFT)
	_dents.append({"node": node, "material": material, "age": 0.0})
	set_process(true)


func _remove_dent(entry: Dictionary) -> void:
	_dents.erase(entry)
	var node: MeshInstance3D = entry["node"]
	if is_instance_valid(node):
		node.queue_free()


func _process(delta: float) -> void:
	for i in range(_dents.size() - 1, -1, -1):
		var entry: Dictionary = _dents[i]
		entry["age"] += delta
		var alpha := FlightFeel.dent_alpha(entry["age"])
		if alpha <= 0.0:
			_remove_dent(entry)
			continue
		var material: StandardMaterial3D = entry["material"]
		material.albedo_color = Color(1.0, 1.0, 1.0, alpha)
	if _dents.is_empty():
		set_process(false)
