class_name RunePillarMesh
extends RefCounted
## Dựng mô hình nhìn thấy của đại trụ cổ ngữ `DestructibleProp.VisualKind.RUNE_PILLAR` bằng code (ArrayMesh).
## - Mọi kích thước tính theo `size` (= prop_size), hình nhìn thấy luôn nằm trong hộp va chạm size (<= 1.0x).
## - Hai surface: `stone` (đá, màu đỉnh tối dần về chân) và `glow` (cổ ngữ phát sáng). Gắn vật liệu bằng `assign_materials`.
## - Xác định theo `seed_value`: cùng seed cho cùng mesh (hướng gãy đỉnh, vạch cổ ngữ), không dùng ngẫu nhiên toàn cục.
## - `build(size, seed, y0, y1)` cắt lát [y0, y1] để gốc trụ / khối đổ khi `cleave()` khớp đúng hình trụ gốc.

const SURFACE_STONE := "stone"
const SURFACE_GLOW := "glow"

const SIDES := 8
const SIDE_STEP := TAU / 8.0
const HALF_SIDE_ANGLE := PI / 8.0
const FACE_COS := 0.9238795325  # cos(22.5 do): đổi apothem -> bán kính đỉnh bát giác
const FACE_TAN := 0.4142135624  # tan(22.5 do): nửa bề rộng mặt / apothem
const EPS := 0.0005

# Biên dạng theo phân số chiều cao; apothem theo phân số nửa bề rộng (1.0 = sát hộp va chạm).
const PLINTH_A := 1.0
const PLINTH_STEP_A := 0.93
const SHAFT_BOTTOM_Y := 0.115
const SHAFT_TOP_Y := 0.90
const SHAFT_BOTTOM_A := 0.84
const SHAFT_TOP_A := 0.72
const COLLAR_Y := [0.36, 0.74]
const COLLAR_BULGE := 0.05
const CAPITAL_FLARE_A := 0.80
const CAPITAL_RIM_A := 0.84

# Gãy đỉnh: mặt phẳng cắt nghiêng, sâu tối đa BREAK_DEPTH_MAX theo hướng gãy; có trụ gần như còn nguyên mũ.
const INTACT_CHANCE := 0.34
const BREAK_DEPTH_INTACT := Vector2(0.02, 0.04)
const BREAK_DEPTH_BROKEN := Vector2(0.09, 0.16)
const BREAK_START := 0.3

# Cổ ngữ: dải ô giữa các vòng đai (phân số chiều cao), mỗi ô một đoạn vạch dọc + 0..2 vạch ngang.
const INLAY_BANDS := [Vector2(0.145, 0.325), Vector2(0.395, 0.705), Vector2(0.775, 0.835)]
const CARDINAL_FACES := [0, 2, 4, 6]
const CELL_PITCH := 0.06
const LINE_CHANCE := 0.8
const LINE_WIDTH_UNITS := 0.5
const BAR_HEIGHT_UNITS := 1.0
const INLAY_OFFSET := 0.016
const VEIN_PIECES := [Vector2(0.83, 0.785), Vector2(0.70, 0.64)]
const VEIN_STEPS := 3
const VEIN_WIDTH_UNITS := 0.5
const VARIATION := 0.07
const BASE_SHADE_MIN := 0.5


## Một bộ tam giác chưa tính pháp tuyến; chiều quay được sửa theo hướng ngoài rồi pháp tuyến phẳng tính lúc commit.
class Soup:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()

	func tri(a: Vector3, b: Vector3, c: Vector3, out_n: Vector3, col: Color) -> void:
		# Godot: mặt trước quay theo chiều kim đồng hồ => cross của mặt trước ngược hướng pháp tuyến ngoài.
		if (b - a).cross(c - a).dot(out_n) > 0.0:
			var tmp := b
			b = c
			c = tmp
		verts.append(a)
		verts.append(b)
		verts.append(c)
		cols.append(col)
		cols.append(col)
		cols.append(col)

	func quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, out_n: Vector3, col: Color) -> void:
		tri(p0, p1, p2, out_n, col)
		tri(p0, p2, p3, out_n, col)

	func commit(mesh: ArrayMesh, surface_name: String, brk: Dictionary, h: float, hx: float, hz: float, y_off: float) -> void:
		var out_v := PackedVector3Array()
		var out_n := PackedVector3Array()
		var out_c := PackedColorArray()
		var i := 0
		while i + 2 < verts.size():
			var a := RunePillarMesh._apply_break(verts[i], brk, h, hx, hz)
			var b := RunePillarMesh._apply_break(verts[i + 1], brk, h, hx, hz)
			var c := RunePillarMesh._apply_break(verts[i + 2], brk, h, hx, hz)
			var cr := (b - a).cross(c - a)
			if cr.length_squared() > 1e-9:
				var n := -cr.normalized()
				var off := Vector3(0.0, y_off, 0.0)
				out_v.append(a - off)
				out_v.append(b - off)
				out_v.append(c - off)
				out_n.append(n)
				out_n.append(n)
				out_n.append(n)
				out_c.append(cols[i])
				out_c.append(cols[i + 1])
				out_c.append(cols[i + 2])
			i += 3
		if out_v.is_empty():
			return
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = out_v
		arrays[Mesh.ARRAY_NORMAL] = out_n
		arrays[Mesh.ARRAY_COLOR] = out_c
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_name(mesh.get_surface_count() - 1, surface_name)


