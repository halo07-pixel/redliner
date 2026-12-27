class_name PauseMenu
extends Control
## Menu tối giản (Tab): bảng phím và độ nhạy chuột. Mở menu thì game tạm dừng.

signal sensitivity_changed(value: float)
signal shake_scale_changed(value: float)
## Bật/tắt chế độ gõ RUNE cho phép 1-5 (nối tới SpellCaster.set_rune_enabled).
signal rune_enabled_changed(enabled: bool)
## Bật/tắt chế độ RUNE toàn Z (nối tới SpellCaster.set_all_z).
signal all_z_changed(enabled: bool)
## Bật/tắt chế độ giảm nháy Impact Frame (nối tới ImpactFrameOverlay.set_reduced_flashes).
signal reduce_flashes_changed(enabled: bool)

const KEYS := [
	["W A S D", "Di chuyển"],
	["Shift", "Chạy nhanh"],
	["Space (x2)", "Nhảy / Bay Phong Thăng"],
	["Ctrl (giữ / x2)", "Ngồi / Đáp & Tắt bay"],
	["Q", "Lăn né / Lướt khi bay"],
	["Chuột trái (nhấn / giữ / bay)", "Combo 3 đòn / Đập nặng / Đâm đáp"],
	["Chuột phải (giữ)", "Ngắm (zoom + hút tâm)"],
	["Chuột giữa", "Khóa mục tiêu"],
	["1 - 5", "Chọn / bỏ chọn phép"],
	["E", "Từ Lực (Nhấc & Ném đá / Đẩy đạn)"],
	["R / Cuộn chuột", "Xoay góc Trảm / Đổi kiểu Bắn"],
	["F / F -> Chuột trái", "Kết Giới / Phản kích tức thì"],
	["T", "Túi đồ & Sách phép"],
	["F1", "Bảng Sandbox"],
	["Tab", "Menu"],
]

@export var sensitivity: float = 0.003
## Giá trị khởi đầu của công tắc RUNE; phải khớp SpellCaster.rune_enabled.
@export var rune_enabled: bool = false
## Giá trị khởi đầu của công tắc toàn Z; phải khớp SpellCaster.all_z.
@export var all_z: bool = true
@export var reduce_flashes: bool = false
@export var sfx_volume: float = 1.0
@export var music_volume: float = 0.85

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

	var shake_label := Label.new()
	shake_label.text = "Độ rung camera"
	box.add_child(shake_label)
	var shake_slider := HSlider.new()
	shake_slider.max_value = 1.0
	shake_slider.step = 0.05
	shake_slider.value = 1.0
	shake_slider.focus_mode = Control.FOCUS_NONE
	shake_slider.value_changed.connect(shake_scale_changed.emit)
	box.add_child(shake_slider)

	_set_bus_volume(&"SFX", sfx_volume)
	_set_bus_volume(&"Music", music_volume)
	_add_volume_slider(box, "Âm lượng SFX", &"SFX", sfx_volume, _on_sfx_volume_changed)
	_add_volume_slider(box, "Âm lượng Nhạc", &"Music", music_volume, _on_music_volume_changed)

	var rune_box := CheckButton.new()
	rune_box.text = "Mini game RUNE (phép 1-5)"
	rune_box.button_pressed = rune_enabled
	rune_box.focus_mode = Control.FOCUS_NONE
	rune_box.toggled.connect(_on_rune_toggled)
	box.add_child(rune_box)

	var all_z_box := CheckButton.new()
	all_z_box.text = "RUNE toàn Z (mọi phép chỉ gõ phím Z)"
	all_z_box.button_pressed = all_z
	all_z_box.focus_mode = Control.FOCUS_NONE
	all_z_box.toggled.connect(_on_all_z_toggled)
	box.add_child(all_z_box)

	var flash_box := CheckButton.new()
	flash_box.text = "Giảm nháy màn hình"
	flash_box.button_pressed = reduce_flashes
	flash_box.focus_mode = Control.FOCUS_NONE
	flash_box.toggled.connect(_on_reduce_flashes_toggled)
	box.add_child(flash_box)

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


func _on_rune_toggled(enabled: bool) -> void:
	rune_enabled = enabled
	rune_enabled_changed.emit(enabled)


func _on_all_z_toggled(enabled: bool) -> void:
	all_z = enabled
	all_z_changed.emit(enabled)


func _on_reduce_flashes_toggled(enabled: bool) -> void:
	reduce_flashes = enabled
	reduce_flashes_changed.emit(enabled)


func _add_volume_slider(box: VBoxContainer, title_text: String, bus_name: StringName,
		initial: float, callback: Callable) -> void:
	var label := Label.new()
	label.text = title_text
	box.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	var idx := AudioServer.get_bus_index(bus_name)
	slider.value = sqrt(AudioServer.get_bus_volume_linear(idx)) if idx >= 0 and not AudioServer.is_bus_mute(idx) else initial
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(callback)
	box.add_child(slider)


func _on_sfx_volume_changed(value: float) -> void:
	sfx_volume = value
	_set_bus_volume(&"SFX", value)


func _on_music_volume_changed(value: float) -> void:
	music_volume = value
	_set_bus_volume(&"Music", value)


static func _set_bus_volume(bus_name: StringName, slider01: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var gain := clampf(slider01, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, gain <= 0.0)
	if gain > 0.0:
		AudioServer.set_bus_volume_linear(idx, gain * gain)
