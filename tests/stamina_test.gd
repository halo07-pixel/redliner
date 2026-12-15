extends SceneTree
## Test Stamina và khung bất tử của Health. Chạy: godot --headless -s tests/stamina_test.gd
## Thoát với mã 0 nếu đạt hết, 1 nếu có lỗi.

var _failures: int = 0


func _initialize() -> void:
	var s := Stamina.new()
	s.max_stamina = 100.0
	s.regen_rate = 35.0
	s.regen_delay = 0.9
	root.add_child(s)
	await process_frame
	_check(s.current == 100.0, "day the luc luc dau")
	_check(s.try_use(30.0) and s.current == 70.0, "tru 30")
	s.tick(0.5)
	_check(s.current == 70.0, "trong thoi gian cho chua hoi")
	s.tick(0.5)
	s.tick(1.0)
	_check(s.current == 100.0, "sau do hoi va khong vuot toi da")
	s.drain(95.0)
	_check(is_equal_approx(s.current, 5.0), "drain tru dan")
	_check(s.try_use(25.0) and s.current == 0.0, "con it van lam duoc, xuong 0")
	_check(not s.try_use(10.0), "het the luc thi tu choi")
	s.drain(10.0)
	_check(s.current == 0.0, "drain khong xuong am")

	var h := Health.new()
	h.max_health = 100.0
	root.add_child(h)
	await process_frame
	h.set_invulnerable(true)
	_check(h.take_damage(30.0) == 0.0 and h.current == 100.0, "bat tu thi khong tru mau")
	h.set_invulnerable(false)
	_check(h.take_damage(30.0) == 30.0 and h.current == 70.0, "het bat tu thi tru mau lai")

	var hb := Hurtbox.new()
	hb.health = h
	var counter := [0]
	hb.hit_received.connect(func(_d: float, _i: Vector3, _s: Node) -> void: counter[0] += 1)
	root.add_child(hb)
	await process_frame
	h.set_invulnerable(true)
	hb.hit(10.0, Vector3.RIGHT)
	_check(counter[0] == 0 and h.current == 70.0, "bat tu: hurtbox khong phat hit_received (khong bi day lui)")
	h.set_invulnerable(false)
	hb.hit(10.0, Vector3.RIGHT)
	_check(counter[0] == 1 and h.current == 60.0, "het bat tu thi nhan don binh thuong")

	for child in root.get_children():
		child.queue_free()
	await process_frame
	print("stamina_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)
