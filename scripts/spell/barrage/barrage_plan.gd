class_name BarragePlan
extends RefCounted
## Số liệu thuần của Vạn Pháp Trận: vòng lớn sau lưng, bố trí đàn vòng nhỏ, lịch tách, truy đuổi, ngắm.
## Hàm thuần theo hạt giống, test được không cần cảnh.
## Hệ tọa độ cục bộ của người thi triển: +x phải, +y lên, -z phía trước.

const COUNTS: Array[int] = [8, 16, 28]
const DAMAGE: Array[float] = [7.0, 8.0, 8.0]
const VARIANTS := 4

# --- Vòng lớn sau lưng: nhiều lớp đồng tâm xếp theo trục sâu, xoay ngược chiều nhau.
const GRAND_DIAMETER: Array[float] = [5.0, 7.0, 9.0]
const GRAND_LAYERS: Array[int] = [3, 4, 5]
## Lớp i nhỏ hơn lớp i-1 một bậc (lớp 0 = 1,0 là lớp ngoài cùng, ở xa nhất).
const GRAND_SCALE_STEP := 0.18
## Mỗi lớp trong tiến lên phía trước một đoạn này so với lớp ngoài (tạo độ dày 3D, tạo hình phễu).
const GRAND_LAYER_GAP := 0.28
const GRAND_SPIN_BASE := 0.16
const GRAND_SPIN_STEP := 0.06
const GRAND_BODY_HEIGHT := 1.6
const GRAND_HEIGHT_RATIO := 0.35

# --- Đàn vòng nhỏ.
## Ba lớp độ sâu: gần, giữa, xa (bán kính quanh người, cỡ vòng, độ sáng).
const DEPTH_LAYERS := 3
const DEPTH_RADIUS: Array[Vector2] = [Vector2(2.5, 4.5), Vector2(4.5, 7.0), Vector2(7.0, 10.0)]
const DEPTH_SIZE: Array[Vector2] = [Vector2(1.0, 1.8), Vector2(1.5, 2.4), Vector2(2.2, 3.2)]
const DEPTH_BRIGHTNESS: Array[float] = [1.0, 0.75, 0.5]
const HEIGHT_MIN := 2.4
const HEIGHT_MAX := 8.5
## Các vòng nằm trong ±AZIMUTH_SPREAD độ quanh hướng trước mặt: sau lưng để trống cho vòng lớn.
const AZIMUTH_SPREAD := 110.0
const MIN_GAP := 1.3
const PLACE_TRIES := 40
## Các vòng nhỏ mọc ra trong khoảng thời gian này (giây), sau vòng lớn.
const SPAWN_WINDOW := 0.9
const SPIN_MAX := 0.6
const TILT_X := 1.1
const TILT_Z := 0.9

# --- Xả: tách vòng, bay truy đuổi, dừng lơ lửng, bắn.
const FIRE_STEP_MIN := 0.04
const FIRE_STEP_MAX := 0.09
const HOVER_RANGE_MIN := 6.0
const HOVER_RANGE_MAX := 8.0
## Vòng dừng ở phía người thi triển so với mục tiêu, lệch tối đa góc này.
const HOVER_ARC_DEG := 55.0
const HOVER_ELEVATION_MIN_DEG := 12.0
const HOVER_ELEVATION_MAX_DEG := 35.0
const AIM_ERROR_DEG: Array[float] = [8.0, 5.0, 3.0]
const LEAD_FACTOR: Array[float] = [0.6, 0.8, 0.95]
const LEAD_ITERATIONS := 2
const EPSILON := 0.0001


class Circle extends RefCounted:
	var position: Vector3
	var size: float
	## Góc nghiêng (radian): x ngả trước/sau, z nghiêng sang bên.
	var tilt: Vector3
	var spin: float
	var delay: float
	var variant: int
	## 0 gần, 1 giữa, 2 xa.
	var depth_layer: int
	var brightness: float


static func circle_count(level: int) -> int:
	return COUNTS[clampi(level, 1, COUNTS.size()) - 1]


