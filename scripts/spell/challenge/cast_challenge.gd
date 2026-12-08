class_name CastChallenge
extends Node
## Chạy một lượt gõ chuỗi phím của phép. Chấm theo con trỏ trong chuỗi, không theo chữ đang hiện.
## Không có giao diện. Đồng hồ là thời gian thực (µs) vì hit-stop đổi `Engine.time_scale`.

signal started(keys: PackedInt32Array)
## Chữ thứ `index` bắt đầu sống.
signal glyph_shown(index: int, key: int)
## Gõ đúng; `ratio` = thời gian bấm tính theo phần của `glyph_lifetime`.
signal glyph_hit(index: int, ratio: float)
## Bấm nhầm một phím trong bộ; `count` = tổng số lỗi của lượt.
signal mistake(keycode: int, count: int)
## Phát đúng một lần mỗi lượt (cấp 0 = hỏng); không phát khi `abort`.
signal finished(result: ChallengeResult)
signal aborted

const USEC_PER_SEC := 1_000_000.0
## Bù sai số số thực ở đúng ngưỡng cấp.
const EPSILON := 0.000001
const MAX_LEVEL := 3

## Nguồn thời gian (µs). Test thay bằng đồng hồ giả.
var clock: Callable = Time.get_ticks_usec

var _pool := KeyPool.new()
var _profile: ChallengeProfile
var _keys: PackedInt32Array
var _running: bool = false
## Tăng mỗi lần start/abort, để nhận ra listener đã đổi lượt giữa chừng.
var _run_id: int = 0
var _index: int = 0
var _shown_usec: int = 0
var _deadline_usec: int = 0
var _ratio_sum: float = 0.0
var _mistakes: int = 0
## Phím đang giữ: phải nhả rồi bấm lại mới tính tiếp.
var _held: Dictionary = {}


func start(sequence: String, profile: ChallengeProfile) -> void:
	abort()
	_keys = RuneSequence.keys_for(sequence)
	_profile = profile
	_index = 0
	_ratio_sum = 0.0
	_mistakes = 0
	_held = {}
	if _keys.is_empty() or profile == null or profile.glyph_lifetime <= 0.0:
		push_error("CastChallenge: chuỗi '%s' hoặc profile không hợp lệ." % sequence)
		_keys = PackedInt32Array()
		finished.emit(ChallengeResult.new())  # cấp 0, để bên gọi không chờ mãi
		return
	_running = true
	var run := _run_id
	started.emit(_keys.duplicate())
	if run == _run_id:
		_show_glyph(clock.call())


func abort() -> void:
	var was_running := _running
	_run_id += 1
	_running = false
	if was_running:
		aborted.emit()


func is_running() -> bool:
	return _running


## Vị trí con trỏ (số chữ đã gõ đúng).
func index() -> int:
	return _index


## Phần thời gian sống còn lại của chữ đang hiện (1 = vừa hiện, 0 = tắt).
func life_left() -> float:
	if not _running:
		return 0.0
	return clampf((_deadline_usec - int(clock.call())) / (_profile.glyph_lifetime * USEC_PER_SEC), 0.0, 1.0)


## Cấp để vòng phép siết dần: theo tốc độ tới giờ, nhưng không vượt quá mức tiến độ chuỗi.
func projected_level() -> int:
	if _index == 0 or _keys.is_empty():
		return 0
	@warning_ignore("integer_division")
	var progress_cap := 1 + _index * MAX_LEVEL / _keys.size()
	return mini(_level_for(_ratio_sum / _index), progress_cap)


## Chấm hỏng nếu chữ đang hiện đã tắt tính tới `now_usec`.
func tick(now_usec: int) -> void:
	if _running and now_usec > _deadline_usec:
		_finish(true)


func feed(keycode: int, pressed: bool, t_usec: int) -> void:
	var run := _run_id
	tick(t_usec)
	if run != _run_id or not _running or not _pool.has(keycode):
		return
	if not pressed:
		_held.erase(keycode)
	elif not _held.has(keycode):
		_held[keycode] = true
		if keycode == _keys[_index]:
			_hit(t_usec)
		else:
			_miss(keycode, t_usec)


func _process(_delta: float) -> void:
	if _running:
		tick(clock.call())


## Chỉ chặn phím của bộ mini game; WASD, Q... đi qua bình thường.
func _input(event: InputEvent) -> void:
	var key_event := event as InputEventKey
	if not _running or key_event == null or not _pool.has(key_event.physical_keycode):
		return
	get_viewport().set_input_as_handled()
	if not key_event.echo:
		feed(key_event.physical_keycode, key_event.pressed, clock.call())


func _show_glyph(now_usec: int) -> void:
	_shown_usec = now_usec
	_deadline_usec = now_usec + roundi(_profile.glyph_lifetime * USEC_PER_SEC)
	glyph_shown.emit(_index, _keys[_index])


func _hit(t_usec: int) -> void:
	var ratio := clampf((t_usec - _shown_usec) / (_profile.glyph_lifetime * USEC_PER_SEC), 0.0, 1.0)
	_ratio_sum += ratio
	var hit_index := _index
	_index += 1
	var run := _run_id
	glyph_hit.emit(hit_index, ratio)
	if run != _run_id:
		return
	if _index >= _keys.size():
		_finish(false)
	else:
		_show_glyph(t_usec)


func _miss(keycode: int, t_usec: int) -> void:
	_mistakes += 1
	_deadline_usec -= roundi(_profile.mistake_penalty * _profile.glyph_lifetime * USEC_PER_SEC)
	var run := _run_id
	mistake.emit(keycode, _mistakes)
	if run == _run_id:
		tick(t_usec)


func _finish(failed: bool) -> void:
	_running = false
	var result := ChallengeResult.new()
	result.typed = _index
	result.total = _keys.size()
	result.mistakes = _mistakes
	result.average_ratio = _ratio_sum / _index if _index > 0 else 0.0
	result.level = 0 if failed else _level_for(result.average_ratio)
	finished.emit(result)


func _level_for(average: float) -> int:
	var level := 1
	if average <= _profile.level3_ratio + EPSILON:
		level = 3
	elif average <= _profile.level2_ratio + EPSILON:
		level = 2
	return 1 if _mistakes >= _profile.mistakes_cap else level
