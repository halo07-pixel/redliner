class_name IdleBreathingRig
extends Node
## Gắn IdleBreathing (SkeletonModifier3D) vào Skeleton3D của model lúc chạy (trước FlightPoseRig).

@export var model: Node3D
@export var animator: Node
@export var character: CharacterBody3D

var breathing: IdleBreathing


func _ready() -> void:
	if model == null or animator == null:
		push_warning("IdleBreathingRig: chưa gán model hoặc animator.")
		return
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		push_warning("IdleBreathingRig: không có Skeleton3D trong model.")
		return
	breathing = IdleBreathing.new()
	breathing.name = "IdleBreathing"
	found[0].add_child(breathing)
	breathing.setup(animator, character)
