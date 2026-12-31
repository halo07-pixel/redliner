class_name SlashArcFx
extends Node
## Đại kiếm: cung chém lưỡi liềm lúc lưỡi quét tới, và vết cắt + tia lửa + loé sáng tại chỗ trúng.
## Chỉ nghe signal của PlayerCombat. Cung đứng hình theo hit-stop của nhân vật.

const ARC_SHADER := preload("res://shaders/slash_arc.gdshader")
const CUT_SHADER := preload("res://shaders/slash_cut.gdshader")
const ARC_HALF_ANGLE := deg_to_rad(108.0)
const ARC_SEGMENTS := 36
const ARC_HEIGHT := 1.15  # m trên gốc người chơi
const ARC_LIFT_PITCH := deg_to_rad(26.0)  # ngửa cung về phía camera cho dễ đọc
const FROZEN_AGE_RATE := 0.15
# Theo `greatsword_swung(step)`: [bán kính, bề dày, roll quanh hướng nhìn (độ), lật hướng quét, đời (s), lệch yaw (độ)].
# Đòn bổ nghiêng + lệch yaw: cung thẳng đứng nhìn từ sau lưng chỉ còn một vạch.
const STYLES := {
	0: [2.7, 1.3, 26.0, false, 0.26, 0.0],
	1: [2.7, 1.3, -26.0, true, 0.26, 0.0],
	2: [3.4, 1.75, 64.0, false, 0.36, 32.0],
	3: [3.4, 1.75, 64.0, false, 0.36, 32.0],
	4: [3.0, 1.3, 8.0, false, 0.3, 0.0],
	5: [2.8, 1.3, 44.0, false, 0.28, 0.0],
	6: [2.9, 1.0, -12.0, true, 0.26, 0.0],
}
const CHARGED_SCALE := 1.3
const CUT_LENGTH := 2.3
const CUT_WIDTH := 0.72
const CUT_LIFE := 0.2
const CUT_HEAVY_SCALE := 1.4
const SPARK_COUNT := 26
const SPARK_LIFE := 0.32
const LIGHT_ENERGY := 3.5
const LIGHT_RANGE := 6.5
const LIGHT_LIFE := 0.16
const HIT_COLOR := Color(1.0, 0.18, 0.28)
const BURST_COUNT := 70

@export var combat: PlayerCombat
@export var body: Node3D
@export var animator: Node
@export var camera_rig: CameraRig

var _pending: int = -1  # đòn đang vung, chờ tới lúc chạm
var _last_step: int = 0
var _cut_count: int = 0
var _live: Array[Dictionary] = []  # {node, mat, age, life, kind, scale}
var _spark_process: ParticleProcessMaterial
var _burst_process: ParticleProcessMaterial
var _spark_mesh: QuadMesh


func _ready() -> void:
	# nội suy vật lý đang bật: node FX sinh trong callback vật lý sẽ bị vẽ ở gốc toạ độ một khung
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if combat:
		combat.greatsword_swung.connect(_on_swung)
		combat.combo_attacked.connect(_on_contact)
		combat.swing_cancelled.connect(func() -> void: _pending = -1)
		combat.greatsword_hit.connect(_on_hit)
	_spark_process = ParticleProcessMaterial.new()
	_spark_process.direction = Vector3.UP
	_spark_process.spread = 26.0
	_spark_process.initial_velocity_min = 6.0
	_spark_process.initial_velocity_max = 17.0
	_spark_process.gravity = Vector3(0.0, -14.0, 0.0)
	_spark_process.damping_min = 8.0
	_spark_process.damping_max = 18.0
	_spark_process.scale_min = 0.5
	_spark_process.scale_max = 1.3
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.95, 0.9, 1.0))
	ramp.set_color(1, Color(1.0, 0.05, 0.15, 0.0))
	ramp.add_point(0.35, Color(1.0, 0.25, 0.3, 1.0))
	var ramp_texture := GradientTexture1D.new()
	ramp_texture.gradient = ramp
	ramp_texture.use_hdr = true
	_spark_process.color_ramp = ramp_texture
	_burst_process = _spark_process.duplicate()
	_burst_process.spread = 180.0
	_burst_process.initial_velocity_min = 9.0
	_burst_process.initial_velocity_max = 20.0
	_spark_mesh = QuadMesh.new()
	_spark_mesh.size = Vector2(0.035, 0.42)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(2.6, 2.0, 2.0)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_spark_mesh.material = mat


