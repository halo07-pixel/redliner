extends "res://scripts/mannequin.gd"
## Thân low poly (M44): các KHỐI RỜI dựng trong Blender (tools/blender/make_bots.py), gắn vào 15 Empty trùng tên 15 khớp proxy.
## Là con của `mannequin.gd` nên dùng lại nguyên API/hoạt ảnh (RigAnimator, IK chân, flash, fade_out, render layers); chỉ khác ở chỗ
## dựng thân: lấy cây khớp từ .glb thay vì tạo khối bằng code. Vị trí khớp trong .glb khớp mannequin.gd (test_m44 kiểm tra), nên IK
## và hitbox không đổi. Màu: vật liệu trong .glb đặt tên theo VAI TRÒ, ở đây tô theo `color` của loại bot (như mannequin.gd).
## Vũ khí: glb low poly (kiếm/rìu/dao/súng) theo `MannequinGltf.weapon_config`, đặt trong khung "hình nhân khối" (kiếm dọc +Y, súng -Z).
## `has_asset(kind)` false (tắt LOWPOLY hoặc thiếu file) -> chủ nhân dùng lớp cũ.

const MannequinGltfScript = preload("res://scripts/mannequin_gltf.gd")
const VisualData = preload("res://scripts/data/visual_data.gd")
const LowpolyClipsScript = preload("res://scripts/lowpoly_clips.gd")


static func has_asset(k: String) -> bool:
	return bool(VisualData.LOWPOLY["enabled"]) and VisualData.LOWPOLY["bots"].has(k) and ResourceLoader.exists(String(VisualData.LOWPOLY["bots"][k])) \
			and VisualData.LOWPOLY["bodies"].has(k) and ResourceLoader.exists(String(VisualData.LOWPOLY["bodies"][k]))


## Nạp nền model + vũ khí khi vào trận (như MannequinGltf.warm_up).
static func warm_up() -> void:
	LowpolyClipsScript.warm_up()
	for k in VisualData.LOWPOLY["bots"]:
		if has_asset(k):
			ResourceLoader.load_threaded_request(String(VisualData.LOWPOLY["bots"][k]))
			ResourceLoader.load_threaded_request(String(VisualData.LOWPOLY["bodies"][k]))
	for k in MannequinGltfScript.WEAPONS:
		var f: String = String(MannequinGltfScript.weapon_config(k)["file"])
		if f.ends_with(".glb") and ResourceLoader.exists(f):
			ResourceLoader.load_threaded_request(f)


var skeleton: Skeleton3D = null            # thân liền mạch (M44b): chép biến đổi 15 khớp sang 15 xương mỗi khung hình
var skin_root: Node3D = null
var _bone_joint: Array = []                # [(chỉ số xương, nút khớp)] theo thứ tự cha trước con
var _skin_r: Basis = Basis.IDENTITY        # khung trục xoay gốc của armature xuất từ Blender


func _ready() -> void:
	var scene := load(String(VisualData.LOWPOLY["bots"][kind])) as PackedScene
	var holder: Node3D = scene.instantiate()
	var hips: Node3D = holder.find_child("hips", true, false)
	hips.get_parent().remove_child(hips)
	holder.free()
	add_child(hips)
	for jn in JOINT_NAMES:
		joints[jn] = hips if jn == "hips" else hips.find_child(jn, true, false)
	_attach_body()
	_tint(hips)
	_tint(skin_root)
	var rig: Dictionary = Global.RIG.get(kind, Global.RIG["dummy"])
	if String(rig["weapon"]) != "none" and MannequinGltfScript.WEAPONS.has(kind):
		_attach_weapon()
	reset_pose()
	animator = AnimatorScript.new()
	animator.setup(self)
	animator.clip_lib = LowpolyClipsScript          # M47: clip dựng trong Blender (chân/thân/đầu + overlay chém/bắn/choáng)
	animator.clips_enabled = LowpolyClipsScript.available()


