extends SceneTree
## Test ChallengeGenerator và KeyPool. Chạy: godot --headless -s tests/challenge_generator_test.gd

const SEEDS := 200

var _failures: int = 0
var _failed_labels: Dictionary = {}


func _initialize() -> void:
	_test_determinism()
	_test_rules(_profile(2, 3, 0, 0, 0.7, 0.7))
	_test_rules(_profile(4, 5, 1, 0, 0.6, 0.55))
	_test_rules(_profile(6, 8, 1, 1, 0.65, 0.45))
	_test_rules(_profile(3, 3, 5, 5, 0.1, 0.1))
	_test_copy_and_errors()
	_test_key_pool()
	print("ChallengeGenerator test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(1 if _failures > 0 else 0)


func _test_determinism() -> void:
	var p := _profile(6, 8, 1, 1, 0.65, 0.45)
	var a := ChallengeGenerator.build(p, 42)
	var b := ChallengeGenerator.build(p, 42)
	_check(a != b and a.notes[0] != b.notes[0], "moi lan build tra doi tuong moi")
	_check(_signature(a) == _signature(b), "cung seed cung pattern")
	var different := 0
	for s in range(1, 11):
		if _signature(ChallengeGenerator.build(p, s)) != _signature(a):
			different += 1
	_check(different >= 9, "khac seed thi khac pattern")


func _test_rules(p: ChallengeProfile) -> void:
	var pool := KeyPool.new()
	for s in SEEDS:
		var pattern := ChallengeGenerator.build(p, s)
		var notes := pattern.notes
		_check(notes.size() >= p.note_count_min and notes.size() <= p.note_count_max, "so not trong khoang")
		var holds := mini(p.hold_count, notes.size())
		_check(_count(notes, ChallengeNote.Type.HOLD) == holds, "dung so HOLD")
		_check(_count(notes, ChallengeNote.Type.MASH) == mini(p.mash_count, notes.size() - holds), "dung so MASH")
		_check(is_equal_approx(notes[0].time, p.approach_time), "not dau doi du thoi gian co vong")
		for i in notes.size():
			_check_note(notes[i], pool, p)
			if i == 0:
				continue
			var prev := notes[i - 1]
			_check(notes[i].time - prev.end_time() >= ChallengeGenerator.MIN_INTERVAL - 0.0001, "khoang cach toi thieu")
			_check(not notes[i].key in [prev.key, prev.alt_key], "khong lap phim lien")
			_check(not is_equal_approx(notes[i].angle, prev.angle), "hai not lien khong trung goc")


func _check_note(note: ChallengeNote, pool: KeyPool, p: ChallengeProfile) -> void:
	_check(pool.has(note.key), "phim trong bo")
	_check(note.ring >= 0 and note.ring < p.ring_count, "ring hop le")
	_check(note.angle >= 0.0 and note.angle < 360.0, "goc hop le")
	match note.type:
		ChallengeNote.Type.TAP:
			_check(note.duration == 0.0 and note.alt_key == KEY_NONE, "TAP khong co do dai/phim phu")
		ChallengeNote.Type.HOLD:
			_check(note.duration >= p.hold_duration_min and note.duration <= p.hold_duration_max, "do dai HOLD")
		ChallengeNote.Type.MASH:
			_check(pool.has(note.alt_key) and note.alt_key != note.key, "MASH hai phim khac nhau")
			_check(note.press_count == p.mash_presses and note.duration == p.mash_duration, "thong so MASH")


func _test_copy_and_errors() -> void:
	var p := _profile(2, 3, 0, 0, 0.7, 0.7)
	p.perfect_window = 0.09
	p.stray_penalty = 0.1
	p.level3_at = 0.9
	var pattern := ChallengeGenerator.build(p, 1, KeyPool.new([KEY_H, KEY_J, KEY_K, KEY_L]))
	_check(pattern.perfect_window == 0.09 and pattern.stray_penalty == 0.1 and pattern.level3_at == 0.9, "chep thong so cham")
	_check(pattern.keys == PackedInt32Array([KEY_H, KEY_J, KEY_K, KEY_L]), "pattern mang theo bo phim")
	_check(ChallengeGenerator.build(null, 1) == null, "profile null tra null")
	_check(ChallengeGenerator.build(p, 1, KeyPool.new([KEY_H, KEY_J])) == null, "bo phim qua nho tra null")


func _test_key_pool() -> void:
	var pool := KeyPool.new()
	_check(pool.size() == 16, "bo mac dinh 16 phim")
	_check(not pool.has(KEY_W) and not pool.has(KEY_E) and not pool.has(KEY_1), "khong co phim cam")
	var custom := KeyPool.new([KEY_H, KEY_H, KEY_W, KEY_J])
	_check(custom.keys() == PackedInt32Array([KEY_H, KEY_J]), "loc phim cam va trung")
	var copy := custom.keys()
	copy[0] = KEY_W
	_check(custom.has(KEY_H) and not custom.has(KEY_W), "keys() tra ban sao")
	_check(KeyPool.label_for(KEY_H) == "H", "nhan phim")


func _profile(low: int, high: int, holds: int, mashes: int, start: float, end: float) -> ChallengeProfile:
	var p := ChallengeProfile.new()
	p.note_count_min = low
	p.note_count_max = high
	p.hold_count = holds
	p.mash_count = mashes
	p.interval_start = start
	p.interval_end = end
	p.ring_count = 3
	return p


func _count(notes: Array[ChallengeNote], type: int) -> int:
	return notes.filter(func(n: ChallengeNote) -> bool: return n.type == type).size()


func _signature(pattern: ChallengePattern) -> Array:
	return pattern.notes.map(func(n: ChallengeNote) -> Array:
		return [n.type, n.key, n.alt_key, n.time, n.duration, n.ring, n.angle])


func _check(ok: bool, label: String) -> void:
	if not ok and not _failed_labels.has(label):
		_failed_labels[label] = true
		_failures += 1
		printerr("FAIL: ", label)