static func damage_per_bolt(level: int) -> float:
	return DAMAGE[clampi(level, 1, DAMAGE.size()) - 1]


static func aim_error_deg(level: int) -> float:
	return AIM_ERROR_DEG[clampi(level, 1, AIM_ERROR_DEG.size()) - 1]


static func lead_factor(level: int) -> float:
	return LEAD_FACTOR[clampi(level, 1, LEAD_FACTOR.size()) - 1]


# ------------------------------------------------------------------ vòng lớn
static func grand_diameter(level: int) -> float:
	return GRAND_DIAMETER[clampi(level, 1, GRAND_DIAMETER.size()) - 1]


static func grand_layer_count(level: int) -> int:
	return GRAND_LAYERS[clampi(level, 1, GRAND_LAYERS.size()) - 1]


static func grand_layer_scale(index: int) -> float:
	return 1.0 - GRAND_SCALE_STEP * float(maxi(index, 0))


## Dịch về phía trước (hướng -z của người thi triển) so với lớp ngoài cùng.
static func grand_layer_offset(index: int) -> float:
	return GRAND_LAYER_GAP * float(maxi(index, 0))


## Tốc độ quay (radian/giây); lớp kề nhau ngược chiều, lớp trong nhanh hơn.
static func grand_layer_spin(index: int) -> float:
	var sign := 1.0 if index % 2 == 0 else -1.0
	return sign * (GRAND_SPIN_BASE + GRAND_SPIN_STEP * float(maxi(index, 0)))


static func grand_center_height(level: int) -> float:
	return maxf(GRAND_BODY_HEIGHT, grand_diameter(level) * GRAND_HEIGHT_RATIO)


# ------------------------------------------------------------------ đàn vòng nhỏ
static func layout(count: int, seed_value: int) -> Array[Circle]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var result: Array[Circle] = []
	for i in count:
		var layer := i % DEPTH_LAYERS
		var best := Vector3.ZERO
		var best_gap := -1.0
		for attempt in PLACE_TRIES:
			var p := _random_position(rng, layer)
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
		c.depth_layer = layer
		c.brightness = DEPTH_BRIGHTNESS[layer]
		var sr: Vector2 = DEPTH_SIZE[layer]
		c.size = lerpf(sr.x, sr.y, pow(rng.randf(), 1.4))
		c.tilt = Vector3(rng.randf_range(-TILT_X, TILT_X), 0.0, rng.randf_range(-TILT_Z, TILT_Z))
		c.spin = rng.randf_range(0.1, SPIN_MAX) * (1.0 if rng.randf() < 0.5 else -1.0)
		c.delay = rng.randf() * SPAWN_WINDOW
		c.variant = rng.randi_range(0, VARIANTS - 1)
		result.append(c)
	return result


static func _random_position(rng: RandomNumberGenerator, layer: int) -> Vector3:
	var azimuth := deg_to_rad(rng.randf_range(-AZIMUTH_SPREAD, AZIMUTH_SPREAD))
	var rr: Vector2 = DEPTH_RADIUS[layer]
	var radius := rng.randf_range(rr.x, rr.y)
	var height := rng.randf_range(HEIGHT_MIN, HEIGHT_MAX)
	return Vector3(sin(azimuth) * radius, height, -cos(azimuth) * radius)


