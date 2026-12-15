class_name InventoryUI
extends Control
## Giao diện túi đồ: bấm T mở bảng giữa màn hình gồm ô trang bị quanh hình nhân (trái) và lưới ba lô (phải).
## Mặc đồ vào ô trang bị là đang cầm/dùng món đó. Kéo thả giữa các ô (ô đích có đồ thì đổi chỗ);
## Shift+click chuyển nhanh ba lô <-> ô trang bị; chuột phải ô trang bị để tháo về ba lô.
## Tab "Phép" (SpellbookUI) liệt kê phép đã học và kéo vào 5 ô phím 1-5.
## Giao diện chỉ gọi Inventory/SkillBar, không tự đổi dữ liệu.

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
@export var spell_book: SpellBook
@export var skill_bar: SkillBar

var _dim: ColorRect
var _panel_root: CenterContainer
var _tabs: TabContainer
var _bag_slots: Array[ItemSlot] = []
var _equip_slots: Dictionary = {}  # tên socket -> ItemSlot


func _ready() -> void:
	z_index = 10
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	if inventory:
		inventory.bag_changed.connect(_refresh)
		inventory.equipment_changed.connect(_on_equipment_changed)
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
	_tabs = TabContainer.new()
	box.add_child(_tabs)
	var columns := HBoxContainer.new()
	columns.name = "Trang bị"
	columns.add_theme_constant_override("separation", 24)
	_tabs.add_child(columns)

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

	if spell_book and skill_bar:
		var spells := SpellbookUI.new()
		spells.name = "Phép"
		spells.book = spell_book
		spells.bar = skill_bar
		_tabs.add_child(spells)

	box.add_child(_make_label("Kéo thả để di chuyển  ·  Shift+click: mặc / cất nhanh  ·  Chuột phải ô trang bị: tháo  ·  T hoặc Esc: đóng"))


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


func is_open() -> bool:
	return _dim != null and _dim.visible


func _set_open(open: bool) -> void:
	_dim.visible = open
	_panel_root.visible = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	opened.emit(open)


func _refresh() -> void:
	if inventory == null:
		return
	for i in _bag_slots.size():
		var item: ItemData = inventory.bag[i]
		_bag_slots[i].show_item(item)
	for socket: StringName in _equip_slots:
		_equip_slots[socket].show_item(inventory.equipment.get(socket), "", EQUIP_LABELS[socket])


func _on_equipment_changed(_socket: StringName, _item: ItemData) -> void:
	_refresh()


func _on_item_dropped(from_kind: StringName, from_index: Variant, to_kind: StringName, to_index: Variant) -> void:
	if inventory:
		inventory.move(from_kind, from_index, to_kind, to_index)


func _on_quick_moved(kind: StringName, index: Variant) -> void:
	if inventory:
		inventory.quick_transfer(kind, index)


## Chuột phải: ô trang bị thì tháo về ba lô.
func _on_slot_cleared(kind: StringName, index: Variant) -> void:
	if inventory == null:
		return
	if kind == &"equip":
		inventory.quick_transfer(kind, index)


## Bắt đầu kéo: ô nào nhận được món thì sáng xanh, ô không nhận được thì tối đi (hết kéo ô tự trả lại).
func _on_drag_started(from_kind: StringName, from_index: Variant) -> void:
	if inventory == null:
		return
	var all_slots: Array = _bag_slots + _equip_slots.values()
	for slot: ItemSlot in all_slots:
		if slot.kind == from_kind and slot.index == from_index:
			continue
		slot.mark_drop_target(inventory.can_move(from_kind, from_index, slot.kind, slot.index))
