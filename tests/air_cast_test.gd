extends SceneTree
## Test phần toán thuần của vòng phép cổ tay khi bay (AirCastMath) và bụi sát đất (FlightFeel).
## Chạy: godot --headless -s tests/air_cast_test.gd

var _failures: int = 0


func _initialize() -> void:
	_test_counts()
	_test_rest_layout()
	_test_spin()
	_test_charge()
	_test_beat_flash()
	_test_funnel()
	_test_appear_and_fade()
	_test_ground_dust()
	_test_heat_color()
	print("Air cast test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(1 if _failures > 0 else 0)


func _state(setup: Callable = Callable()) -> AirCastMath.State:
	var s := AirCastMath.State.new()
	s.appear = 1.0
	s.fade = 1.0
	if setup.is_valid():
		setup.call(s)
	return s


func _test_counts() -> void:
	_check(AirCastMath.ring_count(1) == 3, "cap 1: 3 vong")
	_check(AirCastMath.ring_count(2) == 4, "len cap: them vong thu tu")
	_check(AirCastMath.ring_count(3) == 4, "cap 3: van 4 vong")
	_check(AirCastMath.ring_count(0) == 3, "cap thap bat thuong: 3 vong")
	_check(AirCastMath.ring_for_beat(0, 3) == 0 and AirCastMath.ring_for_beat(1, 3) == 1 and AirCastMath.ring_for_beat(3, 3) == 0, "moi chu dung: mot vong sang theo luot")
	_check(AirCastMath.ring_for_beat(5, 4) == 1, "4 vong: quay vong dung")
	_check(AirCastMath.ring_for_beat(-1, 3) == 0, "chi so am khong vo")


func _test_rest_layout() -> void:
	var s := _state()
	var last_y := -1.0
	for i in AirCastMath.RING_COUNT:
		var r := AirCastMath.radius(i, s)
		_check(r >= 0.12 - 0.0001 and r <= 0.25 + 0.0001, "vong %d ban kinh 12-25 cm: %s" % [i, r])
		var y := AirCastMath.height(i, s)
		_check(y > last_y, "vong %d xep doc gay tang dan" % i)
		_check(y >= 0.0 and y <= AirCastMath.WAND_TIP, "vong %d nam trong chieu dai gay" % i)
		last_y = y


func _test_spin() -> void:
	var s := _state()
	var alternating := true
	for i in range(1, AirCastMath.RING_COUNT):
		alternating = alternating and signf(AirCastMath.spin_speed(i, s)) == -signf(AirCastMath.spin_speed(i - 1, s))
	_check(alternating, "cac vong quay nguoc chieu nhau")
	var fast := _state(func(st: AirCastMath.State) -> void: st.spin_boost = 1.0)
	_check(absf(AirCastMath.spin_speed(0, fast)) > absf(AirCastMath.spin_speed(0, s)) * 2.0, "chu dung: vong quay nhanh len")
	var charged := _state(func(st: AirCastMath.State) -> void: st.charge = 1.0)
	_check(absf(AirCastMath.spin_speed(1, charged)) > absf(AirCastMath.spin_speed(1, s)), "gong: quay nhanh dan")
	_check(signf(AirCastMath.spin_speed(1, fast)) == signf(AirCastMath.spin_speed(1, s)), "tang toc khong dao chieu quay")


func _test_charge() -> void:
	var prev_r := AirCastMath.radius(2, _state())
	var prev_y := AirCastMath.height(2, _state())
	var monotone := true
	for step in range(1, 11):
		var charge := step / 10.0
		var s := _state(func(st: AirCastMath.State) -> void: st.charge = charge)
		var r := AirCastMath.radius(2, s)
		var y := AirCastMath.height(2, s)
		monotone = monotone and r <= prev_r and y <= prev_y
		prev_r = r
		prev_y = y
	_check(monotone, "gong: vong sit lai (ban kinh va do cao khong tang)")
	var full := _state(func(st: AirCastMath.State) -> void: st.charge = 1.0)
	_check(AirCastMath.radius(2, full) < AirCastMath.radius(2, _state()) * 0.7, "gong het co: ban kinh con < 70%")
	_check(AirCastMath.radius(2, full) > 0.05, "gong het co: van thay vong")
	_check(AirCastMath.intensity(0, full) > AirCastMath.intensity(0, _state()), "gong: sang dan")


func _test_beat_flash() -> void:
	var s := _state()
	var flash := _state(func(st: AirCastMath.State) -> void: st.flash[1] = 1.0)
	_check(AirCastMath.intensity(1, flash) > AirCastMath.intensity(1, s) + 0.5, "chu dung: vong do bung sang")
	_check(is_equal_approx(AirCastMath.intensity(0, flash), AirCastMath.intensity(0, s)), "vong khac khong bi anh huong")


func _test_funnel() -> void:
	var rest := _state()
	var funnel := _state(func(st: AirCastMath.State) -> void: st.funnel = 1.0)
	var count := AirCastMath.ring_count(rest.level)
	for i in count:
		_check(AirCastMath.height(i, funnel) > AirCastMath.height(i, rest), "ban: vong %d truot ra dau gay" % i)
		_check(AirCastMath.height(i, funnel) <= AirCastMath.WAND_TIP + 0.0001, "ban: vong %d khong vuot dau gay" % i)
	_check(is_equal_approx(AirCastMath.height(count - 1, funnel), AirCastMath.WAND_TIP), "ban: vong cuoi nam dung dau gay")
	var narrowing := true
	for i in range(1, count):
		narrowing = narrowing and AirCastMath.radius(i, funnel) < AirCastMath.radius(i - 1, funnel)
	_check(narrowing, "ban: thanh pheu (ban kinh nho dan ve dau gay)")
	var half := _state(func(st: AirCastMath.State) -> void: st.funnel = 0.5)
	var y_half := AirCastMath.height(0, half)
	_check(y_half > AirCastMath.height(0, rest) and y_half < AirCastMath.height(0, funnel), "pheu noi suy lien tuc")
	var lvl4 := _state(func(st: AirCastMath.State) -> void:
		st.level = 2
		st.funnel = 1.0)
	_check(is_equal_approx(AirCastMath.height(3, lvl4), AirCastMath.WAND_TIP), "4 vong: vong thu tu o dau gay")


func _test_appear_and_fade() -> void:
	var hidden := _state(func(st: AirCastMath.State) -> void: st.appear = 0.0)
	_check(AirCastMath.intensity(0, hidden) == 0.0, "chua hien: khong sang")
	_check(not AirCastMath.ring_visible(0, hidden), "chua hien: an vong")
	var gone := _state(func(st: AirCastMath.State) -> void: st.fade = 0.0)
	_check(not AirCastMath.ring_visible(0, gone), "tan het: an vong")
	_check(AirCastMath.ring_visible(0, _state()), "dang hien: thay vong")
	var l1 := _state()
	_check(not AirCastMath.ring_visible(3, l1), "cap 1: vong thu tu an")
	var l2 := _state(func(st: AirCastMath.State) -> void:
		st.level = 2
		st.extra = 1.0)
	_check(AirCastMath.ring_visible(3, l2), "len cap: vong thu tu hien")
	var l2_new := _state(func(st: AirCastMath.State) -> void:
		st.level = 2
		st.extra = 0.0)
	_check(not AirCastMath.ring_visible(3, l2_new), "vong thu tu moc dan tu 0")
	_check(AirCastMath.appear_for_time(0.0) == 0.0 and AirCastMath.appear_for_time(AirCastMath.APPEAR_TIME) == 1.0, "mong hien trong APPEAR_TIME")
	_check(AirCastMath.appear_for_time(AirCastMath.APPEAR_TIME * 3.0) == 1.0, "hien xong thi giu 1")
	var small := AirCastMath.radius(0, _state(func(st: AirCastMath.State) -> void: st.appear = 0.2))
	_check(small < AirCastMath.radius(0, _state()), "vua moc: vong nho hon")


func _test_ground_dust() -> void:
	var near := FlightFeel.ground_dust_rate(1.0, 9.0)
	var high := FlightFeel.ground_dust_rate(FlightFeel.GROUND_DUST_HEIGHT + 0.5, 9.0)
	_check(near > 0.0, "bay sat dat: co bui")
	_check(high == 0.0, "bay cao hon %s m: khong bui" % FlightFeel.GROUND_DUST_HEIGHT)
	_check(FlightFeel.ground_dust_rate(0.5, 9.0) > FlightFeel.ground_dust_rate(2.5, 9.0), "cang sat dat cang nhieu bui")
	_check(FlightFeel.ground_dust_rate(1.0, 1.0) == 0.0, "bay cham: khong bui")
	_check(FlightFeel.ground_dust_rate(1.0, 14.0) > FlightFeel.ground_dust_rate(1.0, 9.0), "nhanh hon: nhieu bui hon")
	_check(FlightFeel.ground_dust_rate(-1.0, 9.0) == 0.0, "khong co mat dat (do cao am): khong bui")
	_check(FlightFeel.ground_dust_rate(0.0, 50.0) <= 1.0, "toc do bui tran 1")


func _test_heat_color() -> void:
	var cool := Color(0.25, 1.0, 0.85)
	var hot := Color(1.0, 0.5, 0.1)
	_check(FlightFeel.heat_blend(0.0) == 0.0, "nhiet 0: giu mau goc")
	_check(FlightFeel.heat_blend(FlightController.MAX_HEAT) == 1.0, "nhiet toi da: mau cam hoan toan")
	_check(FlightFeel.heat_blend(99.0) == 1.0, "nhiet vuot tran bi chan")
	_check(FlightFeel.heat_blend(2.0) > FlightFeel.heat_blend(1.0), "nhiet tang thi ngả cam")
	var mid := cool.lerp(hot, FlightFeel.heat_blend(2.0))
	_check(mid.r > cool.r and mid.g < cool.g, "mau chuyen dan tu xanh ngoc sang cam")


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)
