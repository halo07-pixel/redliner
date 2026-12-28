class_name SkillBarHud
extends Control
## Thanh phép 5 ô ở đáy màn hình: số phím, tên phép, mờ khi chưa dùng được
## (ô rỗng, chưa mặc gậy, thiếu mana) và lớp phủ hồi chiêu theo `SpellSkill.cooldown`.
## Chỉ đọc dữ liệu từ SkillBar/SpellCaster/Loadout/Mana, không đổi gì.

const CELL_SIZE := Vector2(96, 64)
const CELL_GAP := 8.0
const DIM_ALPHA := 0.4
const EMPTY_ALPHA := 0.3
const COOLDOWN_COLOR := Color(0, 0, 0, 0.6)
const CELL_BG := Color(0.05, 0.07, 0.1, 0.75)
const SELECTED_BG := Color(0.12, 0.24, 0.36, 0.9)
const SELECTED_BORDER := Color(0.45, 0.88, 1.0, 0.95)
const BOTTOM_MARGIN := 20.0
## Chỗ chừa phía trên cho số phím để không đè lên tên phép.
const KEY_LABEL_HEIGHT := 20.0

@export var bar: SkillBar
@export var caster: SpellCaster
@export var loadout: Loadout
@export var mana: Mana

var selected_slot: int = -1
var _cells: Array[Control] = []
var _backs: Array[ColorRect] = []
var _borders: Array[ReferenceRect] = []
var _names: Array[Label] = []
var _overlays: Array[ColorRect] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	if bar:
		bar.changed.connect(_refresh)
	if loadout:
		loadout.changed.connect(_refresh)
	if mana:
		mana.changed.connect(_on_mana_changed)
	if caster:
		caster.selected_slot_changed.connect(set_selected_slot)
		selected_slot = caster.selected_slot
	_refresh()


func _process(_delta: float) -> void:
	for i in SkillBar.SLOT_COUNT:
		_update_cooldown(i)


func set_selected_slot(slot: int) -> void:
	selected_slot = slot
	_refresh()


## Trạng thái một ô: {skill, usable, cooldown (0 = dùng được .. 1 = vừa bắt đầu hồi), selected}.
func slot_state(slot: int) -> Dictionary:
	var skill: SpellSkill = bar.skill_at(slot) if bar else null
	if skill == null:
		return {"skill": null, "usable": false, "cooldown": 0.0, "selected": false}
	var usable := (loadout == null or loadout.can_cast()) and (mana == null or mana.current >= skill.mana_cost)
	var fraction := 0.0
	if caster and skill.cooldown > 0.0:
		fraction = clampf(caster.cooldown_left(skill.id) / skill.cooldown, 0.0, 1.0)
	return {"skill": skill, "usable": usable, "cooldown": fraction, "selected": slot == selected_slot}


func _build() -> void:
	var count := SkillBar.SLOT_COUNT
	var width := CELL_SIZE.x * count + CELL_GAP * (count - 1)
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -width * 0.5
	offset_right = width * 0.5
	offset_top = -(CELL_SIZE.y + BOTTOM_MARGIN)
	offset_bottom = -BOTTOM_MARGIN
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(CELL_GAP))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	for i in count:
		var cell := _build_cell(i)
		row.add_child(cell)
		_cells.append(cell)


func _build_cell(slot: int) -> Control:
	var cell := Control.new()
	cell.custom_minimum_size = CELL_SIZE
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := ColorRect.new()
	back.color = CELL_BG
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(back)
	_backs.append(back)
	var key := Label.new()
	key.text = str(slot + 1)
	key.position = Vector2(6, 2)
	cell.add_child(key)
	var name_label := Label.new()
	name_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	name_label.offset_top = KEY_LABEL_HEIGHT
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cell.add_child(name_label)
	_names.append(name_label)
	var overlay := ColorRect.new()
	overlay.color = COOLDOWN_COLOR
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.size = Vector2(CELL_SIZE.x, 0.0)
	overlay.position = Vector2(0.0, CELL_SIZE.y)
	cell.add_child(overlay)
	_overlays.append(overlay)
	var border := ReferenceRect.new()
	border.editor_only = false
	border.border_color = SELECTED_BORDER
	border.border_width = 2.5
	border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	border.visible = false
	cell.add_child(border)
	_borders.append(border)
	return cell


func _on_mana_changed(_current: float, _maximum: float) -> void:
	_refresh()


func _refresh() -> void:
	var item: ItemData = loadout.main_weapon() if loadout else null
	var heavy := item != null and item.two_handed_heavy
	visible = not heavy
	if heavy and caster and caster.selected_slot >= 0:
		caster.select_slot(-1)
	for i in _cells.size():
		var state := slot_state(i)
		var skill: SpellSkill = state["skill"]
		var is_selected: bool = state["selected"]
		_names[i].text = skill.display_name if skill else "—"
		_cells[i].modulate.a = EMPTY_ALPHA if skill == null else (1.0 if state["usable"] else DIM_ALPHA)
		_backs[i].color = SELECTED_BG if is_selected else CELL_BG
		_borders[i].visible = is_selected


func _update_cooldown(slot: int) -> void:
	var fraction: float = slot_state(slot)["cooldown"]
	var height := CELL_SIZE.y * fraction
	_overlays[slot].size.y = height
	_overlays[slot].position.y = CELL_SIZE.y - height
