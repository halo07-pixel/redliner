class_name BlackCutsFx
extends Node
## Hình của Phán Quyết: vết cắt đen viền đỏ bám trên ngực mục tiêu (theo xương nên giật cùng thân);
## sắp nổ thì rực trắng, nổ thì từng vết phóng thành đường chém xuyên thân + vòng sóng, tia lửa, loé, rung máy.
## Chỉ nghe signal của BlackCuts.

const MARK_SHADER := preload("res://shaders/black_mark.gdshader")
const CUT_SHADER := preload("res://shaders/slash_cut.gdshader")
const RING_SHADER := preload("res://shaders/shock_ring.gdshader")
const CHEST_BONE := &"Chest"
# Chỗ của từng vết quanh ngực: [lệch ngang (m), cao (m), góc trên màn hình (độ)].
const SLOTS := [[-0.34, 2.05, 36.0], [0.34, 1.66, -38.0], [0.1, 2.5, 6.0], [-0.18, 1.25, 72.0]]
const SURFACE_OFFSET := 0.9  # m từ trục mục tiêu ra phía camera
const MARK_SIZE := Vector2(1.25, 0.34)
const COOL_TIME := 0.3
const BLAST_SIZE := Vector2(4.4, 0.8)
const BLAST_STAGGER := 0.05
const BLAST_LIFE := 0.3
const RING_SIZE := 6.5
const RING_LIFE := 0.34
const LIGHT_ENERGY := 8.0
const LIGHT_RANGE := 9.0
const LIGHT_LIFE := 0.3
const SHAKE := Vector2(0.1, 0.34)
const FADE_TIME := 0.3

@export var cuts: BlackCuts
@export var camera_rig: CameraRig
@export var slash_fx: SlashArcFx

var _marks: Dictionary = {}  # instance_id -> Array[Dictionary]
var _effects: Array[Dictionary] = []  # {node, mat, age, life, kind}
var _serial: int = 0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # như SlashArcFx: không vẽ nhầm ở gốc toạ độ
	if cuts:
		cuts.mark_added.connect(_on_mark_added)
		cuts.detonation_started.connect(_on_detonation_started)
		cuts.detonated.connect(_on_detonated)
		cuts.marks_cleared.connect(_on_cleared)


## Số vết đang hiện trên mục tiêu (test).
func mark_nodes(target: Node3D) -> int:
	return (_marks.get(target.get_instance_id(), []) as Array).size()


func _camera_basis() -> Basis:
	var camera := camera_rig.camera_node() if camera_rig else null
	return camera.global_basis.orthonormalized() if camera else Basis.IDENTITY


func _anchor(entry: Dictionary) -> Transform3D:
	var skeleton := entry.skeleton as Skeleton3D
	if is_instance_valid(skeleton):
		return skeleton.get_global_transform_interpolated() * skeleton.get_bone_global_pose(int(entry.bone))
	return (entry.target as Node3D).get_global_transform_interpolated()


func _on_mark_added(target: Node3D, count: int) -> void:
	var list: Array = _marks.get_or_add(target.get_instance_id(), [])
	if count <= list.size():
		for entry: Dictionary in list:
			entry.age = 0.0  # đã đầy: loé lại
		return
	var slot: Array = SLOTS[list.size() % SLOTS.size()]
	var view := _camera_basis()
	var toward := Vector3(view.z.x, 0.0, view.z.z).normalized()
	var right := Vector3(view.x.x, 0.0, view.x.z).normalized()
	var point := target.global_position + toward * SURFACE_OFFSET + right * float(slot[0]) + Vector3.UP * float(slot[1])

	var skeleton: Skeleton3D = null
	var bone := -1
	for found: Node in target.find_children("*", "Skeleton3D", true, false):
		bone = (found as Skeleton3D).find_bone(CHEST_BONE)
		if bone >= 0:
			skeleton = found
			break
	_serial += 1
	var mat := ShaderMaterial.new()
	mat.shader = MARK_SHADER
	mat.render_priority = 3
	mat.set_shader_parameter(&"seed", float(_serial % 23) * 1.7)
	var node := _quad(MARK_SIZE, mat, "BlackMark")
	var entry := {"target": target, "skeleton": skeleton, "bone": bone, "node": node, "mat": mat,
			"angle": deg_to_rad(float(slot[2])), "age": 0.0, "charge": -1.0, "delay": 0.0}
	entry.offset = _anchor(entry).affine_inverse() * point
	list.append(entry)
	_place(entry)


func _on_detonation_started(target: Node3D, _count: int, delay: float) -> void:
	for entry: Dictionary in _marks.get(target.get_instance_id(), []):
		entry.charge = 0.0
		entry.delay = delay


