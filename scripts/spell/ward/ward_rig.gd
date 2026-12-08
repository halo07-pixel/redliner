class_name WardRig
extends Node3D
## Hình ảnh kết giới Thất Tinh: chồng các vòng vàng nằm ngang quanh người (quay ngược chiều nhau) bên trong lớp vỏ mờ.
## Chỉ nghe signal của Barrier. Gắn làm con của nhân vật (gốc ở chân).

const SHADER := preload("res://shaders/barrage_circle.gdshader")
const SHELL_SHADER := preload("res://shaders/ward_shell.gdshader")
const TEXTURE_PATH := "res://assets/spell/ward_%d.png"
const LAYER_COUNT := 7
## Độ cao và đường kính từng lớp (từ chân lên đầu), tạo hình quả trám như ảnh tham khảo.
const LAYER_HEIGHTS: Array[float] = [0.05, 0.5, 0.95, 1.4, 1.85, 2.3, 2.75]
const LAYER_SIZES: Array[float] = [2.1, 2.4, 2.6, 2.7, 2.5, 2.2, 1.8]
const LAYER_SPIN: Array[float] = [0.5, -0.65, 0.8, -0.95, 0.8, -0.65, 0.5]
const LAYER_INTENSITY := 0.6
const RISE_STEP := 0.09
const RISE_TIME := 0.45
const FALL_TIME := 0.7
const BREAK_TIME := 0.45
const FLASH_DECAY := 3.5
const RIPPLE_TIME := 0.65
const SHELL_RADIUS := 1.5
const SHELL_HEIGHT := 1.7
const SHELL_CENTER := 1.4

@export var tint: Color = Color(1.0, 0.78, 0.3)
@export var accent: Color = Color(1.0, 0.97, 0.8)

var _layers: Array[MeshInstance3D] = []
var _lit: Array[bool] = []
var _show: PackedFloat32Array = PackedFloat32Array()
var _flash: PackedFloat32Array = PackedFloat32Array()
var _shell: MeshInstance3D
var _shell_mat: ShaderMaterial
var _barrier: Barrier
var _age: float = 0.0
var _fall_age: float = -1.0
var _break_age: float = -1.0
var _ripple_age: float = -1.0
var _ripple_dir: Vector3 = Vector3.FORWARD
var _grow: float = 0.0


func _ready() -> void:
	for i in LAYER_COUNT:
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("art", ArtTextures.load_mipped(TEXTURE_PATH % i))
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("accent", accent)
		m.set_shader_parameter("intensity", LAYER_INTENSITY)
		var node := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(LAYER_SIZES[i], LAYER_SIZES[i])
		node.mesh = quad
		node.material_override = m
		node.rotation.x = -PI / 2.0  # nằm ngang
		node.position = Vector3(0.0, LAYER_HEIGHTS[i], 0.0)
		node.set_instance_shader_parameter("reveal", 0.0)
		node.visible = false
		add_child(node)
		_layers.append(node)
		_lit.append(false)
	_show.resize(LAYER_COUNT)
	_flash.resize(LAYER_COUNT)
	_show.fill(0.0)
	_flash.fill(0.0)
	_shell_mat = ShaderMaterial.new()
	_shell_mat.shader = SHELL_SHADER
	_shell_mat.set_shader_parameter("tint", tint)
	var sphere := SphereMesh.new()
	sphere.radius = SHELL_RADIUS
	sphere.height = SHELL_RADIUS * 2.0
	sphere.radial_segments = 48
	sphere.rings = 24
	_shell = MeshInstance3D.new()
	_shell.mesh = sphere
	_shell.material_override = _shell_mat
	_shell.position = Vector3(0.0, SHELL_CENTER, 0.0)
	_shell.scale = Vector3(1.0, SHELL_HEIGHT / SHELL_RADIUS, 1.0)
	_shell.visible = false
	add_child(_shell)


func bind(barrier: Barrier) -> void:
	_barrier = barrier
	barrier.raised.connect(_on_raised)
	barrier.upgraded.connect(_on_upgraded)
	barrier.hit_absorbed.connect(_on_hit)
	barrier.broken.connect(_on_broken)
	barrier.expired.connect(_on_expired)


## Các tầng sáng cho `count` tầng: rải đều từ chân tới đầu (3 tầng: dưới, giữa, trên).
static func lit_indices(count: int) -> Array[int]:
	var result: Array[int] = []
	var n := clampi(count, 1, LAYER_COUNT)
	if n == 1:
		result.append(LAYER_COUNT / 2)
		return result
	for k in n:
		result.append(roundi(float(k) * (LAYER_COUNT - 1) / float(n - 1)))
	return result


