class_name GroundMotion
extends RefCounted
## Toán di chuyển trên sàn (hàm tĩnh, không giữ trạng thái): tắt dần theo hàm mũ và xoay theo tốc độ.

## Sai lệch vận tốc dưới mức này (m/s) thì coi như đã tới đích (hàm mũ không tự chạm đích).
const SPEED_SNAP := 0.05
## Góc giữa vận tốc và hướng bấm từ mức này tính là đổi hướng.
const REDIRECT_ANGLE := PI / 4.0
## Dưới tốc độ này (m/s) tính là đang khởi hành.
const START_SPEED := 0.6


## 0 = đi bộ trở xuống, 1 = chạy bứt.
static func run_factor(speed: float, walk_speed: float, rush_speed: float) -> float:
	return clampf(inverse_lerp(walk_speed, rush_speed, speed), 0.0, 1.0)


## `rates` = (khởi hành, giữ đà, phanh, đổi hướng), đơn vị 1/s.
static func response_rate(horiz: Vector2, target: Vector2, rates: Vector4) -> float:
	if target.length_squared() <= 0.0001:
		return rates.z
	if horiz.length() < START_SPEED:
		return rates.x
	return rates.w if absf(horiz.angle_to(target)) > REDIRECT_ANGLE else rates.y


## Bẻ vận tốc đích về hướng thân theo `weight`: chạy nhanh thì đi theo cung cua thay vì trượt ngang.
static func steer(target: Vector2, facing: Vector2, weight: float) -> Vector2:
	if target.length_squared() <= 0.0001:
		return target
	return target.rotated(target.angle_to(facing) * weight)


## Vận tốc ngang mới trên sàn. `facing` = Vector2.ZERO khi đi ngang (strafe): không bẻ hướng.
static func ground_velocity(horiz: Vector2, target: Vector2, facing: Vector2, walk_speed: float,
		rush_speed: float, rates: Vector4, delta: float) -> Vector2:
	var rate := response_rate(horiz, target, rates)
	if facing != Vector2.ZERO:
		target = steer(target, facing, run_factor(horiz.length(), walk_speed, rush_speed))
	return damp(horiz, target, rate, delta)


static func damp(horiz: Vector2, target: Vector2, rate: float, delta: float) -> Vector2:
	var next := horiz.lerp(target, 1.0 - exp(-rate * delta))
	return target if next.distance_to(target) < SPEED_SNAP else next
