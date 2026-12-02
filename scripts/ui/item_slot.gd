class_name ItemSlot
extends Button
## Một ô đồ có thể kéo thả. Chỉ phát signal, không biết gì về Inventory.

signal item_dropped(from_kind: StringName, from_index: int, to_kind: StringName, to_index: int)
signal cleared(kind: StringName, index: int)

var kind: StringName = &"bag"
var index: int = 0
var has_item: bool = false


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(76, 76)
	clip_text = true
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _get_drag_data(_at_position: Vector2) -> Variant:
	if not has_item:
		return null
	var preview := Label.new()
	preview.text = text.replace("\n", " ")
	set_drag_preview(preview)
	return {"kind": kind, "index": index}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("kind") and data.has("index")


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	item_dropped.emit(data["kind"], data["index"], kind, index)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		cleared.emit(kind, index)
