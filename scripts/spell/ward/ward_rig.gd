class_name WardRig
extends Node3D
## Hình ảnh kết giới Thất Tinh: MỘT mặt phẳng đứng trước mặt nhân vật, gồm 1/3/7 layer xếp song song theo chiều sâu
## (xoay ngược chiều nhau). Không có vỏ cầu, không có vòng dưới chân. Layer ngoài cùng (xa người nhất) vỡ trước.
## Chỉ nghe signal của Barrier và hỏi hướng chắn của nó. Gắn làm con của nhân vật (gốc ở chân).

const SHADER := preload("res://shaders/barrage_circle.gdshader")
const TEXTURE_PATH := "res://assets/spell/ward_%d.png"
const LAYER_DIAMETER := 2.4
const INNER_SCALE := 0.78
const DISC_DISTANCE := 1.2
const DISC_HEIGHT := 1.25
const LAYER_SPIN_BASE := 0.5
const LAYER_SPIN_STEP := 0.12
const LAYER_INTENSITY := 0.6
## Nhiều layer cộng sáng chồng nhau nên mỗi layer mờ đi theo số layer: brightness = LAYER_BRIGHTNESS / count^LAYER_BRIGHTNESS_EXP.
const LAYER_BRIGHTNESS := 1.1
const LAYER_BRIGHTNESS_EXP := 0.38
const GLOW_NEAR := 0.2
const GLOW_FAR := 0.08
const RISE_STEP := 0.09
const RISE_TIME := 0.45
const FALL_TIME := 0.7
const FALL_STAGGER := 0.06
const BREAK_TIME := 0.45
const BREAK_SCALE := 0.55
const BREAK_FLASH := 1.4
const SLIDE_RATE := 8.0
const FLASH_DECAY := 3.5
const HIT_FLASH := 1.8
const UPGRADE_FLASH := 1.5
const RIPPLE_TIME := 0.65
const RIPPLE_REACH := 0.9
const FACE_RATE := 10.0
const SHARD_AMOUNT := 16
const SHARD_LIFETIME := 0.6
const SHARD_SPEED_MIN := 1.2
const SHARD_SPEED_MAX := 3.2
const SHARD_SIZE := 0.05

@export var tint: Color = Color(1.0, 0.78, 0.3)
@export var accent: Color = Color(1.0, 0.97, 0.8)

class Layer extends RefCounted:
	var node: MeshInstance3D
	var slot: int = -1  # -1 = không dùng ở cấp hiện tại
	var born: float = 0.0
	var shown: float = 0.0
	var flash: float = 0.0
	var break_age: float = -1.0
	var depth: float = 0.0
	var scale_now: float = 1.0
	var ripple_age: float = -1.0
	var ripple_pos: Vector2 = Vector2.ZERO


var _layers: Array[Layer] = []
var _pivot: Node3D
var _shards: CPUParticles3D
var _barrier: Barrier
var _age: float = 0.0
var _fall_age: float = -1.0
var _count: int = 0
var _left: int = 0
var _up: bool = false


func _ready() -> void:
	_pivot = Node3D.new()
	_pivot.position = Vector3(0.0, DISC_HEIGHT, 0.0)
	add_child(_pivot)
	for i in WardModel.ART_COUNT:
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("art", ArtTextures.load_mipped(TEXTURE_PATH % i))
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("accent", accent)
		m.set_shader_parameter("intensity", LAYER_INTENSITY)
		m.set_shader_parameter("glow_near", GLOW_NEAR)
		m.set_shader_parameter("glow_far", GLOW_FAR)
		var node := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(LAYER_DIAMETER, LAYER_DIAMETER)
		node.mesh = quad
		node.material_override = m
		node.visible = false
		_pivot.add_child(node)
		node.set_instance_shader_parameter("reveal", 0.0)
		var layer := Layer.new()
		layer.node = node
		_layers.append(layer)
	_build_shards()


