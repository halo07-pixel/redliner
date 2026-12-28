class_name LookAtRig
extends Node
## Gắn LookAtModifier (SkeletonModifier3D) vào Skeleton3D lúc chạy (sau IdleBreathingRig & FlightPoseRig).

@export var model: Node3D
@export var character: CharacterBody3D
@export var pivot: Node3D
@export var lock_on: LockOn
@export var combat: PlayerCombat

var modifier: LookAtModifier


func _ready() -> void:
	if model == null or character == null:
		push_warning("LookAtRig: chưa gán model hoặc character.")
		return
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		push_warning("LookAtRig: không có Skeleton3D trong model.")
		return
	modifier = LookAtModifier.new()
	modifier.name = "LookAtModifier"
	found[0].add_child(modifier)
	modifier.setup(character, pivot, lock_on, combat)
