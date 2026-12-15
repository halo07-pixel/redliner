class_name SpellRigLayers
extends RefCounted
## Cấu hình và cập nhật các lớp vòng phép cho SpellRig: 5 vòng chính đồng trục (mở dần theo cấp 1-3),
## 1 vòng cổ ngữ phẳng dưới chân và 8 vòng vệ tinh. Tách khỏi SpellRig để giữ kích thước file gọn.

enum Kind { MAIN, GROUND, SATELLITE }

const CIRCLE_SHADER := preload("res://shaders/spell_circle.gdshader")
const ART_CORE := preload("res://assets/spell/ring_core.png")
const ART_MID := preload("res://assets/spell/ring_mid.png")
const ART_SEAL := preload("res://assets/spell/ring_seal.png")
const ART_OUTER := preload("res://assets/spell/ring_outer.png")
const ART_GROUND := preload("res://assets/spell/ring_ground.png")
const ART_SAT: Array[Texture2D] = [
	preload("res://assets/spell/ring_sat_0.png"),
	preload("res://assets/spell/ring_sat_1.png"),
	preload("res://assets/spell/ring_sat_2.png"),
	preload("res://assets/spell/ring_sat_3.png"),
]

const UNLOCK_RATE := 3.5
const AIR_MAIN_SCALE := 0.56
const AIR_SAT_SCALE := 0.58
const AIR_Z_OFFSET := -0.35


class Layer extends RefCounted:
	var node: MeshInstance3D
	var mat: ShaderMaterial
	var kind: int = 0
	var order: int = 0
	var min_level: int = 1
	var radius: float = 1.0
	var z: float = 0.0
	var z_compact: float = 0.0
	var z_tunnel: float = 0.0
	var spin: float = 0.0
	var delay: float = 0.0
	var duration: float = 0.4
	var intensity: float = 1.0
	var far: float = 0.0
	var phase_seed: float = 0.0
	var angle: float = 0.0
	var spin_now: float = 0.0
	var scale_now: float = 0.0
	var z_now: float = 0.0
	var intensity_now: float = 0.0
	var unlock_t: float = 0.0
	# vệ tinh
	var orbit_radius: float = 0.0
	var orbit_angle: float = 0.0
	var orbit_speed: float = 0.0
	var tilt: Vector2 = Vector2.ZERO


static func build_all(parent: Node3D, satellite_count: int) -> Array[Layer]:
	var layers: Array[Layer] = []
	# 5 vòng chính đồng trục có thị sai sâu dần; vòng 4 mở ở cấp 2, vòng 5 mở ở cấp 3.
	layers.append(_add(parent, Kind.MAIN, 0, 1, ART_CORE, 0.58, -0.26, -0.20, -0.45, 85.0, 0.00, 0.34, 1.05, 0.00))
	layers.append(_add(parent, Kind.MAIN, 1, 1, ART_MID, 1.08, -0.70, -0.42, -1.20, -46.0, 0.08, 0.40, 0.90, 0.05))
	layers.append(_add(parent, Kind.MAIN, 2, 1, ART_SEAL, 1.62, -1.22, -0.68, -2.15, 30.0, 0.14, 0.44, 0.85, 0.12))
	layers.append(_add(parent, Kind.MAIN, 3, 2, ART_OUTER, 2.25, -1.82, -0.95, -3.30, -22.0, 0.18, 0.48, 0.85, 0.22))
	layers.append(_add(parent, Kind.MAIN, 4, 3, ART_GROUND, 2.85, -2.50, -1.25, -4.65, 16.0, 0.22, 0.52, 0.88, 0.32))
	# 1 vòng cổ ngữ phẳng dưới chân (chỉ hiện ở mặt đất).
	layers.append(_add(parent, Kind.GROUND, 5, 1, ART_GROUND, 1.75, 0.0, 0.0, 0.0, -24.0, 0.02, 0.45, 0.72, 0.15))

	var rng := RandomNumberGenerator.new()
	rng.seed = 20241204
	for i in satellite_count:
		var min_lvl := 1 if i < 4 else (2 if i < 6 else 3)
		var layer := _add(parent, Kind.SATELLITE, 6 + i, min_lvl, ART_SAT[i % ART_SAT.size()],
			rng.randf_range(0.26, 0.46), -0.55 - 0.24 * i, -0.45 - 0.1 * (i % 3), -2.2 - 0.2 * i,
			rng.randf_range(45.0, 95.0) * (1.0 if i % 2 == 0 else -1.0),
			0.22 + 0.04 * i, 0.35, 0.95, 0.7 if i % 2 == 1 else 0.25)
		layer.orbit_radius = 1.35 + 0.32 * (i % 3)
		layer.orbit_angle = 360.0 * float(i) / float(maxi(satellite_count, 1))
		layer.orbit_speed = (24.0 + 6.0 * i) * (-1.0 if i % 2 == 0 else 1.0)
		layer.tilt = Vector2(rng.randf_range(-0.48, 0.48), rng.randf_range(-0.55, 0.55))
		layers.append(layer)
	return layers


