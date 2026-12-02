extends SceneTree
## Quét hoạt ảnh hành động của bot: với mỗi loại bot x mỗi hành động, đo độ giật (bước xoay lớn nhất mỗi khung), độ khác biệt giữa các hành động
## (rõ ràng), trở về tư thế nền sau khi xong, độ cao hông lúc chết. In bảng; test_bot_actions dùng cùng phép đo để khẳng định.
##   timeout 300 godot --headless --path . -s tools/tests/audit_bot_actions.gd

const KINDS: Array = ["swordsman", "gunner", "elite", "rusher", "bomber", "titan"]
const ACTIONS: Array = ["swing", "shoot", "parry", "parry_miss", "parry_hit", "hurt", "clash", "stagger", "die", "throw", "slam"]
const DUR: Dictionary = {"swing": 0.9, "shoot": 0.3, "parry": 0.4, "parry_miss": 0.3, "parry_hit": 0.3, "hurt": 0.3, "clash": 0.5, "stagger": 0.9, "die": 1.5, "throw": 0.5, "slam": 1.0}
const DATA: Dictionary = {"swing": {"windup": 0.28, "active": 0.12, "recovery": 0.5}, "hurt": {"direction": Vector3(0, 0, 1)}, "clash": {"direction": Vector3(0, 0, 1)}, "die": {"direction": Vector3(0, 0, 1)}, "slam": {"windup": 0.5, "active": 0.2, "recovery": 0.3}}
var L


func _initialize() -> void:
	_run()


func _frames(m: Node, n: int, speed: float = 0.0) -> void:
	for i in n:
		m.animate(1.0 / 60.0, speed, true, 0.0, "", 1.0)


func _pose(m: Node) -> Dictionary:
	var d: Dictionary = {}
	for jn in m.JOINT_NAMES:
		d[jn] = (m.get_joint(jn) as Node3D).quaternion
	d["hips_y"] = (m.get_joint("hips") as Node3D).position.y
	return d


func _dist(a: Dictionary, b: Dictionary) -> float:
	var s: float = 0.0
	var n: int = 0
	for jn in a:
		if jn == "hips_y":
			continue
		s += rad_to_deg((a[jn] as Quaternion).angle_to(b[jn]))
		n += 1
	return s / maxf(n, 1)


func _maxstep(a: Dictionary, b: Dictionary) -> float:
	var m: float = 0.0
	for jn in a:
		if jn == "hips_y":
			continue
		m = maxf(m, rad_to_deg((a[jn] as Quaternion).angle_to(b[jn])))
	return m


func _run() -> void:
	await process_frame
	L = load("res://scripts/mannequin_lowpoly.gd")
	for kind in KINDS:
		print("== ", kind)
		var m: Node3D = L.new()
		m.kind = kind
		m.ik_feet = false
		root.add_child(m)
		await process_frame
		_frames(m, 40)
		var base: Dictionary = _pose(m)
		var mids: Dictionary = {}
		for act in ACTIONS:
			_frames(m, 40)
			m.play(act, DUR[act], DATA.get(act, {}))
			var prev: Dictionary = _pose(m)
			var worst: float = 0.0
			var n: int = int(float(DUR[act]) * 60.0) + 40
			var mid: Dictionary = {}
			var minhy: float = 9.0
			for i in n:
				_frames(m, 1)
				var cur: Dictionary = _pose(m)
				worst = maxf(worst, _maxstep(prev, cur))
				prev = cur
				minhy = minf(minhy, float(cur["hips_y"]))
				if i == int(float(DUR[act]) * 60.0 * 0.45):
					mid = cur
			mids[act] = mid
			var resid: float = _dist(_pose(m), base)
			print("  %-10s giật max %5.1f°/khung   sau xong lệch nền %5.1f°   hông thấp nhất %.2f" % [act, worst, resid, minhy])
			if act == "die":
				m.clear_overlay()
				_frames(m, 90)
		var weak: Array = []
		for i in ACTIONS.size():
			for j in range(i + 1, ACTIONS.size()):
				var dd: float = _dist(mids[ACTIONS[i]], mids[ACTIONS[j]])
				if dd < 12.0:
					weak.append("%s~%s %.0f°" % [ACTIONS[i], ACTIONS[j], dd])
		print("  cặp khó phân biệt (<12° trung bình): ", weak)
		print("  khác nền lúc giữa hành động: ", ACTIONS.map(func(a): return "%s %.0f" % [a, _dist(mids[a], base)]))
		m.queue_free()
		await process_frame
	quit()
