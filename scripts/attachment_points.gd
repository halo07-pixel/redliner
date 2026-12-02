class_name AttachmentPoints
extends Node
## Gắn / gỡ đồ lên nhân vật qua các xương "socket" có sẵn trong model.
## Trục của socket:
##   head, back, hip_*: +Y = hướng lên, -Z = phía trước (như quy ước Godot), món đồ dựng thẳng đứng.
##   hand_*: +Y = hướng RA TRƯỚC (thân vật cầm nằm ngang xuyên qua nắm tay), +Z = hướng lên.
## Gốc của món đồ nằm ở điểm bám; với tay, gốc là tâm nắm (thân vật cần trải dài theo +Y).
## "right"/"left" là bên của nhân vật (nhân vật quay mặt -Z, bên phải của nó là +X).

signal equipped(socket: StringName, item: Node3D)
signal unequipped(socket: StringName)

const SOCKETS: Dictionary = {
	&"head": &"Socket_Head",
	&"back": &"Socket_Back",
	&"hand_right": &"Socket_HandRight",
	&"hand_left": &"Socket_HandLeft",
	&"hip_right": &"Socket_HipRight",
	&"hip_left": &"Socket_HipLeft",
}

@export var model: Node3D

var _skeleton: Skeleton3D
var _attachments: Dictionary = {}  # tên socket -> BoneAttachment3D
var _items: Dictionary = {}  # tên socket -> Node3D


func _ready() -> void:
	if model == null:
		return
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		push_warning("Không tìm thấy Skeleton3D trong model nhân vật.")
		return
	_skeleton = skeletons[0] as Skeleton3D


func has_socket(socket: StringName) -> bool:
	return _skeleton != null and SOCKETS.has(socket) \
		and _skeleton.find_bone(SOCKETS[socket]) >= 0


func is_equipped(socket: StringName) -> bool:
	return _items.has(socket) and is_instance_valid(_items[socket])


## Gắn món đồ (PackedScene) vào socket, thay món đang gắn (nếu có). Trả về node món đồ.
func equip(socket: StringName, item_scene: PackedScene) -> Node3D:
	if not has_socket(socket) or item_scene == null:
		push_warning("Socket không hợp lệ hoặc thiếu món đồ: %s" % socket)
		return null
	unequip(socket)
	var item := item_scene.instantiate() as Node3D
	if item == null:
		return null
	_get_attachment(socket).add_child(item)
	_items[socket] = item
	equipped.emit(socket, item)
	return item


func unequip(socket: StringName) -> void:
	var had_item := is_equipped(socket)
	if had_item:
		(_items[socket] as Node3D).queue_free()
	_items.erase(socket)
	if had_item:
		unequipped.emit(socket)


## Gắn nếu đang trống, gỡ nếu đang có. Trả về true khi đã gắn.
func toggle(socket: StringName, item_scene: PackedScene) -> bool:
	if is_equipped(socket):
		unequip(socket)
		return false
	return equip(socket, item_scene) != null


func clear() -> void:
	for socket in _items.keys():
		unequip(socket)


func _get_attachment(socket: StringName) -> BoneAttachment3D:
	if _attachments.has(socket):
		return _attachments[socket]
	var attachment := BoneAttachment3D.new()
	attachment.name = "Attach_%s" % socket
	_skeleton.add_child(attachment)
	attachment.bone_name = SOCKETS[socket]
	_attachments[socket] = attachment
	return attachment
