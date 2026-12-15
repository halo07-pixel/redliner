class_name AimAssist
extends RefCounted
## Hỗ trợ ngắm nhẹ (hàm thuần): chọn mục tiêu thuộc nhóm `lock_target` gần tâm tia nhìn nhất
## trong hình nón `max_angle_deg` (10-15°) và tầm `max_distance`. Khóa mục tiêu (chuột giữa) luôn ưu tiên.

const DEFAULT_MAX_ANGLE_DEG := 12.5
const DEFAULT_MAX_DISTANCE := 35.0
const MIN_DISTANCE := 0.05


## Trả về chỉ số điểm gần trục `ray_dir` nhất trong hình nón `max_angle_deg` và tầm `max_distance`;
## -1 nếu không có điểm nào đạt điều kiện.
static func pick_point(ray_origin: Vector3, ray_dir: Vector3, points: Array[Vector3],
		max_angle_deg: float = DEFAULT_MAX_ANGLE_DEG,
		max_distance: float = DEFAULT_MAX_DISTANCE) -> int:
	if ray_dir.length_squared() < 0.0001 or points.is_empty():
		return -1
	var dir := ray_dir.normalized()
	var min_cos := cos(deg_to_rad(clampf(max_angle_deg, 0.1, 89.0)))
	var best_idx := -1
	var best_cos := min_cos
	var best_dist := INF
	for i in points.size():
		var to := points[i] - ray_origin
		var dist := to.length()
		if dist < MIN_DISTANCE or dist > max_distance:
			continue
		var cos_ang := clampf(to.dot(dir) / dist, -1.0, 1.0)
		if cos_ang < min_cos:
			continue
		if cos_ang > best_cos + 0.0001 or (absf(cos_ang - best_cos) <= 0.0001 and dist < best_dist):
			best_idx = i
			best_cos = cos_ang
			best_dist = dist
	return best_idx


## Tìm mục tiêu tốt nhất: ưu tiên `lock_on.target` nếu hợp lệ; nếu không thì chọn ứng viên
## nhóm `lock_target` gần tâm camera nhất trong nón `max_angle_deg`.
static func find_target(camera: Camera3D, tree: SceneTree, lock_on: LockOn = null,
		max_angle_deg: float = DEFAULT_MAX_ANGLE_DEG,
		max_distance: float = DEFAULT_MAX_DISTANCE) -> Node3D:
	if lock_on and is_instance_valid(lock_on.target):
		return lock_on.target
	if camera == null or tree == null or camera.get_viewport() == null:
		return null
	var center := camera.get_viewport().get_visible_rect().size * 0.5
	var origin := camera.project_ray_origin(center)
	var dir := camera.project_ray_normal(center)
	var candidates: Array[Node3D] = []
	var points: Array[Vector3] = []
	for node in tree.get_nodes_in_group(&"lock_target"):
		var candidate := node as Node3D
		if candidate == null or not is_instance_valid(candidate):
			continue
		var health := candidate.get_node_or_null("Health") as Health
		if health and health.is_dead:
			continue
		candidates.append(candidate)
		points.append(CameraRig.lock_point_of(candidate))
	var idx := pick_point(origin, dir, points, max_angle_deg, max_distance)
	return candidates[idx] if idx >= 0 else null
