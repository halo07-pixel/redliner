class_name FlightBar
extends Control
## Thanh thời gian bay và 4 vạch nhiệt của cú lướt. Chỉ nghe signal của FlightController.

const BAR_COLOR := Color(0.55, 0.85, 1.0)
const BACK_COLOR := Color(0, 0, 0, 0.55)
const HEAT_COLOR := Color(1.0, 0.6, 0.2)
const PIP_SIZE := Vector2(32, 8)

@export var flight: FlightController

var _label: Label
var _bar: ProgressBar
var _pips: Array[ColorRect] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build()
	if flight:
		flight.started.connect(_on_started)
		flight.time_changed.connect(_on_time_changed)
		flight.heat_changed.connect(_on_heat_changed)
		flight.ended.connect(func(_reason: int) -> void: visible = false)


func _build() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_label)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 10)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_theme_stylebox_override("fill", _flat(BAR_COLOR))
	_bar.add_theme_stylebox_override("background", _flat(BACK_COLOR))
	box.add_child(_bar)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	for i in int(FlightController.MAX_HEAT):
		var pip := ColorRect.new()
		pip.custom_minimum_size = PIP_SIZE
		pip.color = BACK_COLOR
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(pip)
		_pips.append(pip)


func _flat(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	return style


func _on_started(duration: float) -> void:
	visible = true
	_bar.visible = duration > 0.0
	_label.text = "Phong Thăng"
	_on_heat_changed(0.0)


func _on_time_changed(left: float, total: float) -> void:
	if total <= 0.0:
		_bar.visible = false
		_label.text = "Phong Thăng"
		return
	_bar.visible = true
	_bar.max_value = total
	_bar.value = left
	var title := "GÕ ĐỂ GIA HẠN" if flight.is_sustaining() else "Phong Thăng"
	_label.text = "%s  %.1f s" % [title, left]


## Vạch đang nguội mờ dần theo phần còn lại.
func _on_heat_changed(stacks: float) -> void:
	for i in _pips.size():
		_pips[i].color = BACK_COLOR.lerp(HEAT_COLOR, clampf(stacks - i, 0.0, 1.0))
