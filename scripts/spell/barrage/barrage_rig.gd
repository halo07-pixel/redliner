class_name BarrageRig
extends Node3D
## Hình ảnh và lịch bắn của Vạn Pháp Trận: đàn vòng phép mọc trên trời, chờ ngắm, rồi mỗi vòng bắn một mũi tia dò mục tiêu.
## Chỉ vẽ và hẹn giờ; sát thương do bên nghe `bolt_hit` quyết (giai đoạn nối vào game dùng Hurtbox.hit).
## Gắn làm con của người thi triển (hệ tọa độ cục bộ: -z là phía trước).

signal bolt_hit(index: int, position: Vector3, damage: float)
signal all_fired
signal dismissed

const SHADER := preload("res://shaders/barrage_circle.gdshader")
const TEXTURE_PATH := "res://assets/spell/barrage_%d.png"
const REVEAL_TIME := 0.7
const FADE_OUT_TIME := 0.8
const HOLD_BREATH_SPEED := 1.6
const FLASH_DECAY := 4.0
const BOLT_SPEED := 38.0
const BOLT_LENGTH := 1.6
const BOLT_WIDTH := 0.09
const BOLT_ARC := 0.18
const BURST_TIME := 0.35
const BURST_SIZE := 1.4
const CENTER_HEIGHT := 1.5

@export var tint: Color = Color(0.45, 0.8, 1.0)
@export var accent: Color = Color(0.95, 1.0, 1.0)

var _circles: Array[BarragePlan.Circle] = []
var _nodes: Array[MeshInstance3D] = []
var _flash: PackedFloat32Array = PackedFloat32Array()
var _materials: Array[ShaderMaterial] = []
var _bolt_mesh: BoxMesh
var _bolt_material: StandardMaterial3D
var _bursts: Array[Dictionary] = []
var _bolts: Array[Dictionary] = []
var _age: float = 0.0
var _level: int = 1
var _seed: int = 0
var _state: int = 0  # 0 rảnh, 1 mọc/chờ, 2 đang bắn, 3 đang tan
var _fire_times: PackedFloat32Array = PackedFloat32Array()
var _fire_clock: float = 0.0
var _next_fire: int = 0
var _target_getter: Callable
var _fade: float = 1.0


func _ready() -> void:
	for v in BarragePlan.VARIANTS:
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("art", ArtTextures.load_mipped(TEXTURE_PATH % v))
		_materials.append(m)
	_bolt_mesh = BoxMesh.new()
	_bolt_mesh.size = Vector3(BOLT_WIDTH, BOLT_WIDTH, BOLT_LENGTH)
	_bolt_material = StandardMaterial3D.new()
	_bolt_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bolt_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_bolt_material.albedo_color = Color(accent.r, accent.g, accent.b, 1.0)
	_bolt_material.emission_enabled = true
	_bolt_material.emission = tint
	_bolt_material.emission_energy_multiplier = 3.0
	_apply_colors()


func _apply_colors() -> void:
	for m in _materials:
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("accent", accent)


## Dựng đàn vòng cho `level` (1..3). Gọi lại thì dựng lại.
func summon(level: int, seed_value: int) -> void:
	clear()
	_level = level
	_seed = seed_value
	_circles = BarragePlan.layout(BarragePlan.circle_count(level), seed_value)
	_apply_colors()
	for i in _circles.size():
		var c: BarragePlan.Circle = _circles[i]
		var node := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(c.size, c.size)
		node.mesh = quad
		node.material_override = _materials[c.variant]
		node.position = c.position
		node.set_instance_shader_parameter("reveal", 0.0)
		node.set_instance_shader_parameter("seed", float(i) * 0.137)
		add_child(node)
		# Mặt vòng hướng về người thi triển rồi nghiêng theo tilt.
		node.look_at(Vector3(0.0, CENTER_HEIGHT, 0.0), Vector3.UP)
		node.rotate_object_local(Vector3.RIGHT, c.tilt.x)
		node.rotate_object_local(Vector3.BACK, c.tilt.z)
		_nodes.append(node)
	_flash.resize(_circles.size())
	_flash.fill(0.0)
	_age = 0.0
	_fade = 1.0
	_state = 1


## Ngắm xong: xả. `target_getter` trả về điểm đích (hệ tọa độ toàn cục) tại thời điểm mỗi mũi bắn.
func unleash(target_getter: Callable) -> void:
	if _state != 1:
		return
	_target_getter = target_getter
	_fire_times = BarragePlan.fire_times(_circles.size(), _seed + 1)
	_fire_clock = 0.0
	_next_fire = 0
	_state = 2


## Hủy hoặc xả xong: tan dần.
func dismiss() -> void:
	if _state == 0 or _state == 3:
		return
	_state = 3
	_age = 0.0


func clear() -> void:
	for n in _nodes:
		n.queue_free()
	_nodes.clear()
	_circles.clear()
	for b in _bolts:
		(b["node"] as Node).queue_free()
	_bolts.clear()
	for b in _bursts:
		(b["node"] as Node).queue_free()
	_bursts.clear()
	_state = 0


