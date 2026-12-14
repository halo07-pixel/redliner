class_name SurfacePolish
extends Node
## Làm đẹp bề mặt model có sẵn bằng thuộc tính vật liệu (không đổi mesh, không đổi logic):
## viền sáng (rim) để tách khỏi nền tối và mắt/khe phát sáng mạnh hơn khi qua glow.
## Nhân đôi vật liệu của model thành override riêng nên không đụng vào tài nguyên gốc;
## lớp phủ báo đòn / chớp trắng của boss (material_overlay) vẫn hoạt động bình thường.

const RIM_ENABLED := true
const RIM_AMOUNT := 0.55
const RIM_TINT := 0.5  # 0 = viền trắng, 1 = viền theo màu vật liệu
const EMISSION_BOOST := 2.2  # nhân độ sáng của vật liệu đang phát sáng (mắt boss)
const METALLIC_MIN := 0.0  # nâng độ kim loại tối thiểu (0 = giữ nguyên)

@export var model: Node3D


func _ready() -> void:
	polish_model(model)


func polish_model(new_model: Node3D) -> void:
	model = new_model
	if model == null:
		push_warning("SurfacePolish: chưa gán model.")
		return
	for node in model.find_children("*", "MeshInstance3D", true, false):
		_polish(node as MeshInstance3D)


func _polish(mesh_instance: MeshInstance3D) -> void:
	if mesh_instance.mesh == null:
		return
	for surface in mesh_instance.mesh.get_surface_count():
		var source := mesh_instance.get_active_material(surface) as StandardMaterial3D
		if source == null:
			continue
		var mat := source.duplicate() as StandardMaterial3D
		if RIM_ENABLED:
			mat.rim_enabled = true
			mat.rim = RIM_AMOUNT
			mat.rim_tint = RIM_TINT
		if mat.emission_enabled:
			mat.emission_energy_multiplier *= EMISSION_BOOST
		mat.metallic = maxf(mat.metallic, METALLIC_MIN)
		mesh_instance.set_surface_override_material(surface, mat)
