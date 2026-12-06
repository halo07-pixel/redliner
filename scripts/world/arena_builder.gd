class_name ArenaBuilder
extends Node3D
## Dựng đấu trường bằng khối đơn giản khi chạy: nền đá tròn có viền, cột đá và mảnh vỡ quanh sân,
## núi xa làm điểm tựa (xa hơn thì nhạt hơn, như sương xa), đuốc ấm, và đèn viền lạnh cho nhân vật.
## Không có logic chơi: chỉ dựng hình/va chạm tĩnh. Mọi thông số là biến @export.

@export var center: Vector3 = Vector3(0.0, 0.0, -6.0)
@export_range(10.0, 40.0, 0.5) var arena_radius: float = 24.0
@export_range(0, 20) var pillar_count: int = 10
@export_range(14.0, 40.0, 0.5) var pillar_ring_radius: float = 21.0
@export_range(0, 24) var mountain_count: int = 16
@export var mountain_ring_radius: Vector2 = Vector2(170.0, 260.0)
@export var seed_value: int = 7

const STONE := Color(0.55, 0.56, 0.62)
const FLOOR := Color(0.62, 0.63, 0.69)
const MOUNTAIN_NEAR := Color(0.16, 0.21, 0.32)
const MOUNTAIN_FAR := Color(0.34, 0.44, 0.62)  # trùng màu đường chân trời của bầu trời
const TORCH_COLOR := Color(1.0, 0.62, 0.30)
const RIM_COLOR := Color(0.55, 0.75, 1.0)
const RIM_ENERGY := 0.5

var _rng := RandomNumberGenerator.new()
var _stone_material: StandardMaterial3D
var _torch_tweens: Array[Tween] = []


func _ready() -> void:
	_rng.seed = seed_value
	_stone_material = _make_stone_material(STONE)
	_build_floor()
	_build_pillars()
	_build_mountains()
	_build_rim_light()


func _make_stone_material(color: Color) -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.04
	var texture := NoiseTexture2D.new()
	texture.noise = noise
	texture.seamless = true
	texture.width = 256
	texture.height = 256
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = texture
	mat.roughness = 0.92
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.35, 0.35, 0.35)
	return mat


func _build_floor() -> void:
	var disc := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = arena_radius
	mesh.bottom_radius = arena_radius
	mesh.height = 0.2
	mesh.radial_segments = 64
	disc.mesh = mesh
	disc.material_override = _make_stone_material(FLOOR)
	disc.position = center + Vector3(0.0, -0.08, 0.0)  # mặt trên cao hơn nền 0,02 m
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)
	# Viền đá thấp quanh sân để mắt thấy ranh giới.
	var rim := MeshInstance3D.new()
	var rim_mesh := CylinderMesh.new()
	rim_mesh.top_radius = arena_radius + 0.8
	rim_mesh.bottom_radius = arena_radius + 0.8
	rim_mesh.height = 0.5
	rim_mesh.radial_segments = 64
	rim.mesh = rim_mesh
	rim.material_override = _stone_material
	rim.position = center + Vector3(0.0, -0.2, 0.0)
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rim)


func _build_pillars() -> void:
	for i in pillar_count:
		var angle := TAU * (float(i) + _rng.randf_range(-0.25, 0.25)) / float(pillar_count)
		var radius := pillar_ring_radius + _rng.randf_range(-1.2, 1.5)
		var broken := _rng.randf() < 0.4
		var height := _rng.randf_range(3.0, 5.0) if broken else _rng.randf_range(7.0, 10.0)
		var width := _rng.randf_range(0.8, 1.2)
		var at := center + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		_add_pillar(at, width, height, angle)
		if broken:
			_add_rubble(at, angle)
		elif i % 3 == 0:
			_add_torch(at + Vector3(-cos(angle), 0.0, -sin(angle)) * (width + 0.4), 2.4)


