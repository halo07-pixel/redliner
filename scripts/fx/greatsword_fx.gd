class_name GreatswordFX
extends Node
## Hiệu ứng đại kiếm: vệt chém dựng theo lưỡi kiếm thật (xương socket tay phải), thời điểm tiếng vung,
## khựng thêm khi đòn kết trúng. Chỉ nghe signal, không đụng logic đánh.

## Đến lúc phát tiếng vung của đòn `step` (ngay trước khi lưỡi kiếm quét tới).
signal whoosh(step: int)

const SOCKET := &"Socket_HandRight"
const BLADE_BASE := 0.35  # m tính từ socket, dọc lưỡi (khớp scenes/items/greatsword.tscn)
const BLADE_TIP := 1.6
const TRAIL_LEAD := 0.07  # vệt bắt đầu trước lúc chạm
const TRAIL_END: Array[float] = [0.46, 0.46, 0.60]  # thôi nhả vệt (s từ lúc bấm)
const TRAIL_LIFE: Array[float] = [0.12, 0.12, 0.18]
const WHOOSH_LEAD := 0.05
const SUBDIVISIONS := 5  # đoạn nội suy giữa hai khung, để cung không bị gãy góc
const FINISHER_STEP := 2
const FINISHER_STOP_TIME := 0.14
const FINISHER_STOP_SCALE := 0.08
const COLOR_HOT := Color(1.0, 0.97, 0.9)
const COLOR_BODY := Color(0.95, 0.55, 0.22)

@export var combat: PlayerCombat
@export var animator: Node
@export var hitbox: Hitbox
## Node chứa Skeleton3D của nhân vật.
@export var model: Node3D

var _skeleton: Skeleton3D
var _bone: int = -1
var _mesh := ImmediateMesh.new()
var _points: Array[Dictionary] = []  # {base, dir, age, life, start}
var _step: int = 0
var _time: float = -1.0  # đồng hồ theo animation: đứng lại khi khựng
var _whooshed: bool = false
var _new_strip: bool = true


func _ready() -> void:
	process_priority = 100  # lấy tư thế sau khi animation đã cập nhật
	var found := model.find_children("*", "Skeleton3D", true, false) if model else []
	if not found.is_empty():
		_skeleton = found[0]
		_bone = _skeleton.find_bone(SOCKET)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	var node := MeshInstance3D.new()
	node.name = "Trail"
	node.top_level = true
	node.mesh = _mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	if combat:
		combat.greatsword_swung.connect(_on_swung)
		combat.swing_cancelled.connect(func() -> void: _time = -1.0)
	if hitbox:
		hitbox.hit_landed.connect(_on_hit_landed)


func trail_point_count() -> int:
	return _points.size()


func _on_swung(step: int) -> void:
	_step = step
	_time = 0.0
	_whooshed = false
	_new_strip = true


func _on_hit_landed(hurtbox: Hurtbox) -> void:
	if _time < 0.0 or _step != FINISHER_STEP or not combat.is_swinging():
		return
	var target: Node = hurtbox.health.get_parent() if hurtbox.health else hurtbox.get_parent()
	for node: Node in [animator, target]:
		if node and node.has_method(&"apply_hit_stop"):
			node.call(&"apply_hit_stop", FINISHER_STOP_TIME, FINISHER_STOP_SCALE)


func _process(delta: float) -> void:
	if _time < 0.0 and _points.is_empty():
		return
	var frozen := animator != null and animator.has_method(&"is_hit_stopped") and bool(animator.call(&"is_hit_stopped"))
	if not frozen:
		for p in _points:
			p.age += delta
		_points = _points.filter(func(p: Dictionary) -> bool: return p.age < p.life)
		if _time >= 0.0:
			_advance(delta)
	_rebuild()


func _advance(delta: float) -> void:
	_time += delta
	var contact: float = combat.GS_CONTACT[_step]
	if not _whooshed and _time >= contact - WHOOSH_LEAD:
		_whooshed = true
		whoosh.emit(_step)
	if _time > TRAIL_END[_step]:
		_time = -1.0
	elif _time >= contact - TRAIL_LEAD and _bone >= 0:
		var socket := _skeleton.global_transform * _skeleton.get_bone_global_pose(_bone)
		_points.append({"base": socket.origin, "dir": socket.basis.y.normalized(), "age": 0.0,
				"life": TRAIL_LIFE[_step], "start": _new_strip})
		_new_strip = false


func _rebuild() -> void:
	_mesh.clear_surfaces()
	for i in range(1, _points.size()):
		var a := _points[i - 1]
		var b := _points[i]
		if b.start:
			continue
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var mids: Array = []
		for s in SUBDIVISIONS + 1:
			var w := float(s) / SUBDIVISIONS
			var base: Vector3 = (a.base as Vector3).lerp(b.base, w)
			var dir: Vector3 = (a.dir as Vector3).slerp(b.dir, w)
			var fade := pow(clampf(1.0 - lerpf(a.age / a.life, b.age / b.life, w), 0.0, 1.0), 1.5)
			mids.append([base + dir * BLADE_BASE, base + dir * lerpf(BLADE_BASE, BLADE_TIP, 0.7), base + dir * BLADE_TIP, fade])
		# hai dải: thân vệt (gốc trong suốt -> màu), mép ngoài (màu -> trắng nóng)
		for m: Array in mids:
			_vertex(m[0], COLOR_BODY, 0.0)
			_vertex(m[1], COLOR_BODY, 0.55 * m[3])
		_mesh.surface_end()
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for m: Array in mids:
			_vertex(m[1], COLOR_BODY, 0.55 * m[3])
			_vertex(m[2], COLOR_BODY.lerp(COLOR_HOT, m[3]), m[3])
		_mesh.surface_end()


func _vertex(at: Vector3, color: Color, alpha: float) -> void:
	_mesh.surface_set_color(Color(color.r, color.g, color.b, alpha))
	_mesh.surface_add_vertex(at)