func is_busy() -> bool:
	return _state != 0


func circle_total() -> int:
	return _circles.size()


func _process(delta: float) -> void:
	if _state == 0:
		return
	_age += delta
	_update_circles(delta)
	if _state == 2:
		_fire_clock += delta
		while _next_fire < _fire_times.size() and _fire_clock >= _fire_times[_next_fire]:
			_fire(_next_fire)
			_next_fire += 1
		if _next_fire >= _fire_times.size() and _bolts.is_empty() and _bursts.is_empty():
			all_fired.emit()
			dismiss()
	_update_bolts(delta)
	_update_bursts(delta)
	if _state == 3 and _age >= FADE_OUT_TIME:
		clear()
		dismissed.emit()


func _update_circles(delta: float) -> void:
	for i in _nodes.size():
		var c: BarragePlan.Circle = _circles[i]
		var node := _nodes[i]
		var rev := clampf((_age - c.delay) / REVEAL_TIME, 0.0, 1.0)
		rev = ease(rev, -1.8) if rev < 1.0 else 1.0
		if _state == 3:
			rev = 1.0 - clampf((_age - c.delay * 0.4) / FADE_OUT_TIME, 0.0, 1.0)
		node.set_instance_shader_parameter("reveal", rev)
		node.set_instance_shader_parameter("spin", _age * c.spin)
		_flash[i] = maxf(_flash[i] - FLASH_DECAY * delta, 0.0)
		var breath := 0.0
		if _state == 1 and _age > REVEAL_TIME:
			breath = 0.18 * (0.5 + 0.5 * sin(_age * HOLD_BREATH_SPEED + float(i)))
		node.set_instance_shader_parameter("flash", _flash[i] + breath)
		node.position = c.position + Vector3(0.0, sin(_age * 0.7 + float(i) * 1.3) * 0.12, 0.0)


func _fire(index: int) -> void:
	_flash[index] = 1.6
	var origin := to_global(_circles[index].position)
	var target: Vector3 = _target_getter.call() if _target_getter.is_valid() else to_global(Vector3(0, CENTER_HEIGHT, -12))
	var dir := BarragePlan.aim_direction(origin, target, 0.05, index)
	var node := MeshInstance3D.new()
	node.mesh = _bolt_mesh
	node.material_override = _bolt_material
	add_child(node)
	node.global_position = origin
	# Đường bay cong nhẹ về phía mục tiêu (điểm điều khiển lệch ngang theo chỉ số).
	var side := dir.cross(Vector3.UP).normalized() * (BOLT_ARC * origin.distance_to(target)) * (1.0 if index % 2 == 0 else -1.0)
	_bolts.append({"node": node, "start": origin, "ctrl": (origin + target) * 0.5 + side + Vector3.UP * 0.6,
		"end": target, "t": 0.0, "dur": maxf(origin.distance_to(target) / BOLT_SPEED, 0.12), "index": index})


func _update_bolts(delta: float) -> void:
	for i in range(_bolts.size() - 1, -1, -1):
		var b: Dictionary = _bolts[i]
		var t: float = b["t"] + delta / b["dur"]
		var node: Node3D = b["node"]
		var prev := node.global_position
		var s: Vector3 = b["start"]
		var c: Vector3 = b["ctrl"]
		var e: Vector3 = b["end"]
		var tt := minf(t, 1.0)
		var pos := s.lerp(c, tt).lerp(c.lerp(e, tt), tt)
		node.global_position = pos
		if pos.distance_to(prev) > 0.001:
			node.look_at(pos + (pos - prev), Vector3.UP)
		b["t"] = t
		if t >= 1.0:
			node.queue_free()
			_bolts.remove_at(i)
			_spawn_burst(e)
			bolt_hit.emit(b["index"], e, BarragePlan.damage_per_bolt(_level))


func _spawn_burst(at: Vector3) -> void:
	var node := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(BURST_SIZE, BURST_SIZE)
	node.mesh = quad
	node.material_override = _materials[0]
	add_child(node)
	node.global_position = at
	node.set_instance_shader_parameter("reveal", 1.0)
	node.set_instance_shader_parameter("flash", 1.0)
	var cam := get_viewport().get_camera_3d()
	if cam:
		node.look_at(cam.global_position, Vector3.UP)
	_bursts.append({"node": node, "age": 0.0})


func _update_bursts(delta: float) -> void:
	for i in range(_bursts.size() - 1, -1, -1):
		var b: Dictionary = _bursts[i]
		b["age"] += delta
		var k: float = b["age"] / BURST_TIME
		var node: MeshInstance3D = b["node"]
		if k >= 1.0:
			node.queue_free()
			_bursts.remove_at(i)
			continue
		node.scale = Vector3.ONE * (0.4 + k * 1.2)
		node.set_instance_shader_parameter("flash", 1.0 - k)
		node.set_instance_shader_parameter("spin", k * 2.0)
		node.set_instance_shader_parameter("reveal", 1.0 - k * 0.6)