static func build(size: Vector3, seed_value: int, y0: float = 0.0, y1: float = -1.0,
		centered: bool = false) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var h := size.y
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var top := h if y1 < 0.0 else minf(y1, h)
	var bottom := clampf(y0, 0.0, top)
	var segs := _clipped_segments(h, bottom, top)
	if segs.is_empty():
		return mesh

	var brk := _break_params(seed_value)
	var stone := Soup.new()
	var glow := Soup.new()
	for si in segs.size():
		var seg: Array = segs[si]
		_add_segment(stone, seg[0], seg[1], si, h, hx, hz, seed_value)
	if bottom > EPS:
		_add_cap(stone, (segs[0] as Array)[0], false, h, hx, hz)
	_add_cap(stone, (segs[segs.size() - 1] as Array)[1], true, h, hx, hz)

	_add_inlays(glow, h, hx, hz, seed_value, bottom, top)
	_add_collar_strips(glow, h, hx, hz, bottom, top)
	_add_vein(glow, h, hx, hz, seed_value, bottom, top, brk)

	var y_off := (bottom + top) * 0.5 if centered else 0.0
	stone.commit(mesh, SURFACE_STONE, brk, h, hx, hz, y_off)
	glow.commit(mesh, SURFACE_GLOW, brk, h, hx, hz, y_off)
	return mesh


static func assign_materials(mesh: ArrayMesh, stone_mat: Material, glow_mat: Material) -> void:
	for i in mesh.get_surface_count():
		mesh.surface_set_material(i, glow_mat if mesh.surface_get_name(i) == SURFACE_GLOW else stone_mat)


## Apothem (phân số nửa bề rộng) của thân trụ tại độ cao `y_frac` (0..1); chỗ có bậc lấy giá trị lớn hơn.
static func width_at(y_frac: float) -> float:
	var pts := _profile()
	var best := SHAFT_BOTTOM_A
	var found := false
	for i in pts.size() - 1:
		var p := pts[i]
		var q := pts[i + 1]
		if y_frac < minf(p.x, q.x) - EPS or y_frac > maxf(p.x, q.x) + EPS:
			continue
		var a := maxf(p.y, q.y) if absf(q.x - p.x) < EPS else lerpf(p.y, q.y, (y_frac - p.x) / (q.x - p.x))
		if not found or a > best:
			best = a
			found = true
	return best


static func shaft_a(y_frac: float) -> float:
	var t := clampf((y_frac - SHAFT_BOTTOM_Y) / (SHAFT_TOP_Y - SHAFT_BOTTOM_Y), 0.0, 1.0)
	return lerpf(SHAFT_BOTTOM_A, SHAFT_TOP_A, t)


static func _profile() -> PackedVector2Array:
	# (phân số chiều cao, apothem); y không giảm, bậc ngang = hai điểm cùng y.
	var pts := PackedVector2Array([
		Vector2(0.0, PLINTH_A), Vector2(0.05, PLINTH_A), Vector2(0.06, PLINTH_STEP_A),
		Vector2(0.10, PLINTH_STEP_A), Vector2(SHAFT_BOTTOM_Y, SHAFT_BOTTOM_A)])
	for cy: float in COLLAR_Y:
		pts.append(Vector2(cy - 0.025, shaft_a(cy - 0.025)))
		pts.append(Vector2(cy - 0.015, shaft_a(cy) + COLLAR_BULGE))
		pts.append(Vector2(cy + 0.015, shaft_a(cy) + COLLAR_BULGE))
		pts.append(Vector2(cy + 0.025, shaft_a(cy + 0.025)))
	pts.append(Vector2(SHAFT_TOP_Y, SHAFT_TOP_A))
	pts.append(Vector2(SHAFT_TOP_Y, CAPITAL_FLARE_A))
	pts.append(Vector2(0.93, CAPITAL_RIM_A))
	pts.append(Vector2(0.975, CAPITAL_RIM_A))
	pts.append(Vector2(1.0, CAPITAL_FLARE_A))
	return pts


