extends SceneTree
## Test BarragePlan (bố trí đàn vòng và lịch bắn). Chạy: godot --headless -s tests/barrage_plan_test.gd

var _failures: int = 0


func _initialize() -> void:
	_check(BarragePlan.circle_count(1) == 8 and BarragePlan.circle_count(2) == 16 and BarragePlan.circle_count(3) == 28, "so vong theo cap")
	_check(BarragePlan.circle_count(0) == 8 and BarragePlan.circle_count(9) == 28, "cap ngoai khoang bi kep")
	_check(BarragePlan.damage_per_bolt(1) == 7.0 and BarragePlan.damage_per_bolt(3) == 8.0, "sat thuong moi mui")

	var a := BarragePlan.layout(28, 7)
	var b := BarragePlan.layout(28, 7)
	var c := BarragePlan.layout(28, 8)
	_check(a.size() == 28, "du 28 vong")
	_check(a[5].position == b[5].position and a[5].size == b[5].size, "cung hat giong thi giong nhau")
	_check(a[5].position != c[5].position, "khac hat giong thi khac")
	var sizes: Array[float] = []
	var min_gap := 99.0
	for i in a.size():
		var k: BarragePlan.Circle = a[i]
		sizes.append(k.size)
		_check(k.size >= BarragePlan.SIZE_MIN and k.size <= BarragePlan.SIZE_MAX, "co vong trong khoang")
		_check(k.position.y >= BarragePlan.HEIGHT_MIN and k.position.y <= BarragePlan.HEIGHT_MAX, "do cao trong khoang")
		_check(k.variant >= 0 and k.variant < BarragePlan.VARIANTS, "bien the hop le")
		_check(k.delay >= 0.0 and k.delay <= BarragePlan.SPAWN_WINDOW, "tre moc trong khoang")
		for j in range(i + 1, a.size()):
			min_gap = minf(min_gap, k.position.distance_to(a[j].position))
	_check(sizes.max() - sizes.min() > 1.0, "co vong lon nho khac nhau ro")
	_check(min_gap > 0.6, "cac vong khong chong khit len nhau (gap %.2f)" % min_gap)

	var times := BarragePlan.fire_times(28, 3)
	_check(times.size() == 28, "du lich ban")
	var sorted := true
	var step_ok := true
	for i in range(1, times.size()):
		if times[i] < times[i - 1]:
			sorted = false
		var d: float = times[i] - times[i - 1]
		if d < BarragePlan.FIRE_STEP_MIN - 0.0001 or d > BarragePlan.FIRE_STEP_MAX + 0.0001:
			step_ok = false
	_check(sorted and step_ok, "lich ban tang dan, moi buoc 0.04-0.09s")
	_check(times[0] == 0.0, "mui dau ban ngay")
	_check(BarragePlan.total_time(times) == times[27] + BarragePlan.BOLT_FLIGHT, "tong thoi gian")

	var dir := BarragePlan.aim_direction(Vector3.ZERO, Vector3(0, 0, -10), 0.0, 1)
	_check(dir.is_equal_approx(Vector3(0, 0, -1)), "khong tan thi ban thang")
	var spread := BarragePlan.aim_direction(Vector3.ZERO, Vector3(0, 0, -10), 0.2, 1)
	_check(absf(spread.length() - 1.0) < 0.001 and spread.dot(Vector3(0, 0, -1)) > 0.97, "tan nhe van gan huong ngam")

	print("BarragePlan test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(0 if _failures == 0 else 1)


func _check(ok: bool, name: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", name)
