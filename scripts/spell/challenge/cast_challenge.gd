class_name CastChallenge
extends Node
## Chạy một lượt nhập nhịp: nhận phím, chấm từng nốt, phát kết quả. Không có giao diện.
## Đồng hồ là thời gian thực (µs) vì hit-stop đổi `Engine.time_scale`.

enum Grade { PERFECT = 0, GOOD = 1, MISS = 2 }

## error_ms < 0: bấm sớm.
signal note_judged(index: int, grade: int, error_ms: float)
## Phát đúng một lần mỗi lượt (không phát khi `abort`).
signal finished(result: ChallengeResult)
## Các signal dưới đây phục vụ phần hiển thị.
signal started(pattern: ChallengePattern)
## Lượt đang chạy bị hủy (không có `finished`).
signal aborted
## HOLD: 0 khi bắt đầu giữ đúng. MASH: tỉ lệ số lần đã bấm.
signal note_progress(index: int, ratio: float)
signal strayed(keycode: int)

const USEC_PER_SEC := 1_000_000.0
## Bù sai số số thực ở đúng biên khung chấm.
const EPSILON := 0.000001
const GOOD_WEIGHT := 0.6

## Nguồn thời gian (µs). Test thay bằng đồng hồ giả.
var clock: Callable = Time.get_ticks_usec

var _pattern: ChallengePattern
var _keys: PackedInt32Array
var _running: bool = false
## Tăng mỗi lần start/abort, để nhận ra listener đã đổi lượt giữa chừng.
var _run_id: int = 0
var _start_usec: int = 0
var _index: int = 0
var _result: ChallengeResult
var _combo: int = 0
var _strays: int = 0
## Trạng thái của nốt hiện tại.
var _holding: bool = false
var _press_error: float = 0.0
var _mash_count: int = 0
var _mash_last: int = KEY_NONE
## Phím MASH vừa xong: bấm quá đà tới `_grace_until` không bị phạt.
var _grace_keys: Array[int] = []
var _grace_until: float = 0.0


func start(pattern: ChallengePattern) -> void:
	abort()
	_result = ChallengeResult.new()
	_pattern = null
	if pattern == null or pattern.notes.is_empty():
		push_error("CastChallenge: pattern rỗng.")
		finished.emit(_result)  # cấp 0, để bên gọi không chờ mãi
		return
	_pattern = pattern
	_keys = pattern.keys if not pattern.keys.is_empty() else KeyPool.new().keys()
	_index = 0
	_combo = 0
	_strays = 0
	_grace_keys = []
	_reset_note_state()
	_start_usec = clock.call()
	_running = true
	started.emit(pattern)


func abort() -> void:
	var was_running := _running
	_run_id += 1
	_running = false
	if was_running:
		aborted.emit()


## Cấp đạt được nếu tính điểm đã có tới lúc này (0..3), chỉ tăng thêm khi chấm thêm nốt đúng.
func projected_level() -> int:
	return _level_for(_accuracy()) if _pattern and _result else 0


func is_running() -> bool:
	return _running


## Giây đã trôi từ lúc bắt đầu (cho phần hiển thị).
func elapsed() -> float:
	return _seconds(clock.call()) if _running else 0.0


## Tự chấm các nốt đã quá hạn tính tới `now_usec`.
func tick(now_usec: int) -> void:
	_expire(_seconds(now_usec))


func feed(keycode: int, pressed: bool, t_usec: int) -> void:
	var t := _seconds(t_usec)
	var run := _run_id
	_expire(t)
	if run != _run_id or not _running or not _keys.has(keycode):
		return
	if pressed:
		_press(keycode, t)
	else:
		_release(keycode, t)


func _process(_delta: float) -> void:
	if _running:
		tick(clock.call())


func _input(event: InputEvent) -> void:
	var key_event := event as InputEventKey
	if not _running or key_event == null or not _keys.has(key_event.physical_keycode):
		return
	get_viewport().set_input_as_handled()
	if not key_event.echo:
		feed(key_event.physical_keycode, key_event.pressed, clock.call())


func _seconds(t_usec: int) -> float:
	return float(t_usec - _start_usec) / USEC_PER_SEC