## Thân liền mạch: lưới skinned dựng trong Blender (make_skinned_bodies.py), 15 xương trùng tên và vị trí 15 khớp, không xoay lúc nghỉ.
func _attach_body() -> void:
	var ps := load(String(VisualData.LOWPOLY["bodies"][kind])) as PackedScene
	skin_root = ps.instantiate()
	skeleton = skin_root.find_child("*", true, false) as Skeleton3D
	for n in skin_root.find_children("*", "Skeleton3D", true, false):
		skeleton = n
		break
	add_child(skin_root)
	_bone_joint.clear()
	_skin_r = skeleton.get_bone_rest(skeleton.find_bone("hips")).basis
	var by_depth: Array = []
	for jn in JOINT_NAMES:
		var bi: int = skeleton.find_bone(jn)
		if bi >= 0:
			var d: int = 0
			var p: int = skeleton.get_bone_parent(bi)
			while p >= 0:
				d += 1
				p = skeleton.get_bone_parent(p)
			by_depth.append([d, bi, joints[jn]])
	by_depth.sort_custom(func(a, b): return a[0] < b[0])
	for e in by_depth:   # sắp theo độ sâu: cha luôn trước con
		_bone_joint.append([e[1], e[2]])
	_sync_skin()


## Mỗi khung hình: tư thế TOÀN CỤC của khớp (trong khung `self`) -> tư thế xương. Xương xuất từ Blender mang khung trục xoay R ở gốc
## (rest toàn cục của mọi xương = R), nên tư thế toàn cục của xương = (xoay khớp * R, vị trí khớp); tư thế cục bộ = nghịch đảo của cha * nó.
func _sync_skin() -> void:
	if skeleton == null:
		return
	var g_joint: Dictionary = {}
	var g_bone: Dictionary = {}
	for e in _bone_joint:
		var bi: int = int(e[0])
		var j: Node3D = e[1]
		var par: Node = j.get_parent()
		var gj: Transform3D = j.transform
		if par != self and g_joint.has(par):
			gj = (g_joint[par] as Transform3D) * j.transform
		g_joint[j] = gj
		var gb := Transform3D(gj.basis * _skin_r, gj.origin)
		g_bone[bi] = gb
		var pbi: int = skeleton.get_bone_parent(bi)
		skeleton.set_bone_pose(bi, (g_bone[pbi] as Transform3D).affine_inverse() * gb if pbi >= 0 and g_bone.has(pbi) else gb)


func animate(delta: float, speed: float, grounded: bool, vel_y: float, state_name: String = "", side: float = 1.0) -> void:
	super(delta, speed, grounded, vel_y, state_name, side)
	_sync_skin()


## Tô màu theo vai trò vật liệu (tên trong .glb): áo = color, quần/áo ngoài tối 30%, viền = sáng + bớt bão hoà, giày tối 50%, da, tóc, mắt, vạch phát sáng.
## Lưới thân có màu đỉnh (AO + chuyển sắc làm sẵn trong Blender) -> nhân vào màu vật liệu; vải hai mặt vì gấu lượn nhìn thấy mặt trong.
func _tint(root_node: Node) -> void:
	var trim_c := Color.from_hsv(color.h, clampf(color.s * 0.45, 0.0, 1.0), clampf(color.v * 0.35 + 0.62, 0.0, 1.0))
	var hair_c: Color = (VisualData.LOWPOLY["hair"] as Dictionary).get(kind, Color(0.1, 0.08, 0.07))
	var cloth := _mat(color, 0.05, 0.85)
	var pants := _mat(color.darkened(0.3), 0.05, 0.85)
	var dark := _mat(color.darkened(0.5), 0.7, 0.4)
	var skin := _mat(Global.SKIN_COLOR, 0.0, 0.8)
	var trim := _mat(trim_c, 0.0, 0.85)
	var hair := _mat(hair_c, 0.0, 0.6)
	var eye := _mat(Color(0.95, 0.95, 0.95), 0.0, 0.3)
	var sole := _mat(Color(0.09, 0.09, 0.1), 0.0, 0.9)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = color
	glow.emission_enabled = true
	glow.emission = color.lightened(0.3)
	glow.emission_energy_multiplier = 2.5
	var by_role: Dictionary = {"bd_cloth": cloth, "bd_pants": pants, "bd_dark": dark, "bd_skin": skin, "bd_glow": glow, "bd_trim": trim, "bd_hair": hair, "bd_eye": eye, "bd_sole": sole}
	for r in by_role:
		var sm: StandardMaterial3D = by_role[r]
		sm.vertex_color_use_as_albedo = root_node == skin_root
		if r in ["bd_cloth", "bd_pants", "bd_trim", "bd_dark", "bd_glow"]:
			sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	for mi in root_node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var src: Material = m.mesh.surface_get_material(s)
			var role: String = String(src.resource_name) if src != null else "bd_cloth"
			m.set_surface_override_material(s, by_role.get(role, cloth))


