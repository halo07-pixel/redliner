class_name SpellStage
extends RefCounted
## Sân khấu dùng chung cho các cảnh xem thử phép: nền, nhân vật, bia, camera, ánh sáng có glow.

const MODEL := preload("res://assets/characters/player.glb")
const CAMERA_HEIGHT := 1.7
const CAMERA_PITCH := -0.22
const CAMERA_DISTANCE := 6.5


## Dựng sân khấu vào `root`; trả về {player, target, camera, pivot}.
static func build(root: Node3D) -> Dictionary:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.02, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.2, 0.22, 0.3)
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.15
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	sun.light_energy = 0.35
	root.add_child(sun)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.06, 0.07, 0.09)
	ground.material_override = gm
	root.add_child(ground)

	var player := Node3D.new()
	player.name = "Player"
	root.add_child(player)
	var model := MODEL.instantiate() as Node3D
	player.add_child(model)

	var target := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.7
	cap.height = 3.0
	target.mesh = cap
	var tm := StandardMaterial3D.new()
	tm.albedo_color = Color(0.5, 0.15, 0.15)
	target.material_override = tm
	target.position = Vector3(0, 1.5, -14)
	root.add_child(target)

	var pivot := Node3D.new()
	pivot.position = Vector3(0, CAMERA_HEIGHT, 0)
	root.add_child(pivot)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 0, CAMERA_DISTANCE)
	camera.rotation.x = CAMERA_PITCH
	camera.fov = 70.0
	pivot.add_child(camera)
	camera.current = true
	return {"player": player, "target": target, "camera": camera, "pivot": pivot}
