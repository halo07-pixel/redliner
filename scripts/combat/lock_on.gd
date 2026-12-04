class_name LockOn
extends Node
## Khóa mục tiêu (phím F hoặc chuột giữa): chọn node gần nhất thuộc nhóm "lock_target", báo camera bám theo
## và phát `target_changed` để nhân vật quay mặt về mục tiêu. Tự nhả khi mục tiêu hết hạn (bị hạ, xa quá).

signal target_changed(target: Node3D)

@export var camera_rig: CameraRig
@export var origin: Node3D
@export var max_distance: float = 30.0

var target: Node3D
var _mark: Label3D


func _ready() -> void:
	_mark = Label3D.new()
	_mark.text = "◉"
	_mark.font_size = 96
	_mark.pixel_size = 0.004
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.no_depth_test = true
	_mark.modulate = Color(1.0, 0.85, 0.3)
	_mark.top_level = true
	_mark.visible = false
	add_child(_mark)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"lock_on"):
		return
	# Click chuột khi chuột chưa khóa chỉ để camera bắt lại chuột.
	if event is InputEventMouseButton and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	toggle()


func toggle() -> void:
	_set_target(null if target else _find_best())


func _process(_delta: float) -> void:
	if target == null:
		return
	if not is_instance_valid(target) or not target.is_in_group(&"lock_target") \
			or origin.global_position.distance_to(target.global_position) > max_distance * 1.3:
		_set_target(null)
		return
	_mark.global_position = CameraRig.lock_point_of(target)


func _find_best() -> Node3D:
	var best: Node3D = null
	var best_distance := max_distance
	for node in get_tree().get_nodes_in_group(&"lock_target"):
		var candidate := node as Node3D
		if candidate == null:
			continue
		var distance := origin.global_position.distance_to(candidate.global_position)
		if distance < best_distance:
			best = candidate
			best_distance = distance
	return best


func _set_target(new_target: Node3D) -> void:
	target = new_target
	camera_rig.set_lock_target(new_target)
	_mark.visible = new_target != null
	target_changed.emit(new_target)
