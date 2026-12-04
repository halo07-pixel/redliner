class_name PauseMenu
extends Control
## Menu tối giản (Tab): bảng phím và độ nhạy chuột. Mở menu thì game tạm dừng.

signal sensitivity_changed(value: float)

const KEYS := [
	["W A S D", "Di chuyển"],
	["Shift", "Chạy nhanh"],
	["Space", "Nhảy"],
	["Ctrl (giữ)", "Ngồi"],
	["Chuột phải (giữ)", "Ngắm"],
	["C", "Nằm xuống / đứng dậy"],
	["R", "Ragdoll"],
	["1 2 3", "Cầm / cất đồ ở ô nhanh"],
	["T", "Túi đồ"],
	["Tab", "Menu"],
]

@export var sensitivity: float = 0.003

var _panel_root: CenterContainer
var _dim: ColorRect
## Bảng túi đồ đang mở thì phím Tab không mở menu chồng lên (InventoryUI báo qua signal).
var _blocked: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # vẫn nhận phím khi game đang dừng
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	_set_open(false)


func set_blocked(value: bool) -> void:
	_blocked = value


func _unhandled_input(event: InputEvent) -> void:
	if _blocked and not _dim.visible:
		return
	if event.is_action_pressed("menu"):
		_set_open(not _dim.visible)
		get_viewport().set_input_as_handled()


func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.5)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	_panel_root = CenterContainer.new()
	_panel_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel_root)
	var panel := PanelContainer.new()
	_panel_root.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.custom_minimum_size = Vector2(320, 0)
	panel.add_child(box)

	var title := Label.new()
	title.text = "Menu"
	box.add_child(title)

	var sens_label := Label.new()
	sens_label.text = "Độ nhạy chuột"
	box.add_child(sens_label)
	var slider := HSlider.new()
	slider.min_value = 0.001
	slider.max_value = 0.01
	slider.step = 0.0005
	slider.value = sensitivity
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(_on_sensitivity_changed)
	box.add_child(slider)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	box.add_child(grid)
	for row: Array in KEYS:
		for cell: String in row:
			var label := Label.new()
			label.text = cell
			grid.add_child(label)

	var resume := Button.new()
	resume.text = "Tiếp tục"
	resume.focus_mode = Control.FOCUS_NONE
	resume.pressed.connect(_set_open.bind(false))
	box.add_child(resume)


func _set_open(open: bool) -> void:
	_dim.visible = open
	_panel_root.visible = open
	get_tree().paused = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


func _on_sensitivity_changed(value: float) -> void:
	sensitivity = value
	sensitivity_changed.emit(value)