func _add_pillar(at: Vector3, width: float, height: float, angle: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = at
	body.rotation.y = angle
	add_child(body)
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width * 2.0, height, width * 2.0)
	mesh_instance.mesh = mesh
	mesh_instance.material_override = _stone_material
	mesh_instance.position.y = height * 0.5
	body.add_child(mesh_instance)
	# Đế và đầu cột rộng hơn một chút để không trông như hộp trơn.
	for y in [0.2, height - 0.2]:
		var cap := MeshInstance3D.new()
		var cap_mesh := BoxMesh.new()
		cap_mesh.size = Vector3(width * 2.5, 0.4, width * 2.5)
		cap.mesh = cap_mesh
		cap.material_override = _stone_material
		cap.position.y = y
		body.add_child(cap)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width * 2.0, height, width * 2.0)
	shape.shape = box
	shape.position.y = height * 0.5
	body.add_child(shape)


func _add_rubble(at: Vector3, angle: float) -> void:
	for k in 3:
		var block := StaticBody3D.new()
		block.collision_layer = 1
		var offset := Vector3(_rng.randf_range(-2.5, 2.5), 0.0, _rng.randf_range(-2.5, 2.5))
		block.position = at + offset
		block.rotation = Vector3(0.0, _rng.randf() * TAU + angle, 0.0)
		var size := Vector3(_rng.randf_range(0.6, 1.4), _rng.randf_range(0.4, 0.9), _rng.randf_range(0.6, 1.4))
		var mesh_instance := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh_instance.mesh = mesh
		mesh_instance.material_override = _stone_material
		mesh_instance.position.y = size.y * 0.5
		block.add_child(mesh_instance)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		shape.position.y = size.y * 0.5
		block.add_child(shape)
		add_child(block)


## Đuốc: bóng lửa phát sáng cộng đèn ấm nhấp nháy bằng Tween (không dùng _process).
func _add_torch(at: Vector3, height: float) -> void:
	var flame := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.18
	mesh.height = 0.36
	flame.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = TORCH_COLOR
	flame.material_override = mat
	flame.position = at + Vector3(0.0, height, 0.0)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = TORCH_COLOR
	light.omni_range = 11.0
	light.light_energy = 2.0
	light.shadow_enabled = false
	flame.add_child(light)
	var tween := create_tween().set_loops()
	tween.tween_property(light, "light_energy", _rng.randf_range(1.4, 1.8), _rng.randf_range(0.18, 0.3))
	tween.tween_property(light, "light_energy", _rng.randf_range(2.1, 2.6), _rng.randf_range(0.18, 0.3))
	_torch_tweens.append(tween)


func _build_mountains() -> void:
	for i in mountain_count:
		var angle := TAU * (float(i) + _rng.randf_range(-0.3, 0.3)) / float(mountain_count)
		var distance := _rng.randf_range(mountain_ring_radius.x, mountain_ring_radius.y)
		# Xa hơn thì nhạt dần về màu đường chân trời (phối cảnh khí quyển).
		var haze := inverse_lerp(mountain_ring_radius.x, mountain_ring_radius.y, distance)
		var mesh := CylinderMesh.new()
		mesh.top_radius = _rng.randf_range(0.0, 6.0)
		mesh.bottom_radius = _rng.randf_range(35.0, 70.0)
		mesh.height = _rng.randf_range(45.0, 95.0)
		mesh.radial_segments = 7
		var mountain := MeshInstance3D.new()
		mountain.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = MOUNTAIN_NEAR.lerp(MOUNTAIN_FAR, haze * 0.8 + 0.1)
		mountain.material_override = mat
		mountain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mountain.position = center + Vector3(cos(angle) * distance, mesh.height * 0.5 - 2.0, sin(angle) * distance)
		mountain.rotation.y = _rng.randf() * TAU
		add_child(mountain)


## Đèn viền lạnh chiếu từ phía boss về phía camera: viền sáng quanh hai nhân vật, tách khỏi nền.
func _build_rim_light() -> void:
	var rim := DirectionalLight3D.new()
	rim.light_color = RIM_COLOR
	rim.light_energy = RIM_ENERGY
	rim.shadow_enabled = false
	add_child(rim)
	rim.look_at_from_position(Vector3.ZERO, Vector3(0.0, -0.35, 1.0), Vector3.UP)
