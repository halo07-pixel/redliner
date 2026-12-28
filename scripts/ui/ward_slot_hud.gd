class_name WardSlotHud
extends Control
## Ô phòng thủ F cạnh thanh phép: phím, tên, thanh thời gian còn lại của kết giới, lớp phủ hồi chiêu (8 s), mờ khi thiếu mana.
## Chỉ đọc dữ liệu từ WardCaster và Mana, không đổi gì.

const CELL_SIZE := Vector2(72, 64)
## Khoảng cách tới thanh phép (rộng 5 ô x 96 + 4 khe x 8 = 512 px, căn giữa màn hình).
const BAR_HALF_WIDTH := 256.0
const BAR_GAP := 12.0
const BOTTOM_MARGIN := 20.0
const DIM_ALPHA := 0.4
const COOLDOWN_COLOR := Color(0, 0, 0, 0.6)
const TIME_COLOR := Color(1.0, 0.78, 0.3, 0.9)
const TIME_BAR_HEIGHT := 6.0
const KEY_LABEL := "F"
const TITLE := "Kết Giới"

@export var ward: WardCaster
@export var mana: Mana
@export var loadout: Loadout

var _cell: Control
var _overlay: ColorRect
var _time_bar: ColorRect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	if mana:
		mana.changed.connect(func(_c: float, _m: float) -> void: _refresh())
	if loadout:
		loadout.changed.connect(_refresh)
	_refresh()


func _process(_delta: float) -> void:
	var state := slot_state()
	var cooldown_height := CELL_SIZE.y * float(state["cooldown"])
	_overlay.size.y = cooldown_height
	_overlay.position.y = CELL_SIZE.y - cooldown_height
	_time_bar.size.x = CELL_SIZE.x * float(state["remaining"])
	_cell.modulate.a = 1.0 if state["usable"] else DIM_ALPHA


## Trạng thái ô: {usable (đủ mana), up (kết giới đang còn), remaining (0..1 thời gian còn), cooldown (0 dùng được .. 1 vừa bắt đầu hồi)}.
func slot_state() -> Dictionary:
	var up := ward != null and ward.barrier != null and ward.barrier.is_up()
	var remaining := 0.0
	if up:
		var model := ward.barrier.model
		remaining = clampf(model.time_left / WardModel.duration_for(model.level), 0.0, 1.0)
	var cooldown := clampf(ward.cooldown_left() / WardCaster.COOLDOWN, 0.0, 1.0) if ward else 0.0
	var usable := mana == null or mana.current >= WardCaster.MANA_COST
	return {"usable": usable, "up": up, "remaining": remaining, "cooldown": cooldown}


func _build() -> void:
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -(BAR_HALF_WIDTH + BAR_GAP + CELL_SIZE.x)
	offset_right = -(BAR_HALF_WIDTH + BAR_GAP)
	offset_top = -(CELL_SIZE.y + BOTTOM_MARGIN)
	offset_bottom = -BOTTOM_MARGIN
	_cell = Control.new()
	_cell.custom_minimum_size = CELL_SIZE
	_cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cell)
	var back := ColorRect.new()
	back.color = Color(0.05, 0.07, 0.1, 0.75)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cell.add_child(back)
	var key := Label.new()
	key.text = KEY_LABEL
	key.position = Vector2(6, 2)
	_cell.add_child(key)
	var title := Label.new()
	title.text = TITLE
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cell.add_child(title)
	_overlay = ColorRect.new()
	_overlay.color = COOLDOWN_COLOR
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.size = Vector2(CELL_SIZE.x, 0.0)
	_overlay.position = Vector2(0.0, CELL_SIZE.y)
	_cell.add_child(_overlay)
	_time_bar = ColorRect.new()
	_time_bar.color = TIME_COLOR
	_time_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_time_bar.size = Vector2(0.0, TIME_BAR_HEIGHT)
	_time_bar.position = Vector2(0.0, CELL_SIZE.y - TIME_BAR_HEIGHT)
	_cell.add_child(_time_bar)


func _refresh() -> void:
	var item: ItemData = loadout.main_weapon() if loadout else null
	visible = not (item != null and item.two_handed_heavy)
	_cell.modulate.a = 1.0 if slot_state()["usable"] else DIM_ALPHA