static func _clipped_segments(h: float, bottom: float, top: float) -> Array:
	var pts := _profile()
	var out := []
	for i in pts.size() - 1:
		var p := pts[i]
		var q := pts[i + 1]
		var py := p.x * h
		var qy := q.x * h
		if absf(qy - py) < EPS:
			if py >= bottom - EPS and py <= top + EPS:
				out.append([p, q])
			continue
		if qy <= bottom + EPS or py >= top - EPS:
			continue
		var t0 := clampf((bottom - py) / (qy - py), 0.0, 1.0)
		var t1 := clampf((top - py) / (qy - py), 0.0, 1.0)
		out.append([p.lerp(q, t0), p.lerp(q, t1)])
	return out


static func _break_params(seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var ang := rng.randf() * TAU
	var intact := rng.randf() < INTACT_CHANCE
	var range_v := BREAK_DEPTH_INTACT if intact else BREAK_DEPTH_BROKEN
	return {"dir": Vector2(cos(ang), sin(ang)), "depth": rng.randf_range(range_v.x, range_v.y)}


static func _apply_break(p: Vector3, brk: Dictionary, h: float, hx: float, hz: float) -> Vector3:
	var depth: float = brk["depth"]
	if depth <= 0.0:
		return p
	var d: Vector2 = brk["dir"]
	var u := (p.x / hx) * d.x + (p.z / hz) * d.y
	var t := clampf((u + BREAK_START) / (1.0 + BREAK_START), 0.0, 1.0)
	p.y = minf(p.y, h * (1.0 - depth * t))
	return p


static func _corner(theta: float, a: float, y: float, hx: float, hz: float) -> Vector3:
	var r := a / FACE_COS
	return Vector3(cos(theta) * r * hx, y, sin(theta) * r * hz)


static func _add_segment(stone: Soup, p: Vector2, q: Vector2, idx: int, h: float, hx: float, hz: float,
		seed_value: int) -> void:
	var y1 := p.x * h
	var y2 := q.x * h
	var dy := y2 - y1
	var dr := (q.y - p.y) * hx
	var nl := sqrt(dy * dy + dr * dr)
	if nl < 1e-6:
		return
	var n_r := dy / nl
	var n_y := -dr / nl
	var shade := lerpf(BASE_SHADE_MIN, 1.0, smoothstep(0.0, 0.5, (p.x + q.x) * 0.5))
	for k in SIDES:
		var phi := float(k) * SIDE_STEP
		var th0 := phi - HALF_SIDE_ANGLE
		var th1 := phi + HALF_SIDE_ANGLE
		var v := shade * (1.0 - VARIATION * float(absi(k * 7 + idx * 13 + seed_value) % 5) / 4.0)
		stone.quad(
			_corner(th0, p.y, y1, hx, hz), _corner(th1, p.y, y1, hx, hz),
			_corner(th1, q.y, y2, hx, hz), _corner(th0, q.y, y2, hx, hz),
			Vector3(cos(phi) * n_r, n_y, sin(phi) * n_r), Color(v, v, v, 1.0))


static func _add_cap(stone: Soup, edge: Vector2, upward: bool, h: float, hx: float, hz: float) -> void:
	var y := edge.x * h
	var c := Vector3(0.0, y, 0.0)
	var out := Vector3.UP if upward else Vector3.DOWN
	var shade := 1.0 if upward else BASE_SHADE_MIN
	for j in SIDES:
		var th0 := HALF_SIDE_ANGLE + float(j) * SIDE_STEP
		stone.tri(c, _corner(th0, edge.y, y, hx, hz), _corner(th0 + SIDE_STEP, edge.y, y, hx, hz),
			out, Color(shade, shade, shade, 1.0))


static func _face_frame(face: int, hx: float, hz: float) -> Array:
	var phi := float(face) * SIDE_STEP
	var d := Vector3(cos(phi), 0.0, sin(phi))
	var t := Vector3(-sin(phi), 0.0, cos(phi))
	var half := sqrt(pow(d.x * hx, 2.0) + pow(d.z * hz, 2.0))
	return [d, t, half]


static func _inlay_quad(glow: Soup, center: Vector3, tdir: Vector3, w: float, hgt: float, out_n: Vector3) -> void:
	var tw := tdir * (w * 0.5)
	var up := Vector3.UP * (hgt * 0.5)
	glow.quad(center - tw - up, center + tw - up, center + tw + up, center - tw + up, out_n, Color.WHITE)


static func _add_inlays(glow: Soup, h: float, hx: float, hz: float, seed_value: int, bottom: float, top: float) -> void:
	var unit := h * 0.01
	for face: int in CARDINAL_FACES:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value * 31 + face * 7 + 1
		var fr := _face_frame(face, hx, hz)
		var d: Vector3 = fr[0]
		var tdir: Vector3 = fr[1]
		var half: float = fr[2]
		for band_v in INLAY_BANDS:
			var band: Vector2 = band_v
			var y := band.x
			while y + CELL_PITCH <= band.y + 0.0001:
				var y_lo := y * h
				var y_hi := (y + CELL_PITCH) * h
				var a_m := width_at(y + CELL_PITCH * 0.5) * half
				var fw := a_m * FACE_TAN
				# Luôn tiêu thụ rng như nhau để cắt lát không đổi bố cục cổ ngữ.
				var has_line := rng.randf() < LINE_CHANCE
				var bars: Array[Vector3] = []
				for _b in rng.randi_range(0, 2):
					bars.append(Vector3(rng.randf_range(-0.55, 0.55), rng.randf_range(0.18, 0.5), rng.randf_range(-0.3, 0.3)))
				y += CELL_PITCH
				if y_lo < bottom + EPS or y_hi > top - EPS:
					continue
				var yc := (y_lo + y_hi) * 0.5
				var center := d * (a_m + INLAY_OFFSET)
				if has_line:
					_inlay_quad(glow, center + Vector3(0.0, yc, 0.0), tdir, unit * LINE_WIDTH_UNITS, (y_hi - y_lo) * 0.78, d)
				for bar in bars:
					_inlay_quad(glow, center + tdir * (bar.x * fw) + Vector3(0.0, yc + bar.z * (y_hi - y_lo), 0.0),
						tdir, bar.y * fw * 2.0, unit * BAR_HEIGHT_UNITS, d)


static func _add_collar_strips(glow: Soup, h: float, hx: float, hz: float, bottom: float, top: float) -> void:
	var unit := h * 0.01
	var up := Vector3.UP * (unit * 0.45)
	for cy: float in COLLAR_Y:
		var y := cy * h
		if y - 0.2 < bottom or y + 0.2 > top:
			continue
		var a_c := shaft_a(cy) + COLLAR_BULGE
		for k in SIDES:
			var phi := float(k) * SIDE_STEP
			var d := Vector3(cos(phi), 0.0, sin(phi))
			var p0 := _corner(phi - HALF_SIDE_ANGLE, a_c, y, hx, hz)
			var p1 := _corner(phi + HALF_SIDE_ANGLE, a_c, y, hx, hz)
			var pa := p0.lerp(p1, 0.1) + d * INLAY_OFFSET
			var pb := p0.lerp(p1, 0.9) + d * INLAY_OFFSET
			glow.quad(pa - up, pb - up, pb + up, pa + up, d, Color.WHITE)


## Vết nứt sáng zigzag chạy xuống từ chỗ gãy, trên mặt chéo gần hướng gãy nhất (mặt chéo không có cổ ngữ).
static func _add_vein(glow: Soup, h: float, hx: float, hz: float, seed_value: int, bottom: float, top: float,
		brk: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 17 + 5
	var dir: Vector2 = brk["dir"]
	var ang := atan2(dir.y, dir.x)
	if ang < 0.0:
		ang += TAU
	var face := posmod(int(round((ang / SIDE_STEP - 1.0) * 0.5)) * 2 + 1, SIDES)
	var fr := _face_frame(face, hx, hz)
	var d: Vector3 = fr[0]
	var tdir: Vector3 = fr[1]
	var half: float = fr[2]
	var unit := h * 0.01
	for piece_v in VEIN_PIECES:
		var piece: Vector2 = piece_v
		var pts: Array[Vector3] = []
		var lat := rng.randf_range(-0.35, 0.35)
		for i in VEIN_STEPS + 1:
			var yf := lerpf(piece.x, piece.y, float(i) / float(VEIN_STEPS))
			lat = clampf(lat + rng.randf_range(-0.25, 0.25), -0.6, 0.6)
			var a_m := width_at(yf) * half
			pts.append(d * (a_m + INLAY_OFFSET) + tdir * (lat * a_m * FACE_TAN) + Vector3(0.0, yf * h, 0.0))
		if minf(piece.x, piece.y) * h < bottom + EPS or maxf(piece.x, piece.y) * h > top - EPS:
			continue
		var w := tdir * (unit * VEIN_WIDTH_UNITS)
		for i in VEIN_STEPS:
			glow.quad(pts[i] - w, pts[i] + w, pts[i + 1] + w, pts[i + 1] - w, d, Color.WHITE)
