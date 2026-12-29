class_name BlackAstaAura
extends Node
## Hiệu ứng 1 Cánh Đen Black Asta bên vai phải + hạt Anti-Magic khi Nộ cao (>= 50),
## đang chạy bứt (Rush), Black Meteorite (JumpSlash), tụ lực hoặc tung kỹ năng đại kiếm.

const WING_SHADER := preload("res://shaders/black_wing.gdshader")
const ARM_SHADER := preload("res://shaders/anti_magic_arm.gdshader")
const LIGHTNING_SCRIPT := preload("res://scripts/fx/anti_magic_lightning.gd")
const RAGE_WING_THRESHOLD := 50.0
const RAGE_ARM_THRESHOLD := 30.0
const FADE_SPEED := 7.5

@export var model: Node3D
@export var character: CharacterBody3D
@export var rage: Rage
@export var combat: PlayerCombat
@export var skills: GreatswordSkills

var _attach: BoneAttachment3D
var _wing_root: Node3D
var _wing_mat: ShaderMaterial
var _embers: GPUParticles3D
var _skeleton: Skeleton3D
var _arm_mats: Array[Dictionary] = []  # {mat, min_creep, max_creep}
var _arm_nodes: Array[Node3D] = []
var _lightning: Node3D
var _gs_vis: Node3D
var _strength: float = 0.0
var _arm_strength: float = 0.0
var _pulse: float = 0.0
var _wave_phase: float = 0.0


func _ready() -> void:
	process_priority = 120
	_build_wing.call_deferred()


func _build_wing() -> void:
	if model == null:
		return
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var sk := found[0] as Skeleton3D
	if sk.find_bone(&"Chest") < 0:
		return
	_skeleton = sk

	_attach = BoneAttachment3D.new()
	_attach.name = "BlackAstaWingAttach"
	_attach.bone_name = &"Chest"
	sk.add_child(_attach)

	_wing_root = Node3D.new()
	_wing_root.name = "BlackAstaWing"
	# Gắn phía sau vai phải (+X = bên phải nhân vật, +Z = phía sau lưng)
	_wing_root.position = Vector3(0.14, 0.14, 0.12)
	_wing_root.visible = false
	_attach.add_child(_wing_root)

	_wing_mat = ShaderMaterial.new()
	_wing_mat.shader = WING_SHADER
	_wing_mat.set_shader_parameter(&"strength", 0.0)

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "WingMesh"
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_inst.mesh = _make_devil_wing_mesh()
	mesh_inst.material_override = _wing_mat
	_wing_root.add_child(mesh_inst)

	_embers = GPUParticles3D.new()
	_embers.name = "AntiMagicEmbers"
	_embers.amount = 36
	_embers.lifetime = 0.52
	_embers.emitting = false
	_embers.transform_align = GPUParticles3D.TRANSFORM_ALIGN_LOCAL_BILLBOARD
	_embers.transform_align_axis = RenderingServer.PARTICLES_ALIGN_AXIS_Y
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.36, 0.36, 0.28)
	pm.direction = Vector3(0.28, 0.80, 0.35).normalized()
	pm.spread = 46.0
	pm.initial_velocity_min = 0.9
	pm.initial_velocity_max = 2.4
	pm.gravity = Vector3(0.0, 1.8, 0.0)
	pm.use_scale_3d = true
	pm.scale_3d_min = Vector3(0.014, 0.055, 0.014)
	pm.scale_3d_max = Vector3(0.028, 0.13, 0.028)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	grad.colors = PackedColorArray([Color(0.95, 0.14, 0.28, 0.95), Color(0.35, 0.04, 0.10, 0.85), Color(0.05, 0.01, 0.03, 0.0)])
	var tex := GradientTexture1D.new()
	tex.gradient = grad
	pm.color_ramp = tex
	_embers.process_material = pm
	var diamond := SphereMesh.new()
	diamond.radius = 0.5
	diamond.height = 1.6
	diamond.radial_segments = 4
	diamond.rings = 1
	var emat := StandardMaterial3D.new()
	emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	emat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	emat.vertex_color_use_as_albedo = true
	emat.albedo_color = Color.WHITE
	diamond.material = emat
	_embers.draw_pass_1 = diamond
	_wing_root.add_child(_embers)

	_build_arm_corruption(sk)
	_lightning = LIGHTNING_SCRIPT.new()
	_lightning.name = "AntiMagicLightning"
	_wing_root.add_child(_lightning)
	if skills and skills.has_signal(&"black_asta_activated"):
		skills.connect(&"black_asta_activated", func(o: Vector3) -> void:
			_pulse = 1.0
			if _lightning:
				_lightning.spawn_burst(o, 3.2, 9, 0.26, 77))
	if combat and combat.has_signal(&"heavy_smashed"):
		combat.heavy_smashed.connect(func(o: Vector3, _d: Vector3, pwr: float) -> void:
			if _lightning and character and character.has_method(&"is_heavy_weapon") and bool(character.call(&"is_heavy_weapon")):
				_lightning.spawn_burst(o + Vector3.UP * 0.25, 2.8 * pwr, 8, 0.22, int(absf(o.x * 19.0 + o.z * 31.0)) + 5))


