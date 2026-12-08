extends SceneTree
## Test Barrier (node kết giới). Chạy: godot --headless -s tests/barrier_test.gd

var _failures: int = 0
var _events: Array[String] = []


func _initialize() -> void:
	var b := Barrier.new()
	b.raised.connect(func(l: int) -> void: _events.append("raised%d" % l))
	b.upgraded.connect(func(l: int) -> void: _events.append("up%d" % l))
	b.hit_absorbed.connect(func(a: float, o: float, _d: Vector3) -> void: _events.append("hit%d/%d" % [int(a), int(o)]))
	b.broken.connect(func() -> void: _events.append("broken"))
	b.expired.connect(func() -> void: _events.append("expired"))
	_check(not b.is_up() and b.intercept(10.0) == 10.0, "chua dung thi khong chan")
	b.raise(1)
	_check(b.is_up() and b.knockback_blocked(), "dung xong: chan day lui")
	_check(b.intercept(15.0) == 0.0, "hap thu 15")
	b.upgrade(2)
	_check(b.model.level == 2 and b.model.hp == 90.0, "gia co len cap 2")
	b.upgrade(1)
	_check(b.model.level == 2, "khong ha cap")
	_check(b.intercept(100.0) == 10.0 and not b.is_up(), "vo: du 10")
	_check(not b.knockback_blocked(), "vo roi: bi day lui")
	b.raise(1)
	b.tick(5.1)
	_check(not b.is_up() and "expired" in _events, "het gio phat expired")
	_check(_events == ["raised1", "hit15/0", "up2", "hit90/10", "broken", "raised1", "expired"], "chuoi su kien: %s" % str(_events))
	print("Barrier test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(0 if _failures == 0 else 1)


func _check(ok: bool, name: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", name)
