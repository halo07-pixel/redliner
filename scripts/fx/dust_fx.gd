class_name DustFx
extends RefCounted
## Hai lớp hạt đất cát dùng chung: bụi mịn bay chậm (quad mềm) và sỏi nặng rơi nhanh.

const SHADER := preload("res://shaders/soft_dust.gdshader")
const GRAVEL_COLOR := Color(0.30, 0.26, 0.23)
const GRAVEL_GRAVITY := Vector3(0.0, -16.0, 0.0)
const GRAVEL_SIZE := 0.035


static func soft_mesh(size: float, color: Color) -> QuadMesh:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"tint", color)
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size)
	mesh.material = material
	return mesh


## Bộ phát sỏi trong hệ thế giới; người gọi đặt `global_position`, `one_shot` và `emitting`.
static func gravel(amount: int, lifetime: float, speed_min: float, speed_max: float) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.15
	pm.direction = Vector3.UP
	pm.spread = 62.0
	pm.initial_velocity_min = speed_min
	pm.initial_velocity_max = speed_max
	pm.gravity = GRAVEL_GRAVITY
	pm.scale_min = 0.5
	pm.scale_max = 1.6
	var material := StandardMaterial3D.new()
	material.albedo_color = GRAVEL_COLOR
	material.roughness = 0.95
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * GRAVEL_SIZE
	mesh.material = material
	var particles := GPUParticles3D.new()
	particles.top_level = true
	particles.local_coords = false
	particles.emitting = false
	particles.amount = amount
	particles.lifetime = lifetime
	particles.process_material = pm
	particles.draw_pass_1 = mesh
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles
