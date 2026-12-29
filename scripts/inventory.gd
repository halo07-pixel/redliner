class_name Inventory
extends Node
## Túi đồ: các ô trong ba lô và các ô trang bị. Món MẶC trong ô trang bị là món đang cầm/dùng
## (xem Loadout). Chỉ giữ dữ liệu và phát signal; việc gắn đồ lên nhân vật do AttachmentPoints làm,
## giao diện lắng nghe signal.

signal bag_changed
## slot: tên socket (head, back, hand_right...); item null nghĩa là đã tháo.
signal equipment_changed(slot: StringName, item: ItemData)

@export var attachments: AttachmentPoints
@export var bag_size: int = 18
## Số cột của lưới ba lô trong giao diện (18 ô / 6 cột = 3 hàng).
@export var bag_columns: int = 6
## Đồ mặc sẵn lúc đầu, vào ô trang bị theo `socket` của món (vd: ba lô, gậy). Mảng các ItemData.
@export var worn_items: Array = []
## Đồ có sẵn trong ba lô lúc đầu. Mảng các ItemData.
@export var starting_items: Array = []

var bag: Array = []  # ItemData hoặc null
var equipment: Dictionary = {}  # tên socket -> ItemData (đồ đang mặc, không nằm trong ba lô)


func _ready() -> void:
	bag.resize(bag_size)
	for i in mini(starting_items.size(), bag_size):
		bag[i] = starting_items[i]
	for item: ItemData in worn_items:
		_set_equipment(item.socket, item)
	bag_changed.emit()


## Kéo thả. kind là &"bag" (index int) hoặc &"equip" (index là tên socket).
## Ô đích có đồ thì hai bên đổi chỗ; sai loại thì từ chối (trả về false).
func can_move(from_kind: StringName, from_index: Variant, to_kind: StringName, to_index: Variant) -> bool:
	if from_kind == to_kind and from_index == to_index:
		return false
	var src := item_at(from_kind, from_index)
	if src == null:
		return false
	match to_kind:
		&"equip":
			if not src.can_equip(to_index):
				return false
			if from_kind == &"equip":  # đổi chỗ hai ô trang bị: món kia cũng phải hợp ô này
				var other := item_at(&"equip", to_index)
				return other == null or other.can_equip(from_index)
			return true
		&"bag":
			if from_kind == &"equip":
				var other := item_at(&"bag", to_index)
				return other == null or other.can_equip(from_index)
			return true
	return false


func move(from_kind: StringName, from_index: Variant, to_kind: StringName, to_index: Variant) -> bool:
	if not can_move(from_kind, from_index, to_kind, to_index):
		return false
	var src := item_at(from_kind, from_index)
	var dst := item_at(to_kind, to_index)
	_put(from_kind, from_index, dst)
	_put(to_kind, to_index, src)
	bag_changed.emit()
	return true


## Shift+click: ba lô -> ô trang bị hợp lệ (ưu tiên ô trống); ô trang bị -> ô ba lô trống đầu tiên.
func quick_transfer(kind: StringName, index: Variant) -> bool:
	var item := item_at(kind, index)
	if item == null:
		return false
	if kind == &"equip":
		var free := bag.find(null)
		return free >= 0 and move(&"equip", index, &"bag", free)
	var target: StringName = &""
	var right_item: ItemData = equipment.get(&"hand_right")
	var slots: Array[StringName] = item.first_equip_slots()
	if right_item and right_item.two_handed_heavy and slots.has(&"hand_right") and (item.damage > 0.0 or item.enables_casting):
		target = &"hand_right"
	else:
		for slot in slots:
			if target == &"":
				target = slot
			if equipment.get(slot) == null:
				target = slot
				break
	return target != &"" and move(&"bag", index, &"equip", target)


func item_at(kind: StringName, index: Variant) -> ItemData:
	match kind:
		&"bag":
			return bag[index] if index is int and index >= 0 and index < bag.size() else null
		&"equip":
			return equipment.get(index)
	return null


func _put(kind: StringName, index: Variant, item: ItemData) -> void:
	if kind == &"bag":
		bag[index] = item
	elif kind == &"equip":
		_set_equipment(index, item)


func _set_equipment(slot: StringName, item: ItemData) -> void:
	if item:
		equipment[slot] = item
	else:
		equipment.erase(slot)
	if attachments:
		if item:
			attachments.equip(slot, item.scene)
		else:
			attachments.unequip(slot)
	equipment_changed.emit(slot, item)
