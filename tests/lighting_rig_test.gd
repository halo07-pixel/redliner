extends SceneTree
## Test phần tính toán thuần của LightingRig (DoF khi khóa mục tiêu), không cần cảnh.
## Chạy: godot --headless -s tests/lighting_rig_test.gd
## Thoát với mã 0 nếu đạt hết, 1 nếu có lỗi.

var _failures: int = 0


func _initialize() -> void:
	var margin := LightingRig.DOF_TARGET_MARGIN
	_check(is_equal_approx(LightingRig.far_distance_for(10.0), 10.0 + margin), "bat dau mo sau muc tieu mot doan")
	_check(is_equal_approx(LightingRig.far_distance_for(25.0), 25.0 + margin), "muc tieu xa hon thi vung ro keo dai theo")
	_check(LightingRig.far_distance_for(25.0) > LightingRig.far_distance_for(10.0), "xa hon thi bat dau mo xa hon")
	_check(is_equal_approx(LightingRig.far_distance_for(-3.0), margin), "khoang cach am khong lam vung ro hep lai")
	# Boss và đầu tia phép (tia dài nhất ~28 m) phải nằm trong vùng nét.
	_check(LightingRig.far_distance_for(15.0) >= 15.0 + 28.0 * 0.5, "boss va dau tia phep van net")
	_check(LightingRig.DOF_AMOUNT <= 0.025, "do mo khi khoa muc tieu da giam nhe")

	print("lighting_rig_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)
