extends SceneTree
## Test BarragePlan (vòng lớn, bố trí đàn vòng, lịch xả, truy đuổi, ngắm). Chạy: godot --headless -s tests/barrage_plan_test.gd

const REFERENCE_RADIUS := 0.7  # hurtbox boss: capsule bán kính 0,7 cao 3,0 (boss.tscn)
const REFERENCE_BASE := Vector3(0.0, 0.7, -14.0)
const REFERENCE_TOP := Vector3(0.0, 2.3, -14.0)
const SAMPLES := 3000
const HIT_RATE_TARGET: Array[float] = [0.55, 0.70, 0.85]
const HIT_RATE_TOLERANCE := 0.2

var _failures: int = 0


func _initialize() -> void:
	_test_levels()
	_test_grand()
	_test_layout()
	_test_launch()
	_test_hover()
	_test_steer()
	_test_aim()
	_test_capsule()
	_test_hit_rate()
	print("BarragePlan test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(0 if _failures == 0 else 1)


func _test_levels() -> void:
	_check(BarragePlan.circle_count(1) == 8 and BarragePlan.circle_count(2) == 16 and BarragePlan.circle_count(3) == 28, "so vong theo cap")
	_check(BarragePlan.circle_count(0) == 8 and BarragePlan.circle_count(9) == 28, "cap ngoai khoang bi kep")
	_check(BarragePlan.damage_per_bolt(1) == 7.0 and BarragePlan.damage_per_bolt(2) == 8.0 and BarragePlan.damage_per_bolt(3) == 8.0, "sat thuong moi mui")
	_check(BarragePlan.aim_error_deg(1) == 8.0 and BarragePlan.aim_error_deg(2) == 5.0 and BarragePlan.aim_error_deg(3) == 3.0, "sai so huong ngam theo cap")
	_check(BarragePlan.aim_error_deg(9) == 3.0, "sai so kep cap")


func _test_grand() -> void:
	_check(BarragePlan.grand_diameter(1) == 5.0 and BarragePlan.grand_diameter(2) == 7.0 and BarragePlan.grand_diameter(3) == 9.0, "duong kinh vong lon 5/7/9")
	var counts: Array[int] = [BarragePlan.grand_layer_count(1), BarragePlan.grand_layer_count(2), BarragePlan.grand_layer_count(3)]
	_check(counts[0] < counts[1] and counts[1] < counts[2], "cap cao them lop vong lon (%s)" % str(counts))
	_check(counts[0] >= 3, "vong lon luon co do day 3D (>= 3 lop)")
	_check(BarragePlan.grand_layer_scale(0) == 1.0, "lop ngoai cung co 1.0")
	var scale_ok := true
	var offset_ok := true
	var spin_ok := true
	for i in range(1, 5):
		if BarragePlan.grand_layer_scale(i) >= BarragePlan.grand_layer_scale(i - 1):
			scale_ok = false
		var gap := BarragePlan.grand_layer_offset(i) - BarragePlan.grand_layer_offset(i - 1)
		if gap < 0.15 or gap > 0.6:
			offset_ok = false
		if signf(BarragePlan.grand_layer_spin(i)) == signf(BarragePlan.grand_layer_spin(i - 1)):
			spin_ok = false
	_check(scale_ok, "lop trong nho dan")
	_check(offset_ok, "cac lop cach nhau vai chuc cm theo truc sau")
	_check(spin_ok, "lop ke nhau xoay nguoc chieu")
	_check(BarragePlan.grand_layer_scale(BarragePlan.grand_layer_count(3) - 1) > 0.1, "lop trong cung khong teo qua nho")
	var h1 := BarragePlan.grand_center_height(1)
	var h3 := BarragePlan.grand_center_height(3)
	_check(h1 >= 1.5 and h3 > h1, "tam vong lon cao ngang nguoi, vong to thi nang len")


func _test_layout() -> void:
	var a := BarragePlan.layout(28, 7)
	var b := BarragePlan.layout(28, 7)
	var c := BarragePlan.layout(28, 8)
	_check(a.size() == 28, "du 28 vong")
	_check(a[5].position == b[5].position and a[5].size == b[5].size, "cung hat giong thi giong nhau")
	_check(a[5].position != c[5].position, "khac hat giong thi khac")
	var per_layer: Array[int] = [0, 0, 0]
	var radius_sum: Array[float] = [0.0, 0.0, 0.0]
	var min_gap := 99.0
	for i in a.size():
		var k: BarragePlan.Circle = a[i]
		var layer: int = k.depth_layer
		_check(layer >= 0 and layer < BarragePlan.DEPTH_LAYERS, "lop do sau hop le")
		per_layer[layer] += 1
		var azimuth := rad_to_deg(atan2(k.position.x, -k.position.z))
		_check(absf(azimuth) <= BarragePlan.AZIMUTH_SPREAD + 0.01, "tranh vung sau lung: lech %.0f do" % azimuth)
		var horizontal := Vector2(k.position.x, k.position.z).length()
		var rr: Vector2 = BarragePlan.DEPTH_RADIUS[layer]
		_check(horizontal >= rr.x - 0.01 and horizontal <= rr.y + 0.01, "ban kinh theo lop %d: %.2f" % [layer, horizontal])
		var sr: Vector2 = BarragePlan.DEPTH_SIZE[layer]
		_check(k.size >= sr.x - 0.001 and k.size <= sr.y + 0.001, "co vong theo lop %d: %.2f" % [layer, k.size])
		_check(is_equal_approx(k.brightness, BarragePlan.DEPTH_BRIGHTNESS[layer]), "do sang theo lop")
		radius_sum[layer] += horizontal
		_check(k.position.y >= BarragePlan.HEIGHT_MIN and k.position.y <= BarragePlan.HEIGHT_MAX, "do cao trong khoang")
		_check(k.variant >= 0 and k.variant < BarragePlan.VARIANTS, "bien the hop le")
		_check(k.delay >= 0.0 and k.delay <= BarragePlan.SPAWN_WINDOW, "tre moc trong khoang")
		for j in range(i + 1, a.size()):
			min_gap = minf(min_gap, k.position.distance_to(a[j].position))
	_check(per_layer.max() - per_layer.min() <= 1, "chia deu ba lop (%s)" % str(per_layer))
	_check(radius_sum[0] / per_layer[0] < radius_sum[1] / per_layer[1] and radius_sum[1] / per_layer[1] < radius_sum[2] / per_layer[2], "gan, giua, xa theo ban kinh")
	_check(BarragePlan.DEPTH_BRIGHTNESS[0] > BarragePlan.DEPTH_BRIGHTNESS[1] and BarragePlan.DEPTH_BRIGHTNESS[1] > BarragePlan.DEPTH_BRIGHTNESS[2], "gan sang hon xa")
	_check(min_gap > 0.6, "cac vong khong chong khit len nhau (gap %.2f)" % min_gap)
	var small := BarragePlan.layout(8, 3)
	var present := {}
	for k in small:
		present[k.depth_layer] = true
	_check(present.size() == 3, "8 vong van du ca ba lop")


func _test_launch() -> void:
	var times := BarragePlan.launch_times(28, 3)
	_check(times.size() == 28, "du lich tach")
	var sorted := true
	var step_ok := true
	for i in range(1, times.size()):
		if times[i] < times[i - 1]:
			sorted = false
		var d: float = times[i] - times[i - 1]
		if d < BarragePlan.FIRE_STEP_MIN - 0.0001 or d > BarragePlan.FIRE_STEP_MAX + 0.0001:
			step_ok = false
	_check(sorted and step_ok, "lich tach tang dan, moi buoc 0.04-0.09s")
	_check(times[0] == 0.0, "vong dau tach ngay")
	_check(BarragePlan.launch_times(28, 3) == times, "cung hat giong thi cung lich")


func _test_hover() -> void:
	var toward := Vector3(0.0, 0.0, 1.0)
	var min_dot := cos(deg_to_rad(BarragePlan.HOVER_ARC_DEG)) - 0.001
	var distinct := {}
	for i in 28:
		var off := BarragePlan.hover_offset(i, 5, toward)
		var dist := off.length()
		_check(dist >= BarragePlan.HOVER_RANGE_MIN - 0.01 and dist <= BarragePlan.HOVER_RANGE_MAX + 0.01, "tam dung 6-8 m: %.2f" % dist)
		_check(off.y > 0.5, "vong lo lung phia tren muc tieu")
		var flat := Vector3(off.x, 0.0, off.z).normalized()
		_check(flat.dot(toward) >= min_dot, "vong dung o phia nguoi thi trien")
		distinct[snappedf(off.x, 0.01)] = true
	_check(distinct.size() > 20, "cac vong dung o cac cho khac nhau")
	_check(BarragePlan.hover_offset(3, 5, toward) == BarragePlan.hover_offset(3, 5, toward), "hover_offset tat dinh")


func _test_steer() -> void:
	var v := Vector3(0, 0, -10)
	var turned := BarragePlan.steer(v, Vector3(1, 0, 0), 10.0, PI, 0.1)
	_check(is_equal_approx(turned.length(), 10.0), "steer giu toc do")
	_check(absf(v.angle_to(turned) - PI * 0.1) < 0.001, "steer bi gioi han toc do quay (%.3f)" % v.angle_to(turned))
	_check(turned.x > 0.0, "steer quay ve huong muon")
	var snapped := BarragePlan.steer(v, Vector3(0, 0, -1), 10.0, PI, 0.1)
	_check(snapped.is_equal_approx(Vector3(0, 0, -10)), "da dung huong thi giu nguyen")
	var close := BarragePlan.steer(v, Vector3(0.02, 0, -1).normalized(), 10.0, PI, 0.5)
	_check(is_equal_approx(close.normalized().dot(Vector3(0.02, 0, -1).normalized()), 1.0), "gan huong muon thi khop han")
	var from_rest := BarragePlan.steer(Vector3.ZERO, Vector3(0, 1, 0), 5.0, 1.0, 0.1)
	_check(from_rest.is_equal_approx(Vector3(0, 5, 0)), "dung yen thi bay thang theo huong muon")
	var flipped := BarragePlan.steer(Vector3(0, 0, -10), Vector3(0, 0, 1), 10.0, PI, 0.1)
	_check(is_equal_approx(flipped.length(), 10.0) and not is_nan(flipped.x), "quay nguoc 180 do khong sinh NaN")
	var rotated := Vector3(0, 0, -10).angle_to(flipped)
	_check(absf(rotated - PI * 0.1) < 0.001, "quay nguoc cung bi gioi han")


func _test_aim() -> void:
	var origin := Vector3(0, 2, 0)
	var target := Vector3(0, 2, -38)
	_check(BarragePlan.lead_point(origin, target, Vector3(10, 0, 0), 38.0, 0.0).is_equal_approx(target), "khong du doan thi ngam thang vao muc tieu")
	var full := BarragePlan.lead_point(origin, target, Vector3(10, 0, 0), 38.0, 1.0)
	_check(full.x > 10.0 and full.x < 11.5 and is_equal_approx(full.z, -38.0), "du doan day du di truoc muc tieu (%.2f)" % full.x)
	var half := BarragePlan.lead_point(origin, target, Vector3(10, 0, 0), 38.0, 0.5)
	_check(half.x > 4.5 and half.x < 6.0, "du doan mot nua (%.2f)" % half.x)
	_check(BarragePlan.lead_factor(1) < BarragePlan.lead_factor(3) and BarragePlan.lead_factor(3) <= 1.0, "cap cao du doan tot hon")

	var straight := BarragePlan.aim_direction(Vector3.ZERO, Vector3(0, 0, -10), 0.0, 1, 1)
	_check(straight.is_equal_approx(Vector3(0, 0, -1)), "khong sai so thi ban thang")
	var sum_angle := 0.0
	for i in 400:
		var d := BarragePlan.aim_direction(Vector3.ZERO, Vector3(0, 0, -10), 8.0, i, 9)
		_check(absf(d.length() - 1.0) < 0.001, "huong ban la vector don vi")
		sum_angle += rad_to_deg(Vector3(0, 0, -1).angle_to(d))
	var mean := sum_angle / 400.0
	_check(mean > 4.0 and mean < 14.0, "sai so trung binh cua cap 1 quanh 8 do (%.1f)" % mean)
	_check(BarragePlan.aim_direction(Vector3.ZERO, Vector3(0, 0, -10), 8.0, 4, 9) == BarragePlan.aim_direction(Vector3.ZERO, Vector3(0, 0, -10), 8.0, 4, 9), "aim_direction tat dinh")
	_check(BarragePlan.aim_direction(Vector3.ZERO, Vector3(0, 0, -10), 8.0, 4, 9) != BarragePlan.aim_direction(Vector3.ZERO, Vector3(0, 0, -10), 8.0, 5, 9), "moi mui lech khac nhau")


func _test_capsule() -> void:
	var base := Vector3(0, 0.7, -10)
	var top := Vector3(0, 2.3, -10)
	var origin := Vector3(0, 1.5, 0)
	_check(BarragePlan.ray_hits_capsule(origin, Vector3(0, 0, -1), base, top, 0.7, 30.0), "ban trung tam thi trung")
	_check(not BarragePlan.ray_hits_capsule(origin, Vector3(0, 0, -1).rotated(Vector3.UP, deg_to_rad(10.0)), base, top, 0.7, 30.0), "lech 10 do o 10 m thi truot")
	_check(BarragePlan.ray_hits_capsule(origin, Vector3(0, 0, -1).rotated(Vector3.UP, deg_to_rad(3.0)), base, top, 0.7, 30.0), "lech 3 do o 10 m van trung")
	_check(not BarragePlan.ray_hits_capsule(origin, Vector3(0, 0, 1), base, top, 0.7, 30.0), "ban ra sau lung thi truot")
	_check(not BarragePlan.ray_hits_capsule(origin, Vector3(0, 0, -1), base, top, 0.7, 5.0), "ngoai tam xa thi truot")
	_check(BarragePlan.ray_hits_capsule(Vector3(0, 5, 0), (Vector3(0, 2.0, -10) - Vector3(0, 5, 0)).normalized(), base, top, 0.7, 30.0), "ban tu tren cao xuong dinh dau van trung")


func _test_hit_rate() -> void:
	var rates: Array[float] = []
	for level in range(1, 4):
		var hits := 0
		var toward := Vector3(0, 0, 1)
		var center := (REFERENCE_BASE + REFERENCE_TOP) * 0.5
		for n in SAMPLES:
			var origin := center + BarragePlan.hover_offset(n % 28, 11 + n, toward)
			var aim := BarragePlan.lead_point(origin, center, Vector3.ZERO, 38.0, BarragePlan.lead_factor(level))
			var dir := BarragePlan.aim_direction(origin, aim, BarragePlan.aim_error_deg(level), n % 28, 31 + n)
			if BarragePlan.ray_hits_capsule(origin, dir, REFERENCE_BASE, REFERENCE_TOP, REFERENCE_RADIUS, 40.0):
				hits += 1
		rates.append(float(hits) / SAMPLES)
	_check(rates[0] < rates[1] and rates[1] < rates[2], "cap cao trung nhieu hon: %s" % str(rates))
	for i in 3:
		_check(absf(rates[i] - HIT_RATE_TARGET[i]) <= HIT_RATE_TOLERANCE, "ty le trung cap %d ~%.0f%% (do duoc %.0f%%)" % [i + 1, HIT_RATE_TARGET[i] * 100.0, rates[i] * 100.0])
	_check(rates[0] < 0.95, "cap 1 phai truot ro ret (%.0f%%)" % (rates[0] * 100.0))
	print("Ty le trung do duoc (muc tieu dung yen, 6-8 m): cap1 %.0f%%, cap2 %.0f%%, cap3 %.0f%%" % [rates[0] * 100.0, rates[1] * 100.0, rates[2] * 100.0])


func _check(ok: bool, name: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", name)