func _build_arm_corruption(sk: Skeleton3D) -> void:
	# Bọc lớp Hắc Ám & Mạch Anti-Magic từ bàn tay phải (Hand_L) -> cẳng tay -> bắp tay -> vai
	var segments := [
		["Hand_L", "Index1_L", 0.040, 0.032, 0.0, 0.36, 0.4, 0.10],
		["LowerArm_L", "Hand_L", 0.045, 0.034, 0.18, 0.64, 1.3, 0.24],
		["UpperArm_L", "LowerArm_L", 0.054, 0.044, 0.44, 0.90, 2.4, 0.26],
		["Clavicle_L", "UpperArm_L", 0.050, 0.042, 0.72, 1.00, 3.6, 0.14],
	]
	for seg: Array in segments:
		var bone_name: String = seg[0]
		var child_name: String = seg[1]
		var bi := sk.find_bone(bone_name)
		if bi < 0:
			continue
		var attach := BoneAttachment3D.new()
		attach.name = "Corrupt_%s" % bone_name
		attach.bone_name = bone_name
		sk.add_child(attach)
		var ci := sk.find_bone(child_name)
		var axis_local := Vector3.UP
		var seg_len: float = float(seg[7])
		if ci >= 0:
			var d_vec := sk.get_bone_global_rest(bi).affine_inverse() * sk.get_bone_global_rest(ci).origin
			if d_vec.length() > 0.03:
				axis_local = d_vec.normalized()
				seg_len = minf(d_vec.length() * 1.04, seg_len * 1.35)
		var cyl := CylinderMesh.new()
		cyl.top_radius = float(seg[3])
		cyl.bottom_radius = float(seg[2])
		cyl.height = seg_len
		cyl.radial_segments = 16
		cyl.rings = 4
		cyl.cap_top = true
		cyl.cap_bottom = true
		var mat := ShaderMaterial.new()
		mat.shader = ARM_SHADER
		mat.set_shader_parameter(&"creep", 0.0)
		mat.set_shader_parameter(&"phase_offset", float(seg[6]))
		var mesh_inst := MeshInstance3D.new()
		mesh_inst.name = "CorruptMesh"
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh_inst.mesh = cyl
		mesh_inst.material_override = mat
		mesh_inst.position = axis_local * (seg_len * 0.5)
		mesh_inst.quaternion = Quaternion(Vector3.UP, axis_local)
		mesh_inst.visible = false
		attach.add_child(mesh_inst)
		_arm_mats.append({"mat": mat, "node": mesh_inst, "min_c": float(seg[4]), "max_c": float(seg[5])})
		_arm_nodes.append(attach)