func _attach_weapon() -> void:
	var cfg: Dictionary = MannequinGltfScript.weapon_config(kind)
	var asset: Node3D = (load(String(cfg["file"])) as PackedScene).instantiate()
	weapon = _node3d("weapon", joints["hand_r"])
	weapon.add_child(asset)
	_orient_asset(asset, bool(cfg["melee"]), float(cfg["length"]), float(cfg["grip"]), bool(cfg.get("flip", false)))


## Cùng phép với MannequinGltf._orient_asset: trục dài -> +Y (cận chiến) / -Z (súng), dài `length` m, điểm cầm ở gốc.
func _orient_asset(asset: Node3D, melee: bool, length: float, grip: float, flip: bool) -> void:
	var box: AABB = _mesh_aabb(asset)
	var axis: int = 0
	for a in 3:
		if box.size[a] > box.size[axis]:
			axis = a
	var long_axis: Vector3 = [Vector3.RIGHT, Vector3.UP, Vector3.BACK][axis]
	if flip:
		long_axis = -long_axis
	var target: Vector3 = Vector3.UP if melee else Vector3.FORWARD
	var q := Quaternion(long_axis, target) if absf(long_axis.dot(target)) < 0.999 else (Quaternion.IDENTITY if long_axis.dot(target) > 0.0 else Quaternion(Vector3.UP, PI))
	var s: float = length / box.size[axis]
	asset.basis = Basis(q).scaled(Vector3.ONE * s)
	var tail: Vector3 = box.get_center() - long_axis * (box.size[axis] * 0.5)
	asset.position = -(asset.basis * (tail + long_axis * (box.size[axis] * grip)))


func _mesh_aabb(root_node: Node3D) -> AABB:
	var r := AABB()
	var first := true
	for mi in root_node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var a: AABB = m.transform * m.get_aabb()
		var p: Node = m.get_parent()
		while p != root_node and p is Node3D:
			a = (p as Node3D).transform * a
			p = p.get_parent()
		r = a if first else r.merge(a)
		first = false
	return r


## Chớp sáng ngắn trên vũ khí (cửa sổ parry mở); vũ khí glb có mesh nằm sâu trong cây nên tìm đệ quy.
func flash_weapon(duration: float, tint: Color = Color(0.5, 0.9, 1.0, 0.85)) -> void:
	if weapon == null or Global.reduced_fx:
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = tint
	var meshes: Array = weapon.find_children("*", "MeshInstance3D", true, false)
	for m in meshes:
		(m as MeshInstance3D).material_overlay = mat
	var tw := weapon.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, maxf(duration, 0.05))
	tw.tween_callback(func():
		for m in meshes:
			if is_instance_valid(m):
				(m as MeshInstance3D).material_overlay = null)
