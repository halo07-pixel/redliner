class_name Inventory
extends Node
## Túi đồ: các ô trong ba lô và các ô cầm nhanh (phím 1/2/3). Chỉ giữ dữ liệu và phát
## signal; việc gắn đồ lên nhân vật do AttachmentPoints làm, giao diện lắng nghe signal.

signal bag_changed
signal hotbar_changed
## slot: tên socket (head, back, hand_right...); item null nghĩa là đã tháo.
signal equipment_changed(slot: StringName, item: ItemData)
## slot: ô đang cầm, -1 là tay không.
signal held_changed(slot: int)

@export var attachments: AttachmentPoints
@export var bag_size: int = 18
## Số cột của lưới ba lô trong giao diện (18 ô / 6 cột = 3 hàng).
@export var bag_columns: int = 6
@export var hotbar_size: int = 3
## Đồ mặc sẵn lúc đầu, vào ô trang bị theo `socket` của món (vd: ba lô). Mảng các ItemData.
@export var worn_items: Array = []
## Đồ có sẵn trong ba lô lúc đầu. Mảng các ItemData; các món đầu tự vào ô cầm nhanh theo thứ tự.
@export var starting_items: Array = []

var bag: Array = []  # ItemData hoặc null
var equipment: Dictionary = {}  # tên socket -> ItemData (đồ đang mặc, không nằm trong ba lô)
var hotbar: Array = []  # ItemData hoặc null (món vẫn nằm trong ba lô)
var held_slot: int = -1
var _held_item: ItemData


func _ready() -> void:
	bag.resize(bag_size)
	hotbar.resize(hotbar_size)
	for i in mini(starting_items.size(), bag_size):
		bag[i] = starting_items[i]
		if i < hotbar_size:
			hotbar[i] = starting_items[i]
	for item: ItemData in worn_items:
		_set_equipment(item.socket, item)
	bag_changed.emit()
	hotbar_changed.emit()


func _unhandled_input(event: InputEvent) -> void:
	for slot in hotbar_size:
		var action := "hotbar_%d" % (slot + 1)
		if InputMap.has_action(action) and event.is_action_pressed(action):
			use_hotbar(slot)
			return


## Món đang cầm trên tay (null = tay không).
func get_held_item() -> ItemData:
	return _held_item


## Cầm món ở ô cầm nhanh; bấm lại đúng ô đó thì cất.
func use_hotbar(slot: int) -> void:
	if slot < 0 or slot >= hotbar_size or attachments == null:
		return
	var item: ItemData = hotbar[slot]
	if item == null:
		return
	var was_same := held_slot == slot
	_holster()
	if was_same:
		return
	attachments.equip(item.socket, item.scene)
	_held_item = item
	held_slot = slot
	held_changed.emit(held_slot)


func clear_hotbar(slot: int) -> void:
	if slot < 0 or slot >= hotbar_size or hotbar[slot] == null:
		return
	hotbar[slot] = null
	_after_hotbar_change()


## Kéo thả. kind là &"bag" (index int), &"hotbar" (index int) hoặc &"equip" (index là tên socket).
## Ô đích có đồ thì hai bên đổi chỗ; sai loại thì từ chối (trả về false).
func can_move(from_kind: StringName, from_index: Variant, to_kind: StringName, to_index: Variant) -> bool:
	if from_kind == to_kind and from_index == to_index:
		return false
	var src := item_at(from_kind, from_index)
	if src == null:
		return false
	match to_kind:
		&"hotbar":
			return from_kind != &"equip"  # ô cầm nhanh chỉ trỏ tới món nằm trong ba lô
		&"equip":
			if not src.can_equip(to_index):
				return false
			if from_kind == &"equip":  # đổi chỗ hai ô trang bị: món kia cũng phải hợp ô này
				var other := item_at(&"equip", to_index)
				return other == null or other.can_equip(from_index)
			return true
		&"bag":
			if from_kind == &"hotbar":
				return true  # thả về ba lô = bỏ gán
			if from_kind == &"equip":
				var other := item_at(&"bag", to_index)
				return other == null or other.can_equip(from_index)
			return true
	return false


func move(from_kind: StringName, from_index: Variant, to_kind: StringName, to_index: Variant) -> bool:
	if not can_move(from_kind, from_index, to_kind, to_index):
		return false
	var src := item_at(from_kind, from_index)
	if from_kind == &"hotbar":
		if to_kind == &"hotbar":
			var tmp: Variant = hotbar[from_index]
			hotbar[from_index] = hotbar[to_index]
			hotbar[to_index] = tmp
			_after_hotbar_change()
		elif to_kind == &"bag":
			clear_hotbar(from_index)
		else:  # hotbar -> equip: món thật nằm trong ba lô
			var bag_index := bag.find(src)
			if bag_index < 0:
				return false
			return move(&"bag", bag_index, to_kind, to_index)
		return true
	if from_kind == &"bag" and to_kind == &"hotbar":
		for j in hotbar_size:  # một món chỉ nằm ở một ô cầm nhanh
			if hotbar[j] == src:
				hotbar[j] = null
		hotbar[to_index] = src
		_after_hotbar_change()
		return true
	var dst := item_at(to_kind, to_index)
	_put(from_kind, from_index, dst)
	_put(to_kind, to_index, src)
	bag_changed.emit()
	# Món vừa rời ba lô thì không còn nằm ở ô cầm nhanh nữa.
	for j in hotbar_size:
		if hotbar[j] != null and not bag.has(hotbar[j]):
			hotbar[j] = null
	_after_hotbar_change()
	return true


## Shift+click: ba lô/cầm nhanh -> ô trang bị hợp lệ (ưu tiên ô trống); ô trang bị -> ô ba lô trống đầu tiên.
func quick_transfer(kind: StringName, index: Variant) -> bool:
	var item := item_at(kind, index)
	if item == null:
		return false
	if kind == &"equip":
		var free := bag.find(null)
		return free >= 0 and move(&"equip", index, &"bag", free)
	var from_index: Variant = index
	if kind == &"hotbar":
		from_index = bag.find(item)
		if from_index < 0:
			return false
	var target: StringName = &""
	for slot in item.first_equip_slots():
		if target == &"":
			target = slot
		if equipment.get(slot) == null:
			target = slot
			break
	return target != &"" and move(&"bag", from_index, &"equip", target)


func item_at(kind: StringName, index: Variant) -> ItemData:
	match kind:
		&"bag":
			return bag[index] if index is int and index >= 0 and index < bag.size() else null
		&"hotbar":
			return hotbar[index] if index is int and index >= 0 and index < hotbar.size() else null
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
	# Đang cầm món ở chính socket này thì mô hình trên tay giữ nguyên; cất tay xong sẽ hiện lại món trang bị.
	var held_here := _held_item != null and _held_item.socket == slot
	if attachments and not held_here:
		if item:
			attachments.equip(slot, item.scene)
		else:
			attachments.unequip(slot)
	equipment_changed.emit(slot, item)


func _after_hotbar_change() -> void:
	# Món đang cầm không còn ở ô đó nữa thì cất đi.
	if held_slot >= 0 and hotbar[held_slot] != _held_item:
		_holster()
	hotbar_changed.emit()


func _holster() -> void:
	if _held_item and attachments:
		var socket := _held_item.socket
		attachments.unequip(socket)
		var worn: ItemData = equipment.get(socket)
		if worn:
			attachments.equip(socket, worn.scene)
	_held_item = null
	if held_slot != -1:
		held_slot = -1
		held_changed.emit(held_slot)