func _make_devil_wing_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 6 dải lửa cánh dơi cong nhiều đốt (UV.x = 0..1) giúp vertex shader uốn lượn như lửa đen lỏng
	var plumes := [
		[Vector3(0.0, 0.04, 0.0), Vector3(0.32, 0.62, 0.28), Vector3(0.84, 1.02, 0.44), 0.20, 0.10],
		[Vector3(0.0, 0.02, 0.02), Vector3(0.42, 0.44, 0.34), Vector3(1.06, 0.66, 0.52), 0.22, -0.05],
		[Vector3(0.0, -0.02, 0.02), Vector3(0.48, 0.18, 0.38), Vector3(1.08, 0.24, 0.58), 0.19, 0.08],
		[Vector3(0.0, -0.05, 0.02), Vector3(0.42, -0.10, 0.34), Vector3(0.86, -0.26, 0.50), 0.16, -0.08],
		[Vector3(0.0, 0.00, -0.04), Vector3(0.18, 0.42, 0.18), Vector3(0.48, 0.78, 0.30), 0.14, 0.12],
		[Vector3(-0.04, -0.02, 0.04), Vector3(0.24, 0.12, 0.36), Vector3(0.62, 0.10, 0.64), 0.15, -0.06],
	]
	const STEPS := 9
	for plume: Array in plumes:
		var p0: Vector3 = plume[0]
		var p1: Vector3 = plume[1]
		var p2: Vector3 = plume[2]
		var max_w: float = float(plume[3])
		var twist_z: float = float(plume[4])
		for s in STEPS:
			var t0 := float(s) / float(STEPS)
			var t1 := float(s + 1) / float(STEPS)
			var c0 := _bezier2(p0, p1, p2, t0)
			var c1 := _bezier2(p0, p1, p2, t1)
			var w0 := max_w * sin(PI * (0.15 + 0.85 * t0))
			var w1 := max_w * sin(PI * (0.15 + 0.85 * t1))
			var off0 := Vector3(0.0, w0, twist_z * t0)
			var off1 := Vector3(0.0, w1, twist_z * t1)
			_tri(st, c0 + off0, c1 + off1, c1 - off1 * 0.65, Vector2(t0, 1.0), Vector2(t1, 1.0), Vector2(t1, 0.0))
			_tri(st, c0 + off0, c1 - off1 * 0.65, c0 - off0 * 0.65, Vector2(t0, 1.0), Vector2(t1, 0.0), Vector2(t0, 0.0))
	st.generate_normals()
	return st.commit()


static func _bezier2(a: Vector3, b: Vector3, c: Vector3, t: float) -> Vector3:
	var inv := 1.0 - t
	return a * (inv * inv) + b * (2.0 * inv * t) + c * (t * t)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	st.set_uv(ua); st.add_vertex(a)
	st.set_uv(ub); st.add_vertex(b)
	st.set_uv(uc); st.add_vertex(c)


func get_strength() -> float:
	return _strength


