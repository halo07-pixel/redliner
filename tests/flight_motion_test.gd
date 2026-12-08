extends SceneTree
## Test hàm thuần tính vận tốc bay. Chạy: godot --headless -s tests/flight_motion_test.gd

const REST := FlightMotion.REST_PITCH
const DT := 1.0 / 60.0

var _failures: int = 0


func _initialize() -> void:
	_test_fly_angle()
	_test_direction()
	_test_speed_limits()
	_test_brake()
	_test_dash()
	_test_ceiling()
	print("Flight motion test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(1 if _failures > 0 else 0)


func _test_fly_angle() -> void:
	_check(FlightMotion.fly_angle(REST) == 0.0, "goc nghi: bay ngang")
	_check(FlightMotion.fly_angle(REST + 0.14) == 0.0 and FlightMotion.fly_angle(REST - 0.14) == 0.0, "vung chet")
	_check(FlightMotion.fly_angle(REST + 0.16) > 0.0 and FlightMotion.fly_angle(REST + 0.16) < 0.02, "ra khoi vung chet thi tang dan")
	_check(FlightMotion.fly_angle(REST - 0.5) < 0.0, "cui thi bay xuong")
	_check(is_equal_approx(FlightMotion.fly_angle(3.0), deg_to_rad(60.0)), "toi da +60")
	_check(is_equal_approx(FlightMotion.fly_angle(-3.0), -deg_to_rad(60.0)), "toi da -60")


func _test_direction() -> void:
	var w := Vector2(0, -1)
	var level := FlightMotion.direction(w, 0.0, 0.0, REST)
	_check(level.is_equal_approx(Vector3(0, 0, -1)), "W o goc nghi: thang toi truoc")
	var up := FlightMotion.direction(w, 0.0, 0.0, 0.9)
	_check(up.y > 0.8 and up.z < 0.0, "W nguong cao: len")
	_check(FlightMotion.direction(Vector2(0, 1), 0.0, 0.0, 0.9).y == 0.0, "S khong doi do cao")
	_check(FlightMotion.direction(Vector2(1, 0), 0.0, 0.0, 0.9).is_equal_approx(Vector3(1, 0, 0)), "D di ngang")
	_check(FlightMotion.direction(Vector2.ZERO, 1.0, 0.0, REST).is_equal_approx(Vector3.UP), "Space len thang")
	var turned := FlightMotion.direction(w, 0.0, PI * 0.5, REST)
	_check(turned.is_equal_approx(Vector3(-1, 0, 0)), "theo yaw camera: %s" % turned)
	_check(FlightMotion.direction(Vector2.ZERO, 0.0, 0.0, 0.9) == Vector3.ZERO, "khong bam thi khong huong")


func _test_speed_limits() -> void:
	var flat := _run(Vector2(0, -1), 0.0, REST, false)
	_check(is_equal_approx(flat.length(), 9.0), "toc do ngang toi da 9: %s" % flat.length())
	var rise := _run(Vector2.ZERO, 1.0, REST, false)
	_check(is_equal_approx(rise.y, 6.0), "toc do doc toi da 6")
	var steep := _run(Vector2(0, -1), 0.0, 0.9, false)
	_check(steep.y <= 6.001 and Vector2(steep.x, steep.z).length() <= 9.001, "chech: khong vuot 9/6")
	var angle := atan2(steep.y, Vector2(steep.x, steep.z).length())
	_check(absf(angle - FlightMotion.fly_angle(0.9)) < 0.01, "giu dung goc bay")
	_check(is_equal_approx(_run(Vector2(0, -1), 0.0, REST, true).length(), 14.0), "tang toc 14")
	_check(is_equal_approx(_run(Vector2.ZERO, 0.0, REST, true).length(), 14.0), "tang toc khong bam gi: di toi")
	var one := FlightMotion.step(Vector3.ZERO, Vector2(0, -1), 0.0, 0.0, REST, false, 5.0, DT)
	_check(is_equal_approx(one.length(), 20.0 * DT), "gia toc 20 m/s2")


func _test_brake() -> void:
	var v := FlightMotion.step(Vector3(0, 0, -9), Vector2.ZERO, 0.0, 0.0, REST, false, 5.0, DT)
	_check(is_equal_approx(v.length(), 9.0 - 12.0 * DT), "ham 12 m/s2")
	for i in 120:
		v = FlightMotion.step(v, Vector2.ZERO, 0.0, 0.0, REST, false, 5.0, DT)
	_check(v == Vector3.ZERO, "tha phim thi lo lung")


func _test_dash() -> void:
	var forward := FlightMotion.dash_velocity(Vector2.ZERO, 0.0, 0.0, REST)
	_check(forward.is_equal_approx(Vector3(0, 0, -18)), "khong bam gi: luot toi")
	_check(FlightMotion.dash_velocity(Vector2.ZERO, -1.0, 0.0, REST).is_equal_approx(Vector3(0, -18, 0)), "Ctrl: luot xuong")
	var up := FlightMotion.dash_velocity(Vector2.ZERO, 0.0, 0.0, 0.9)
	_check(up.y > 14.0 and is_equal_approx(up.length(), 18.0), "luot theo goc bay")
	_check(FlightMotion.dash_velocity(Vector2(-1, 0), 0.0, 0.0, REST).is_equal_approx(Vector3(-18, 0, 0)), "doi huong ngay")


func _test_ceiling() -> void:
	var v := FlightMotion.step(Vector3(0, 6, 0), Vector2.ZERO, 1.0, 0.0, REST, false, 40.0, DT)
	_check(v.y == 0.0, "cham tran thi khong len nua")
	var near := FlightMotion.limit_ceiling(Vector3(0, 18, 0), 39.9, DT)
	_check(near.y * DT <= 0.1001, "khong vuot tran")
	_check(FlightMotion.limit_ceiling(Vector3(0, -5, 0), 45.0, DT).y == -5.0, "van xuong duoc")


func _run(input: Vector2, vertical: float, pitch: float, boost: bool) -> Vector3:
	var v := Vector3.ZERO
	for i in 120:
		v = FlightMotion.step(v, input, vertical, 0.0, pitch, boost, 5.0, DT)
	return v


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)
