class_name BossPad
extends RigidBody3D
## Giáp vai của boss. Lúc đầu gắn cứng vào xương (đóng băng, không va chạm); khi boss vào giai đoạn 2
## thì `drop()` tách ra khỏi boss, rơi xuống đất theo vật lý rồi biến mất sau `lifetime` giây.
## Chỉ va chạm với mặt đất (layer 16), không đụng người chơi hay boss.

@export var lifetime: float = 4.0

@onready var _collision: CollisionShape3D = $Collision


func _ready() -> void:
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	_collision.disabled = true


## Gọi từ `_physics_process` của boss: việc đổi trạng thái vật lý (reparent, bật va chạm,
## bỏ đóng băng) phải làm sau khi bước vật lý kết thúc, nên chuyển sang `_do_drop` bằng call_deferred.
func drop(impulse: Vector3) -> void:
	_do_drop.call_deferred(impulse)


func _do_drop(impulse: Vector3) -> void:
	if not is_inside_tree():
		return
	var start := global_transform
	var model_scale := start.basis.get_scale()
	var scene := get_tree().current_scene
	if scene == null:
		queue_free()
		return
	reparent(scene, false)
	# Scale của model boss không áp lên RigidBody được: bỏ khỏi thân, đưa sang các node con.
	global_transform = Transform3D(start.basis.orthonormalized(), start.origin)
	for child in get_children():
		if child is Node3D:
			child.scale *= model_scale
	_collision.set_deferred("disabled", false)
	set_deferred("freeze", false)
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	apply_central_impulse(impulse)
	apply_torque_impulse(Vector3(randf_range(-0.6, 0.6), randf_range(-0.6, 0.6), randf_range(-0.6, 0.6)))
	var tween := create_tween()
	tween.tween_interval(lifetime)
	tween.tween_callback(queue_free)
