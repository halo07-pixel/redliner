extends SceneTree
## Test Health, không cần giao diện. Chạy: godot --headless -s tests/health_test.gd
## Thoát với mã 0 nếu đạt hết, 1 nếu có lỗi.

var _failures: int = 0
var _died_count: int = 0
var _damaged_total: float = 0.0
var _last_changed: Array = []
var _received: Array = []


func _initialize() -> void:
	var h := Health.new()
	h.max_health = 50.0
	h.died.connect(func() -> void: _died_count += 1)
	h.damaged.connect(func(amount: float, _source: Node) -> void: _damaged_total += amount)
	h.changed.connect(func(current: float, maximum: float) -> void: _last_changed = [current, maximum])
	root.add_child(h)
	await process_frame

	_check(h.current == 50.0 and h.fraction() == 1.0, "day mau luc dau")
	_check(_last_changed == [50.0, 50.0], "phat changed luc dau")
	_check(h.take_damage(20.0) == 20.0 and h.current == 30.0, "tru 20 mau")
	_check(h.take_damage(0.0) == 0.0 and h.take_damage(-5.0) == 0.0, "sat thuong <= 0 bi bo qua")
	h.heal(100.0)
	_check(h.current == 50.0, "heal khong vuot toi da")
	_check(h.take_damage(80.0) == 50.0, "chi tru toi da luong mau con lai")
	_check(h.current == 0.0 and h.is_dead and _died_count == 1, "chet dung mot lan")
	_check(h.take_damage(10.0) == 0.0 and _died_count == 1, "da chet thi khong tru them / khong phat died lai")
	h.heal(10.0)
	_check(h.current == 0.0, "da chet thi heal khong co tac dung")
	_check(_damaged_total == 70.0, "tong sat thuong thuc te = 70")
	h.reset()
	_check(not h.is_dead and h.current == 50.0 and _last_changed == [50.0, 50.0], "reset hoi sinh day mau")
	_check(h.take_damage(10.0) == 10.0, "nhan sat thuong lai sau reset")

	var hurtbox := Hurtbox.new()
	hurtbox.health = h
	hurtbox.hit_received.connect(func(d: float, impulse: Vector3, _s: Node) -> void: _received = [d, impulse])
	root.add_child(hurtbox)
	hurtbox.hit(5.0, Vector3(1, 0, 0))
	_check(h.current == 35.0, "hurtbox chuyen sat thuong cho Health")
	_check(_received == [5.0, Vector3(1, 0, 0)], "hurtbox phat hit_received kem xung luc")

	hurtbox.queue_free()
	h.queue_free()
	await process_frame
	print("health_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)