## Số hiệu ứng đang sống (test).
func live_count() -> int:
	return _live.size()


func _on_swung(step: int) -> void:
	_pending = step
	_last_step = step


func _on_contact(_step: int, _is_heavy: bool, _is_riposte: bool) -> void:
	if _pending < 0 or body == null or not body.is_inside_tree():
		return
	var style: Array = STYLES.get(_pending, STYLES[0])
	var size := CHARGED_SCALE if combat.gs_is_charged_hit() else 1.0
	_pending = -1
	var mat := ShaderMaterial.new()
	mat.shader = ARC_SHADER
	mat.set_shader_parameter(&"flip", 1.0 if style[3] else 0.0)
	mat.set_shader_parameter(&"seed", float(_cut_count % 17) * 3.1)
	var arc := _add_mesh(_build_arc(float(style[0]) * size, float(style[1]) * size), mat, "SlashArc")
	var yaw := Basis(Vector3.UP, body.global_rotation.y + deg_to_rad(float(style[5])))
	var basis := yaw * Basis(Vector3.RIGHT, ARC_LIFT_PITCH) * Basis(Vector3.BACK, deg_to_rad(float(style[2])))
	arc.global_transform = Transform3D(basis, body.global_position + Vector3.UP * ARC_HEIGHT)
	_live.append({"node": arc, "mat": mat, "age": 0.0, "life": float(style[4]), "kind": &"arc", "basis": basis})
	_animate(_live.back())


func _on_hit(hurtbox: Hurtbox, heavy: bool) -> void:
	if body == null or not is_inside_tree():
		return
	var target := (hurtbox.health.get_parent() if hurtbox.health else hurtbox.get_parent()) as Node3D
	if target == null:
		return
	var from := body.global_position
	var flat := Vector3(from.x - target.global_position.x, 0.0, from.z - target.global_position.z)
	var point := target.global_position + flat.limit_length(StrikeAssist.body_radius(target)) \
		+ Vector3.UP * (1.9 if heavy else 1.35)
	var camera := camera_rig.camera_node() if camera_rig else null
	var view := camera.global_basis if camera else Basis.IDENTITY
	point += view.z * 0.35  # kéo về phía camera để không chìm trong thân
	var angle := _cut_angle(_last_step)
	var direction := (view.x * cos(angle) + view.y * sin(angle)).normalized()
	_spawn_cut(point, direction, view.z, CUT_HEAVY_SCALE if heavy else 1.0)
	spawn_sparks(point, direction)
	_spawn_light(point)


## Hướng lưỡi đi trên màn hình (rad), suy từ cùng kiểu cung nên vết cắt luôn thuận theo đòn.
func _cut_angle(step: int) -> float:
	_cut_count += 1
	var jitter := deg_to_rad(float((_cut_count * 37) % 17) - 8.0)
	var style: Array = STYLES.get(step, STYLES[0])
	return deg_to_rad(float(style[2])) + (0.0 if style[3] else PI) + jitter


