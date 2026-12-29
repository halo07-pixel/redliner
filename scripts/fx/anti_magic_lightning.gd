class_name AntiMagicLightning
extends Node3D
## Sét Anti-Magic 3D thủ tục bằng ImmediateMesh: lõi đen đặc viền đỏ thẫm rực,
## seed tái lập theo nhịp 22 Hz, không cấp phát node mỗi khung.

const REBUILD_HZ := 24.0
const CORE_COLOR := Color(0.010, 0.006, 0.018, 0.98)
const AURA_COLOR := Color(0.96, 0.05, 0.17, 0.92)
const SPARK_COLOR := Color(0.75, 0.03, 0.14, 0.90)

var _mesh_inst: MeshInstance3D
var _imm: ImmediateMesh
var _mat: StandardMaterial3D
var _continuous_chains: Array = []  # Array of [Vector3 start, Vector3 end]
var _continuous_on: bool = false
var _continuous_intensity: float = 0.0
var _bursts: Array[Dictionary] = []  # {origin, radius, count, age, duration, seed}
var _tick_acc: float = 0.0
var _last_tick: int = -1


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_imm = ImmediateMesh.new()
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.vertex_color_use_as_albedo = true
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.name = "LightningMesh"
	_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_inst.mesh = _imm
	_mesh_inst.material_override = _mat
	add_child(_mesh_inst)


func set_continuous_arcs(enabled: bool, chains: Array, intensity: float = 1.0) -> void:
	_continuous_on = enabled and intensity > 0.05 and not chains.is_empty()
	_continuous_intensity = clampf(intensity, 0.0, 1.0)
	_continuous_chains = chains if _continuous_on else []
	if not _continuous_on and _bursts.is_empty() and _imm:
		_imm.clear_surfaces()


func spawn_burst(origin: Vector3, radius: float = 2.6, bolt_count: int = 7,
		duration: float = 0.22, seed_val: int = 1) -> void:
	_bursts.append({
		"origin": origin,
		"radius": maxf(radius, 0.5),
		"count": clampi(bolt_count, 2, 12),
		"age": 0.0,
		"duration": clampf(duration, 0.08, 0.6),
		"seed": seed_val,
	})


func clear_active() -> void:
	_continuous_on = false
	_continuous_chains.clear()
	_bursts.clear()
	if _imm:
		_imm.clear_surfaces()


func _process(delta: float) -> void:
	_tick_acc += delta
	for i in range(_bursts.size() - 1, -1, -1):
		var b: Dictionary = _bursts[i]
		b["age"] = float(b["age"]) + delta
		if float(b["age"]) >= float(b["duration"]):
			_bursts.remove_at(i)

	if not _continuous_on and _bursts.is_empty():
		if _imm and _imm.get_surface_count() > 0:
			_imm.clear_surfaces()
		return

	var tick_idx := int(_tick_acc * REBUILD_HZ)
	if tick_idx == _last_tick and not _continuous_on:
		return
	_last_tick = tick_idx
	_rebuild_mesh(tick_idx)


