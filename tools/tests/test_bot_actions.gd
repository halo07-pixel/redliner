extends SceneTree
## Hành động của bot (M47c-1): mỗi loại chỉ xét các hành động nó thật sự dùng (xem bot.gd/titan.gd).
## Khẳng định: không giật (bước xoay lớn nhất mỗi khung <= 26°), trả về tư thế nền sau khi xong (<= 3°), mỗi hành động có khớp lệch nền >= 15°,
## các hành động khác nhau khó nhầm (>= 7° trung bình khớp, trừ cặp cùng bản chất), chết thì hông hạ thấp, bomber có "throw", Titan dùng "slam".
##   godot --headless --path . -s tools/tests/test_bot_actions.gd
const ACTS: Dictionary = {
	"swordsman": ["swing", "parry", "parry_miss", "parry_hit", "hurt", "clash", "stagger", "die"],
	"elite": ["swing", "parry", "parry_miss", "parry_hit", "hurt", "clash", "stagger", "die"],
	"rusher": ["swing", "parry", "parry_miss", "parry_hit", "hurt", "clash", "stagger", "die"],
	"gunner": ["shoot", "hurt", "stagger", "die"],
	"bomber": ["throw", "shoot", "hurt", "stagger", "die"],
	"titan": ["swing", "slam", "hurt", "stagger", "die"],
}
const DUR: Dictionary = {"swing": 0.9, "shoot": 0.3, "parry": 0.4, "parry_miss": 0.3, "parry_hit": 0.3, "hurt": 0.3, "clash": 0.5, "stagger": 0.9, "die": 1.5, "throw": 0.5, "slam": 1.0}
const DATA: Dictionary = {"swing": {"windup": 0.28, "active": 0.12, "recovery": 0.5}, "hurt": {"direction": Vector3(0, 0, 1)}, "clash": {"direction": Vector3(0, 0, 1)}, "die": {"direction": Vector3(0, 0, 1)}, "slam": {"windup": 0.5, "active": 0.2, "recovery": 0.3}}
var fails: int = 0


func _check(ok: bool, msg: String) -> void:
	if ok:
		print("  ok  ", msg)
	else:
		fails += 1
		print("  FAIL ", msg)


func _initialize() -> void:
	_run()


func _frames(m: Node, n: int) -> void:
	for i in n:
		m.animate(1.0 / 60.0, 0.0, true, 0.0, "", 1.0)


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
		if jn != "hips_y":
			s += rad_to_deg((a[jn] as Quaternion).angle_to(b[jn]))
			n += 1
	return s / maxf(n, 1)


func _maxstep(a: Dictionary, b: Dictionary) -> float:
	var m: float = 0.0
	for jn in a:
		if jn != "hips_y":
			m = maxf(m, rad_to_deg((a[jn] as Quaternion).angle_to(b[jn])))
	return m


func _run() -> void:
	await process_frame
	var L = load("res://scripts/mannequin_lowpoly.gd")
	for kind in ACTS:
		print("== ", kind)
		var m: Node3D = L.new()
		m.kind = kind
		m.ik_feet = false
		root.add_child(m)
		await process_frame
		_frames(m, 40)
		var base: Dictionary = _pose(m)
		var mids: Dictionary = {}
		for act in ACTS[kind]:
			_frames(m, 40)
			m.play(act, DUR[act], DATA.get(act, {}))
			var prev: Dictionary = _pose(m)
			var worst: float = 0.0
			var minhy: float = 9.0
			var peak: float = 0.0
			var n: int = int(float(DUR[act]) * 60.0) + 40
			for i in n:
				_frames(m, 1)
				var cur: Dictionary = _pose(m)
				worst = maxf(worst, _maxstep(prev, cur))
				prev = cur
				minhy = minf(minhy, float(cur["hips_y"]))
				peak = maxf(peak, _maxstep(cur, base))
				if i == int(float(DUR[act]) * 60.0 * 0.45):
					mids[act] = cur
			_check(worst <= 26.0, "%s/%s không giật (%.1f°/khung)" % [kind, act, worst])
			if act != "die":
				_check(_dist(_pose(m), base) <= 3.0, "%s/%s trả về nền" % [kind, act])
			_check(peak >= 15.0, "%s/%s khác nền rõ (khớp lệch nhất %.0f°)" % [kind, act, peak])
			if act == "die":
				_check(minhy < 0.5, "%s/die hông hạ thấp (%.2f)" % [kind, minhy])
				m.clear_overlay()
				_frames(m, 90)
		var acts: Array = ACTS[kind]
		for i in acts.size():
			for j in range(i + 1, acts.size()):
				var a: String = acts[i]
				var b: String = acts[j]
				if ["parry_miss~parry_hit", "parry_miss~hurt", "parry_hit~hurt", "hurt~die", "stagger~clash", "parry_miss~die", "parry_hit~die"].has(a + "~" + b):
					continue   # cùng kiểu phản ứng ngắn: khác nhau ở thời điểm/ngữ cảnh, không bắt buộc xa nhau
				var dd: float = _dist(mids[a], mids[b])
				_check(dd >= 7.0, "%s %s~%s phân biệt (%.0f°)" % [kind, a, b, dd])
		m.queue_free()
		await process_frame
	print("FAILS: ", fails)
	quit(1 if fails > 0 else 0)
