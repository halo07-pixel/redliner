class_name SpellbookUI
extends VBoxContainer
## Tab "Phép" trong túi đồ: danh sách phép đã học (tên, mô tả, mana, tầng) và hàng 5 ô phím 1-5.
## Kéo phép từ danh sách vào ô; kéo ô sang ô để đổi chỗ; chuột phải ô để bỏ gán.
## Giao diện chỉ gọi SkillBar.assign/unassign, không tự đổi dữ liệu.

const SLOT_SIZE := Vector2(112, 64)
const DRAG_KEY := "spell_id"

@export var book: SpellBook
@export var bar: SkillBar

var _list: VBoxContainer
var _slots: Array[BarSlot] = []


## Một dòng trong danh sách phép đã học; kéo đi để gán vào ô.
class SkillRow extends Button:
	var skill: SpellSkill

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if skill == null:
			return null
		var preview := Label.new()
		preview.text = skill.display_name
		set_drag_preview(preview)
		return {SpellbookUI.DRAG_KEY: skill.id}


## Một ô trong hàng 5 ô: nhận thả phép, kéo đi được, chuột phải bỏ gán.
class BarSlot extends Button:
	signal dropped(slot: int, id: StringName)
	signal cleared(slot: int)

	var slot: int = 0
	var spell_id: StringName = &""

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if spell_id == &"":
			return null
		var preview := Label.new()
		preview.text = text
		set_drag_preview(preview)
		return {SpellbookUI.DRAG_KEY: spell_id}

	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.has(SpellbookUI.DRAG_KEY)

	func _drop_data(_at_position: Vector2, data: Variant) -> void:
		dropped.emit(slot, data[SpellbookUI.DRAG_KEY])

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			cleared.emit(slot)
			accept_event()


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	_build()
	if book:
		book.learned.connect(_on_learned)
	if bar:
		bar.changed.connect(_refresh)
	_refresh()


func _build() -> void:
	add_child(_make_label("Phép đã học (kéo vào ô bên dưới)"))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(660, 270)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	add_child(_make_label("Thanh phép: phím 1-5 chọn ô, chuột trái để niệm  ·  Chuột phải ô: bỏ gán"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	for i in SkillBar.SLOT_COUNT:
		var slot := BarSlot.new()
		slot.slot = i
		slot.custom_minimum_size = SLOT_SIZE
		slot.dropped.connect(_on_slot_dropped)
		slot.cleared.connect(_on_slot_cleared)
		row.add_child(slot)
		_slots.append(slot)


func _refresh() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	if book:
		for skill in book.known_skills():
			_list.add_child(_make_row(skill))
	for i in _slots.size():
		var skill: SpellSkill = bar.skill_at(i) if bar else null
		_slots[i].spell_id = skill.id if skill else &""
		_slots[i].text = "%d\n%s" % [i + 1, skill.display_name if skill else "—"]


func _make_row(skill: SpellSkill) -> SkillRow:
	var row := SkillRow.new()
	row.skill = skill
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.custom_minimum_size = Vector2(630, 0)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.text = "%s   ·   Mana %d   ·   Tầng %d\n%s" % [skill.display_name, roundi(skill.mana_cost), skill.tier, skill.description]
	row.mouse_default_cursor_shape = Control.CURSOR_DRAG
	return row


func _make_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.modulate = Color(1, 1, 1, 0.8)
	return label


func _on_learned(_skill: SpellSkill) -> void:
	_refresh()


func _on_slot_dropped(slot: int, id: StringName) -> void:
	if bar:
		bar.assign(slot, id)


func _on_slot_cleared(slot: int) -> void:
	if bar:
		bar.unassign(slot)