func _expire(t: float) -> void:
	var run := _run_id  # `t` chỉ đúng cho lượt này; listener có thể start lượt mới
	while _running and run == _run_id:
		var note := _pattern.notes[_index]
		if note.type == ChallengeNote.Type.MASH:
			if t <= note.end_time() + EPSILON:
				return
			_end_mash(note)
			continue
		var deadline := note.end_time() if _holding else note.time
		if t <= deadline + _pattern.miss_window + EPSILON:
			return
		_judge(Grade.MISS, _pattern.miss_window)


func _press(keycode: int, t: float) -> void:
	var note := _pattern.notes[_index]
	if note.type == ChallengeNote.Type.MASH:
		_press_mash(note, keycode, t)
		return
	if _holding:
		if keycode != note.key:
			_stray(keycode, t)
		return
	var error := t - note.time
	if absf(error) > _pattern.miss_window + EPSILON:
		_stray(keycode, t)
		return
	var grade := _grade_for(error) if keycode == note.key else Grade.MISS
	if note.type == ChallengeNote.Type.HOLD and grade != Grade.MISS:
		_holding = true
		_press_error = error
		note_progress.emit(_index, 0.0)
		return
	_judge(grade, error)


## HOLD lấy mức kém hơn giữa lúc bấm và lúc nhả.
func _release(keycode: int, t: float) -> void:
	var note := _pattern.notes[_index]
	if not _holding or keycode != note.key:
		return
	var error := t - note.end_time()
	var press_grade := _grade_for(_press_error)
	var release_grade := _grade_for(error)
	if press_grade > release_grade:
		_judge(press_grade, _press_error)
	else:
		_judge(release_grade, error)


func _press_mash(note: ChallengeNote, keycode: int, t: float) -> void:
	var is_mash_key := keycode == note.key or keycode == note.alt_key
	if t < note.time - _pattern.miss_window - EPSILON or not is_mash_key:
		_stray(keycode, t)
		return
	if keycode == _mash_last:
		return  # phải luân phiên: lặp cùng phím thì không tính
	_mash_last = keycode
	_mash_count += 1
	var run := _run_id
	note_progress.emit(_index, float(_mash_count) / maxi(note.press_count, 1))
	if run == _run_id and _mash_count >= note.press_count:
		_end_mash(note)


func _end_mash(note: ChallengeNote) -> void:
	var grade := Grade.MISS
	if _mash_count >= note.press_count:
		grade = Grade.PERFECT
	elif _mash_count >= note.press_count * _pattern.mash_good_ratio - EPSILON:
		grade = Grade.GOOD
	_grace_keys = [note.key, note.alt_key]
	_grace_until = note.end_time() + _pattern.miss_window
	_judge(grade, 0.0)


func _stray(keycode: int, t: float) -> void:
	if keycode in _grace_keys and t <= _grace_until + EPSILON:
		return
	_strays += 1
	strayed.emit(keycode)


func _grade_for(error: float) -> Grade:
	if absf(error) <= _pattern.perfect_window + EPSILON:
		return Grade.PERFECT
	if absf(error) <= _pattern.good_window + EPSILON:
		return Grade.GOOD
	return Grade.MISS


func _reset_note_state() -> void:
	_holding = false
	_press_error = 0.0
	_mash_count = 0
	_mash_last = KEY_NONE


func _judge(grade: Grade, error: float) -> void:
	var index := _index
	match grade:
		Grade.PERFECT:
			_result.perfect += 1
		Grade.GOOD:
			_result.good += 1
		Grade.MISS:
			_result.miss += 1
	_combo = 0 if grade == Grade.MISS else _combo + 1
	_result.max_combo = maxi(_result.max_combo, _combo)
	_index += 1
	_reset_note_state()
	var run := _run_id
	note_judged.emit(index, grade, error * 1000.0)
	if run == _run_id and _index >= _pattern.notes.size():
		_finish()


func _finish() -> void:
	_running = false
	_result.accuracy = _accuracy()
	_result.level = _level_for(_result.accuracy)
	finished.emit(_result)


func _accuracy() -> float:
	var score := _result.perfect + _result.good * GOOD_WEIGHT
	return clampf(score / _pattern.notes.size() - _strays * _pattern.stray_penalty, 0.0, 1.0)


func _level_for(accuracy: float) -> int:
	if accuracy < _pattern.fizzle_below - EPSILON:
		return 0
	if accuracy < _pattern.level2_at - EPSILON:
		return 1
	if accuracy < _pattern.level3_at - EPSILON:
		return 2
	return 3
