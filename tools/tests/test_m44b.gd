extends SceneTree
## M44b "Thân liền mạch có xương": mỗi bot có lưới skinned liền (Skeleton3D 15 xương trùng 15 khớp), xương chạy theo khớp mỗi khung hình,
## ở tư thế nghỉ không làm biến dạng lưới, xoay khớp thì lưới uốn theo (không còn khối rời), thiếu file thì has_asset false (chủ nhân dùng lớp cũ).
##   timeout 200 godot --headless --path . -s tools/tests/test_m44b.gd

const KINDS: Array = ["swordsman", "gunner", "elite", "rusher", "bomber", "titan"]
var failures: int = 0
var G
var LP


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  PASS  ", msg)
	else:
		failures += 1
		printerr("  FAIL  ", msg)


func _initialize() -> void:
	_run()


func _verts_y_range(sk: Skeleton3D, mi: MeshInstance3D) -> Array:
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var lo: float = 1e9
	var hi: float = -1e9
	for v in vs:
		lo = minf(lo, v.y)
		hi = maxf(hi, v.y)
	return [lo, hi]


func _run() -> void:
	await process_frame
	G = root.get_node("Global")
	LP = load("res://scripts/mannequin_lowpoly.gd")
	var expected_bones: Array = ["hips", "spine", "head", "shoulder_l", "elbow_l", "hand_l", "shoulder_r", "elbow_r", "hand_r", "hip_l", "knee_l", "ankle_l", "hip_r", "knee_r", "ankle_r"]
	for kind in KINDS:
		print("[%s]" % kind)
		_check(LP.has_asset(kind), "có thân liền + chi tiết")
		var m: Node3D = LP.new()
		m.kind = kind
		m.color = Color(0.8, 0.3, 0.2)
		m.ik_feet = false
		root.add_child(m)
		await process_frame
		var sk: Skeleton3D = m.skeleton
		_check(sk != null and sk.get_bone_count() == 15, "Skeleton3D có 15 xương")
		var names_ok: bool = true
		for jn in expected_bones:
			if sk.find_bone(jn) < 0:
				names_ok = false
		_check(names_ok, "đủ 15 tên xương trùng tên khớp")
		var meshes: Array = m.skin_root.find_children("*", "MeshInstance3D", true, false)
		_check(meshes.size() == 1 and (meshes[0] as MeshInstance3D).skin != null, "một lưới liền có Skin")
		var mi: MeshInstance3D = meshes[0]
		var tri_count: int = (mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		for s in mi.mesh.get_surface_count():
			if s > 0:
				tri_count += (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		_check(tri_count >= 15000, "lưới thân %d tam giác (mượt)" % tri_count)
		m.animate(1.0 / 60.0, 0.0, true, 0.0, "", 1.0)      # animator đặt tư thế rồi xương chép theo
		# tư thế nghỉ: chân chạm đất, đầu ở độ cao người (theo vị trí xương toàn cục)
		var ank_y: float = sk.get_bone_global_pose(sk.find_bone("ankle_l")).origin.y
		var head_y: float = sk.get_bone_global_pose(sk.find_bone("head")).origin.y
		_check(ank_y > 0.0 and ank_y < 0.12 and head_y > 1.5 and head_y < 1.75, "mắt cá %.2f m, đầu %.2f m (chân chạm đất, cao ~1,85 m)" % [ank_y, head_y])
		# xương trùng khớp: vị trí toàn cục của xương = khớp
		var pos_ok: bool = true
		for jn in expected_bones:
			var bp: Vector3 = sk.get_bone_global_pose(sk.find_bone(jn)).origin
			var jp: Vector3 = (m.get_joint(jn) as Node3D).global_position - m.global_position
			if bp.distance_to(jp) > 0.01:
				pos_ok = false
				printerr("    lệch ", jn, " xương=", bp, " khớp=", jp)
		_check(pos_ok, "xương nằm đúng vị trí khớp sau mỗi lần animate")
		# xoay khớp gối 70° (đặt SAU animate vì animator ghi đè khớp): xương gối xoay theo
		(m.get_joint("knee_l") as Node3D).rotation_degrees = Vector3(-70.0, 0.0, 0.0)
		m._sync_skin()
		var kang: float = rad_to_deg(sk.get_bone_pose_rotation(sk.find_bone("knee_l")).get_angle())
		var hang: float = rad_to_deg(sk.get_bone_pose_rotation(sk.find_bone("hip_l")).get_angle())
		_check(absf(kang - 70.0) < 3.0 and hang < 5.0, "xoay khớp gối 70° -> xương gối xoay %.0f°, xương hông %.0f°" % [kang, hang])
		m.queue_free()
		await process_frame

	print("[thiếu thân liền -> lớp cũ]")
	_check(not LP.has_asset("không_có"), "loại không có asset -> has_asset false (chủ nhân dùng lớp cũ)")
	_check(G.LOWPOLY["bodies"].keys().size() == 6, "LOWPOLY.bodies đủ 6 loại")

	print("")
	if failures == 0:
		print("TEST M44b: TẤT CẢ ĐẠT")
	else:
		printerr("TEST M44b: %d THẤT BẠI" % failures)
	quit(failures)
