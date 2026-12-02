class_name ItemData
extends Resource
## Mô tả một món đồ: tên, scene để gắn lên nhân vật và socket gắn (xem AttachmentPoints).

@export var id: StringName = &""
@export var display_name: String = ""
@export var scene: PackedScene
## Socket gắn: head, back, hand_right, hand_left, hip_right, hip_left.
@export var socket: StringName = &"hand_right"