func _on_detonated(target: Node3D, count: int, _damage: float) -> void:
	var list: Array = _marks.get(target.get_instance_id(), [])
	_marks.erase(target.get_instance_id())
	var view := _camera_basis()
	var centre := target.global_position + Vector3.UP * 1.9 + view.z * SURFACE_OFFSET
	for i in list.size():
		var entry: Dictionary = list[i]
		var at: Vector3 = (entry.node as Node3D).global_position
		var angle: float = entry.angle
		(entry.node as Node).queue_free()
		var mat := ShaderMaterial.new()
		mat.shader = CUT_SHADER
		mat.render_priority = 5
		var line := _quad(BLAST_SIZE, mat, "BlackBlast")
		var direction := (view.x * cos(angle) + view.y * sin(angle)).normalized()
		line.global_transform = Transform3D(Basis(direction, view.z.cross(direction).normalized(), view.z), at)
		line.visible = false
		_effects.append({"node": line, "mat": mat, "age": -BLAST_STAGGER * i, "life": BLAST_LIFE, "kind": &"line",
				"basis": line.global_basis})
		if slash_fx:
			slash_fx.spawn_sparks(at, direction)
	var ring_mat := ShaderMaterial.new()
	ring_mat.shader = RING_SHADER
	ring_mat.render_priority = 4
	var ring := _quad(Vector2.ONE * RING_SIZE * (0.6 + 0.1 * count), ring_mat, "BlackRing")
	ring.global_transform = Transform3D(view, centre)
	_effects.append({"node": ring, "mat": ring_mat, "age": 0.0, "life": RING_LIFE, "kind": &"ring"})
	if slash_fx:
		slash_fx.spawn_burst(centre)
	var light := OmniLight3D.new()
	light.top_level = true
	light.light_color = Color(1.0, 0.12, 0.22)
	light.light_energy = LIGHT_ENERGY
	light.omni_range = LIGHT_RANGE
	add_child(light)
	light.global_position = centre + view.z * 0.8
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, LIGHT_LIFE)
	tween.tween_callback(light.queue_free)
	if camera_rig:
		camera_rig.shake(SHAKE.x, SHAKE.y)


func _on_cleared(target: Node3D) -> void:
	for entry: Dictionary in _marks.get(target.get_instance_id(), []):
		_effects.append({"node": entry.node, "mat": entry.mat, "age": 0.0, "life": FADE_TIME, "kind": &"fade"})
	_marks.erase(target.get_instance_id())


func _quad(size: Vector2, mat: Material, node_name: String) -> MeshInstance3D:
	var mesh := QuadMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.name = node_name
	node.top_level = true
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _place(entry: Dictionary) -> void:
	var view := _camera_basis()
	var angle: float = entry.angle
	var direction := (view.x * cos(angle) + view.y * sin(angle)).normalized()
	var node := entry.node as Node3D
	var swell := 1.0
	var heat := 1.0 - clampf(entry.age / COOL_TIME, 0.0, 1.0)
	if entry.charge >= 0.0:  # sắp nổ: rực dần và phình ra
		var ratio := clampf(entry.charge / maxf(entry.delay, 0.001), 0.0, 1.0)
		heat = maxf(heat, ratio * ratio)
		swell = 1.0 + 0.45 * ratio
	(entry.mat as ShaderMaterial).set_shader_parameter(&"heat", heat)
	var stretch := lerpf(0.35, 1.0, clampf(entry.age / 0.08, 0.0, 1.0))
	node.global_transform = Transform3D(Basis(direction, view.z.cross(direction).normalized(), view.z),
			_anchor(entry) * (entry.offset as Vector3))
	node.global_basis = node.global_basis.scaled_local(Vector3(stretch * swell, swell, 1.0))


func _process(delta: float) -> void:
	for id: int in _marks.keys():
		var list: Array = _marks[id]
		for entry: Dictionary in list:
			if not is_instance_valid(entry.target):
				(entry.node as Node).queue_free()
				continue
			entry.age += delta
			if entry.charge >= 0.0:
				entry.charge += delta
			_place(entry)
		list = list.filter(func(e: Dictionary) -> bool: return is_instance_valid(e.target))
		if list.is_empty():
			_marks.erase(id)
		else:
			_marks[id] = list
	for i in range(_effects.size() - 1, -1, -1):
		var fx := _effects[i]
		fx.age += delta
		var node := fx.node as MeshInstance3D
		if fx.age >= fx.life:
			node.queue_free()
			_effects.remove_at(i)
			continue
		if fx.age < 0.0:
			continue
		var t: float = clampf(fx.age / fx.life, 0.0, 1.0)
		var mat := fx.mat as ShaderMaterial
		match fx.kind:
			&"line":
				node.visible = true
				mat.set_shader_parameter(&"width", 1.0 - smoothstep(0.3, 1.0, t))
				mat.set_shader_parameter(&"alpha_mul", 1.0 - smoothstep(0.55, 1.0, t))
				node.global_basis = (fx.basis as Basis).scaled_local(Vector3(lerpf(0.3, 1.15, minf(t / 0.18, 1.0)), 1.0, 1.0))
			&"ring":
				mat.set_shader_parameter(&"progress", t)
			&"fade":
				mat.set_shader_parameter(&"alpha_mul", 1.0 - t)
