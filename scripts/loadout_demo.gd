extends Node
## Điều khiển thử việc gắn đồ và đổi biến thể (tạm thời, có thể xóa khi game có menu thật).
##   1: mũ   2: ba lô   3: gậy (tay phải)   T: đổi phe   B: đổi thân hình

@export var attachments: AttachmentPoints
@export var variant: CharacterVariant
@export var hat_scene: PackedScene
@export var backpack_scene: PackedScene
@export var baton_scene: PackedScene


func _unhandled_input(event: InputEvent) -> void:
	if attachments:
		if event.is_action_pressed("item_hat"):
			attachments.toggle(&"head", hat_scene)
		elif event.is_action_pressed("item_backpack"):
			attachments.toggle(&"back", backpack_scene)
		elif event.is_action_pressed("item_baton"):
			attachments.toggle(&"hand_right", baton_scene)
	if variant:
		if event.is_action_pressed("cycle_team"):
			variant.cycle_team()
		elif event.is_action_pressed("cycle_build"):
			variant.cycle_build()
