extends SceneTree
## Test WardModel (kết giới hấp thụ sát thương). Chạy: godot --headless -s tests/ward_model_test.gd

var _failures: int = 0


func _initialize() -> void:
	_check(WardModel.layers_for(1) == 3 and WardModel.layers_for(2) == 5 and WardModel.layers_for(3) == 7, "so tang theo cap")
	_check(WardModel.absorb_for(1) == 40.0 and WardModel.absorb_for(3) == 160.0, "hap thu theo cap")
	_check(WardModel.duration_for(2) == 7.0, "thoi gian theo cap")
	_check(WardModel.layers_for(9) == 7 and WardModel.layers_for(0) == 3, "cap ngoai khoang bi kep")

	var w := WardModel.new(1)
	_check(w.active() and w.remaining_ratio() == 1.0 and w.layers_left() == 3, "moi dung: day")
	var overflow := w.absorb(10.0)
	_check(overflow == 0.0 and is_equal_approx(w.hp, 30.0), "hap thu tron 10")
	_check(w.layers_left() == 3 and is_equal_approx(w.remaining_ratio(), 0.75), "con 75% van du 3 tang")
	w.absorb(20.0)  # còn 10/40 = 25%
	_check(w.layers_left() == 1, "con mot phan tu thi chi con 1 tang (%d)" % w.layers_left())
	overflow = w.absorb(25.0)
	_check(is_equal_approx(overflow, 15.0) and w.broken and not w.active(), "vo: phan du 15 di qua")
	_check(w.absorb(5.0) == 5.0, "da vo thi khong hap thu")

	var t := WardModel.new(2)
	t.tick(6.9)
	_check(t.active() and not t.expired, "chua het gio")
	t.tick(0.2)
	_check(t.expired and not t.active(), "het gio")
	_check(t.absorb(10.0) == 10.0, "het gio thi khong hap thu")

	var up := WardModel.new(1)
	up.absorb(30.0)
	up.upgrade(3)
	_check(up.level == 3 and up.hp == 160.0 and up.time_left == 9.0, "gia co len cap 3: day lai")
	up.upgrade(2)
	_check(up.level == 3, "khong ha cap")
	_check(WardModel.new(3).knockback_blocked(), "dang con ket gioi thi khong bi day lui")
	var gone := WardModel.new(1)
	gone.absorb(999.0)
	_check(not gone.knockback_blocked(), "vo roi thi bi day lui")

	print("WardModel test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(0 if _failures == 0 else 1)


func _check(ok: bool, name: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", name)