func _on_raised(level: int) -> void:
	_age = 0.0
	_fall_age = -1.0
	_break_age = -1.0
	_apply_lit(WardModel.layers_for(level))
	_shell.visible = true


func _on_upgraded(level: int) -> void:
	_apply_lit(WardModel.layers_for(level))
	for i in LAYER_COUNT:
		if _lit[i]:
			_flash[i] = 1.5


func _on_hit(_absorbed: float, _overflow: float, direction: Vector3) -> void:
	_ripple_age = 0.0
	# Hướng đòn tới từ phía nguồn, vỏ gợn ở chỗ trúng (ngược hướng bay).
	var d := -direction if direction != Vector3.ZERO else Vector3.FORWARD
	_ripple_dir = global_transform.basis.inverse() * d.normalized()
	var best := 0
	var best_gap := 99.0
	for i in LAYER_COUNT:
		if not _lit[i]:
			continue
		var gap := absf(LAYER_HEIGHTS[i] - (SHELL_CENTER + _ripple_dir.y * SHELL_HEIGHT))
		if gap < best_gap:
			best_gap = gap
			best = i
	_flash[best] = 1.8
	_apply_lit(_barrier.model.layers_left() if _barrier and _barrier.model else 1)


func _on_broken() -> void:
	_break_age = 0.0


func _on_expired() -> void:
	_fall_age = 0.0


func _apply_lit(count: int) -> void:
	var idx := lit_indices(count)
	for i in LAYER_COUNT:
		_lit[i] = idx.has(i)


func _process(delta: float) -> void:
	if not _shell.visible:
		return
	_age += delta
	var gone := false
	if _break_age >= 0.0:
		_break_age += delta
		gone = _break_age >= BREAK_TIME
	if _fall_age >= 0.0:
		_fall_age += delta
		gone = _fall_age >= FALL_TIME
	for i in LAYER_COUNT:
		_update_layer(i, delta)
	_update_shell(delta)
	if gone:
		_hide_all()


func _update_layer(i: int, delta: float) -> void:
	var node := _layers[i]
	var want := 1.0 if _lit[i] else 0.0
	var rise := clampf((_age - float(i) * RISE_STEP) / RISE_TIME, 0.0, 1.0)
	if _fall_age >= 0.0:
		# Thu dần từ trên xuống: tầng cao tan trước.
		var order := float(LAYER_COUNT - 1 - i) * 0.06
		rise *= 1.0 - clampf((_fall_age - order) / (FALL_TIME * 0.6), 0.0, 1.0)
	_show[i] = move_toward(_show[i], want * rise, delta * 4.0) if _break_age < 0.0 else _show[i]
	var rev := _show[i]
	var scale_k := 1.0
	if _break_age >= 0.0:
		var k := clampf(_break_age / BREAK_TIME, 0.0, 1.0)
		rev = _show[i] * (1.0 - k)
		scale_k = 1.0 + k * 0.55
		_flash[i] = maxf(_flash[i], 1.2 * (1.0 - k))
	node.visible = rev > 0.002
	node.scale = Vector3.ONE * scale_k
	node.set_instance_shader_parameter("reveal", rev)
	node.set_instance_shader_parameter("spin", _age * LAYER_SPIN[i])
	_flash[i] = maxf(_flash[i] - FLASH_DECAY * delta, 0.0)
	node.set_instance_shader_parameter("flash", _flash[i])


func _update_shell(delta: float) -> void:
	_grow = move_toward(_grow, 1.0, delta * 2.2)
	var g := _grow
	var fade := 1.0
	if _fall_age >= 0.0:
		g = 1.0 - clampf(_fall_age / FALL_TIME, 0.0, 1.0)
	if _break_age >= 0.0:
		fade = 1.0 - clampf(_break_age / BREAK_TIME, 0.0, 1.0)
	_shell_mat.set_shader_parameter("grow", g)
	_shell_mat.set_shader_parameter("intensity", 0.9 * fade)
	if _ripple_age >= 0.0:
		_ripple_age += delta
		var k := _ripple_age / RIPPLE_TIME
		_shell_mat.set_shader_parameter("hit_dir", _ripple_dir)
		_shell_mat.set_shader_parameter("ripple", clampf(k, 0.0, 1.0) if k < 1.0 else 0.0)
		if k >= 1.0:
			_ripple_age = -1.0


func _hide_all() -> void:
	_shell.visible = false
	_grow = 0.0
	for i in LAYER_COUNT:
		_layers[i].visible = false
		_show[i] = 0.0
		_lit[i] = false
