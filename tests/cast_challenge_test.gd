extends SceneTree
## Test CastChallenge kiểu RUNE. Chạy: godot --headless -s tests/cast_challenge_test.gd
## Thời gian do test chỉ định (µs), không phụ thuộc khung hình.

const START := 5_000_000

var _failures: int = 0
var _log: Array = []
var _results: Array[ChallengeResult] = []
var _now: int = START


func _initialize() -> void:
	_test_cursor()
	_test_repeat_needs_release()
	_test_other_keys_and_mistakes()
	_test_lifetime()
	_test_levels()
	_test_lifecycle()
	await _test_input()
	print("CastChallenge test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(1 if _failures > 0 else 0)


func _test_cursor() -> void:
	var c := _run("ZXV")
	_check(_log == [["started", 3], ["shown", 0, KEY_Z]], "bat dau thi hien chu dau")
	_log.clear()
	_tap(c, KEY_Z, 0.4)
	_check(_log == [["hit", 0, 0.25], ["shown", 1, KEY_X]], "dung thi con tro tien, hien chu ke")
	_tap(c, KEY_X, 0.41)
	_tap(c, KEY_V, 0.42)
	_check(_results.size() == 1 and _results[0].typed == 3 and _results[0].total == 3, "go mot mach")
	_check(_results[0].level == 3 and _results[0].mistakes == 0, "go nhanh la cap 3")
	_check(not c.is_running(), "xong thi dung")
	c.free()


func _test_repeat_needs_release() -> void:
	var c := _run("ZZ")
	_press(c, KEY_Z, 0.1)
	_press(c, KEY_Z, 0.2)
	_check(c.index() == 1 and _count("mistake") == 0, "giu phim khong tinh hai lan")
	_release(c, KEY_Z, 0.3)
	_press(c, KEY_Z, 0.4)
	_check(_results.size() == 1 and _results[0].typed == 2, "nha roi bam lai thi tinh")
	c.free()


func _test_other_keys_and_mistakes() -> void:
	var c := _run("ZX")
	for key in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_F, KEY_N, KEY_SHIFT]:
		_tap(c, key, 0.1)
	_check(_count("mistake") == 0 and c.index() == 0, "phim ngoai ZXVBGC di qua, khong tinh sai")
	_tap(c, KEY_G, 0.2)
	_check(_log.back() == ["mistake", KEY_G, 1] and c.index() == 0, "bam nham trong 6 phim tinh mot loi")
	# 1.6 s, tru 30% thoi gian goc (0.48 s): han con 1.12 s
	c.tick(_at(1.11))
	_check(c.is_running(), "chua toi han da rut")
	c.tick(_at(1.13))
	_check(_results.size() == 1 and _results[0].level == 0 and _results[0].mistakes == 1, "loi rut ngan thoi gian song 30%")
	c.free()

	c = _run("ZX")
	for i in 4:
		_tap(c, KEY_B, 0.05 * (i + 1))
	_check(_results.size() == 1 and _results[0].level == 0, "dap loan thi hong")
	c.free()

	c = _run("ZX")
	_tap(c, KEY_B, 1.3)
	_check(_results.size() == 1 and _results[0].level == 0, "rut ngan qua thoi diem hien tai thi hong ngay")
	c.free()


func _test_lifetime() -> void:
	var c := _run("ZX")
	c.tick(_at(1.59))
	_check(c.is_running() and absf(c.life_left() - 1.0) < 0.001, "life_left theo dong ho cua node")
	_now = _at(0.4)
	_check(absf(c.life_left() - 0.75) < 0.001, "chu mo dan")
	_tap(c, KEY_Z, 1.5)
	c.tick(_at(3.0))
	_check(c.is_running(), "moi chu co thoi gian song rieng")
	c.tick(_at(3.11))
	_check(_results.size() == 1 and _results[0].level == 0 and _results[0].typed == 1, "chu tat han thi hong")
	_tap(c, KEY_X, 3.2)
	_check(_results.size() == 1, "finished dung mot lan")
	c.free()

	c = _run("ZX")
	_tap(c, KEY_Z, 1.7)
	_check(_results.size() == 1 and _results[0].typed == 0, "bam sau khi chu tat khong duoc tinh")
	c.free()


