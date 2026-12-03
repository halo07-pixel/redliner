class_name InventoryUI
extends Control
## Giao diện túi đồ: thanh ô cầm nhanh luôn hiện ở đáy màn hình; bấm T để mở ba lô.
## Bảng trái: ô trang bị theo socket của nhân vật. Bảng phải: lưới ba lô.
## Kéo thả giữa mọi loại ô (ô đích có đồ thì đổi chỗ); Shift+click chuyển nhanh ba lô <-> ô trang bị;
## chuột phải vào ô cầm nhanh để bỏ gán. Giao diện chỉ gọi Inventory, không tự đổi dữ liệu.

@export var inventory: Inventory

var _dim: ColorRect
var _panel_root: CenterContainer
var _bag_slots: Array[ItemSlot] = []
var _hotbar_slots: Array[ItemSlot] = []
var _equip_slots: Dictionary = {}  # tên socket -> ItemSlot

# Thứ tự bố trí nhìn từ phía trước nhân vật (bên phải của nhân vật nằm bên trái màn hình); "" là ô trống.
const EQUIP_LAYOUT: Array[StringName] = [
	&"", &"head", &"",
	&"hand_right", &"back", &"hand_left",
	&"hip_right", &"", &"hip_left",
]
const EQUIP_LABELS: Dictionary = {
	&"head": "Đầu", &"back": "Lưng", &"hand_right": "Tay phải",
	&"hand_left": "Tay trái", &"hip_right": "Hông phải", &"hip_left": "Hông trái",
}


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
		# Chuột đã được camera thả ra khi bấm Esc; ở đây chỉ đóng bảng.
		_dim.visible = false
		_panel_root.visible = false


func _build() -> void:
	# Thanh ô cầm nhanh ở đáy màn hình.
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(spacer)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(bar)
	var margin := Control.new()
	margin.custom_minimum_size = Vector2(0, 18)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(margin)
	for i in (inventory.hotbar_size if inventory else 3):
		var slot := _make_slot(&"hotbar", i)
		slot.pressed.connect(_on_hotbar_pressed.bind(i))
		bar.add_child(slot)
		_hotbar_slots.append(slot)

	# Bảng ba lô ở giữa màn hình, có lớp mờ phía sau để bấm ra ngoài không bắt lại chuột.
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

	# Trái: trang bị.
	var equip_box := VBoxContainer.new()
	columns.add_child(equip_box)
	var equip_title := Label.new()
	equip_title.text = "Trang bị"
	equip_box.add_child(equip_title)
	var equip_grid := GridContainer.new()
	equip_grid.columns = 3
	equip_grid.add_theme_constant_override("h_separation", 8)
	equip_grid.add_theme_constant_override("v_separation", 8)
	equip_box.add_child(equip_grid)
	for socket in EQUIP_LAYOUT:
		if socket == &"":
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(76, 76)
			equip_grid.add_child(gap)
			continue
		var slot := _make_slot(&"equip", socket)
		equip_grid.add_child(slot)
		_equip_slots[socket] = slot

	# Phải: ba lô (ô cầm nhanh nằm ngay bên dưới, ở thanh đáy màn hình).
	var bag_box := VBoxContainer.new()
	columns.add_child(bag_box)
	var bag_title := Label.new()
	bag_title.text = "Ba lô"
	bag_box.add_child(bag_title)
	var grid := GridContainer.new()
	grid.columns = maxi(1, inventory.bag_columns if inventory else 9)
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	bag_box.add_child(grid)
	for i in (inventory.bag_size if inventory else 27):
		var slot := _make_slot(&"bag", i)
		grid.add_child(slot)
		_bag_slots.append(slot)

	var hint := Label.new()
	hint.text = "Kéo thả để đổi chỗ / mặc đồ. Shift+click: chuyển nhanh. Kéo món xuống ô cầm nhanh để gán phím, chuột phải vào ô đó để bỏ gán. T hoặc Esc để đóng."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(520, 0)
	box.add_child(hint)


func _make_slot(kind: StringName, index: Variant) -> ItemSlot:
	var slot := ItemSlot.new()
	slot.kind = kind
	slot.index = index
	slot.item_dropped.connect(_on_item_dropped)
	slot.cleared.connect(_on_slot_cleared)
	slot.quick_moved.connect(_on_quick_moved)
	if inventory:
		slot.drop_validator = inventory.can_move
	return slot


func _set_open(open: bool) -> void:
	_dim.visible = open
	_panel_root.visible = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


func _refresh() -> void:
	if inventory == null:
		return
	for i in _bag_slots.size():
		_show_item(_bag_slots[i], inventory.bag[i], "")
	for i in _hotbar_slots.size():
		_show_item(_hotbar_slots[i], inventory.hotbar[i], "%d\n" % (i + 1))
	for socket: StringName in _equip_slots:
		_show_item(_equip_slots[socket], inventory.equipment.get(socket), EQUIP_LABELS[socket] + "\n")
	_on_held_changed(inventory.held_slot)


func _show_item(slot: ItemSlot, item: ItemData, prefix: String) -> void:
	slot.has_item = item != null
	slot.icon = item.icon if item else null
	if item:
		slot.text = prefix + item.display_name
		slot.tooltip_text = item.display_name if item.description.is_empty() \
			else "%s\n%s" % [item.display_name, item.description]
	else:
		slot.text = prefix + "—"
		slot.tooltip_text = ""


func _on_equipment_changed(_socket: StringName, _item: ItemData) -> void:
	_refresh()


func _on_held_changed(slot: int) -> void:
	for i in _hotbar_slots.size():
		_hotbar_slots[i].set_held(i == slot)


func _on_hotbar_pressed(slot: int) -> void:
	if inventory:
		inventory.use_hotbar(slot)


func _on_item_dropped(from_kind: StringName, from_index: Variant, to_kind: StringName, to_index: Variant) -> void:
	if inventory:
		inventory.move(from_kind, from_index, to_kind, to_index)


func _on_quick_moved(kind: StringName, index: Variant) -> void:
	if inventory:
		inventory.quick_transfer(kind, index)


func _on_slot_cleared(kind: StringName, index: Variant) -> void:
	if inventory and kind == &"hotbar":
		inventory.clear_hotbar(index)