func _spawn_cut(point: Vector3, direction: Vector3, toward_camera: Vector3, size: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = CUT_SHADER
	mat.render_priority = 4
	var quad := QuadMesh.new()
	quad.size = Vector2(CUT_LENGTH * size, CUT_WIDTH * size)
	var cut := _add_mesh(quad, mat, "SlashCut")
	var side := toward_camera.cross(direction).normalized()
	var basis := Basis(direction, side, direction.cross(side))
	cut.global_transform = Transform3D(basis, point)
	_live.append({"node": cut, "mat": mat, "age": 0.0, "life": CUT_LIFE * size, "kind": &"cut", "basis": basis})
	_animate(_live.back())


## Tia lửa theo đường chém: phun mạnh theo `direction`, một ít dội ngược.
func spawn_sparks(point: Vector3, direction: Vector3) -> void:
	_emit_sparks(point, direction, SPARK_COUNT, _spark_process)
	_emit_sparks(point, -direction, SPARK_COUNT / 2, _spark_process)


## Tia lửa toé mọi hướng (Phán Quyết nổ).
func spawn_burst(point: Vector3) -> void:
	_emit_sparks(point, Vector3.UP, BURST_COUNT, _burst_process)


func _emit_sparks(point: Vector3, direction: Vector3, amount: int, process: ParticleProcessMaterial) -> void:
	var sparks := GPUParticles3D.new()
	sparks.top_level = true
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.amount = amount
	sparks.lifetime = SPARK_LIFE
	sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	sparks.process_material = process
	sparks.draw_pass_1 = _spark_mesh
	add_child(sparks)
	var side := direction.cross(Vector3.FORWARD if absf(direction.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	sparks.global_transform = Transform3D(Basis(side, direction, side.cross(direction)), point)
	sparks.emitting = true
	get_tree().create_timer(SPARK_LIFE + 0.2).timeout.connect(sparks.queue_free)


func _spawn_light(point: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = HIT_COLOR
	light.light_energy = LIGHT_ENERGY
	light.omni_range = LIGHT_RANGE
	light.shadow_enabled = false
	light.top_level = true
	add_child(light)
	light.global_position = point
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, LIGHT_LIFE)
	tween.tween_callback(light.queue_free)


func _add_mesh(mesh: Mesh, mat: Material, node_name: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.top_level = true
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## Dải cong trong mặt XZ, giữa cung hướng -Z; UV.x 0 ở đầu bên phải, UV.y 0 ở mép trong.
func _build_arc(radius: float, thickness: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in ARC_SEGMENTS + 1:
		var t := float(i) / ARC_SEGMENTS
		var angle := lerpf(ARC_HALF_ANGLE, -ARC_HALF_ANGLE, t)
		var inner := radius - thickness * pow(maxf(sin(t * PI), 0.0), 0.8)
		var out_dir := Vector3(sin(angle), 0.0, -cos(angle))
		st.set_uv(Vector2(t, 0.0))
		st.add_vertex(out_dir * inner)
		st.set_uv(Vector2(t, 1.0))
		st.add_vertex(out_dir * radius)
	return st.commit()


func _process(delta: float) -> void:
	if _live.is_empty():
		return
	var frozen := animator != null and animator.has_method(&"is_hit_stopped") and bool(animator.call(&"is_hit_stopped"))
	for i in range(_live.size() - 1, -1, -1):
		var entry := _live[i]
		entry.age += delta * (FROZEN_AGE_RATE if frozen else 1.0)
		if entry.age >= entry.life or not is_instance_valid(entry.node):
			if is_instance_valid(entry.node):
				(entry.node as Node).queue_free()
			_live.remove_at(i)
			continue
		_animate(entry)


func _animate(entry: Dictionary) -> void:
	var t: float = clampf(entry.age / entry.life, 0.0, 1.0)
	var mat := entry.mat as ShaderMaterial
	var node := entry.node as Node3D
	if entry.kind == &"arc":
		mat.set_shader_parameter(&"progress", t)
		var grow := lerpf(0.94, 1.1, 1.0 - pow(1.0 - t, 3.0))
		node.global_basis = (entry.basis as Basis).scaled_local(Vector3.ONE * grow)
	else:
		var stretch := lerpf(0.45, 1.15, minf(t / 0.2, 1.0))
		mat.set_shader_parameter(&"width", 1.0 - smoothstep(0.25, 1.0, t))
		mat.set_shader_parameter(&"alpha_mul", 1.0 - smoothstep(0.6, 1.0, t))
		node.global_basis = (entry.basis as Basis).scaled_local(Vector3(stretch, 1.0, 1.0))
