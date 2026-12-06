class_name RibbonTrail
extends MeshInstance3D
## Dải vệt gió bám theo một điểm trên người: ghi lại vị trí mỗi khung, vẽ thành dải mỏng dần
## về phía đuôi và mờ dần theo tuổi. Dải luôn quay mặt về camera. Chỉ là hình ảnh, không có logic chơi.

@export var target: Node3D
@export var offset: Vector3 = Vector3.ZERO
@export var color: Color = Color(0.75, 0.88, 1.0, 0.7)
@export var max_width: float = 0.12
@export var lifetime: float = 0.4
## Chỉ thêm điểm mới khi đã đi được ít nhất quãng này (m), tránh dồn điểm khi đứng yên.
@export var min_step: float = 0.04

var _points: Array[Vector3] = []
var _ages: Array[float] = []
var _active: bool = false
var _mesh := ImmediateMesh.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	material_override = mat
	set_process(false)


func start() -> void:
	_active = true
	_points.clear()
	_ages.clear()
	set_process(true)


func stop() -> void:
	_active = false


func _process(delta: float) -> void:
	for i in _ages.size():
		_ages[i] += delta
	while not _ages.is_empty() and _ages[0] >= lifetime:
		_ages.remove_at(0)
		_points.remove_at(0)
	if _active and is_instance_valid(target):
		var p := target.global_transform * offset
		if _points.is_empty() or _points[-1].distance_to(p) >= min_step:
			_points.append(p)
			_ages.append(0.0)
	_rebuild()
	if not _active and _points.is_empty():
		set_process(false)


func _rebuild() -> void:
	_mesh.clear_surfaces()
	if _points.size() < 2:
		return
	var camera := get_viewport().get_camera_3d()
	var view := -camera.global_transform.basis.z if camera else Vector3.FORWARD
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var last := _points.size() - 1
	for i in _points.size():
		var tangent := (_points[mini(i + 1, last)] - _points[maxi(i - 1, 0)])
		var side := tangent.cross(view)
		side = side.normalized() if side.length_squared() > 0.000001 else Vector3.UP
		var fade := 1.0 - clampf(_ages[i] / lifetime, 0.0, 1.0)
		# Dày nhất ở đầu (điểm mới), thon dần về đuôi.
		var half := max_width * 0.5 * pow(fade, 0.8)
		var c := Color(color.r, color.g, color.b, color.a * fade * fade)
		_mesh.surface_set_color(c)
		_mesh.surface_add_vertex(_points[i] + side * half)
		_mesh.surface_set_color(c)
		_mesh.surface_add_vertex(_points[i] - side * half)
	_mesh.surface_end()
