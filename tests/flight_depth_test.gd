extends SceneTree
## Test hàm thuần của gói "chiều sâu khi bay": camera nghiêng theo hướng rẽ, bóng đổ dưới chân,
## vòng lõm trên đất (FlightFeel). Không cần cảnh.
## Chạy: godot --headless -s tests/flight_depth_test.gd

const DT := 1.0 / 60.0

var _failures: int = 0


func _initialize() -> void:
	_test_roll()
	_test_roll_follow()
	_test_shadow()
	_test_dent()
	print("Flight depth test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(1 if _failures > 0 else 0)


func _test_roll() -> void:
	var full := 9.0
	_check(FlightFeel.roll_for(0.0, full) == 0.0, "dung yen: khong nghieng")
	var right := FlightFeel.roll_for(4.0, full)
	var left := FlightFeel.roll_for(-4.0, full)
	_check(right > 0.0 and left < 0.0, "dau theo huong re (phai duong, trai am)")
	_check(is_equal_approx(right, -left), "doi xung trai/phai")
	_check(is_equal_approx(FlightFeel.roll_for(full, full), FlightFeel.ROLL_MAX_DEG), "toc do ngang day: nghieng toi da")
	_check(is_equal_approx(FlightFeel.roll_for(full * 0.5, full), FlightFeel.ROLL_MAX_DEG * 0.5), "nua toc do: nua goc")
	_check(FlightFeel.roll_for(99.0, full) == FlightFeel.ROLL_MAX_DEG, "vuot toc do day van bi chan o tran")
	_check(FlightFeel.roll_for(-99.0, full) == -FlightFeel.ROLL_MAX_DEG, "tran am")
	_check(FlightFeel.ROLL_MAX_DEG <= 12.0, "tran khong qua 12 do")
	_check(FlightFeel.roll_for(5.0, 0.0) == 0.0 and FlightFeel.roll_for(5.0, -1.0) == 0.0, "toc do day <= 0: khong chia cho 0")


func _test_roll_follow() -> void:
	var roll := 0.0
	for i in 600:
		roll = FlightFeel.follow(roll, FlightFeel.roll_for(9.0, 9.0), FlightFeel.ROLL_RATE_UP, FlightFeel.ROLL_RATE_DOWN, DT)
	_check(absf(roll - FlightFeel.ROLL_MAX_DEG) < 0.01, "lam muot hoi tu ve goc dich")
	var step := FlightFeel.follow(0.0, FlightFeel.ROLL_MAX_DEG, FlightFeel.ROLL_RATE_UP, FlightFeel.ROLL_RATE_DOWN, DT)
	_check(step > 0.0 and step < FlightFeel.ROLL_MAX_DEG, "mot khung chua toi dich (khong giat)")
	for i in 600:  # hạ cánh: đích = 0
		roll = FlightFeel.follow(roll, 0.0, FlightFeel.ROLL_RATE_UP, FlightFeel.ROLL_RATE_DOWN, DT)
	_check(absf(roll) < FlightFeel.ROLL_SETTLE, "ha canh: tra ve thang")


func _test_shadow() -> void:
	_check(FlightFeel.shadow_params(-1.0) == Vector2.ZERO, "khong co mat dat: khong bong")
	_check(FlightFeel.shadow_params(FlightFeel.SHADOW_MAX_HEIGHT) == Vector2.ZERO, "dung tran: khong bong")
	_check(FlightFeel.shadow_params(FlightFeel.SHADOW_MAX_HEIGHT + 5.0) == Vector2.ZERO, "qua tran: khong bong")
	var near := FlightFeel.shadow_params(0.0)
	_check(near.x > 0.0 and near.y > 0.0, "sat dat: co bong")
	_check(is_equal_approx(near.x, FlightFeel.SHADOW_ALPHA_NEAR) and is_equal_approx(near.y, FlightFeel.SHADOW_RADIUS_NEAR), "sat dat: dam nhat, nho nhat")
	var mid := FlightFeel.shadow_params(FlightFeel.SHADOW_MAX_HEIGHT * 0.5)
	_check(mid.x > 0.0 and mid.x < near.x, "cao hon thi mo hon")
	_check(mid.y > near.y, "cao hon thi to hon")
	var last_alpha := 2.0
	var last_radius := -1.0
	var ok := true
	for i in 31:
		var p := FlightFeel.shadow_params(i * 0.5)
		# Ở đúng trần (i = 30) bóng tắt hẳn nên bán kính về 0: chỉ so bán kính khi còn bóng.
		ok = ok and p.x <= last_alpha and (p.x == 0.0 or p.y >= last_radius) and p.x >= 0.0 and p.x <= 1.0
		last_alpha = p.x
		if p.x > 0.0:
			last_radius = p.y
	_check(ok, "cang cao cang mo va to, do dam trong 0..1")
	var just_below := FlightFeel.shadow_params(FlightFeel.SHADOW_MAX_HEIGHT - 0.01)
	_check(just_below.x < 0.01, "sat tran gan nhu tan het (khong nhay dot ngot)")
	_check(FlightFeel.SHADOW_MAX_HEIGHT > FlightFeel.GROUND_DUST_HEIGHT, "bong nhin xa hon bui")


func _test_dent() -> void:
	_check(not FlightFeel.dent_wanted(-1.0), "khong co mat dat: khong vong lom")
	_check(FlightFeel.dent_wanted(0.0) and FlightFeel.dent_wanted(FlightFeel.DENT_MAX_HEIGHT - 0.01), "sat dat: co vong lom")
	_check(not FlightFeel.dent_wanted(FlightFeel.DENT_MAX_HEIGHT) and not FlightFeel.dent_wanted(12.0), "bay cao: khong vong lom")
	_check(is_equal_approx(FlightFeel.dent_alpha(0.0), 1.0), "vong lom moi: dam nhat")
	_check(FlightFeel.dent_alpha(FlightFeel.DENT_LIFETIME) == 0.0 and FlightFeel.dent_alpha(99.0) == 0.0, "het gio: tan het")
	_check(FlightFeel.dent_alpha(-1.0) == 1.0, "tuoi am khong vuot 1")
	var half := FlightFeel.dent_alpha(FlightFeel.DENT_LIFETIME * 0.5)
	_check(half > 0.0 and half < 1.0, "giua doi: mo mot nua")
	var last := 2.0
	var ok := true
	for i in 41:
		var a := FlightFeel.dent_alpha(i * 0.1)
		ok = ok and a <= last
		last = a
	_check(ok, "vong lom chi mo dan")
	_check(FlightFeel.DENT_LIFETIME >= 2.5 and FlightFeel.DENT_LIFETIME <= 3.5, "song khoang 3 giay")
	_check(FlightFeel.DENT_MAX >= 1, "gioi han so vong lom dang ton tai")


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)
