class_name FusionSequence
extends Node
## Hỗn Chiến, cả 3 Boss đã gục: xác phân rã cùng lúc, bay vào tâm thành lõi hư không, sân ngả tím.
## Chỉ lo hình; ArenaDirector quyết định trạng thái trận. Lõi nhường chỗ cho Boss hợp thể.

signal finished

const GATHER_DELAY := 1.6  # chờ slow-mo của cú gục cuối và cho xác nằm xuống
const DISSOLVE_TIME := 1.4
const SHIFT_TIME := 4.0
const SHIFT_START := GATHER_DELAY + DISSOLVE_TIME
const TOTAL_TIME := SHIFT_START + SHIFT_TIME

const MOTES_PER_BOSS := 28
const MOTE_RADIUS := 0.14
const MOTE_STAGGER := 0.45  # phần thời gian phân rã dùng để các hạt rời xác lần lượt
const MOTE_ARC_HEIGHT := 4.0
const CORE_HEIGHT := 4.0
const CORE_RADIUS := 1.1
const CORE_PULSE := 0.08
const CORE_EMISSION := 0.9  # cao hơn thì lõi cháy trắng, mất màu tím
const CORE_LIGHT_ENERGY := 3.0
const CORE_LIGHT_RANGE := 22.0
const MIN_SCALE := 0.001  # scale 0 làm basis suy biến (NaN)
const VOID_COLOR := Color(0.62, 0.22, 1.0)
const SKIP_HINT := "Enter: bỏ qua"

var running := false
var elapsed := 0.0

var _corpses: Array[Boss] = []
var _scales: Array[Vector3] = []
var _center := Vector3.ZERO
var _shift: VoidShift
var _fx: Node3D
var _hint: CanvasLayer
var _motes: Array = []  # [node, điểm đầu, độ trễ 0..MOTE_STAGGER, lệch ngang]
var _core: MeshInstance3D


func start(corpses: Array[Boss], center: Vector3, shift: VoidShift) -> void:
	cancel()
	_corpses = corpses
	for corpse in corpses:
		_scales.append(corpse.model.scale)
	_center = center + Vector3.UP * CORE_HEIGHT
	_shift = shift
	_fx = Node3D.new()
	add_child(_fx)
	_hint = CanvasLayer.new()
	var label := Label.new()
	label.text = SKIP_HINT
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 36)
	_hint.add_child(label)
	add_child(_hint)
	running = true


## Nhảy thẳng tới cuối: xác biến mất, lõi đủ lớn, sân đã tím.
func skip() -> void:
	if running:
		advance(TOTAL_TIME)


## Dọn hình và trả màu gốc (khi reset trận hoặc đổi đấu trường).
func cancel() -> void:
	running = false
	elapsed = 0.0
	if _shift:
		_shift.restore()
		_shift = null
	for node in [_fx, _hint]:
		if is_instance_valid(node):
			node.queue_free()
	_fx = null
	_hint = null
	_core = null
	_motes.clear()
	_corpses = []
	_scales.clear()


## Boss hợp thể đã ra sân: bỏ lõi và hạt, giữ tông tím.
func remove_core() -> void:
	if is_instance_valid(_fx):
		_fx.queue_free()
	_fx = null
	_core = null
	_motes.clear()
	_corpses = []
	_scales.clear()


## Đấu lại từ lúc hợp thể: đổi sang tím ngay, không chạy lại chuỗi.
func tint_now(shift: VoidShift) -> void:
	cancel()
	_shift = shift
	_shift.apply(1.0)


func _process(delta: float) -> void:
	if running:
		advance(delta)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if running and key and key.pressed and not key.echo and key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		skip()


func advance(delta: float) -> void:
	if not running:
		return
	elapsed += delta
	if elapsed >= GATHER_DELAY:
		var t := clampf((elapsed - GATHER_DELAY) / DISSOLVE_TIME, 0.0, 1.0)
		if _motes.is_empty():
			_spawn_motes()
		_move_motes(t)
		for i in _corpses.size():
			if is_instance_valid(_corpses[i]):
				_corpses[i].model.scale = _scales[i] * maxf(1.0 - t, MIN_SCALE)
				_corpses[i].visible = t < 1.0
		_pulse_core(t)
	if _shift and elapsed >= SHIFT_START:
		_shift.apply((elapsed - SHIFT_START) / SHIFT_TIME)
	if elapsed >= TOTAL_TIME:
		running = false
		_hint.queue_free()
		_hint = null
		finished.emit()


func _spawn_motes() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = MOTE_RADIUS
	sphere.height = MOTE_RADIUS * 2.0
	sphere.radial_segments = 8
	sphere.rings = 4
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for corpse in _corpses:
		if not is_instance_valid(corpse):
			continue
		var mat := _glow(corpse.glow_color.lerp(VOID_COLOR, 0.5), 2.5)
		for i in MOTES_PER_BOSS:
			var mote := MeshInstance3D.new()
			mote.mesh = sphere
			mote.material_override = mat
			mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_fx.add_child(mote)
			var from := corpse.global_position + Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(0.1, 1.6), rng.randf_range(-1.2, 1.2))
			_motes.append([mote, from, rng.randf() * MOTE_STAGGER, rng.randf_range(-2.0, 2.0)])
	_core = MeshInstance3D.new()
	var core_mesh := SphereMesh.new()
	core_mesh.radius = CORE_RADIUS
	core_mesh.height = CORE_RADIUS * 2.0
	_core.mesh = core_mesh
	_core.material_override = _glow(VOID_COLOR, CORE_EMISSION)
	_core.position = _center
	_core.scale = Vector3.ONE * MIN_SCALE
	_fx.add_child(_core)
	var light := OmniLight3D.new()
	light.light_color = VOID_COLOR
	light.light_energy = CORE_LIGHT_ENERGY
	light.omni_range = CORE_LIGHT_RANGE
	_core.add_child(light)


func _move_motes(t: float) -> void:
	for m in _motes:
		var mote := m[0] as MeshInstance3D
		var k := clampf((t - float(m[2])) / (1.0 - MOTE_STAGGER), 0.0, 1.0)
		var from := m[1] as Vector3
		var side := (_center - from).cross(Vector3.UP).normalized() * float(m[3])
		var arc := Vector3.UP * MOTE_ARC_HEIGHT + side
		mote.global_position = from.lerp(_center, k * k) + arc * sin(PI * k)
		mote.visible = k < 1.0


func _pulse_core(growth: float) -> void:
	if is_instance_valid(_core):
		_core.scale = Vector3.ONE * maxf(growth, MIN_SCALE) * (1.0 + CORE_PULSE * sin(elapsed * 5.0))


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.darkened(0.5)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat
