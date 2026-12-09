class_name FlightAim
extends Node
## Ngắm khi ở trên không: điểm đích là mục tiêu đang khóa, hoặc chỗ tia từ giữa màn hình chạm đất /
## Hurtbox boss; phép bắn từ ngực tới điểm đó. Chỉ đọc, không đổi gì.

const MAX_PITCH := deg_to_rad(70.0)
## Lớp va chạm tia ngắm nhìn thấy: 1 = địa hình, 4 = Hurtbox boss.
const AIM_MASK := 1 | 4
const RAY_LENGTH := 200.0

@export var character: CharacterBody3D
@export var camera: Camera3D
@export var lock_on: LockOn


## Hướng từ `from` tới `to`: x = yaw (quay quanh Y, 0 = -Z), y = pitch đã kẹp (dương = lên).
static func angles_to(from: Vector3, to: Vector3) -> Vector2:
	var delta := to - from
	var flat := Vector2(delta.x, delta.z).length()
	return Vector2(atan2(-delta.x, -delta.z), clampf(atan2(delta.y, flat), -MAX_PITCH, MAX_PITCH))


func on_floor() -> bool:
	return character.is_on_floor()


## {yaw, pitch, distance, clamped} từ điểm cao `chest_height` trên chân nhân vật.
func solve(chest_height: float) -> Dictionary:
	var chest := character.global_position + Vector3.UP * chest_height
	var point := _target_point(chest)
	var angles := angles_to(chest, point)
	var delta := point - chest
	var raw_pitch := atan2(delta.y, Vector2(delta.x, delta.z).length())
	return {
		"yaw": angles.x,
		"pitch": angles.y,
		"distance": delta.length(),
		"clamped": absf(raw_pitch) > MAX_PITCH,
	}


func is_locked() -> bool:
	return lock_on != null and lock_on.target != null and is_instance_valid(lock_on.target)


## Chỗ vẽ tâm ngắm: giữa màn hình, hoặc trên điểm khóa (phép bắn thẳng vào đó).
func screen_mark() -> Vector2:
	if is_locked():
		var point := CameraRig.lock_point_of(lock_on.target)
		if not camera.is_position_behind(point):
			return camera.unproject_position(point)
	return camera.get_viewport().get_visible_rect().size * 0.5


func _target_point(chest: Vector3) -> Vector3:
	if is_locked():
		return CameraRig.lock_point_of(lock_on.target)
	var center := camera.get_viewport().get_visible_rect().size * 0.5
	var origin := camera.project_ray_origin(center)
	var normal := camera.project_ray_normal(center)
	# Bắt đầu ngang chỗ nhân vật để không dính vật nằm giữa camera và lưng.
	var from := origin + normal * maxf((chest - origin).dot(normal), 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, from + normal * RAY_LENGTH, AIM_MASK)
	query.collide_with_areas = true
	query.exclude = [character.get_rid()]
	var hit := character.get_world_3d().direct_space_state.intersect_ray(query)
	return hit["position"] if hit else from + normal * RAY_LENGTH
