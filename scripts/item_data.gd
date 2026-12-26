class_name ItemData
extends Resource
## Mô tả một món đồ: tên, scene để gắn lên nhân vật và socket gắn (xem AttachmentPoints).

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
## Sát thương mỗi đòn khi cầm món này đánh (chuột trái). 0 = không đánh được.
@export var damage: float = 0.0
## Chỗ để gắn icon sau này; chưa có thì ô đồ hiện chữ.
@export var icon: Texture2D
@export var scene: PackedScene
## Gậy/vũ khí phép: mặc ở tay thì niệm phép được (xem Loadout.can_cast).
@export var enables_casting: bool = false
## Đại kiếm hai tay: mặc ở tay phải thì đổi bộ dáng đứng/chạy, lăn thành lướt (xem Animator, Player).
@export var two_handed_heavy: bool = false
## Chỉ số cộng/nhân khi MẶC món này ở bất kỳ ô trang bị nào (xem Loadout.stat).
@export var modifiers: Array[StatModifier] = []
## Màu nhận diện, hiện thành vạch ở đáy ô đồ (khi chưa có icon).
@export var color: Color = Color(0.6, 0.65, 0.75)
## Socket mặc định khi cầm bằng phím nhanh: head, back, hand_right, hand_left, hip_right, hip_left.
@export var socket: StringName = &"hand_right"
## Các ô trang bị được phép mặc món này. Để trống thì chỉ hợp với `socket`.
@export var equip_slots: Array[StringName] = []


func can_equip(slot: StringName) -> bool:
	if equip_slots.is_empty():
		return slot == socket
	return equip_slots.has(slot)


func first_equip_slots() -> Array[StringName]:
	if equip_slots.is_empty():
		return [socket]
	return equip_slots