static func _add(parent: Node3D, kind: int, order: int, min_level: int, art: Texture2D, radius: float,
		z: float, z_compact: float, z_tunnel: float, spin: float, delay: float, duration: float,
		intensity: float, far: float) -> Layer:
	var layer := Layer.new()
	layer.kind = kind
	layer.order = order
	layer.min_level = min_level
	layer.radius = radius
	layer.z = z
	layer.z_compact = z_compact
	layer.z_tunnel = z_tunnel
	layer.spin = spin
	layer.delay = delay
	layer.duration = duration
	layer.intensity = intensity
	layer.far = far
	layer.phase_seed = float(order) * 3.7
	layer.angle = float(order) * 41.0
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mesh := MeshInstance3D.new()
	mesh.mesh = quad
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = CIRCLE_SHADER
	mat.set_shader_parameter("art", art)
	mat.set_shader_parameter("seed", layer.phase_seed)
	mat.set_shader_parameter("sweep_speed", 0.85 + 0.25 * float(order % 3))
	mesh.material_override = mat
	mesh.visible = false
	parent.add_child(mesh)
	layer.node = mesh
	layer.mat = mat
	return layer


static func reset_layers(layers: Array[Layer]) -> void:
	for layer in layers:
		layer.unlock_t = 1.0 if layer.min_level <= 1 else 0.0
		layer.scale_now = 0.0
		layer.intensity_now = 0.0
		layer.spin_now = layer.spin
		layer.node.visible = false