func _rebuild_mesh(tick_idx: int) -> void:
	if _imm == null:
		return
	_imm.clear_surfaces()
	var arcs: Array[Dictionary] = []

	if _continuous_on:
		var rng := RandomNumberGenerator.new()
		rng.seed = 9001 + tick_idx * 37
		for c: Variant in _continuous_chains:
			if c is Array and (c as Array).size() >= 2:
				var a: Vector3 = c[0]
				var b: Vector3 = c[1]
				if a.distance_squared_to(b) > 0.002:
					arcs.append({
						"a": a, "b": b,
						"jag": 0.11 * _continuous_intensity,
						"width": 0.011 * (0.65 + 0.55 * _continuous_intensity),
						"seed": rng.randi(),
						"alpha": _continuous_intensity,
					})

	for b: Dictionary in _bursts:
		var u := clampf(float(b["age"]) / float(b["duration"]), 0.0, 1.0)
		var fade := 1.0 - u * u
		var rng := RandomNumberGenerator.new()
		rng.seed = int(b["seed"]) * 131 + tick_idx * 17
		var origin: Vector3 = b["origin"]
		var radius: float = float(b["radius"])
		var cnt: int = int(b["count"])
		for k in cnt:
			var ang := (TAU / float(cnt)) * float(k) + rng.randf_range(-0.35, 0.35)
			var elev := rng.randf_range(-0.25, 0.68)
			var dir := Vector3(cos(ang) * cos(elev), sin(elev), sin(ang) * cos(elev)).normalized()
			var tip := origin + dir * rng.randf_range(radius * 0.55, radius)
			arcs.append({
				"a": origin + Vector3(0.0, 0.08, 0.0), "b": tip,
				"jag": radius * 0.18,
				"width": 0.016 * fade,
				"seed": rng.randi(),
				"alpha": fade,
			})

	if arcs.is_empty():
		return

	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	var cam_pos := cam.global_position if cam and is_instance_valid(cam) else Vector3(0.0, 2.0, 6.0)

	_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for arc: Dictionary in arcs:
		_emit_bolt(arc["a"], arc["b"], float(arc["jag"]), float(arc["width"]), int(arc["seed"]), float(arc["alpha"]), cam_pos)
	_imm.surface_end()


func _emit_bolt(a: Vector3, b: Vector3, jag: float, width: float, seed_val: int, alpha: float, cam_pos: Vector3) -> void:
	var ab := b - a
	var length := ab.length()
	if length < 0.02:
		return
	var dir := ab / length
	var ref_up := Vector3.UP if absf(dir.y) < 0.92 else Vector3.RIGHT
	var side := dir.cross(ref_up).normalized()
	var up := side.cross(dir).normalized()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	const SEGS := 10
	var pts: Array[Vector3] = []
	pts.resize(SEGS + 1)
	for i in SEGS + 1:
		var t := float(i) / float(SEGS)
		var p := a.lerp(b, t)
		if i > 0 and i < SEGS:
			var env := sin(PI * t)
			p += side * rng.randf_range(-jag, jag) * env + up * rng.randf_range(-jag, jag) * env
		pts[i] = p

	var view_dir := (cam_pos - a.lerp(b, 0.5)).normalized()
	var aura := Color(AURA_COLOR.r, AURA_COLOR.g, AURA_COLOR.b, AURA_COLOR.a * alpha)
	var core := Color(CORE_COLOR.r, CORE_COLOR.g, CORE_COLOR.b, CORE_COLOR.a * alpha)
	var spark := Color(SPARK_COLOR.r, SPARK_COLOR.g, SPARK_COLOR.b, SPARK_COLOR.a * alpha)

	for i in SEGS:
		var p0 := pts[i]
		var p1 := pts[i + 1]
		var seg := (p1 - p0).normalized()
		var n := seg.cross(view_dir).normalized()
		if n.length_squared() < 0.01:
			n = side
		var taper := 1.0 - 0.35 * (float(i) / float(SEGS))
		_quad(p0, p1, n * (width * 1.95 * taper), aura if (i % 2 == 0) else spark)
		_quad(p0 + view_dir * 0.005, p1 + view_dir * 0.005, n * (width * 0.88 * taper), core)


func _quad(p0: Vector3, p1: Vector3, hw: Vector3, col: Color) -> void:
	_imm.surface_set_color(col); _imm.surface_add_vertex(p0 - hw)
	_imm.surface_set_color(col); _imm.surface_add_vertex(p0 + hw)
	_imm.surface_set_color(col); _imm.surface_add_vertex(p1 + hw)
	_imm.surface_set_color(col); _imm.surface_add_vertex(p0 - hw)
	_imm.surface_set_color(col); _imm.surface_add_vertex(p1 + hw)
	_imm.surface_set_color(col); _imm.surface_add_vertex(p1 - hw)
