class_name Telegraph
extends Node3D
## Vùng cảnh báo vẽ dưới sàn: viền ngoài mờ là vùng sẽ bị đánh, phần đỏ bên trong lớn dần và chạm
## viền đúng lúc đòn trúng. Có hai dạng: vòng tròn và dải chữ nhật (lao tới, quét ngang).

## Mặt sàn nhìn thấy cao tới 0.05 m (nắp đĩa viền trong `ArenaBuilder`), vùng báo phải nằm trên nó.
const FLOOR_LIFT := 0.08
## Vẽ sau mọi hiệu ứng phép trên sàn, để lửa/trận pháp của người chơi không che mất cảnh báo.
const RENDER_PRIORITY := 2
const OUTLINE_WIDTH := 0.14
const SHADER := preload("res://shaders/telegraph.gdshader")
const DEFAULT_COLOR := Color(1.0, 0.12, 0.07)
const OUTER_BASE_ALPHA := 0.22
const OUTER_RIM_ALPHA := 0.75
const FILL_BASE_ALPHA := 0.5
const FILL_RIM_ALPHA := 0.9
## Hai lớp lệch pha nhịp thở để viền ngoài và phần đang đầy không đập cùng lúc.
const FILL_PHASE := 1.6

var _tint: Color = DEFAULT_COLOR

var _circle_outer: MeshInstance3D
var _circle_fill: MeshInstance3D
var _line_outer: MeshInstance3D
var _line_fill: MeshInstance3D


func _ready() -> void:
	top_level = true
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 1.0
	cylinder.bottom_radius = 1.0
	cylinder.height = 0.02
	cylinder.radial_segments = 48
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 0.02, 1.0)
	_circle_outer = _make_mesh(cylinder, false, OUTER_BASE_ALPHA, OUTER_RIM_ALPHA, 0.0)
	_circle_fill = _make_mesh(cylinder, false, FILL_BASE_ALPHA, FILL_RIM_ALPHA, FILL_PHASE)
	_line_outer = _make_mesh(box, true, OUTER_BASE_ALPHA, OUTER_RIM_ALPHA, 0.0)
	_line_fill = _make_mesh(box, true, FILL_BASE_ALPHA, FILL_RIM_ALPHA, FILL_PHASE)
	for outer: MeshInstance3D in [_circle_outer, _line_outer]:
		(outer.material_override as ShaderMaterial).set_shader_parameter(&"outline_width", OUTLINE_WIDTH)
	clear()


func show_circle(center: Vector3, radius: float, progress: float) -> void:
	_hide_all()
	global_position = Vector3(center.x, center.y + FLOOR_LIFT, center.z)
	global_rotation = Vector3.ZERO
	_circle_outer.visible = true
	_circle_fill.visible = true
	_circle_outer.scale = Vector3(radius, 1.0, radius)
	var inner := maxf(radius * clampf(progress, 0.0, 1.0), 0.001)
	_circle_fill.scale = Vector3(inner, 1.0, inner)
	_circle_fill.position.y = 0.01
	_set_progress([_circle_outer, _circle_fill], progress)


## origin: điểm bắt đầu; yaw: hướng (mặt trước = -Z); dải đi từ origin ra phía trước.
func show_line(origin: Vector3, yaw: float, length: float, width: float, progress: float) -> void:
	_hide_all()
	global_position = Vector3(origin.x, origin.y + FLOOR_LIFT, origin.z)
	global_rotation = Vector3(0.0, yaw, 0.0)
	_line_outer.visible = true
	_line_fill.visible = true
	_line_outer.scale = Vector3(width, 1.0, length)
	_line_outer.position = Vector3(0.0, 0.0, -length * 0.5)
	var filled := maxf(length * clampf(progress, 0.0, 1.0), 0.001)
	_line_fill.scale = Vector3(width * 0.96, 1.0, filled)
	_line_fill.position = Vector3(0.0, 0.01, -filled * 0.5)
	_set_progress([_line_outer, _line_fill], progress)


func clear() -> void:
	_hide_all()


func set_color(color: Color) -> void:
	_tint = Color(color.r, color.g, color.b)
	for mesh in [_circle_outer, _circle_fill, _line_outer, _line_fill]:
		if mesh:
			(mesh.material_override as ShaderMaterial).set_shader_parameter(&"tint", _tint)


func _hide_all() -> void:
	for mesh in [_circle_outer, _circle_fill, _line_outer, _line_fill]:
		if mesh:
			mesh.visible = false


func _set_progress(meshes: Array, progress: float) -> void:
	var p := clampf(progress, 0.0, 1.0)
	for mesh in meshes:
		(mesh.material_override as ShaderMaterial).set_shader_parameter(&"progress", p)


func _make_mesh(mesh: Mesh, is_line: bool, base_alpha: float, rim_alpha: float, phase: float) -> MeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.render_priority = RENDER_PRIORITY
	material.set_shader_parameter(&"tint", _tint)
	material.set_shader_parameter(&"is_line", is_line)
	material.set_shader_parameter(&"base_alpha", base_alpha)
	material.set_shader_parameter(&"rim_alpha", rim_alpha)
	material.set_shader_parameter(&"phase", phase)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance
