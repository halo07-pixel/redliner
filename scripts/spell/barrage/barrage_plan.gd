class_name BarragePlan
extends RefCounted
## Bố trí và lịch bắn của Vạn Pháp Trận. Hàm thuần theo hạt giống, test được không cần cảnh.
## Hệ tọa độ cục bộ của người thi triển: +x phải, +y lên, -z phía trước.

const COUNTS: Array[int] = [8, 16, 28]
const DAMAGE: Array[float] = [7.0, 8.0, 8.0]
const VARIANTS := 4
const SIZE_MIN := 1.0
const SIZE_MAX := 3.4
const HEIGHT_MIN := 2.4
const HEIGHT_MAX := 8.5
const RADIUS_MIN := 2.5
const RADIUS_MAX := 9.0
## Các vòng nằm trong khoảng ±AZIMUTH_SPREAD độ quanh hướng trước mặt (phần sau lưng để trống cho camera).
const AZIMUTH_SPREAD := 150.0
const MIN_GAP := 1.3
const PLACE_TRIES := 40
## Các vòng mọc ra trong khoảng thời gian này (giây).
const SPAWN_WINDOW := 0.9
const FIRE_STEP_MIN := 0.04
const FIRE_STEP_MAX := 0.09
## Thời gian bay tối đa của một mũi tia (giây), cộng vào tổng thời gian đợt bắn.
const BOLT_FLIGHT := 0.5
const SPIN_MAX := 0.6


class Circle extends RefCounted:
	var position: Vector3
	var size: float
	## Góc nghiêng (radian): x ngả trước/sau, z nghiêng sang bên.
	var tilt: Vector3
	var spin: float
	var delay: float
	var variant: int


static func circle_count(level: int) -> int:
	return COUNTS[clampi(level, 1, COUNTS.size()) - 1]


static func damage_per_bolt(level: int) -> float:
	return DAMAGE[clampi(level, 1, DAMAGE.size()) - 1]


static func layout(count: int, seed_value: int) -> Array[Circle]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var result: Array[Circle] = []
	for i in count:
		var best: Vector3 = Vector3.ZERO
		var best_gap := -1.0
		for attempt in PLACE_TRIES:
			var p := _random_position(rng)
			var gap := 99.0
			for other in result:
				gap = minf(gap, p.distance_to(other.position))
			if gap > best_gap:
				best_gap = gap
				best = p
			if gap >= MIN_GAP:
				break
		var c := Circle.new()
		c.position = best
		# Vòng lớn hiếm hơn vòng nhỏ.
		c.size = lerpf(SIZE_MIN, SIZE_MAX, pow(rng.randf(), 1.7))
		c.tilt = Vector3(rng.randf_range(-1.1, 1.1), 0.0, rng.randf_range(-0.9, 0.9))
		c.spin = rng.randf_range(0.1, SPIN_MAX) * (1.0 if rng.randf() < 0.5 else -1.0)
		c.delay = rng.randf() * SPAWN_WINDOW
		c.variant = rng.randi_range(0, VARIANTS - 1)
		result.append(c)
	return result


static func _random_position(rng: RandomNumberGenerator) -> Vector3:
	var azimuth := deg_to_rad(rng.randf_range(-AZIMUTH_SPREAD, AZIMUTH_SPREAD))
	var radius := rng.randf_range(RADIUS_MIN, RADIUS_MAX)
	var height := rng.randf_range(HEIGHT_MIN, HEIGHT_MAX)
	return Vector3(sin(azimuth) * radius, height, -cos(azimuth) * radius)


## Thời điểm (giây, từ lúc bấm xả) mỗi vòng bắn: tăng dần, mỗi bước 0,04-0,09 s.
static func fire_times(count: int, seed_value: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var times := PackedFloat32Array()
	var t := 0.0
	for i in count:
		times.append(t)
		t += rng.randf_range(FIRE_STEP_MIN, FIRE_STEP_MAX)
	return times


static func total_time(times: PackedFloat32Array) -> float:
	return (times[times.size() - 1] if not times.is_empty() else 0.0) + BOLT_FLIGHT


## Hướng bắn từ `origin` tới `target`, tản ngẫu nhiên nhẹ (`spread` radian) theo chỉ số mũi.
static func aim_direction(origin: Vector3, target: Vector3, spread: float, index: int) -> Vector3:
	var base := (target - origin).normalized()
	if spread <= 0.0 or base == Vector3.ZERO:
		return base
	var rng := RandomNumberGenerator.new()
	rng.seed = index * 7919 + 13
	var axis := base.cross(Vector3.UP)
	if axis.length() < 0.001:
		axis = base.cross(Vector3.RIGHT)
	axis = axis.normalized()
	var dir := base.rotated(axis, rng.randf_range(-spread, spread))
	return dir.rotated(base, rng.randf_range(-PI, PI)).normalized()