func _process(delta: float) -> void:
	if _wing_root == null:
		return
	var heavy := character != null and character.has_method(&"is_heavy_weapon") and bool(character.call(&"is_heavy_weapon"))
	var target := 0.0
	if heavy:
		var rushing := character.has_method(&"is_rushing") and bool(character.call(&"is_rushing"))
		var jump_slashing := character.has_method(&"is_jump_slashing") and bool(character.call(&"is_jump_slashing"))
		var skill_busy := skills != null and skills.is_busy()
		var charging := combat != null and combat.is_gs_charging()
		var black_asta := skills != null and skills.is_black_asta()
		var rage_val := rage.current if rage != null else 0.0
		if black_asta or rushing or jump_slashing or skill_busy or charging:
			target = 1.0
		elif rage_val >= RAGE_WING_THRESHOLD:
			target = lerpf(0.55, 0.88, clampf((rage_val - RAGE_WING_THRESHOLD) / 50.0, 0.0, 1.0))

	_strength = move_toward(_strength, target, delta * FADE_SPEED)
	_pulse = move_toward(_pulse, 0.0, delta * 3.5)
	_wing_root.visible = _strength > 0.02 or (_lightning != null)
	if _wing_mat:
		_wing_mat.set_shader_parameter(&"strength", _strength)
	var wing_vis := _strength > 0.02
	var wing_mesh := _wing_root.get_node_or_null("WingMesh")
	if wing_mesh:
		wing_mesh.visible = wing_vis
	if _embers:
		_embers.emitting = _strength > 0.25
	if wing_vis:
		_wave_phase += delta * 6.5
		var s := lerpf(0.55, 1.08, _strength) * (1.0 + 0.03 * sin(_wave_phase))
		_wing_root.scale = Vector3.ONE * s
		_wing_root.rotation.y = -0.15 + 0.08 * sin(_wave_phase * 0.7)

	var black_asta_on := heavy and skills != null and skills.is_black_asta()
	var arm_target := 0.0
	if heavy:
		var rv := rage.current if rage != null else 0.0
		if black_asta_on:
			arm_target = 1.0
		elif (combat != null and combat.is_gs_charging()) or (skills != null and skills.is_busy()):
			arm_target = 0.85
		elif rv >= RAGE_ARM_THRESHOLD:
			arm_target = lerpf(0.28, 0.72, clampf((rv - RAGE_ARM_THRESHOLD) / 70.0, 0.0, 1.0))
	_arm_strength = move_toward(_arm_strength, arm_target, delta * FADE_SPEED)
	for entry: Dictionary in _arm_mats:
		var min_c: float = float(entry["min_c"])
		var max_c: float = float(entry["max_c"])
		var seg_c := clampf((_arm_strength - min_c) / maxf(max_c - min_c, 0.05), 0.0, 1.0)
		var mesh_node := entry["node"] as MeshInstance3D
		var mat := entry["mat"] as ShaderMaterial
		mesh_node.visible = seg_c > 0.02
		if mesh_node.visible:
			mat.set_shader_parameter(&"creep", seg_c)
			mat.set_shader_parameter(&"pulse", _pulse)

	if _lightning and _skeleton:
		var show_elec := heavy and (black_asta_on or _strength >= 0.72)
		if show_elec:
			var chains: Array = []
			var sh_pos := _bone_world("Clavicle_L")
			var elb_pos := _bone_world("LowerArm_L")
			var hand_pos := _bone_world("Socket_HandRight")
			var blade_dir := Vector3.UP
			if _gs_vis == null or not is_instance_valid(_gs_vis):
				var found_gs := character.find_children("*", "GreatswordVisual", true, false) if character else []
				if not found_gs.is_empty():
					_gs_vis = found_gs[0] as Node3D
			if _gs_vis != null and is_instance_valid(_gs_vis) and _gs_vis.is_inside_tree():
				hand_pos = _gs_vis.global_position
				blade_dir = _gs_vis.global_basis.y.normalized()
			else:
				var sock_idx := _skeleton.find_bone(&"Socket_HandRight")
				if sock_idx >= 0:
					blade_dir = (_skeleton.global_transform.basis * _skeleton.get_bone_global_pose(sock_idx).basis.y).normalized()
			var tip_pos := hand_pos + blade_dir * (1.85 if black_asta_on else 1.45)
			var mid_pos := hand_pos + blade_dir * 0.75
			if sh_pos != Vector3.ZERO and hand_pos != Vector3.ZERO:
				chains.append([sh_pos, elb_pos])
				chains.append([elb_pos, hand_pos])
				chains.append([hand_pos + blade_dir * 0.25, mid_pos])
				chains.append([mid_pos, tip_pos])
				if black_asta_on:
					chains.append([hand_pos + blade_dir * 0.18, tip_pos])
					chains.append([_wing_root.global_position + _wing_root.global_basis * Vector3(0.08, 0.08, 0.08),
						_wing_root.global_position + _wing_root.global_basis * Vector3(0.62, 0.44, 0.34)])
			_lightning.set_continuous_arcs(true, chains, clampf(maxf(_strength, _arm_strength), 0.35, 1.0))
		else:
			_lightning.set_continuous_arcs(false, [], 0.0)


func _bone_world(bone_name: String) -> Vector3:
	if _skeleton == null:
		return Vector3.ZERO
	var idx := _skeleton.find_bone(bone_name)
	if idx < 0:
		return Vector3.ZERO
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(idx).origin