func _build_shards() -> void:
	_shards = CPUParticles3D.new()
	_shards.one_shot = true
	_shards.emitting = false
	_shards.amount = SHARD_AMOUNT
	_shards.lifetime = SHARD_LIFETIME
	_shards.explosiveness = 1.0
	_shards.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_shards.emission_ring_axis = Vector3(0.0, 0.0, 1.0)
	_shards.emission_ring_height = 0.05
	_shards.emission_ring_radius = LAYER_DIAMETER * 0.45
	_shards.emission_ring_inner_radius = LAYER_DIAMETER * 0.4
	_shards.direction = Vector3(0.0, 0.0, -1.0)
	_shards.spread = 70.0
	_shards.initial_velocity_min = SHARD_SPEED_MIN
	_shards.initial_velocity_max = SHARD_SPEED_MAX
	_shards.gravity = Vector3(0.0, -3.0, 0.0)
	var quad := QuadMesh.new()
	quad.size = Vector2(SHARD_SIZE, SHARD_SIZE * 2.4)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.albedo_color = tint
	quad.material = material
	_shards.mesh = quad
	_pivot.add_child(_shards)


func bind(barrier: Barrier) -> void:
	_barrier = barrier
	barrier.raised.connect(_on_raised)
	barrier.upgraded.connect(_on_upgraded)
	barrier.hit_absorbed.connect(_on_hit)
	barrier.broken.connect(_on_broken)
	barrier.expired.connect(_on_expired)


## Tỉ lệ cỡ layer theo vị trí: layer trong cùng nhỏ hơn một chút, layer ngoài cùng đủ cỡ.
static func layer_scale(slot: int, count: int) -> float:
	if count <= 1:
		return 1.0
	return lerpf(INNER_SCALE, 1.0, float(clampi(slot, 0, count - 1)) / float(count - 1))


## Vị trí z (trong hệ của mặt phẳng, -z là phía trước) của layer ở `slot`: layer ngoài cùng ở xa người nhất.
static func layer_z(slot: int) -> float:
	return -(DISC_DISTANCE + WardModel.layer_depth(slot))


static func layer_brightness(count: int) -> float:
	return LAYER_BRIGHTNESS / pow(float(maxi(count, 1)), LAYER_BRIGHTNESS_EXP)


static func layer_spin(slot: int) -> float:
	var sign := 1.0 if slot % 2 == 0 else -1.0
	return sign * (LAYER_SPIN_BASE + LAYER_SPIN_STEP * float(maxi(slot, 0)))


# ------------------------------------------------------------------ signal
func _on_raised(level: int) -> void:
	_age = 0.0
	_fall_age = -1.0
	_up = true
	for layer in _layers:
		layer.slot = -1
		layer.shown = 0.0
		layer.break_age = -1.0
		layer.ripple_age = -1.0
		layer.flash = 0.0
	_assign_slots(level, 0.0)
	for layer in _layers:
		if layer.slot >= 0:
			layer.depth = WardModel.layer_depth(layer.slot)
			layer.scale_now = layer_scale(layer.slot, _count)
	_left = _count


func _on_upgraded(level: int) -> void:
	_assign_slots(level, _age)
	_left = _count
	for layer in _layers:
		if layer.slot >= 0:
			layer.flash = UPGRADE_FLASH


func _assign_slots(level: int, from_time: float) -> void:
	var arts := WardModel.art_indices(level)
	_count = arts.size()
	for layer in _layers:
		layer.slot = -1
	for slot in arts.size():
		var layer := _layers[arts[slot]]
		var was_new := layer.shown <= 0.0 and layer.break_age < 0.0
		layer.slot = slot
		layer.break_age = -1.0
		if was_new:
			layer.born = from_time + float(slot) * RISE_STEP
			layer.depth = WardModel.layer_depth(slot)
			layer.scale_now = layer_scale(slot, _count)


func _on_hit(_absorbed: float, _overflow: float, direction: Vector3) -> void:
	var hit_slot := _left - 1
	var hit_layer := _layer_at_slot(hit_slot)
	if hit_layer:
		hit_layer.flash = HIT_FLASH
		hit_layer.ripple_age = 0.0
		hit_layer.ripple_pos = _ripple_point(direction)
	var left_now := _barrier.model.layers_left() if _barrier and _barrier.model else 0
	for slot in range(left_now, _left):
		_break_layer(_layer_at_slot(slot))
	_left = left_now


func _on_broken() -> void:
	# Phần còn lại (nếu có layer chưa vỡ do làm tròn) vỡ nốt.
	for slot in range(0, _left):
		_break_layer(_layer_at_slot(slot))
	_left = 0


func _on_expired() -> void:
	_fall_age = 0.0


