extends SceneTree
## M47b "Hoạt ảnh Blender cho viewmodel người chơi": clip kiếm/parry/nạp đạn dựng trong Blender (tools/blender/make_viewmodel_clips.py -> viewmodel.glb)
## nạp được, khớp nhịp gameplay (windup/active/recovery, parry_window, WEAPONS.reload), bộ phận súng chạy theo clip, thiếu clip thì rơi về key code.
##   timeout 150 godot --headless --path . -s tools/tests/test_m47b.gd

var failures: int = 0
var G
var C


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  PASS  ", msg)
	else:
		failures += 1
		printerr("  FAIL  ", msg)


func _initialize() -> void:
	_run()


func _fresh(id: String = "pistol") -> Node3D:
	var v: Node3D = load("res://scripts/viewmodel.gd").new()
	root.add_child(v)
	v.set_weapon(id, false)
	return v


func _run() -> void:
	await process_frame
	G = root.get_node("Global")
	C = load("res://scripts/viewmodel_clips.gd")

	print("[thư viện clip viewmodel]")
	_check(C.available(), "viewmodel.glb nạp được")
	for nm in ["VM_Swing", "VM_Parry", "VM_ParryHit", "VM_ParryFail", "VM_Clash", "VM_Reload_pistol", "VM_Reload_shotgun", "VM_Reload_launcher", "VM_Reload_sniper"]:
		_check(C.has_track(nm, "sword") or C.has_track(nm, "gun"), "%s có track" % nm)
	for id in ["pistol", "shotgun", "launcher", "sniper"]:
		_check(C.has_track("VM_Reload_" + id, "part"), "VM_Reload_%s có track bộ phận" % id)
	var s0: Dictionary = C.sample("VM_Swing", "sword", 0.0)
	_check((s0["pos"] as Vector3).distance_to(Vector3(0.34, -0.55, -0.6)) < 0.01 and absf((s0["rot"] as Vector3).x - 72.0) < 0.5, "khung đầu của chém = tư thế nghỉ")
	var s1: Dictionary = C.sample("VM_Swing", "sword", 0.3)
	_check(absf((s1["rot"] as Vector3).x) > 60.0, "đỉnh lấy đà: vai giơ cao, Euler không lật")
	var last: Dictionary = C.sample("VM_Swing", "sword", 99.0)
	_check((last["pos"] as Vector3).distance_to(Vector3(0.34, -0.55, -0.6)) < 0.01, "khung cuối về tư thế nghỉ")

	print("[khớp nhịp gameplay]")
	var v: Node3D = _fresh()
	v.play_swing(0.3, 0.12, 0.4)
	_check(v._sw.clip_name == "swing" and absf(v._sw.total() - 0.82) < 0.01, "chém: tổng %.3f s = windup+active+recovery" % v._sw.total())
	_check(absf(v._sw.cancel_from - 0.42) < 0.001, "cửa sổ hủy giữ nguyên")
	v.raise()
	v._sw.start("x", [], 0.0)
	v._sw.clear()
	v.raise()
	_check(v._sw.clip_name == "parry" and absf(v._sw.total() - (float(G.VIEWMODEL["guard_in"]) + float(G.COMBAT["parry_window"]) + 0.18)) < 0.01, "parry: tổng thời gian đúng guard_in + parry_window + 0.18")
	v.parry_fail()
	_check(absf(v._sw.total() - 0.53) < 0.01, "parry hụt 0.53 s")
	v.parry_hit()
	_check(absf(v._sw.total() - 0.35) < 0.01, "parry trúng 0.35 s")
	v.clash(Vector3(1, 0, 1))
	_check(absf(v._sw.total() - 0.46) < 0.01, "clash 0.46 s")
	v.queue_free()
	for id in ["pistol", "shotgun", "launcher", "sniper"]:
		var g: Node3D = _fresh(id)
		g.set_reloading(true)
		var want: float = float(G.WEAPONS[id]["reload"])
		_check(absf(g._gn.total() - want) < 0.01, "%s: nạp %.3f s = %.3f s" % [id, g._gn.total(), want])
		g.queue_free()

	print("[bộ phận súng chạy theo clip rồi về chỗ cũ]")
	for id in ["pistol", "shotgun", "launcher", "sniper"]:
		var g2: Node3D = _fresh(id)
		var part: Dictionary = g2._anim_parts[id]
		var n: Node3D = part["node"]
		var rest: Vector3 = part["pos"]
		var rrot: Vector3 = part["rot"]
		g2.set_reloading(true)
		var moved: float = 0.0
		var total: float = g2._gn.total()
		var steps: int = int(total * 60.0) + 30
		for i in steps:
			g2.update(1.0 / 60.0, 0.0, true)
			g2._process(1.0 / 60.0)
			moved = maxf(moved, maxf(n.position.distance_to(rest), absf(n.rotation_degrees.x - rrot.x) + absf(n.rotation_degrees.z - rrot.z)))
		for i in 90:
			g2.update(1.0 / 60.0, 0.0, true)
			g2._process(1.0 / 60.0)
		_check(moved > 0.03, "%s: bộ phận di chuyển khi nạp (%.3f)" % [id, moved])
		_check(n.position.distance_to(rest) < 0.005 and absf(n.rotation_degrees.x - rrot.x) < 1.0, "%s: bộ phận về chỗ cũ" % id)
		g2.queue_free()

	print("[thiếu clip -> rơi về key code]")
	C._cache.erase("VM_Swing")
	C._cache.erase("VM_Reload_pistol")
	var f: Node3D = _fresh()
	f.play_swing(0.3, 0.12, 0.4)
	_check(f._sw.clip_name == "swing" and absf(f._sw.total() - 0.82) < 0.01 and f._sw.keys.size() == 5, "chém dùng 5 key code khi thiếu clip")
	f.set_reloading(true)
	_check(absf(f._gn.total() - float(G.WEAPONS["pistol"]["reload"])) < 0.01, "nạp súng lục vẫn đúng thời gian khi thiếu clip")
	f.queue_free()

	print("")
	if failures == 0:
		print("TEST M47b: TẤT CẢ ĐẠT")
	else:
		printerr("TEST M47b: %d THẤT BẠI" % failures)
	quit(failures)
