class_name ItemSlot
extends Button
## Một ô đồ có thể kéo thả. Chỉ phát signal, không biết gì về Inventory.
## kind: &"bag" / &"hotbar" (index là số) hoặc &"equip" (index là tên socket).

signal item_dropped(from_kind: StringName, from_index: Variant, to_kind: StringName, to_index: Variant)
signal cleared(kind: StringName, index: Variant)
signal quick_moved(kind: StringName, index: Variant)

const COLOR_HELD := Color(1.0, 0.88, 0.35)
const COLOR_REJECT := Color(1.0, 0.35, 0.35)

var kind: StringName = &"bag"
var index: Variant = 0
var has_item: bool = false
## Hỏi bên ngoài xem thả được không: func(from_kind, from_index, to_kind, to_index) -> bool.
## Không gán thì ô nhận mọi thứ.
var drop_validator: Callable

var _held: bool = false
var _rejecting: bool = false


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(76, 76)
	clip_text = true
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _ready() -> void:
	mouse_exited.connect(_set_rejecting.bind(false))


func set_held(value: bool) -> void:
	_held = value
	_update_tint()


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_set_rejecting(false)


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


func _set_rejecting(value: bool) -> void:
	_rejecting = value
	_update_tint()


func _update_tint() -> void:
	if _rejecting:
		self_modulate = COLOR_REJECT
	elif _held:
		self_modulate = COLOR_HELD
	else:
		self_modulate = Color.WHITE
