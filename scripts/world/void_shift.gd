class_name VoidShift
extends RefCounted
## Đổi tông sân sang tím hư không: chỉ đổi màu (trời, sương, nắng, vật liệu, đèn), không dựng lại địa hình.
## Ghi lại màu gốc nên `restore()` trả đúng như cũ.

const HUE := 0.76  # tím
const STONE_MIN_SATURATION := 0.45
const STONE_BLEND := 0.55  # phần màu đá ngả tím; cao hơn thì Boss tím chìm vào nền
const GLOW_SATURATION := 0.7

var _entries: Array = []  # [đối tượng, thuộc tính hoặc tham số shader, màu gốc, màu đích]
var _seen: Dictionary = {}


static func stone_tint(c: Color) -> Color:
	var target := Color.from_hsv(HUE, maxf(c.s, STONE_MIN_SATURATION), c.v, c.a)
	return c.lerp(target, STONE_BLEND)


static func glow_tint(c: Color) -> Color:
	return Color.from_hsv(HUE, GLOW_SATURATION, c.v, c.a)


func capture(rig: LightingRig, built_root: Node) -> void:
	if rig and rig.world_environment and rig.world_environment.environment:
		var env := rig.world_environment.environment
		if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
			for prop in [&"sky_top_color", &"sky_horizon_color", &"ground_horizon_color", &"ground_bottom_color"]:
				_add(env.sky.sky_material, prop, false)
		for prop in [&"ambient_light_color", &"fog_light_color", &"volumetric_fog_albedo"]:
			_add(env, prop, false)
	if rig and rig.sun:
		_add(rig.sun, &"light_color", false)
	if built_root:
		_walk(built_root)


func apply(weight: float) -> void:
	for e in _entries:
		if is_instance_valid(e[0]):
			_write(e[0], e[1], (e[2] as Color).lerp(e[3], clampf(weight, 0.0, 1.0)))


func restore() -> void:
	apply(0.0)


func _walk(node: Node) -> void:
	if node is Light3D:
		_add(node, &"light_color", true)
	if node is GeometryInstance3D:
		_material((node as GeometryInstance3D).material_override)
	if node is MeshInstance3D and (node as MeshInstance3D).mesh:
		var mesh := (node as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			_material((node as MeshInstance3D).get_active_material(i))
	if node is GPUParticles3D and (node as GPUParticles3D).draw_pass_1 is PrimitiveMesh:
		_material(((node as GPUParticles3D).draw_pass_1 as PrimitiveMesh).material)
	for child in node.get_children():
		_walk(child)


## Vật liệu dùng chung chỉ ghi một lần.
func _material(mat: Material) -> void:
	if mat == null or _seen.has(mat):
		return
	_seen[mat] = true
	if mat is BaseMaterial3D:
		var base := mat as BaseMaterial3D
		_add(base, &"albedo_color", base.emission_enabled)
		if base.emission_enabled:
			_add(base, &"emission", true)
	elif mat is ShaderMaterial and (mat as ShaderMaterial).get_shader_parameter(&"mist_color") is Color:
		_add(mat, &"mist_color", false)


func _add(target: Object, prop: StringName, glow: bool) -> void:
	var from: Color = (target as ShaderMaterial).get_shader_parameter(prop) if target is ShaderMaterial else target.get(prop)
	_entries.append([target, prop, from, glow_tint(from) if glow else stone_tint(from)])


func _write(target: Object, prop: StringName, value: Color) -> void:
	if target is ShaderMaterial:
		(target as ShaderMaterial).set_shader_parameter(prop, value)
	else:
		target.set(prop, value)
