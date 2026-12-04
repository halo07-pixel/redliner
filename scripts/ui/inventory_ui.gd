class_name InventoryUI
extends Control
## Giao diện túi đồ. Thanh ô cầm nhanh hiện ở đáy màn hình khi chơi; bấm T mở bảng giữa màn hình
## gồm: ô trang bị quanh hình nhân (trái), lưới ba lô và hàng ô cầm nhanh 1/2/3 (phải).
## Kéo thả giữa mọi loại ô (ô đích có đồ thì đổi chỗ); Shift+click chuyển nhanh ba lô <-> ô trang bị;
## chuột phải vào ô cầm nhanh để bỏ gán. Giao diện chỉ gọi Inventory, không tự đổi dữ liệu.

const SLOT := 76.0
const GAP := 8.0
## Ô trang bị đặt theo (cột, hàng), nhìn từ phía trước nhân vật: bên phải của nhân vật nằm bên trái màn hình.
const EQUIP_CELLS: Dictionary = {
	&"head": Vector2i(1, 0),
	&"hand_right": Vector2i(0, 1), &"back": Vector2i(1, 1), &"hand_left": Vector2i(2, 1),
	&"hip_right": Vector2i(0, 2), &"hip_left": Vector2i(2, 2),
}
const EQUIP_LABELS: Dictionary = {
	&"head": "Đầu", &"back": "Lưng", &"hand_right": "Tay phải",
	&"hand_left": "Tay trái", &"hip_right": "Hông phải", &"hip_left": "Hông trái",
}

## Báo bảng đang mở/đóng để nhân vật ngừng nhận phím điều khiển và menu Tab không mở chồng lên.
signal opened(is_open: bool)

@export var inventory: Inventory

var _dim: ColorRect
var _panel_root: CenterContainer
var _bar: HBoxContainer  # thanh cầm nhanh ở đáy màn hình (chỉ hiện khi bảng đóng)
var _bag_slots: Array[ItemSlot] = []
var _hotbar_slots: Array[ItemSlot] = []  # cả thanh đáy lẫn hàng trong bảng, cùng dữ liệu
var _hotbar_by_index: Array = []  # chỉ số ô -> mảng ItemSlot (thanh đáy + trong bảng)
var _equip_slots: Dictionary = {}  # tên socket -> ItemSlot


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	if inventory:
		inventory.bag_changed.connect(_refresh)
		inventory.hotbar_changed.connect(_refresh)
		inventory.equipment_changed.connect(_on_equipment_changed)
		inventory.held_changed.connect(_on_held_changed)
	_refresh()
	_set_open(false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory"):
		_set_open(not _dim.visible)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and _dim.visible:
		# Đóng như phím T (khóa chuột lại) và chặn Esc để camera không thả chuột ra nữa.
		_set_open(false)
		get_viewport().set_input_as_handled()


func _build() -> void:
	var hotbar_count := inventory.hotbar_size if inventory else 3
	_hotbar_by_index.resize(hotbar_count)
	for i in hotbar_count:
		_hotbar_by_index[i] = []

	# Thanh ô cầm nhanh ở đáy màn hình.
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(spacer)
	_bar = HBoxContainer.new()
	_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_bar)
	var margin := Control.new()
	margin.custom_minimum_size = Vector2(0, 18)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(margin)
	for i in hotbar_count:
		_bar.add_child(_make_hotbar_slot(i))

	# Bảng ở giữa màn hình, có lớp mờ phía sau để bấm ra ngoài không bắt lại chuột.
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.35)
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
	panel.add_child(box)
	var title := Label.new()
	title.text = "Túi đồ"
	box.add_child(title)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	box.add_child(columns)

	# Trái: hình nhân + ô trang bị.
	var equip_box := VBoxContainer.new()
	columns.add_child(equip_box)
	equip_box.add_child(_make_label("Trang bị (mặc lên người)"))
	equip_box.add_child(_build_figure())

	# Phải: ba lô, bên dưới là hàng ô cầm nhanh.
	var bag_box := VBoxContainer.new()
	bag_box.add_theme_constant_override("separation", 6)
	columns.add_child(bag_box)
	bag_box.add_child(_make_label("Ba lô"))
	var grid := GridContainer.new()
	grid.columns = maxi(1, inventory.bag_columns if inventory else 6)
	grid.add_theme_constant_override("h_separation", int(GAP))
	grid.add_theme_constant_override("v_separation", int(GAP))
	bag_box.add_child(grid)
	for i in (inventory.bag_size if inventory else 18):
		var slot := _make_slot(&"bag", i)
		grid.add_child(slot)
		_bag_slots.append(slot)
	bag_box.add_child(_make_label("Cầm nhanh (bấm phím 1 2 3 để cầm)"))
	var hotbar_row := HBoxContainer.new()
	hotbar_row.add_theme_constant_override("separation", int(GAP))
	bag_box.add_child(hotbar_row)
	for i in hotbar_count:
		hotbar_row.add_child(_make_hotbar_slot(i))

	box.add_child(_make_label("Kéo thả để di chuyển  ·  Shift+click: mặc / cất nhanh  ·  Chuột phải ô cầm nhanh: bỏ gán  ·  T hoặc Esc: đóng"))