func _test_levels() -> void:
	# [thoi gian moi chu (s), cap]
	for case in [[0.56, 3], [0.57, 2], [1.04, 2], [1.05, 1], [1.55, 1]]:
		var c := _run("ZXV")
		var t := 0.0
		for key in [KEY_Z, KEY_X, KEY_V]:
			t += case[0]
			_tap(c, key, t)
		_check(_results.size() == 1 and _results[0].level == case[1], "cap theo toc do %s" % [case])
		_check(absf(_results[0].average_ratio - case[0] / 1.6) < 0.001, "ti le trung binh %s" % [case])
		c.free()

	var c := _run("ZXV")
	_tap(c, KEY_G, 0.01)
	_tap(c, KEY_Z, 0.02)
	_tap(c, KEY_G, 0.03)
	_tap(c, KEY_X, 0.04)
	_tap(c, KEY_G, 0.05)
	_tap(c, KEY_V, 0.06)
	_check(_results[0].level == 1 and _results[0].mistakes == 3, "tu 3 loi toi da cap 1")
	c.free()

	c = _run("ZXVBGZ")
	var projected: Array[int] = []
	var t := 0.0
	for key in [KEY_Z, KEY_X, KEY_V, KEY_B, KEY_G, KEY_Z]:
		t += 0.1
		_tap(c, key, t)
		projected.append(c.projected_level())
	_check(projected == [1, 2, 2, 3, 3, 3], "cap du kien tang dan theo tien do chuoi")
	c.free()


func _test_lifecycle() -> void:
	var c := _run("ZX")
	c.abort()
	c.abort()
	_tap(c, KEY_Z, 0.1)
	c.tick(_at(9.0))
	_check(_count("aborted") == 1 and _results.is_empty() and not c.is_running(), "abort: aborted mot lan, khong finished")
	c.free()

	c = _run("ZX")
	c.glyph_hit.connect(func(_i: int, _r: float) -> void: c.abort())
	_tap(c, KEY_Z, 0.1)
	_check(_results.is_empty() and _count("shown") == 1, "abort trong glyph_hit thi dung han")
	c.free()

	c = _run("ZX")
	c.finished.connect(func(_r: ChallengeResult) -> void:
		if _results.size() == 1:
			_now = _at(9.0)
			c.start("VB", ChallengeProfile.new()))
	c.tick(_at(9.0))
	_check(_results.size() == 1 and c.is_running(), "start trong finished: luot moi khong bi cham theo gio cu")
	c.free()

	for bad in ["", "Z", "ZQ"]:
		c = _run(bad)
		_check(_results.size() == 1 and _results[0].level == 0 and not c.is_running(), "chuoi sai '%s' tra cap 0" % bad)
		c.free()


func _test_input() -> void:
	var c := _run("ZZ")
	root.add_child(c)
	await process_frame
	_now = _at(0.1)
	c._input(_key_event(KEY_W, true, false))
	_check(not root.is_input_handled() and c.index() == 0, "WASD di qua binh thuong")
	c._input(_key_event(KEY_Z, true, false))
	_check(root.is_input_handled() and c.index() == 1, "nhan phim theo physical_keycode va chan lai")
	c._input(_key_event(KEY_Z, true, true))
	_check(c.index() == 1, "phim lap (echo) bi bo qua")
	c.queue_free()


# ------------------------------------------------------------ tiện ích
func _run(sequence: String) -> CastChallenge:
	_log = []
	_results = []
	_now = START
	var c := CastChallenge.new()
	c.clock = func() -> int: return _now
	c.started.connect(func(keys: PackedInt32Array) -> void: _log.append(["started", keys.size()]))
	c.glyph_shown.connect(func(i: int, key: int) -> void: _log.append(["shown", i, key]))
	c.glyph_hit.connect(func(i: int, ratio: float) -> void: _log.append(["hit", i, snappedf(ratio, 0.001)]))
	c.mistake.connect(func(key: int, count: int) -> void: _log.append(["mistake", key, count]))
	c.aborted.connect(func() -> void: _log.append(["aborted"]))
	c.finished.connect(func(r: ChallengeResult) -> void: _results.append(r))
	c.start(sequence, ChallengeProfile.new())
	return c


func _count(kind: String) -> int:
	return _log.filter(func(entry: Array) -> bool: return entry[0] == kind).size()


func _at(seconds: float) -> int:
	return START + roundi(seconds * 1_000_000.0)


func _press(c: CastChallenge, key: int, seconds: float) -> void:
	c.feed(key, true, _at(seconds))


func _release(c: CastChallenge, key: int, seconds: float) -> void:
	c.feed(key, false, _at(seconds))


func _tap(c: CastChallenge, key: int, seconds: float) -> void:
	_press(c, key, seconds)
	_release(c, key, seconds)


func _key_event(key: int, pressed: bool, echo: bool) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.pressed = pressed
	e.echo = echo
	return e


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)
