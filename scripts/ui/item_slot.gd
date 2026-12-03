class_name ItemSlot
extends Button
## Một ô đồ có thể kéo thả. Chỉ phát signal, không biết gì về Inventory.
## kind: &"bag" / &"hotbar" (index là số) hoặc &"equip" (index là tên socket).
## Hiển thị: tên món ở giữa, vạch màu của món ở đáy, nhãn nhỏ góc trên trái (caption),
## số phím góc trên phải (badge). Khi đang kéo: ô nhận được thì sáng xanh, ô không nhận được thì tối đi.

signal item_dropped(from_kind: StringName, from_index: Variant, to_kind: StringName, to_index: Variant)
signal cleared(kind: StringName, index: Variant)
signal quick_moved(kind: StringName, index: Variant)

const COLOR_HELD := Color(1.0, 0.88, 0.35)
const COLOR_REJECT := Color(1.0, 0.35, 0.35)
const COLOR_VALID := Color(0.65, 1.0, 0.65)
const COLOR_INVALID := Color(0.5, 0.5, 0.5)
const COLOR_EMPTY := Color(1, 1, 1, 0.55)
const CAPTION_EMPTY := Color(1, 1, 1, 0.6)
const CAPTION_WORN := Color(0.6, 0.85, 1.0)

var kind: StringName = &"bag"
var index: Variant = 0
var has_item: bool = false:
	set(value):
		has_item = value
		_update_tint()
## Hỏi bên ngoài xem thả được không: func(from_kind, from_index, to_kind, to_index) -> bool.
## Không gán thì ô nhận mọi thứ.
var drop_validator: Callable

var _held: bool = false
var _rejecting: bool = false
var _drag_state: int = 0  # 1: nhận được, -1: không nhận được, 0: không kéo gì
var _stripe: ColorRect
var _badge: Label
var _caption: Label


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(76, 76)
	clip_text = true
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stripe = ColorRect.new()
	_stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stripe.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_stripe.offset_top = -6
	_stripe.offset_bottom = 0
	_stripe.visible = false
	add_child(_stripe)
	_caption = _make_corner_label(HORIZONTAL_ALIGNMENT_LEFT)
	_badge = _make_corner_label(HORIZONTAL_ALIGNMENT_RIGHT)
	_badge.add_theme_color_override("font_color", COLOR_HELD)


func _ready() -> void:
	mouse_exited.connect(_set_rejecting.bind(false))
	_update_tint()


## item null = ô trống.
func show_item(item: ItemData, badge: String = "", caption: String = "") -> void:
	has_item = item != null
	text = item.display_name if item else ""
	icon = item.icon if item else null
	tooltip_text = ""
	if item:
		tooltip_text = item.display_name if item.description.is_empty() \
			else "%s\n%s" % [item.display_name, item.description]
		_stripe.color = item.color
	_stripe.visible = item != null
	_badge.text = badge
	_caption.text = caption
	_caption.add_theme_color_override("font_color", CAPTION_WORN if item else CAPTION_EMPTY)


func set_held(value: bool) -> void:
	_held = value
	_update_tint()


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		var data: Variant = get_viewport().gui_get_drag_data()
		if data is Dictionary and data.has("kind") and data.has("index") \
				and drop_validator.is_valid() \
				and not (data["kind"] == kind and data["index"] == index):
			_drag_state = 1 if drop_validator.call(data["kind"], data["index"], kind, index) else -1
			_update_tint()
	elif what == NOTIFICATION_DRAG_END:
		_drag_state = 0
		_rejecting = false
		_update_tint()


func _get_drag_data(_at_position: Vector2) -> Variant:
	if not has_item:
		return null
	var preview := Label.new()
	preview.text = text.replace("\n", " ")
	set_drag_preview(preview)
	return {"kind": kind, "index": index}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not (data is Dictionary and data.has("kind") and data.has("index")):
		return false
	var ok := true
	if drop_validator.is_valid():
		ok = drop_validator.call(data["kind"], data["index"], kind, index)
	_set_rejecting(not ok)
	return ok


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	_set_rejecting(false)
	item_dropped.emit(data["kind"], data["index"], kind, index)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		cleared.emit(kind, index)
	elif event.button_index == MOUSE_BUTTON_LEFT and event.shift_pressed:
		quick_moved.emit(kind, index)
		accept_event()  # không để Button phát `pressed` (khỏi cầm món khi chỉ muốn chuyển ô)


func _make_corner_label(align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", 11)
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	label.offset_left = 4
	label.offset_right = -4
	label.offset_top = 2
	add_child(label)
	return label


func _set_rejecting(value: bool) -> void:
	_rejecting = value
	_update_tint()


func _update_tint() -> void:
	if _rejecting:
		self_modulate = COLOR_REJECT
	elif _drag_state == 1:
		self_modulate = COLOR_VALID
	elif _drag_state == -1:
		self_modulate = COLOR_INVALID
	elif _held:
		self_modulate = COLOR_HELD
	elif not has_item:
		self_modulate = COLOR_EMPTY
	else:
		self_modulate = Color.WHITE
