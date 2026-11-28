extends RefCounted
## Clip hoạt ảnh viewmodel người chơi do chính dự án dựng trong Blender (M47b): `tools/blender/make_viewmodel_clips.py` -> viewmodel.glb.
## Ba Empty: `sword` (tư thế TUYỆT ĐỐI của SwordPivot), `gun` (tuyệt đối của GunPivot), `part` (độ LỆCH của bộ phận súng khi nạp).
## Mỗi khung bake vị trí + góc Euler YXZ (độ, liên tục theo khung) — đúng đơn vị `Layer` của Viewmodel đang dùng.
## `keys()` lấy mẫu clip thành key cho Layer với các đoạn co giãn thời gian theo gameplay (windup/active/recovery giữ nguyên nhịp chơi).
## Thiếu file / thiếu clip -> trả mảng rỗng và Viewmodel dùng key viết bằng code như cũ.

const VisualData = preload("res://scripts/data/visual_data.gd")
const FPS: float = 30.0
## Góc Euler nghỉ dùng làm gợi ý liên tục cho khung đầu (vai kiếm xoay > 90° không bị lật).
const REST_EULER: Dictionary = {"sword": Vector3(72.0, 0.0, -6.0), "gun": Vector3.ZERO, "part": Vector3.ZERO}

static var _cache: Dictionary = {}
static var _loaded: bool = false
static var _failed: bool = false


static func _path() -> String:
	return String(VisualData.LOWPOLY["viewmodel_clips"])


static func available() -> bool:
	if _failed:
		return false
	if not _loaded:
		_load()
	return not _failed


static func has_clip(clip_name: String) -> bool:
	return available() and _cache.has(clip_name)


static func clip_names() -> Array:
	return _cache.keys() if available() else []


## Độ dài clip (giây). 0 nếu không có.
static func length(clip_name: String) -> float:
	if not has_clip(clip_name):
		return 0.0
	return float(_cache[clip_name]["length"])


static func has_track(clip_name: String, empty: String) -> bool:
	return has_clip(clip_name) and (_cache[clip_name]["tracks"] as Dictionary).has(empty)


static func _load() -> void:
	_loaded = true
	if not bool(VisualData.LOWPOLY["enabled"]) or not ResourceLoader.exists(_path()):
		_failed = true
		return
	var ps := ResourceLoader.load(_path()) as PackedScene
	if ps == null:
		_failed = true
		return
	var scene: Node = ps.instantiate()
	var player: AnimationPlayer = null
	for n in scene.find_children("*", "AnimationPlayer", true, false):
		player = n
		break
	if player == null:
		scene.free()
		_failed = true
		return
	for nm in player.get_animation_list():
		if String(nm) == "RESET":
			continue
		_cache[String(nm)] = _bake(player.get_animation(nm))
	scene.free()
	_failed = _cache.is_empty()


static func _bake(anim: Animation) -> Dictionary:
	var pos_t: Dictionary = {}
	var rot_t: Dictionary = {}
	for t in anim.get_track_count():
		var en: String = String(anim.track_get_path(t)).get_slice(":", 0).get_file()
		match anim.track_get_type(t):
			Animation.TYPE_POSITION_3D:
				pos_t[en] = t
			Animation.TYPE_ROTATION_3D:
				rot_t[en] = t
	var len: float = maxf(anim.length, 0.001)
	var n: int = maxi(2, int(round(len * FPS)) + 1)
	var tracks: Dictionary = {}
	for en in REST_EULER:
		if not pos_t.has(en) and not rot_t.has(en):
			continue
		var pos := PackedVector3Array()
		var rot := PackedVector3Array()
		var prev: Vector3 = REST_EULER[en]
		for i in n:
			var tm: float = minf(float(i) / FPS, len)
			pos.append(anim.position_track_interpolate(int(pos_t[en]), tm) if pos_t.has(en) else Vector3.ZERO)
			var e: Vector3 = prev
			if rot_t.has(en):
				e = _euler(anim.rotation_track_interpolate(int(rot_t[en]), tm), prev)
			rot.append(e)
			prev = e
		tracks[en] = {"pos": pos, "rot": rot}
	return {"length": len, "n": n, "tracks": tracks}


## Quaternion -> Euler YXZ (độ), chọn nghiệm gần khung trước nhất.
static func _euler(q: Quaternion, prev_deg: Vector3) -> Vector3:
	var e: Vector3 = Basis(q).get_euler()
	var pv: Vector3 = Vector3(deg_to_rad(prev_deg.x), deg_to_rad(prev_deg.y), deg_to_rad(prev_deg.z))
	var best := Vector3.ZERO
	var best_d: float = INF
	for c in [e, Vector3(PI - e.x, e.y + PI, e.z + PI)]:
		var cv: Vector3 = c
		cv = Vector3(_near(cv.x, pv.x), _near(cv.y, pv.y), _near(cv.z, pv.z))
		var d: float = cv.distance_to(pv)
		if d < best_d:
			best_d = d
			best = cv
	return Vector3(rad_to_deg(best.x), rad_to_deg(best.y), rad_to_deg(best.z))


static func _near(a: float, ref: float) -> float:
	return a - roundf((a - ref) / TAU) * TAU


## Lấy mẫu một Empty tại thời điểm clip t (giây, kẹp vào [0, length]): {"pos": Vector3, "rot": Vector3 độ}.
static func sample(clip_name: String, empty: String, t: float) -> Dictionary:
	if not has_track(clip_name, empty):
		return {}
	var c: Dictionary = _cache[clip_name]
	var tr: Dictionary = c["tracks"][empty]
	var fi: float = clampf(t, 0.0, float(c["length"])) * FPS
	var i0: int = clampi(int(floor(fi)), 0, int(c["n"]) - 1)
	var i1: int = mini(i0 + 1, int(c["n"]) - 1)
	var fr: float = fi - floor(fi)
	return {"pos": (tr["pos"][i0] as Vector3).lerp(tr["pos"][i1], fr), "rot": (tr["rot"][i0] as Vector3).lerp(tr["rot"][i1], fr)}


## Sinh key cho `Viewmodel.Layer` từ clip. `segments` = [[clip_t0, clip_t1, thời gian thật, độ cứng k], ...] liên tiếp theo clip;
## mỗi đoạn lấy mẫu mỗi 1/30 s thời gian clip rồi co giãn về thời gian thật. `end_base` = khung cuối về tư thế nền (không dùng giá trị clip).
## Trả [] nếu thiếu clip/track -> nơi gọi dùng key code.
static func keys(clip_name: String, empty: String, segments: Array, end_base: bool = false) -> Array:
	if not has_track(clip_name, empty):
		return []
	var out: Array = []
	for si in segments.size():
		var s: Array = segments[si]
		var c0: float = float(s[0])
		var c1: float = float(s[1])
		var real: float = maxf(float(s[2]), 0.0001)
		var k: float = float(s[3])
		var steps: int = maxi(1, int(ceil((c1 - c0) * FPS - 0.0001)))
		for i in range(1, steps + 1):
			var ct: float = c0 + (c1 - c0) * float(i) / float(steps)
			var smp: Dictionary = sample(clip_name, empty, ct)
			var key: Dictionary = {"d": real / float(steps), "pos": smp["pos"], "rot": smp["rot"], "ease": "lin", "k": k}
			if end_base and si == segments.size() - 1 and i == steps:
				key = {"d": real / float(steps), "base": true, "ease": "lin", "k": k}
			out.append(key)
	return out
