class_name FlightMotion
extends RefCounted
## Hàm thuần tính vận tốc bay: không đụng node, không đọc Input, test được không cần vật lý.
## `input` theo quy ước Input.get_vector (x = phải, y = lùi); `vertical` = Space (+1) / Ctrl (-1).

## Góc nghỉ của camera: ở góc này W bay ngang.
const REST_PITCH := -0.3
const DEAD_ZONE := 0.15
const MAX_FLY_ANGLE := PI / 3.0
const HORIZONTAL_SPEED := 9.0
const VERTICAL_SPEED := 6.0
const BOOST_SPEED := 14.0
const DASH_SPEED := 18.0
const ACCELERATION := 20.0
const BRAKE := 12.0
const CEILING := 40.0
const _EPSILON := 0.0001


## Góc bay (radian, dương = lên) theo góc camera, đã bù góc nghỉ và vùng chết.
static func fly_angle(camera_pitch: float) -> float:
	var offset := camera_pitch - REST_PITCH
	var beyond := maxf(absf(offset) - DEAD_ZONE, 0.0)
	return signf(offset) * minf(beyond, MAX_FLY_ANGLE)


## Hướng muốn bay (độ dài 0..1). Chỉ W đi theo góc bay; S, A, D đi ngang.
static func direction(input: Vector2, vertical: float, yaw: float, camera_pitch: float) -> Vector3:
	var angle := fly_angle(camera_pitch) if input.y < 0.0 else 0.0
	var local := Vector3(input.x, -input.y * sin(angle), input.y * cos(angle))
	var result := local.rotated(Vector3.UP, yaw)
	result.y += vertical
	return result.limit_length(1.0)


## Vận tốc sau `delta` giây. Đang tăng tốc mà không bấm gì thì đi tới như giữ W.
static func step(velocity: Vector3, input: Vector2, vertical: float, yaw: float,
		camera_pitch: float, boosting: bool, height: float, delta: float) -> Vector3:
	var wanted := direction(input, vertical, yaw, camera_pitch)
	if boosting and wanted.length() < _EPSILON:
		wanted = direction(Vector2.UP, 0.0, yaw, camera_pitch)
	var target := _target_velocity(wanted, boosting)
	var rate := BRAKE if target == Vector3.ZERO else ACCELERATION
	return limit_ceiling(velocity.move_toward(target, rate * delta), height, delta)


## Đang thi triển trên không: vẫn nhích được nhưng không quá `max_speed` (0 = đứng yên).
static func casting_step(velocity: Vector3, input: Vector2, vertical: float, yaw: float,
		camera_pitch: float, max_speed: float, height: float, delta: float) -> Vector3:
	var target := direction(input, vertical, yaw, camera_pitch) * max_speed
	return limit_ceiling(velocity.move_toward(target, ACCELERATION * delta), height, delta)


## Vận tốc một cú lướt: đổi hướng ngay, không bấm gì thì lướt tới.
static func dash_velocity(input: Vector2, vertical: float, yaw: float, camera_pitch: float) -> Vector3:
	var wanted := direction(input, vertical, yaw, camera_pitch)
	if wanted.length() < _EPSILON:
		wanted = direction(Vector2.UP, 0.0, yaw, camera_pitch)
	return wanted.normalized() * DASH_SPEED


## Không cho vượt trần: vận tốc lên chỉ đủ chạm trần trong khung này.
static func limit_ceiling(velocity: Vector3, height: float, delta: float) -> Vector3:
	if velocity.y > 0.0 and delta > 0.0:
		velocity.y = minf(velocity.y, maxf(CEILING - height, 0.0) / delta)
	return velocity


## Đổi hướng thành vận tốc, giữ đúng góc bay mà không vượt tốc độ ngang / dọc.
static func _target_velocity(wanted: Vector3, boosting: bool) -> Vector3:
	var strength := wanted.length()
	if strength < _EPSILON:
		return Vector3.ZERO
	var unit := wanted / strength
	var horizontal := BOOST_SPEED if boosting else HORIZONTAL_SPEED
	var vertical := VERTICAL_SPEED * horizontal / HORIZONTAL_SPEED
	var flat := Vector2(unit.x, unit.z).length()
	var speed := horizontal / flat if flat > _EPSILON else INF
	if absf(unit.y) > _EPSILON:
		speed = minf(speed, vertical / absf(unit.y))
	return unit * speed * strength
