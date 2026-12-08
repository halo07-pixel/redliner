extends SceneTree
## Test CastChallenge (chấm điểm mini game). Chạy: godot --headless -s tests/cast_challenge_test.gd
## Thời gian do test chỉ định (µs), không phụ thuộc khung hình.

const START := 5_000_000
const K1 := KEY_H
const K2 := KEY_J
const K3 := KEY_K

var _failures: int = 0
var _judged: Array = []
var _results: Array[ChallengeResult] = []
var _now: int = START


func _initialize() -> void:
	_test_tap()
	_test_wrong_and_stray()
	_test_hold()
	_test_mash()
	_test_formula_and_levels()
	_test_lifecycle()
	_test_view_signals()
	await _test_input()
	print("CastChallenge test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(1 if _failures > 0 else 0)


func _test_tap() -> void:
	var c := _run([_tap(K1, 1.0), _tap(K2, 2.0), _tap(K3, 3.0), _tap(K1, 4.0)])
	_press(c, K1, 1.0)
	_check(_grade(0) == CastChallenge.Grade.PERFECT, "dung gio la PERFECT")
	_press(c, K2, 2.1)
	_check(_grade(1) == CastChallenge.Grade.GOOD, "lech 100 ms la GOOD")
	_check(is_equal_approx(_judged[1][2], 100.0), "error_ms duong khi bam tre")
	_press(c, K3, 2.85)
	_check(_grade(2) == CastChallenge.Grade.MISS, "lech 150 ms: dung phim van MISS")
	_check(_judged[2][2] < 0.0, "error_ms am khi bam som")
	c.tick(_at(4.17))
	_check(_judged.size() == 3, "chua qua han thi chua MISS")
	c.tick(_at(4.2))
	_check(_judged.size() == 4 and _grade(3) == CastChallenge.Grade.MISS, "qua han tu dong MISS")
	_check(_results.size() == 1, "het not thi finished")
	_check(_results[0].perfect == 1 and _results[0].good == 1 and _results[0].miss == 2, "dem P/G/M")
	_check(_results[0].max_combo == 2, "combo lon nhat")
	c.free()

	c = _run([_tap(K1, 1.0)])
	_press(c, K1, 1.06)
	_check(_grade(0) == CastChallenge.Grade.PERFECT, "bien Perfect tinh la PERFECT")
	c.free()
	c = _run([_tap(K1, 1.0)])
	_press(c, K1, 0.88)
	_check(_grade(0) == CastChallenge.Grade.GOOD, "bien Good tinh la GOOD")
	c.free()


func _test_wrong_and_stray() -> void:
	var c := _run([_tap(K1, 1.0), _tap(K2, 2.0)])
	_press(c, K3, 0.3)
	_check(_judged.is_empty(), "phim lac ngoai khung khong an not")
	_press(c, KEY_W, 1.0)
	_check(_judged.is_empty(), "phim ngoai bo bi bo qua")
	_press(c, K3, 1.0)
	_check(_grade(0) == CastChallenge.Grade.MISS, "phim sai trong khung la MISS")
	_press(c, K2, 2.0)
	_check(is_equal_approx(_results[0].accuracy, 0.5 - 0.05), "phim lac bi phat 0.05")
	c.free()

	c = _run([_tap(K1, 1.0), _tap(K2, 2.0)])
	_press(c, K1, 1.0)
	_press(c, K3, 1.5)
	_press(c, K2, 2.0)
	_check(_results[0].max_combo == 2, "phim lac khong dut combo")
	c.free()


func _test_hold() -> void:
	var c := _run([_hold(K1, 1.0, 0.6)])
	_press(c, K1, 1.0)
	_check(_judged.is_empty(), "HOLD chua cham khi moi bam")
	_release(c, K1, 1.6)
	_check(_grade(0) == CastChallenge.Grade.PERFECT, "HOLD bam va nha dung")
	c.free()

	c = _run([_hold(K1, 1.0, 0.6)])
	_press(c, K1, 1.0)
	_release(c, K1, 1.2)
	_check(_grade(0) == CastChallenge.Grade.MISS, "HOLD nha som la MISS")
	c.free()

	c = _run([_hold(K1, 1.0, 0.6)])
	_press(c, K1, 1.0)
	_release(c, K1, 1.7)
	_check(_grade(0) == CastChallenge.Grade.GOOD, "HOLD lay diem kem hon (nha lech)")
	c.free()

	c = _run([_hold(K1, 1.0, 0.6)])
	_press(c, K1, 1.1)
	_release(c, K1, 1.6)
	_check(_grade(0) == CastChallenge.Grade.GOOD and is_equal_approx(_judged[0][2], 100.0), "HOLD lay diem kem hon (bam lech)")
	c.free()

	c = _run([_hold(K1, 1.0, 0.6)])
	_press(c, K1, 1.0)
	c.tick(_at(1.8))
	_check(_grade(0) == CastChallenge.Grade.MISS, "HOLD giu qua lau la MISS")
	c.free()

	c = _run([_hold(K1, 1.0, 0.6)])
	_press(c, K1, 1.0)
	_press(c, K2, 1.3)
	_check(_judged.is_empty(), "phim khac khi dang giu khong huy HOLD")
	_release(c, K1, 1.6)
	_check(is_equal_approx(_results[0].accuracy, 0.95), "phim khac khi dang giu bi phat")
	c.free()


func _test_mash() -> void:
	var c := _run([_mash(K1, K2, 1.0, 1.0, 6)])
	for i in 6:
		_press(c, K1 if i % 2 == 0 else K2, 1.0 + 0.1 * i)
	_check(_judged.size() == 1 and _grade(0) == CastChallenge.Grade.PERFECT, "MASH du lan la PERFECT")
	c.free()

	c = _run([_mash(K1, K2, 1.0, 1.0, 10)])
	for i in 7:
		_press(c, K1 if i % 2 == 0 else K2, 1.0 + 0.1 * i)
	c.tick(_at(2.05))
	_check(_grade(0) == CastChallenge.Grade.GOOD, "MASH 70% la GOOD")
	c.free()

	c = _run([_mash(K1, K2, 1.0, 1.0, 6)])
	for i in 6:
		_press(c, K1, 1.0 + 0.1 * i)
	c.tick(_at(2.05))
	_check(_grade(0) == CastChallenge.Grade.MISS, "MASH mot phim lap lai chi tinh mot lan")
	c.free()

	c = _run([_mash(K1, K2, 1.0, 1.0, 4), _tap(K3, 3.0)])
	for i in 8:
		_press(c, K1 if i % 2 == 0 else K2, 1.0 + 0.1 * i)
	_press(c, K3, 3.0)
	_check(is_equal_approx(_results[0].accuracy, 1.0), "bam du roi bam them khong bi phat")
	c.free()


func _test_formula_and_levels() -> void:
	# [so PERFECT, so GOOD, so MISS, do chinh xac, cap]
	var cases := [
		[4, 0, 0, 1.0, 3],
		[0, 5, 0, 0.6, 2],
		[2, 0, 2, 0.5, 1],
		[1, 0, 3, 0.25, 0],
		[17, 0, 3, 0.85, 3],
		[7, 0, 13, 0.35, 1],
	]
	for case in cases:
		var notes: Array = []
		var total: int = case[0] + case[1] + case[2]
		for i in total:
			notes.append(_tap(K1, 1.0 + i))
		var c := _run(notes)
		for i in total:
			if i < case[0]:
				_press(c, K1, 1.0 + i)
			elif i < case[0] + case[1]:
				_press(c, K1, 1.1 + i)
		c.tick(_at(total + 2.0))
		_check(is_equal_approx(_results[0].accuracy, case[3]), "do chinh xac %s" % [case])
		_check(_results[0].level == case[4], "cap %s" % [case])
		c.free()


func _test_lifecycle() -> void:
	var c := _run([_tap(K1, 1.0)])
	c.abort()
	_press(c, K1, 1.0)
	c.tick(_at(9.0))
	_check(_judged.is_empty() and _results.is_empty() and not c.is_running(), "abort khong phat gi nua")
	c.free()

	c = _run([_tap(K1, 1.0)])
	_press(c, K1, 1.0)
	_press(c, K1, 1.01)
	c.tick(_at(9.0))
	c.abort()
	_check(_results.size() == 1, "finished dung mot lan")
	c.free()

	c = _run([_tap(K1, 1.0), _tap(K2, 2.0)])
	c.note_judged.connect(func(_i: int, _g: int, _e: float) -> void: c.abort())
	c.tick(_at(9.0))
	_check(_judged.size() == 1 and _results.is_empty(), "abort trong note_judged thi dung han")
	c.free()

	c = _run([_tap(K1, 1.0)])
	var next := ChallengePattern.new()
	next.notes.assign([_tap(K2, 1.0)])
	c.finished.connect(func(_r: ChallengeResult) -> void:
		if _results.size() == 1:
			_now = _at(9.0)
			c.start(next))
	c.feed(K2, true, _at(9.0))
	_check(_judged.size() == 1 and c.is_running(), "start trong finished: luot moi khong bi cham theo gio cu")
	c.free()

	c = _run([])
	_check(_results.size() == 1 and _results[0].level == 0, "pattern rong tra cap 0, khong treo")
	_check(not c.is_running(), "pattern rong khong chay")
	c.free()


func _test_input() -> void:
	var c := _run([_tap(K1, 1.0)])
	root.add_child(c)
	await process_frame
	_now = _at(1.0)
	c._input(_key_event(KEY_W, true, false))
	_check(_judged.is_empty() and not root.is_input_handled(), "WASD di qua binh thuong")
	c._input(_key_event(K1, true, true))
	_check(_judged.is_empty(), "phim lap (echo) bi bo qua")
	c._input(_key_event(K1, true, false))
	_check(_judged.size() == 1 and _grade(0) == CastChallenge.Grade.PERFECT, "nhan phim qua _input theo physical_keycode")
	_check(root.is_input_handled(), "chan phim cua mini game")
	c.queue_free()


func _test_view_signals() -> void:
	var log: Array = []
	var c := _run([_hold(K1, 1.0, 0.6), _mash(K1, K2, 3.0, 1.0, 4), _tap(K3, 6.0)])
	c.started.connect(func(p: ChallengePattern) -> void: log.append(["started", p.notes.size()]))
	c.aborted.connect(func() -> void: log.append(["aborted"]))
	c.note_progress.connect(func(i: int, r: float) -> void: log.append(["progress", i, r]))
	c.strayed.connect(func(k: int) -> void: log.append(["stray", k]))

	_press(c, K3, 0.2)
	_check(log == [["stray", K3]], "strayed khi bam phim lac")
	log.clear()
	_press(c, K1, 1.0)
	_check(log == [["progress", 0, 0.0]], "note_progress khi bat dau giu HOLD")
	_release(c, K1, 1.6)
	log.clear()
	_press(c, K1, 3.0)
	_press(c, K2, 3.1)
	_check(log == [["progress", 1, 0.25], ["progress", 1, 0.5]], "note_progress theo so lan MASH")
	_check(c.projected_level() == 0, "1/3 not tru phim lac con duoi nguong fizzle")
	_press(c, K1, 3.2)
	_press(c, K2, 3.3)
	_check(c.projected_level() == 2, "cap du kien tang theo diem da co")

	log.clear()
	c.abort()
	c.abort()
	_check(log == [["aborted"]], "aborted phat dung mot lan, chi khi dang chay")
	var pattern := ChallengePattern.new()
	pattern.notes.assign([_tap(K1, 1.0)])
	log.clear()
	c.start(pattern)
	_check(log == [["started", 1]], "started mang theo pattern")
	_check(c.projected_level() == 0, "luot moi bat dau tu cap 0")
	_press(c, K1, 1.0)
	log.clear()
	c.abort()
	_check(log.is_empty(), "da xong thi abort khong phat aborted")
	c.free()


# ------------------------------------------------------------ tiện ích
func _run(notes: Array) -> CastChallenge:
	_judged = []
	_results = []
	_now = START
	var pattern := ChallengePattern.new()
	pattern.notes.assign(notes)
	var c := CastChallenge.new()
	c.clock = func() -> int: return _now
	c.note_judged.connect(func(i: int, g: int, e: float) -> void: _judged.append([i, g, e]))
	c.finished.connect(func(r: ChallengeResult) -> void: _results.append(r))
	c.start(pattern)
	return c


func _note(type: int, key: int, time: float) -> ChallengeNote:
	var n := ChallengeNote.new()
	n.type = type
	n.key = key
	n.time = time
	return n


func _tap(key: int, time: float) -> ChallengeNote:
	return _note(ChallengeNote.Type.TAP, key, time)


func _hold(key: int, time: float, duration: float) -> ChallengeNote:
	var n := _note(ChallengeNote.Type.HOLD, key, time)
	n.duration = duration
	return n


func _mash(key: int, alt: int, time: float, duration: float, presses: int) -> ChallengeNote:
	var n := _note(ChallengeNote.Type.MASH, key, time)
	n.alt_key = alt
	n.duration = duration
	n.press_count = presses
	return n


func _key_event(key: int, pressed: bool, echo: bool) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.pressed = pressed
	e.echo = echo
	return e


func _at(seconds: float) -> int:
	return START + roundi(seconds * 1_000_000.0)


func _press(c: CastChallenge, key: int, seconds: float) -> void:
	c.feed(key, true, _at(seconds))


func _release(c: CastChallenge, key: int, seconds: float) -> void:
	c.feed(key, false, _at(seconds))


func _grade(i: int) -> int:
	return _judged[i][1] if i < _judged.size() else -1


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)
