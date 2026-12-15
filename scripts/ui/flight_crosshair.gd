class_name FlightCrosshair
extends Control
## Tâm ngắm (giữa màn hình, hoặc bám mục tiêu khóa/được hút), hiện khi đang giữ chuột phải hoặc đang bay.
## Chuyển xám khi phép không với tới điểm đang ngắm; sáng nổi khi đang hút nhẹ mục tiêu.

const READY_COLOR := Color(0.85, 0.97, 1.0, 0.95)
const ASSIST_COLOR := Color(0.35, 1.0, 0.85, 0.95)
const FAR_COLOR := Color(0.55, 0.55, 0.58, 0.7)
const DARK := Color(0, 0, 0, 0.6)
const RADIUS := 11.0
const DOT_RADIUS := 2.5
## Tầm dài nhất của các tia (cấp 3), dùng khi chưa thi triển.
const DEFAULT_RANGE := 28.0
## Tia bắt đầu cách ngực một đoạn (xem SpellCaster).
const MUZZLE_OFFSET := 0.6

@export var flight: FlightController
@export var aim: FlightAim
@export var caster: SpellCaster
@export var player: Node

var in_range: bool = false
var assisted: bool = false
var mark := Vector2.ZERO
var _flying: bool = false
var _aiming: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_physics_process(false)
	if flight:
		flight.started.connect(func(_duration: float) -> void: _set_flying(true))
		flight.ended.connect(func(_reason: int) -> void: _set_flying(false))
	if player and player.has_signal(&"aim_changed"):
		player.connect(&"aim_changed", _set_aiming)


func _set_flying(value: bool) -> void:
	_flying = value
	_refresh_visibility()


func _set_aiming(value: bool) -> void:
	_aiming = value
	_refresh_visibility()


func _refresh_visibility() -> void:
	var shown := _flying or _aiming
	visible = shown
	set_physics_process(shown)


func _physics_process(_delta: float) -> void:
	if aim == null or caster == null:
		return
	var solution := aim.solve(caster.beam_height, _aiming)
	in_range = not solution["clamped"] and solution["distance"] <= _reach() + MUZZLE_OFFSET
	assisted = solution.get("target") != null
	mark = aim.screen_mark(_aiming)
	queue_redraw()


func _reach() -> float:
	if caster.phase != SpellCaster.Phase.IDLE and caster.active_skill:
		return caster.active_skill.length_for(caster.level)
	return DEFAULT_RANGE


func _draw() -> void:
	var color := (ASSIST_COLOR if assisted else READY_COLOR) if in_range else FAR_COLOR
	draw_arc(mark, RADIUS, 0.0, TAU, 32, DARK, 5.0, true)
	draw_arc(mark, RADIUS, 0.0, TAU, 32, color, 2.0, true)
	draw_circle(mark, DOT_RADIUS, color)