static func update_layer(layer: Layer, delta: float, state: Dictionary) -> void:
	var air: bool = state["air"]
	if air and layer.kind == Kind.GROUND:
		layer.node.visible = false
		return

	var lvl: int = state["level"]
	if lvl >= layer.min_level:
		layer.unlock_t = move_toward(layer.unlock_t, 1.0, delta * UNLOCK_RATE)
	else:
		layer.unlock_t = 0.0
	if layer.unlock_t <= 0.001:
		layer.node.visible = false
		return

	var t: float = state["t"]
	var f: float = state["f"]
	var pre: float = state["pre"]
	var c: float = state["charge"]
	var pulse: float = state["pulse"]
	var fizzle: bool = state["fizzle"]
	var failed: bool = state["failed"]
	var fz: float = state["fz"]
	var fade_start: float = state["fade_start"]
	var brightness: float = state["brightness"]
	var chest_height: float = state["chest_height"]
	var forward_offset: float = state["forward_offset"]

	var appear_raw := SpellCurves.segment(t, layer.delay, layer.duration) * layer.unlock_t
	var appear := SpellCurves.ease_out_back(appear_raw, 1.15)
	var breathe := 1.0 + 0.025 * sin(t * (5.0 + 5.0 * c) + layer.phase_seed)
	var lvl_boost := 1.0 + 0.14 * float(lvl - 1)
	var air_scale := (AIR_SAT_SCALE if layer.kind == Kind.SATELLITE else AIR_MAIN_SCALE) if air else 1.0
	var scale_t := layer.radius * appear * (1.0 - 0.22 * c) * breathe * (1.0 + 0.16 * pulse) * air_scale
	if layer.kind == Kind.GROUND:
		scale_t = layer.radius * appear * (0.9 + 0.25 * float(lvl - 1)) * (1.0 + 0.1 * pulse)

	var z_base := lerpf(layer.z, layer.z_compact, c) + (AIR_Z_OFFSET if air else 0.0)
	var z_t := lerpf(-0.15, z_base, appear)
	var spin_t := layer.spin * (1.0 + 2.4 * c + 0.45 * float(lvl - 1)) * (1.0 + 4.5 * (1.0 - appear_raw))
	var intensity_t := layer.intensity * appear_raw * (0.8 + 0.85 * c + 0.9 * pulse) * lvl_boost
	var dissolve := 0.0
	var orbit_scale := (1.0 - 0.30 * c) * appear * (AIR_SAT_SCALE if air else 1.0)
	var orbit_speed := layer.orbit_speed * (1.0 + 2.0 * c)

	if pre > 0.0 and f < 0.0:
		scale_t *= 1.0 - 0.18 * SpellCurves.ease_in_cubic(pre)
		z_t += 0.2 * pre
		intensity_t *= 1.0 + pre
		spin_t *= 1.0 + 2.0 * pre
	if f >= 0.0:
		var snap := SpellCurves.ease_out_cubic(SpellCurves.segment(f, 0.0, 0.28))
		if layer.kind == Kind.GROUND:
			scale_t = layer.radius * appear * lerpf(1.0, 1.65, snap)
			dissolve = SpellCurves.ease_in_out(SpellCurves.segment(f, fade_start * 0.6, 0.35))
		else:
			scale_t = layer.radius * appear * lerpf(0.76, 1.32, snap) * (1.0 + 0.08 * f) * air_scale
			z_t = lerpf(z_base, layer.z_tunnel, snap)
			spin_t = -layer.spin * 5.0 * SpellCurves.decay_pulse(f, 3.0) + layer.spin * 0.5
			intensity_t = layer.intensity * (1.0 + 2.0 * SpellCurves.decay_pulse(f, 5.0)) * lvl_boost
			var fade_order := float(maxi(4 - layer.order, 0)) if layer.order < 5 else float(layer.order - 5) * 0.45
			dissolve = SpellCurves.ease_in_out(SpellCurves.segment(f, fade_start + fade_order * 0.06, 0.35))
			orbit_scale *= 1.0 + 1.4 * SpellCurves.ease_out_cubic(SpellCurves.segment(f, 0.0, 0.5))
			z_t -= 8.0 * SpellCurves.ease_out_cubic(SpellCurves.segment(f, 0.0, 0.6)) if layer.kind == Kind.SATELLITE else 0.0
	if fizzle:
		dissolve = SpellCurves.ease_in_out(SpellCurves.segment(fz, float(layer.order) * 0.025, 0.25))
		intensity_t *= 1.0 + (-0.75 if failed else 0.8) * SpellCurves.decay_pulse(fz, 8.0)
		spin_t *= 3.0
		scale_t *= 1.0 - 0.15 * SpellCurves.ease_out_cubic(SpellCurves.segment(fz, 0.0, 0.3))

	var k := 1.0 - exp(-22.0 * delta)
	layer.spin_now = lerpf(layer.spin_now, spin_t, 1.0 - exp(-6.0 * delta))
	layer.angle += layer.spin_now * delta
	layer.scale_now = lerpf(layer.scale_now, scale_t, k) if appear_raw > 0.999 else scale_t
	layer.z_now = lerpf(layer.z_now, z_t, k) if appear_raw > 0.999 else z_t
	layer.intensity_now = lerpf(layer.intensity_now, intensity_t, k) if appear_raw > 0.999 else intensity_t

	var rot := Basis.IDENTITY
	var pos := Vector3.ZERO
	match layer.kind:
		Kind.MAIN:
			rot = Basis(Vector3.BACK, deg_to_rad(layer.angle))
			pos = Vector3(0.0, 0.0, layer.z_now)
		Kind.GROUND:
			rot = Basis(Vector3.RIGHT, -PI * 0.5) * Basis(Vector3.BACK, deg_to_rad(layer.angle))
			pos = Vector3(0.0, -chest_height + 0.06, forward_offset)
		_:
			layer.orbit_angle += orbit_speed * delta
			var orbit := layer.orbit_radius * orbit_scale
			rot = Basis(Vector3.UP, layer.tilt.y) * Basis(Vector3.RIGHT, layer.tilt.x) \
				* Basis(Vector3.BACK, deg_to_rad(layer.angle))
			pos = Vector3(cos(deg_to_rad(layer.orbit_angle)) * orbit,
				sin(deg_to_rad(layer.orbit_angle)) * orbit, layer.z_now)
	var scale_value := maxf(layer.scale_now, 0.0001)
	layer.node.transform = Transform3D(rot.scaled(Vector3.ONE * scale_value), pos)
	layer.node.visible = layer.scale_now > 0.001 and layer.intensity_now > 0.001 and dissolve < 0.999
	layer.mat.set_shader_parameter("intensity", layer.intensity_now * brightness)
	layer.mat.set_shader_parameter("reveal", appear_raw)
	layer.mat.set_shader_parameter("dissolve", dissolve)
