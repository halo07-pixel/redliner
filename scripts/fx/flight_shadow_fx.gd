class_name FlightShadowFx
extends Node
## Bóng tối dưới chân khi bay để đọc được độ cao. Chỉ vẽ: nghe `FlightGroundFx.ground_sampled`,
## độ đậm và kích thước tính ở FlightFeel.shadow_params (có test). Một quad tròn nằm sát đất,
## xoay theo pháp tuyến mặt đất (không cần chính xác).

const LIFT := 0.04  # nâng quad khỏi mặt đất bấy nhiêu mét để khỏi nhấp nháy z-fighting
const SHADOW_COLOR := Color(0.0, 0.0, 0.0)

@export var ground_fx: FlightGroundFx

var _quad: MeshInstance3D
var _material: StandardMaterial3D


func _ready() -> void:
	if ground_fx == null:
		push_warning("FlightShadowFx: chưa gán ground_fx.")
		return
	_build_quad()
	ground_fx.ground_sampled.connect(_on_ground_sampled)


func _build_quad() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	gradient.colors = PackedColorArray([Color(SHADOW_COLOR, 1.0), Color(SHADOW_COLOR, 0.7), Color(SHADOW_COLOR, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_texture = texture
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE
	mesh.material = _material
	_quad = MeshInstance3D.new()
	_quad.mesh = mesh
	_quad.top_level = true
	_quad.visible = false
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_quad)


func _on_ground_sampled(height: float, point: Vector3, normal: Vector3, _speed: float) -> void:
	var params := FlightFeel.shadow_params(height)
	_quad.visible = params.x > 0.0
	if not _quad.visible:
		return
	var up := normal.normalized() if normal.length_squared() > 0.5 else Vector3.UP
	_quad.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up)).scaled(Vector3.ONE * params.y * 2.0), point + up * LIFT)
	_material.albedo_color = Color(1.0, 1.0, 1.0, params.x)
