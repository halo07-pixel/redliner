class_name ChallengeHud
extends CanvasLayer
## Thanh nốt, PERFECT/GOOD/MISS và combo. Chỉ nghe signal của CastChallenge.
## Đặt giữa màn hình, hơi thấp, để không đè thanh phép ở đáy.

const CENTER_Y_RATIO := 0.66
const BAR_MAX_WIDTH := 620.0
const BAR_WIDTH_RATIO := 0.6
const BAR_HEIGHT := 56.0
const HIT_OFFSET := 90.0
const PIXELS_PER_SEC := 280.0
const NOTE_RADIUS := 22.0
const FEEDBACK_TIME := 0.7
const STRAY_TIME := 0.15
const DARK := Color(0.02, 0.03, 0.05, 0.82)
const GRADE_TEXT: Array[String] = ["PERFECT", "GOOD", "MISS"]
const GRADE_COLOR: Array[Color] = [Color(1.0, 0.85, 0.35), Color(0.45, 0.85, 1.0), Color(1.0, 0.35, 0.3)]

@export var challenge: CastChallenge
@export var caster: SpellCaster
@export var color_main: Color = Color(0.25, 1.0, 0.7)

var _state := ChallengeViewState.new()
var _canvas: Control
var _feedback: String = ""
var _feedback_color: Color = Color.WHITE
var _feedback_left: float = 0.0
var _stray_left: float = 0.0
var _combo: int = 0
var _mash_ratio: float = 0.0


func _ready() -> void:
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.visible = false
	_canvas.draw.connect(_draw_hud)
	add_child(_canvas)
	if challenge == null:
		push_warning("ChallengeHud: chưa gán challenge.")
		return
	challenge.started.connect(_on_started)
	challenge.note_judged.connect(_on_note_judged)
	challenge.note_progress.connect(func(_i: int, ratio: float) -> void: _mash_ratio = ratio)
	challenge.strayed.connect(func(_key: int) -> void: _stray_left = STRAY_TIME)
	challenge.finished.connect(_on_finished)
	challenge.aborted.connect(_on_aborted)


func is_showing() -> bool:
	return _canvas.visible


func feedback_text() -> String:
	return _feedback


func combo() -> int:
	return _combo


func _on_started(pattern: ChallengePattern) -> void:
	_state.begin(pattern)
	_combo = 0
	_mash_ratio = 0.0
	_stray_left = 0.0
	_show_feedback("", Color.WHITE)
	if caster and caster.active_skill:
		color_main = caster.active_skill.color_main
	_canvas.visible = true


func _on_note_judged(index: int, grade: int, _error_ms: float) -> void:
	_state.advance(index)
	_mash_ratio = 0.0
	_combo = 0 if grade == CastChallenge.Grade.MISS else _combo + 1
	_show_feedback(GRADE_TEXT[grade], GRADE_COLOR[grade])


func _on_finished(result: ChallengeResult) -> void:
	_state.clear()
	if result.level == 0:
		_show_feedback("TỊT PHÉP", GRADE_COLOR[CastChallenge.Grade.MISS])
	elif result.miss == 0:
		_show_feedback("HOÀN HẢO", GRADE_COLOR[CastChallenge.Grade.PERFECT])
	else:
		_show_feedback("CẤP %d" % result.level, Color.WHITE)


func _on_aborted() -> void:
	_state.clear()
	_show_feedback("", Color.WHITE)
	_canvas.visible = false


func _show_feedback(text: String, color: Color) -> void:
	_feedback = text
	_feedback_color = color
	_feedback_left = FEEDBACK_TIME


func _process(delta: float) -> void:
	if not _canvas.visible:
		return
	_feedback_left = maxf(_feedback_left - delta, 0.0)
	_stray_left = maxf(_stray_left - delta, 0.0)
	if _state.pattern == null and _feedback_left <= 0.0:
		_canvas.visible = false
	_canvas.queue_redraw()


# ------------------------------------------------------------ vẽ
func _draw_hud() -> void:
	var size := _canvas.size
	var width := minf(BAR_MAX_WIDTH, size.x * BAR_WIDTH_RATIO)
	var bar := Rect2((size.x - width) * 0.5, size.y * CENTER_Y_RATIO - BAR_HEIGHT * 0.5, width, BAR_HEIGHT)
	if _state.pattern:
		_draw_bar(bar)
	if _feedback_left > 0.0 and not _feedback.is_empty():
		_draw_text(_feedback, Vector2(size.x * 0.5, bar.position.y - 18.0), 34, _feedback_color)
	if _combo > 1:
		_draw_text("x%d" % _combo, Vector2(bar.end.x + 36.0, bar.get_center().y + 10.0), 28, Color.WHITE)


func _draw_bar(bar: Rect2) -> void:
	var hit := Vector2(bar.position.x + HIT_OFFSET, bar.get_center().y)
	var hit_color := GRADE_COLOR[CastChallenge.Grade.MISS] if _stray_left > 0.0 else Color.WHITE
	_canvas.draw_rect(bar, DARK)
	_canvas.draw_arc(hit, NOTE_RADIUS + 5.0, 0.0, TAU, 40, hit_color, 3.0, true)
	var elapsed := challenge.elapsed()
	var indices := _state.visible_indices(elapsed)
	indices.reverse()  # nốt gần nhất vẽ trên cùng
	for index in indices:
		_draw_note(_state.pattern.notes[index], hit, elapsed, bar.end.x - NOTE_RADIUS)


func _draw_note(note: ChallengeNote, hit: Vector2, elapsed: float, limit_x: float) -> void:
	var x := minf(hit.x + (note.time - elapsed) * PIXELS_PER_SEC, limit_x)
	var head := Vector2(maxf(x, hit.x) if note.duration > 0.0 else x, hit.y)
	var text := KeyPool.label_for(note.key)
	if note.duration > 0.0:
		var tail_x := clampf(hit.x + (note.end_time() - elapsed) * PIXELS_PER_SEC, head.x, limit_x)
		_canvas.draw_line(head, Vector2(tail_x, hit.y), Color(color_main, 0.55), NOTE_RADIUS)
	_canvas.draw_circle(head, NOTE_RADIUS, color_main)
	_canvas.draw_circle(head, NOTE_RADIUS - 4.0, DARK)
	if note.type == ChallengeNote.Type.MASH:
		text = "%s %s" % [text, KeyPool.label_for(note.alt_key)]
		var done := roundi(_mash_ratio * note.press_count) if note == _state.pattern.notes[_state.next_index] else 0
		_draw_text("%d/%d" % [done, note.press_count], head + Vector2(0.0, NOTE_RADIUS + 20.0), 18, Color.WHITE)
	_draw_text(text, head + Vector2(0.0, 8.0), 22, Color.WHITE)


## Chữ canh giữa theo `at`, có viền tối.
func _draw_text(text: String, at: Vector2, font_size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var origin := at - Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * 0.5, 0.0)
	_canvas.draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, DARK)
	_canvas.draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