func _layer_at_slot(slot: int) -> Layer:
	for layer in _layers:
		if layer.slot == slot:
			return layer
	return null


func _break_layer(layer: Layer) -> void:
	if layer == null or layer.break_age >= 0.0:
		return
	layer.break_age = 0.0
	layer.flash = BREAK_FLASH
	_shards.position = layer.node.position
	_shards.scale = Vector3.ONE * layer.scale_now
	_shards.restart()
	_shards.emitting = true


## Điểm gợn sóng trên mặt layer (-1..1) theo hướng từ người tới nguồn đòn, trong hệ của mặt phẳng.
func _ripple_point(direction: Vector3) -> Vector2:
	if direction == Vector3.ZERO:
		return Vector2.ZERO
	var local := _pivot.global_basis.inverse() * direction.normalized()
	var p := Vector2(local.x, -local.y) * RIPPLE_REACH
	return p.limit_length(RIPPLE_REACH)


# ------------------------------------------------------------------ mỗi khung
func _process(delta: float) -> void:
	if not _up:
		return
	_age += delta
	_face(delta)
	var gone := true
	if _fall_age >= 0.0:
		_fall_age += delta
	for layer in _layers:
		if _update_layer(layer, delta):
			gone = false
	if gone and (_fall_age >= 0.0 or _left == 0):
		_up = false


func _face(delta: float) -> void:
	var dir := _barrier.facing_direction() if _barrier else Vector3.FORWARD
	if dir.length() < 0.001:
		return
	var want := Basis.looking_at(dir, Vector3.UP).get_rotation_quaternion()
	var current := _pivot.global_basis.orthonormalized().get_rotation_quaternion()
	_pivot.global_basis = Basis(current.slerp(want, 1.0 - exp(-FACE_RATE * delta)))


## Trả về true nếu layer còn hiện.
func _update_layer(layer: Layer, delta: float) -> bool:
	var node := layer.node
	if layer.slot < 0:
		node.visible = false
		return false
	layer.depth = lerpf(layer.depth, WardModel.layer_depth(layer.slot), 1.0 - exp(-SLIDE_RATE * delta))
	layer.scale_now = lerpf(layer.scale_now, layer_scale(layer.slot, _count), 1.0 - exp(-SLIDE_RATE * delta))
	var want := 1.0 if _age >= layer.born else 0.0
	layer.shown = move_toward(layer.shown, want, delta / RISE_TIME)
	var rev := layer.shown
	var scale_k := 1.0
	if _fall_age >= 0.0:
		var order := float(_count - 1 - layer.slot) * FALL_STAGGER
		rev *= 1.0 - clampf((_fall_age - order) / (FALL_TIME * 0.6), 0.0, 1.0)
	if layer.break_age >= 0.0:
		layer.break_age += delta
		var k := clampf(layer.break_age / BREAK_TIME, 0.0, 1.0)
		rev *= 1.0 - k
		scale_k = 1.0 + k * BREAK_SCALE
	layer.flash = maxf(layer.flash - FLASH_DECAY * delta, 0.0)
	var visible_now := rev > 0.002
	node.visible = visible_now
	node.position = Vector3(0.0, 0.0, -(DISC_DISTANCE + layer.depth))
	node.scale = Vector3.ONE * layer.scale_now * scale_k
	node.set_instance_shader_parameter("reveal", rev)
	node.set_instance_shader_parameter("spin", _age * layer_spin(layer.slot))
	node.set_instance_shader_parameter("flash", layer.flash)
	node.set_instance_shader_parameter("brightness", layer_brightness(_count))
	_update_ripple(layer, delta)
	if layer.break_age >= BREAK_TIME:
		node.visible = false
		return false
	return visible_now or want > 0.0


func _update_ripple(layer: Layer, delta: float) -> void:
	if layer.ripple_age < 0.0:
		layer.node.set_instance_shader_parameter("ripple", 0.0)
		return
	layer.ripple_age += delta
	var k := layer.ripple_age / RIPPLE_TIME
	if k >= 1.0:
		layer.ripple_age = -1.0
		layer.node.set_instance_shader_parameter("ripple", 0.0)
		return
	layer.node.set_instance_shader_parameter("ripple", maxf(k, 0.001))
	layer.node.set_instance_shader_parameter("ripple_pos", layer.ripple_pos)
