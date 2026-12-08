extends SceneTree
## Test Barrier (node kết giới, cung chắn). Chạy: godot --headless -s tests/barrier_test.gd

var _failures: int = 0
var _events: Array[String] = []


func _initialize() -> void:
	_test_flow()
	_test_arc()
	print("Barrier test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(0 if _failures == 0 else 1)


func _test_flow() -> void:
	var b := Barrier.new()
	b.raised.connect(func(l: int) -> void: _events.append("raised%d" % l))
	b.upgraded.connect(func(l: int) -> void: _events.append("up%d" % l))
	b.hit_absorbed.connect(func(a: float, o: float, _d: Vector3) -> void: _events.append("hit%d/%d" % [int(a), int(o)]))
	b.broken.connect(func() -> void: _events.append("broken"))
	b.expired.connect(func() -> void: _events.append("expired"))
	_check(not b.is_up() and b.intercept(10.0) == 10.0, "chua dung thi khong chan")
	_check(not b.knockback_blocked(), "chua dung: bi day lui")
	b.raise(1)
	_check(b.is_up(), "dung xong")
	_check(b.intercept(15.0) == 0.0 and b.knockback_blocked(), "hap thu 15 tu chinh dien: chan day lui")
	b.upgrade(2)
	_check(b.model.level == 2 and b.model.hp == 90.0, "gia co len cap 2")
	b.upgrade(1)
	_check(b.model.level == 2, "khong ha cap")
	_check(b.intercept(100.0) == 10.0 and not b.is_up(), "vo: du 10")
	_check(b.knockback_blocked(), "don lam vo van tinh la bi chan (da hap thu 90)")
	_check(b.intercept(5.0) == 5.0 and not b.knockback_blocked(), "vo roi: don sau bi day lui")
	b.raise(1)
	b.tick(5.1)
	_check(not b.is_up() and "expired" in _events, "het gio phat expired")
	_check(_events == ["raised1", "hit15/0", "up2", "hit90/10", "broken", "raised1", "expired"], "chuoi su kien: %s" % str(_events))
	b.free()


func _test_arc() -> void:
	var b := Barrier.new()
	var hits: Array[Vector3] = []
	b.hit_absorbed.connect(func(_a: float, _o: float, d: Vector3) -> void: hits.append(d))
	b.raise(2)
	b.set_facing(Vector3(0, 0, -1))
	_check(b.facing_direction().is_equal_approx(Vector3(0, 0, -1)), "set_facing doc lai duoc")
	# Kẻ địch phía trước (z âm) -> chặn; kết giới ở gốc tọa độ.
	_check(b.intercept(20.0, Vector3(0, 0, -6)) == 0.0 and b.knockback_blocked(), "don tu phia truoc (vi tri) bi chan")
	_check(hits.size() == 1 and hits[0].is_equal_approx(Vector3(0, 0, -1)), "signal bao huong ve phia nguon")
	var hp_after_front := b.model.hp
	_check(b.intercept(20.0, Vector3(6, 0, 0)) == 20.0 and not b.knockback_blocked(), "don tu suon di xuyen, bi day lui")
	_check(b.model.hp == hp_after_front and hits.size() == 1, "don xuyen khong tru kết giới va khong phat hit_absorbed")
	_check(b.intercept(20.0, Vector3(0, 0, 6)) == 20.0 and not b.knockback_blocked(), "don tu sau lung di xuyen")
	# Không có vị trí nguồn: lấy hướng từ impulse (impulse đẩy ra xa nguồn, nên nguồn nằm ngược impulse).
	_check(b.intercept(10.0, Vector3.INF, Vector3.ZERO, Vector3(0, 0, 8)) == 0.0 and b.knockback_blocked(), "khong co nguon: impulse day ra sau => nguon o phia truoc => chan")
	_check(b.intercept(10.0, Vector3.INF, Vector3.ZERO, Vector3(0, 0, -8)) == 10.0, "khong co nguon: impulse day ve phia truoc => nguon o sau => xuyen")
	_check(b.intercept(10.0) == 0.0, "khong co gi ca: coi nhu chinh dien")
	# Nguồn thắng impulse khi cả hai cùng có.
	_check(b.intercept(10.0, Vector3(0, 0, -6), Vector3.ZERO, Vector3(0, 0, -8)) == 0.0, "co ca hai: vi tri nguon thang impulse")
	# Hướng truyền vào thắng hướng đã set.
	_check(b.intercept(10.0, Vector3(6, 0, 0), Vector3(1, 0, 0)) == 0.0, "facing truyen vao thang facing da dat")
	# Don bi chan rồi vỡ: phần dư đi xuyên, nhưng đã hấp thụ nên vẫn chặn đẩy lùi.
	var overflow := b.intercept(9999.0, Vector3(0, 0, -6))
	_check(overflow > 0.0 and not b.is_up() and b.knockback_blocked(), "don lam vo kết giới tu chinh dien")
	_check(b.intercept(1.0, Vector3(0, 0, -6)) == 1.0 and not b.knockback_blocked(), "vo roi thi khong chan nua")
	b.free()


func _check(ok: bool, name: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", name)
