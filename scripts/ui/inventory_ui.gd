class_name InventoryUI
extends Control
## Giao diện túi đồ: thanh ô cầm nhanh luôn hiện ở đáy màn hình; bấm T để mở ba lô.
## Kéo món từ ba lô xuống ô cầm nhanh để gán phím; chuột phải vào ô cầm nhanh để bỏ gán.

@export var inventory: Inventory

var _dim: ColorRect
var _panel_root: CenterContainer
var _bag_slots: Array[ItemSlot] = []
var _hotbar_slots: Array[ItemSlot] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	if inventory:
		inventory.bag_changed.connect(_refresh)
		inventory.hotbar_changed.connect(_refresh)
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
	title.text = "Ba lô"
	box.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	for i in (inventory.bag_size if inventory else 6):
		var slot := _make_slot(&"bag", i)
		grid.add_child(slot)
		_bag_slots.append(slot)
	var hint := Label.new()
	hint.text = "Kéo món xuống ô cầm nhanh để gán phím. Chuột phải vào ô cầm nhanh để bỏ gán. T hoặc Esc để đóng."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(260, 0)
	box.add_child(hint)


func _make_slot(kind: StringName, index: int) -> ItemSlot:
	var slot := ItemSlot.new()
	slot.kind = kind
	slot.index = index
	slot.item_dropped.connect(_on_item_dropped)
	slot.cleared.connect(_on_slot_cleared)
	return slot


func _set_open(open: bool) -> void:
	_dim.visible = open
	_panel_root.visible = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


func _refresh() -> void:
	if inventory == null:
		return
	for i in _bag_slots.size():
		var item: ItemData = inventory.bag[i]
		_bag_slots[i].has_item = item != null
		_bag_slots[i].text = item.display_name if item else "—"
	for i in _hotbar_slots.size():
		var item: ItemData = inventory.hotbar[i]
		_hotbar_slots[i].has_item = item != null
		_hotbar_slots[i].text = "%d\n%s" % [i + 1, item.display_name if item else "—"]
	_on_held_changed(inventory.held_slot)


func _on_held_changed(slot: int) -> void:
	for i in _hotbar_slots.size():
		_hotbar_slots[i].self_modulate = Color(1.0, 0.88, 0.35) if i == slot else Color.WHITE


func _on_hotbar_pressed(slot: int) -> void:
	if inventory:
		inventory.use_hotbar(slot)


func _on_item_dropped(from_kind: StringName, from_index: int, to_kind: StringName, to_index: int) -> void:
	if inventory:
		inventory.move(from_kind, from_index, to_kind, to_index)


func _on_slot_cleared(kind: StringName, index: int) -> void:
	if inventory and kind == &"hotbar":
		inventory.clear_hotbar(index)
