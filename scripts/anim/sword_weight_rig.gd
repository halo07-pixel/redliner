class_name SwordWeightRig
extends Node
## Gắn SwordWeightModifier (SkeletonModifier3D) vào Skeleton3D lúc chạy (sau FlightPoseRig, trước LookAtRig).

@export var model: Node3D
@export var character: CharacterBody3D
@export var pivot: Node3D
@export var combat: PlayerCombat

var modifier: SwordWeightModifier


func _ready() -> void:
	if model == null or character == null:
		push_warning("SwordWeightRig: chưa gán model hoặc character.")
		return
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		push_warning("SwordWeightRig: không có Skeleton3D trong model.")
		return
	modifier = SwordWeightModifier.new()
	modifier.name = "SwordWeightModifier"
	found[0].add_child(modifier)
	modifier.setup(character, pivot, combat)
	modifier.blade_scraped.connect(_on_blade_scraped)


func _on_blade_scraped(hit_pos: Vector3, prev_pos: Vector3, _normal: Vector3) -> void:
	var motion_fx := character.get_node_or_null("MotionFx")
	if motion_fx and motion_fx.has_method(&"on_blade_scraped"):
		motion_fx.call(&"on_blade_scraped", hit_pos)
	if prev_pos.distance_to(hit_pos) >= 0.45 and character.get_tree():
		var gp := character.get_tree().get_first_node_in_group(&"ground_physics_fx")
		if gp and gp.has_method(&"spawn_gouge_trail"):
			gp.call(&"spawn_gouge_trail", prev_pos, hit_pos, 0.24, Color(0.28, 0.24, 0.20),
				int(absf(hit_pos.x * 13.0 + hit_pos.z * 29.0)) + 1)
