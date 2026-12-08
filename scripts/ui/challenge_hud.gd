class_name ChallengeHud
extends CanvasLayer
## Kiểu hiển thị RUNE: mỗi lần một chữ lớn ở chỗ ngẫu nhiên quanh nhân vật, mờ dần theo thời gian sống.
## Chỉ nghe signal của CastChallenge, không chấm điểm.

const FONT_SIZE := 108
const OUTLINE_SIZE := 18
const DARK := Color(0.02, 0.03, 0.05)
const WRONG := Color(1.0, 0.25, 0.2)
## Mũ < 1: chữ giữ rõ lâu, mờ nhanh ở cuối.
const FADE_POWER := 0.6
const SHAKE_TIME := 0.18
const SHAKE_PIXELS := 14.0
const FEEDBACK_TIME := 0.6
const FEEDBACK_Y_RATIO := 0.66
const DOT_RADIUS := 8.0
const DOT_GAP := 26.0
const CHEST_HEIGHT := 1.3

@export var challenge: CastChallenge
## Tùy chọn: lấy màu theo phép đang thi triển.
@export var caster: SpellCaster
## Nhân vật làm tâm vành chữ; không gán thì lấy giữa màn hình.
@export var character: Node3D
@export var color_main: Color = Color(0.25, 1.0, 0.7)
## Tắt = ẩn gợi ý (bấm theo trí nhớ), chỉ còn chấm tiến độ.
@export var show_glyph: bool = true
## 0 = ngẫu nhiên; khác 0 = vị trí lặp lại được.
@export var placement_seed: int = 0

var _canvas: Control
var _placer: RunePlacer
var _position := Vector2.INF
var _text: String = ""
var _total: int = 0
var _typed: int = 0
var _active: bool = false
var _shake_left: float = 0.0
var _feedback: String = ""
var _feedback_left: float = 0.0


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
	challenge.glyph_shown.connect(_on_glyph_shown)
	challenge.glyph_hit.connect(func(i: int, _ratio: float) -> void: _typed = i + 1)
	challenge.mistake.connect(func(_key: int, _count: int) -> void: _shake_left = SHAKE_TIME)
	challenge.finished.connect(_on_finished)
	challenge.aborted.connect(_on_aborted)


func is_showing() -> bool:
	return _canvas.visible


func glyph_visible() -> bool:
	return _active and show_glyph


func dots_visible() -> bool:
	return _active and not show_glyph


func glyph_text() -> String:
	return _text


func glyph_position() -> Vector2:
	return _position


func glyph_alpha() -> float:
	return pow(challenge.life_left(), FADE_POWER) if challenge else 0.0


func is_shaking() -> bool:
	return _shake_left > 0.0


func feedback_text() -> String:
	return _feedback


# ------------------------------------------------------------ signal
func _on_started(keys: PackedInt32Array) -> void:
	_placer = RunePlacer.new(placement_seed)
	_position = Vector2.INF
	_total = keys.size()
	_typed = 0
	_active = true
	_shake_left = 0.0
	_feedback = ""
	_feedback_left = 0.0
	if caster and caster.active_skill:
		color_main = caster.active_skill.color_main
	_canvas.visible = true


func _on_glyph_shown(_index: int, key: int) -> void:
	var screen := get_viewport().get_visible_rect().size
	_position = _placer.next_position(screen, _anchor(screen), _position, RunePlacer.hud_rects(screen))
	_text = KeyPool.label_for(key)
	_shake_left = 0.0
	_canvas.queue_redraw()


func _on_finished(result: ChallengeResult) -> void:
	_active = false
	_feedback = "HỎNG" if result.level == 0 else "CẤP %d" % result.level
	_feedback_left = FEEDBACK_TIME


func _on_aborted() -> void:
	_active = false
	_feedback = ""
	_feedback_left = 0.0
	_canvas.visible = false


func _anchor(screen: Vector2) -> Vector2:
	var camera := get_viewport().get_camera_3d()
	if character == null or camera == null:
		return screen * 0.5
	return camera.unproject_position(character.global_position + Vector3.UP * CHEST_HEIGHT)


# ------------------------------------------------------------ vẽ
func _process(delta: float) -> void:
	if not _canvas.visible:
		return
	_shake_left = maxf(_shake_left - delta, 0.0)
	_feedback_left = maxf(_feedback_left - delta, 0.0)
	if not _active and _feedback_left <= 0.0:
		_canvas.visible = false
	_canvas.queue_redraw()


func _draw_hud() -> void:
	var screen := _canvas.size
	var wrong := _shake_left > 0.0
	var shake := Vector2(sin(_shake_left * 120.0) * SHAKE_PIXELS, 0.0) if wrong else Vector2.ZERO
	if glyph_visible():
		_draw_text(_text, _position + shake, FONT_SIZE, WRONG if wrong else color_main, glyph_alpha())
	elif dots_visible():
		_draw_dots(Vector2(screen.x * 0.5, screen.y * FEEDBACK_Y_RATIO) + shake, wrong)
	if not _active and _feedback_left > 0.0:
		var color := WRONG if _feedback == "HỎNG" else Color.WHITE
		_draw_text(_feedback, Vector2(screen.x * 0.5, screen.y * FEEDBACK_Y_RATIO), 40, color, 1.0)


func _draw_dots(center: Vector2, wrong: bool) -> void:
	for i in _total:
		var at := center + Vector2((i - (_total - 1) * 0.5) * DOT_GAP, 0.0)
		var color := color_main if i < _typed else (WRONG if wrong else Color(0.55, 0.6, 0.65))
		_canvas.draw_circle(at, DOT_RADIUS + 3.0, DARK)
		_canvas.draw_circle(at, DOT_RADIUS, color)


## Chữ canh giữa tại `at`, viền tối, vẽ thường (không cộng sáng).
func _draw_text(text: String, at: Vector2, font_size: int, color: Color, alpha: float) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var rise := (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	var origin := at + Vector2(-width * 0.5, rise)
	_canvas.draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		OUTLINE_SIZE, Color(DARK, alpha))
	_canvas.draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(color, alpha))