# ------------------------------------------------------------------ xả
## Thời điểm (giây, từ lúc bấm xả) mỗi vòng tách khỏi nhân vật: tăng dần, mỗi bước 0,04-0,09 s.
static func launch_times(count: int, seed_value: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var times := PackedFloat32Array()
	var t := 0.0
	for i in count:
		times.append(t)
		t += rng.randf_range(FIRE_STEP_MIN, FIRE_STEP_MAX)
	return times


## Vị trí dừng lơ lửng của vòng `index`, tính từ mục tiêu. `toward` là hướng nằm ngang từ mục tiêu về phía người thi triển.
static func hover_offset(index: int, seed_value: int, toward: Vector3) -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 104729 + index * 7919 + 17
	var flat := Vector3(toward.x, 0.0, toward.z)
	flat = flat.normalized() if flat.length() > EPSILON else Vector3.BACK
	var bearing := deg_to_rad(rng.randf_range(-HOVER_ARC_DEG, HOVER_ARC_DEG))
	var elevation := deg_to_rad(rng.randf_range(HOVER_ELEVATION_MIN_DEG, HOVER_ELEVATION_MAX_DEG))
	var distance := rng.randf_range(HOVER_RANGE_MIN, HOVER_RANGE_MAX)
	var dir := flat.rotated(Vector3.UP, bearing) * cos(elevation) + Vector3.UP * sin(elevation)
	return dir.normalized() * distance


## Quay hướng vận tốc về `desired_dir` tối đa `max_turn` radian/giây; độ lớn luôn bằng `speed`.
static func steer(velocity: Vector3, desired_dir: Vector3, speed: float, max_turn: float, delta: float) -> Vector3:
	var want := desired_dir.normalized() if desired_dir.length() > EPSILON else velocity.normalized()
	if want == Vector3.ZERO:
		return Vector3.ZERO
	if velocity.length() < EPSILON:
		return want * speed
	var current := velocity.normalized()
	var angle := current.angle_to(want)
	var limit := max_turn * delta
	if angle <= limit:
		return want * speed
	var axis := current.cross(want)
	if axis.length() < EPSILON:
		axis = current.cross(Vector3.UP)
		if axis.length() < EPSILON:
			axis = current.cross(Vector3.RIGHT)
	return current.rotated(axis.normalized(), limit) * speed


## Điểm ngắm đón đầu: mục tiêu đi tiếp trong thời gian đạn bay, nhân `lead` (0 = ngắm thẳng, 1 = đón đủ).
static func lead_point(origin: Vector3, target: Vector3, target_velocity: Vector3, bolt_speed: float, lead: float) -> Vector3:
	var point := target
	for step in LEAD_ITERATIONS:
		var flight := origin.distance_to(point) / maxf(bolt_speed, EPSILON)
		point = target + target_velocity * flight * lead
	return point


## Hướng bắn từ `origin` tới `aim_point`, lệch ngẫu nhiên Gauss (độ lệch chuẩn `error_deg` theo cả ngang và dọc).
static func aim_direction(origin: Vector3, aim_point: Vector3, error_deg: float, index: int, seed_value: int) -> Vector3:
	var base := (aim_point - origin).normalized()
	if error_deg <= 0.0 or base == Vector3.ZERO:
		return base
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 15485863 + index * 7919 + 13
	var sigma := deg_to_rad(error_deg)
	var right := base.cross(Vector3.UP)
	if right.length() < EPSILON:
		right = base.cross(Vector3.RIGHT)
	right = right.normalized()
	var up := right.cross(base).normalized()
	return base.rotated(up, rng.randfn(0.0, sigma)).rotated(right, rng.randfn(0.0, sigma)).normalized()


## Tia (gốc `origin`, hướng đơn vị `dir`, dài `max_range`) có chạm capsule thẳng đứng (đoạn base-top, bán kính `radius`) không.
static func ray_hits_capsule(origin: Vector3, dir: Vector3, base: Vector3, top: Vector3, radius: float, max_range: float) -> bool:
	var seg := top - base
	var seg_len_sq := seg.length_squared()
	var w := origin - base
	var b := dir.dot(seg)
	var c := seg_len_sq
	var d := dir.dot(w)
	var e := seg.dot(w)
	var denom := c - b * b
	var t := 0.0
	var s := 0.0
	if denom > EPSILON:
		t = (b * e - c * d) / denom
	t = clampf(t, 0.0, max_range)
	s = clampf((e + b * t) / maxf(c, EPSILON), 0.0, 1.0)
	# Chốt lại t theo s đã kẹp để có cặp điểm gần nhất hợp lệ.
	t = clampf(dir.dot(base + seg * s - origin), 0.0, max_range)
	var closest := base + seg * s
	return (origin + dir * t).distance_to(closest) <= radius