## Khung 3x3 ô: vài thanh mờ nối các ô lại thành hình người đứng, ô trang bị đặt đè lên.
func _build_figure() -> Control:
	var cell := SLOT + GAP
	var figure := Control.new()
	figure.custom_minimum_size = Vector2(cell * 3 - GAP, cell * 3 - GAP)
	var bone_color := Color(1, 1, 1, 0.1)
	var mid := cell + SLOT * 0.5
	for rect in [
		Rect2(mid - 10, SLOT * 0.5, 20, cell * 2),  # thân
		Rect2(SLOT * 0.5, cell + SLOT * 0.5 - 8, cell * 2, 16),  # hai tay
		Rect2(SLOT * 0.5, cell * 2 + SLOT * 0.5 - 8, cell * 2, 16),  # hông
	]:
		var bone := ColorRect.new()
		bone.color = bone_color
		bone.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bone.position = rect.position
		bone.size = rect.size
		figure.add_child(bone)
	for socket: StringName in EQUIP_CELLS:
		var c: Vector2i = EQUIP_CELLS[socket]
		var slot := _make_slot(&"equip", socket)
		slot.position = Vector2(c.x, c.y) * cell
		slot.size = Vector2(SLOT, SLOT)
		figure.add_child(slot)
		_equip_slots[socket] = slot
	return figure


func _make_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.modulate = Color(1, 1, 1, 0.8)
	return label


func _make_slot(kind: StringName, index: Variant) -> ItemSlot:
	var slot := ItemSlot.new()
	slot.kind = kind
	slot.index = index
	slot.item_dropped.connect(_on_item_dropped)
	slot.cleared.connect(_on_slot_cleared)
	slot.quick_moved.connect(_on_quick_moved)
	slot.drag_started.connect(_on_drag_started)
	if inventory:
		slot.drop_validator = inventory.can_move
	return slot


func _make_hotbar_slot(i: int) -> ItemSlot:
	var slot := _make_slot(&"hotbar", i)
	slot.pressed.connect(_on_hotbar_pressed.bind(i))
	_hotbar_slots.append(slot)
	_hotbar_by_index[i].append(slot)
	return slot


func _set_open(open: bool) -> void:
	_dim.visible = open
	_panel_root.visible = open
	_bar.visible = not open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	opened.emit(open)


func _refresh() -> void:
	if inventory == null:
		return
	for i in _bag_slots.size():
		var item: ItemData = inventory.bag[i]
		var key := inventory.hotbar.find(item) if item else -1  # món đang gán phím nào thì ghi số đó
		_bag_slots[i].show_item(item, str(key + 1) if key >= 0 else "")
	for i in _hotbar_by_index.size():
		for slot: ItemSlot in _hotbar_by_index[i]:
			slot.show_item(inventory.hotbar[i], str(i + 1))
	for socket: StringName in _equip_slots:
		_equip_slots[socket].show_item(inventory.equipment.get(socket), "", EQUIP_LABELS[socket])
	_on_held_changed(inventory.held_slot)


func _on_equipment_changed(_socket: StringName, _item: ItemData) -> void:
	_refresh()


func _on_held_changed(slot: int) -> void:
	for s in _hotbar_slots:
		s.set_held(s.index == slot)


func _on_hotbar_pressed(slot: int) -> void:
	if inventory:
		inventory.use_hotbar(slot)


func _on_item_dropped(from_kind: StringName, from_index: Variant, to_kind: StringName, to_index: Variant) -> void:
	if inventory:
		inventory.move(from_kind, from_index, to_kind, to_index)


func _on_quick_moved(kind: StringName, index: Variant) -> void:
	if inventory:
		inventory.quick_transfer(kind, index)


## Chuột phải: ô cầm nhanh thì bỏ gán, ô trang bị thì tháo về ba lô.
func _on_slot_cleared(kind: StringName, index: Variant) -> void:
	if inventory == null:
		return
	if kind == &"hotbar":
		inventory.clear_hotbar(index)
	elif kind == &"equip":
		inventory.quick_transfer(kind, index)


## Bắt đầu kéo: ô nào nhận được món thì sáng xanh, ô không nhận được thì tối đi (hết kéo ô tự trả lại).
func _on_drag_started(from_kind: StringName, from_index: Variant) -> void:
	if inventory == null:
		return
	var all_slots: Array = _bag_slots + _hotbar_slots + _equip_slots.values()
	for slot: ItemSlot in all_slots:
		if slot.kind == from_kind and slot.index == from_index:
			continue
		slot.mark_drop_target(inventory.can_move(from_kind, from_index, slot.kind, slot.index))
