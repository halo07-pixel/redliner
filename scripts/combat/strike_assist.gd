class_name StrikeAssist
extends RefCounted
## Lao chém đại kiếm: chọn mục tiêu (khóa F, không thì gần tâm camera) rồi tính hướng quay và cú lướt để lưỡi kiếm
## tới đúng tầm lúc chạm. Chỉ tính toán; PlayerCombat truyền kết quả cho `Player.begin_melee_swing`.

const RANGE := 7.5  # m, khoảng cách phẳng tối đa để lao tới
const CONE_DEG := 40.0  # không khóa mục tiêu: lệch tâm camera quá mức này thì không tự quay
const REACH := 1.35  # m từ mép thân mục tiêu tới tâm người chơi, chỗ lưỡi kiếm ăn chắc
const MAX_HEIGHT_GAP := 2.5  # m, mục tiêu lơ lửng cao hơn thì không lao
const MAX_SPEED := 34.0


static func find_target(player: Node3D, camera: Camera3D, lock_on: LockOn) -> Node3D:
	if player == null or not player.is_inside_tree():
		return null
	var target := AimAssist.find_target(camera, player.get_tree(), lock_on, CONE_DEG, RANGE + 8.0)
	if target == null:
		return null
	var to := target.global_position - player.global_position
	if absf(to.y) > MAX_HEIGHT_GAP or Vector2(to.x, to.z).length() > RANGE:
		return null
	return target


## Góc quay (rad, trục Y) để mặt nhân vật (-Z) hướng về mục tiêu.
static func yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(from.x - to.x, from.z - to.z)


## Khoảng còn thiếu (m) tới vị trí chém đẹp; 0 nếu đã đủ gần.
static func gap(player_pos: Vector3, target: Node3D) -> float:
	var to := target.global_position - player_pos
	return maxf(Vector2(to.x, to.z).length() - body_radius(target) - REACH, 0.0)


## Tốc độ đầu và độ hãm để đi đúng `distance` mét rồi dừng sau `time` giây (khớp `_melee_drag` của Player).
static func lunge(distance: float, time: float) -> Vector2:
	if distance <= 0.01 or time <= 0.0:
		return Vector2.ZERO
	var speed := minf(2.0 * distance / time, MAX_SPEED)
	return Vector2(speed, speed * speed / (2.0 * distance))


static func body_radius(target: Node3D) -> float:
	var shape := target.get_node_or_null("Collision") as CollisionShape3D
	if shape and shape.shape is CapsuleShape3D:
		return (shape.shape as CapsuleShape3D).radius
	return 0.5
