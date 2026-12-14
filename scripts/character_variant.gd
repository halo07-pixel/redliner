class_name CharacterVariant
extends Node
## Biến thể nhân vật: đổi màu theo phe và đổi kiểu thân hình.
## Mọi kiểu thân hình dùng chung khung xương và animation (chỉ co giãn model),
## nên không cần dựng lại model hay animation.

## Phát khi đổi thân hình, kèm tỉ lệ co giãn của model (để khung va chạm và camera theo kịp).
signal build_changed(model_scale: Vector3)

enum Team { NEUTRAL, RED, BLUE, GREEN, YELLOW }
enum Build { NORMAL, TALL, SHORT, STOCKY }

const TEAM_COLORS: Dictionary = {
	Team.NEUTRAL: Color(0.80, 0.80, 0.82),
	Team.RED: Color(0.86, 0.30, 0.28),
	Team.BLUE: Color(0.28, 0.45, 0.86),
	Team.GREEN: Color(0.32, 0.72, 0.42),
	Team.YELLOW: Color(0.92, 0.78, 0.30),
}
const TEAM_NAMES: Dictionary = {
	Team.NEUTRAL: "Trung lập",
	Team.RED: "Đỏ",
	Team.BLUE: "Xanh dương",
	Team.GREEN: "Xanh lá",
	Team.YELLOW: "Vàng",
}
## Kích thước model theo từng kiểu thân hình (x = ngang, y = cao, z = dày).
const BUILD_SCALES: Dictionary = {
	Build.NORMAL: Vector3(1.0, 1.0, 1.0),
	Build.TALL: Vector3(1.0, 1.1, 1.0),
	Build.SHORT: Vector3(1.0, 0.9, 1.0),
	Build.STOCKY: Vector3(1.18, 1.0, 1.18),
}
const BUILD_NAMES: Dictionary = {
	Build.NORMAL: "Cân đối",
	Build.TALL: "Cao",
	Build.SHORT: "Thấp",
	Build.STOCKY: "Vạm vỡ",
}
const JOINT_DARKEN: float = 0.38
## Viền sáng (rim) để nhân vật tách khỏi nền tối; khớp hơi kim loại để bắt sáng.
const RIM_AMOUNT: float = 0.5
const RIM_TINT: float = 0.5
const JOINT_METALLIC: float = 0.4

@export var model: Node3D
@export var team: Team = Team.NEUTRAL:
	set(value):
		team = value
		_apply_team()
@export var build: Build = Build.NORMAL:
	set(value):
		build = value
		_apply_build()

var _ready_done: bool = false


func _ready() -> void:
	_ready_done = true
	_apply_team()
	_apply_build()


func set_team(value: Team) -> void:
	team = value


func set_build(value: Build) -> void:
	build = value


func cycle_team() -> void:
	team = ((int(team) + 1) % Team.size()) as Team


func cycle_build() -> void:
	build = ((int(build) + 1) % Build.size()) as Build


func team_display_name() -> String:
	return TEAM_NAMES.get(team, "Trung lập")


func build_display_name() -> String:
	return BUILD_NAMES.get(build, "Cân đối")


func _apply_team() -> void:
	if not _ready_done or model == null:
		return
	var body_color: Color = TEAM_COLORS[team]
	var body_material := StandardMaterial3D.new()
	body_material.albedo_color = body_color
	body_material.roughness = 0.55
	body_material.rim_enabled = true
	body_material.rim = RIM_AMOUNT
	body_material.rim_tint = RIM_TINT
	var joint_material := StandardMaterial3D.new()
	joint_material.albedo_color = body_color.darkened(JOINT_DARKEN)
	joint_material.roughness = 0.45
	joint_material.metallic = JOINT_METALLIC
	joint_material.rim_enabled = true
	joint_material.rim = RIM_AMOUNT
	joint_material.rim_tint = RIM_TINT

	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var source := mesh_instance.mesh.surface_get_material(surface)
			var is_joint := source != null and source.resource_name == "Joint"
			mesh_instance.set_surface_override_material(
				surface, joint_material if is_joint else body_material)


func _apply_build() -> void:
	if not _ready_done or model == null:
		return
	model.scale = BUILD_SCALES[build]
	build_changed.emit(model.scale)
