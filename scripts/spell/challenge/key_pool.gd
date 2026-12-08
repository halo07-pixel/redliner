class_name KeyPool
extends RefCounted
## Bộ phím của mini game (theo `physical_keycode`). Phím đã dùng cho điều khiển bị loại.

const DEFAULT_KEYS: Array[int] = [
	KEY_H, KEY_J, KEY_K, KEY_L, KEY_B, KEY_N, KEY_M, KEY_U,
	KEY_I, KEY_O, KEY_P, KEY_G, KEY_Y, KEY_Z, KEY_X, KEY_V,
]
const FORBIDDEN_KEYS: Array[int] = [
	KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_SPACE, KEY_CTRL, KEY_Q, KEY_F, KEY_C,
	KEY_R, KEY_T, KEY_TAB, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_E, KEY_ESCAPE,
]

var _keys: PackedInt32Array = PackedInt32Array()


func _init(wanted: Array[int] = DEFAULT_KEYS) -> void:
	for key in wanted:
		if not key in FORBIDDEN_KEYS and not _keys.has(key):
			_keys.append(key)


## Bản sao, sửa không ảnh hưởng bộ phím.
func keys() -> PackedInt32Array:
	return _keys.duplicate()


func has(key: int) -> bool:
	return _keys.has(key)


func size() -> int:
	return _keys.size()


## Chữ in trên phím theo layout thật của người chơi.
static func label_for(physical_keycode: int) -> String:
	var key := physical_keycode
	if DisplayServer.get_name() != "headless":
		var label := DisplayServer.keyboard_get_label_from_physical(physical_keycode as Key)
		if label != KEY_NONE:
			key = label
	return OS.get_keycode_string(key as Key)
