class_name FlightPoseRig
extends Node
## Gắn FlightPose (SkeletonModifier3D) vào Skeleton3D của model lúc chạy. Bộ điều chỉnh phải là con
## trực tiếp của Skeleton3D, mà Skeleton3D nằm trong model glb nên không dựng sẵn trong player.tscn được.

@export var model: Node3D
@export var character: CharacterBody3D
## Node xoay theo hướng nhân vật (đo vận tốc cục bộ).
@export var pivot: Node3D
@export var caster: SpellCaster
@export var flight: FlightController

var pose: FlightPose


func _ready() -> void:
	if model == null or character == null or pivot == null:
		push_warning("FlightPoseRig: chưa gán model, character hoặc pivot.")
		return
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		push_warning("FlightPoseRig: không có Skeleton3D trong model.")
		return
	pose = FlightPose.new()
	pose.name = "FlightPose"
	found[0].add_child(pose)
	pose.setup(character, pivot, caster, flight)
