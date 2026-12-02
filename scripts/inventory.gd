class_name Inventory
extends Node
## Túi đồ: các ô trong ba lô và các ô cầm nhanh (phím 1/2/3). Chỉ giữ dữ liệu và phát
## signal; việc gắn đồ lên nhân vật do AttachmentPoints làm, giao diện lắng nghe signal.

signal bag_changed
signal hotbar_changed
## slot: ô đang cầm, -1 là tay không.
signal held_changed(slot: int)

@export var attachments: AttachmentPoints
@export var bag_size: int = 6
@export var hotbar_size: int = 3
## Đồ luôn mang trên người (vd: ba lô). Mảng các ItemData.
@export var worn_items: Array = []
## Đồ có sẵn trong ba lô lúc đầu. Mảng các ItemData; các món đầu tự vào ô cầm nhanh theo thứ tự.
@export var starting_items: Array = []

var bag: Array = []  # ItemData hoặc null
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
	if attachments:
		for item: ItemData in worn_items:
			attachments.equip(item.socket, item.scene)
	bag_changed.emit()
	hotbar_changed.emit()


func _unhandled_input(event: InputEvent) -> void:
	for slot in hotbar_size:
		var action := "hotbar_%d" % (slot + 1)
		if InputMap.has_action(action) and event.is_action_pressed(action):
			use_hotbar(slot)
			return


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


## Kéo thả: kind là &"bag" hoặc &"hotbar".
func move(from_kind: StringName, from_index: int, to_kind: StringName, to_index: int) -> void:
	if from_kind == to_kind and from_index == to_index:
		return
	if from_kind == &"bag" and to_kind == &"hotbar":
		var item: ItemData = bag[from_index]
		if item == null:
			return
		for j in hotbar_size:  # một món chỉ nằm ở một ô cầm nhanh
			if hotbar[j] == item:
				hotbar[j] = null
		hotbar[to_index] = item
		_after_hotbar_change()
	elif from_kind == &"hotbar" and to_kind == &"hotbar":
		var tmp: Variant = hotbar[from_index]
		hotbar[from_index] = hotbar[to_index]
		hotbar[to_index] = tmp
		_after_hotbar_change()
	elif from_kind == &"hotbar" and to_kind == &"bag":
		clear_hotbar(from_index)
	elif from_kind == &"bag" and to_kind == &"bag":
		var tmp_bag: Variant = bag[from_index]
		bag[from_index] = bag[to_index]
		bag[to_index] = tmp_bag
		bag_changed.emit()


func _after_hotbar_change() -> void:
	# Món đang cầm không còn ở ô đó nữa thì cất đi.
	if held_slot >= 0 and hotbar[held_slot] != _held_item:
		_holster()
	hotbar_changed.emit()


func _holster() -> void:
	if _held_item and attachments:
		attachments.unequip(_held_item.socket)
	_held_item = null
	if held_slot != -1:
		held_slot = -1
		held_changed.emit(held_slot)
