class_name FlightFeel
extends RefCounted
## Hàm thuần cho cảm giác tốc độ khi bay: FOV theo tốc độ thật, camera bị bỏ lại, trần FOV,
## cường độ hiệu ứng, chập chờn khi sắp hết giờ, vệt xoắn quanh người.
## Không đụng node, không đọc Input; FlightFx lấy vận tốc thật rồi gọi các hàm này.

# ---------------------------------------------------------------- FOV
## (tốc độ m/s, độ FOV cộng thêm). Nội suy tuyến tính; vượt mốc cuối thì giữ nguyên.
## 9 m/s = bay ngang, 14 = giữ Q, 18 = đỉnh cú lướt.
const FOV_CURVE: Array[Vector2] = [
	Vector2(0.0, 0.0), Vector2(9.0, 6.0), Vector2(14.0, 16.0), Vector2(18.0, 24.0)]
## Trần / sàn của tổng FOV cuối cùng (độ), gồm cả FOV gốc, nước rút, zoom điện ảnh, rung.
const FOV_TOTAL_MAX := 100.0
const FOV_TOTAL_MIN := 30.0
## Tốc độ bám theo (1/s): giãn nhanh, hạ chậm hơn.
const FOV_RATE_UP := 9.0
const FOV_RATE_DOWN := 4.0

# ---------------------------------------------------------------- camera bị bỏ lại
## Camera lùi thêm tối đa LAG_MAX mét khi đạt LAG_FULL_SPEED, cộng vào độ dài tay đòn (không đụng con lăn).
const LAG_MAX := 1.5
const LAG_FULL_SPEED := 14.0
const LAG_RATE_UP := 5.0
const LAG_RATE_DOWN := 3.0
## Cú lướt giật camera lùi thêm DASH_KICK mét rồi đuổi kịp: hằng số thời gian 0,1 s (~0,3 s còn 5%).
const DASH_KICK := 0.8
const DASH_KICK_TIME := 0.1
const LAG_TOTAL_MAX := 2.2

# ---------------------------------------------------------------- cường độ hiệu ứng
## Cường độ 0..1 (vạch tốc độ, vignette, tiếng gió): 0 khi dưới INTENSITY_FROM, 1 từ INTENSITY_FULL.
const INTENSITY_FROM := 3.0
const INTENSITY_FULL := 18.0
const INTENSITY_RATE_UP := 6.0
const INTENSITY_RATE_DOWN := 3.0

# ---------------------------------------------------------------- bụi sát đất, vệt nóng
## Dưới độ cao này (m, đo bằng tia xuống) bay là cuốn bụi thành rãnh phía sau; dưới tốc độ MIN thì không.
const GROUND_DUST_HEIGHT := 3.0
const GROUND_DUST_MIN_SPEED := 4.0
const GROUND_DUST_FULL_SPEED := 14.0

# ---------------------------------------------------------------- camera nghiêng theo hướng rẽ
## Camera nghiêng tối đa ROLL_MAX_DEG độ khi vận tốc ngang đạt mốc đầy (FlightPose.SIDE_FULL_SPEED).
## Dấu dương = rẽ phải. Giá trị đoán, chỉnh theo mắt.
const ROLL_MAX_DEG := 12.0
const ROLL_RATE_UP := 5.0
const ROLL_RATE_DOWN := 4.0
## Dưới mức này (độ) FlightFx coi như đã thẳng lại và ngủ.
const ROLL_SETTLE := 0.01

# ---------------------------------------------------------------- bóng đổ dưới chân
## Bóng hiện khi mặt đất cách chân dưới SHADOW_MAX_HEIGHT mét; càng cao càng mờ và to.
const SHADOW_MAX_HEIGHT := 15.0
const SHADOW_ALPHA_NEAR := 0.55
const SHADOW_RADIUS_NEAR := 0.5
const SHADOW_RADIUS_FAR := 2.5

# ---------------------------------------------------------------- vòng lõm trên đất
## Chỉ đặt vòng lõm khi cú lướt xuất phát dưới độ cao này (m). Mờ dần hết trong DENT_LIFETIME giây;
## tối đa DENT_MAX vòng cùng tồn tại.
const DENT_MAX_HEIGHT := 3.0
const DENT_LIFETIME := 3.0
const DENT_MAX := 6

# ---------------------------------------------------------------- sắp hết giờ bay
const FLICKER_TIME := 2.0
const FLICKER_HZ := 9.0
const FLICKER_LOW := 0.3


## FOV cộng thêm (độ) theo tốc độ thật (m/s).
static func fov_for_speed(speed: float) -> float:
	var s := maxf(speed, 0.0)
	for i in range(1, FOV_CURVE.size()):
		var from := FOV_CURVE[i - 1]
		var to := FOV_CURVE[i]
		if s <= to.x:
			return lerpf(from.y, to.y, inverse_lerp(from.x, to.x, s))
	return FOV_CURVE[FOV_CURVE.size() - 1].y


## Tổng FOV cuối cùng, có trần để lướt + zoom bắn phép + rung không vượt quá.
static func total_fov(base: float, boost: float, zoom: float, speed_fov: float, shake_punch: float) -> float:
	return clampf(base + boost + zoom + speed_fov + shake_punch, FOV_TOTAL_MIN, FOV_TOTAL_MAX)


## Độ lùi camera (m) cần có ở tốc độ này, trước khi cộng cú giật của lướt.
static func lag_for_speed(speed: float) -> float:
	return LAG_MAX * clampf(speed / LAG_FULL_SPEED, 0.0, 1.0)


## Tổng độ lùi cộng vào tay đòn camera.
static func camera_back(lag: float, kick: float) -> float:
	return clampf(lag + kick, 0.0, LAG_TOTAL_MAX)


## Cú giật của lướt tắt dần theo thời gian.
static func decay_kick(kick: float, delta: float) -> float:
	return kick * exp(-delta / DASH_KICK_TIME)


static func intensity_for_speed(speed: float) -> float:
	return clampf(inverse_lerp(INTENSITY_FROM, INTENSITY_FULL, speed), 0.0, 1.0)


## Tiến `current` về `target`: tốc độ `rate_up` khi tăng, `rate_down` khi giảm (1/s); độc lập tốc độ khung.
static func follow(current: float, target: float, rate_up: float, rate_down: float, delta: float) -> float:
	var rate := rate_up if target > current else rate_down
	return lerpf(current, target, 1.0 - exp(-rate * delta))


## Lượng bụi cuốn lên 0..1: nhiều hơn khi càng sát đất và càng nhanh. height < 0 = không có mặt đất bên dưới.
static func ground_dust_rate(height: float, speed: float) -> float:
	if height < 0.0 or height >= GROUND_DUST_HEIGHT or speed < GROUND_DUST_MIN_SPEED:
		return 0.0
	var closeness := 1.0 - height / GROUND_DUST_HEIGHT
	return clampf(closeness * clampf(speed / GROUND_DUST_FULL_SPEED, 0.0, 1.0), 0.0, 1.0)


## Độ nghiêng camera (độ) theo vận tốc ngang cục bộ (m/s, dương = sang phải). `full_speed` là mốc nghiêng tối đa.
static func roll_for(side_speed_local: float, full_speed: float) -> float:
	if full_speed <= 0.0:
		return 0.0
	return clampf(side_speed_local / full_speed, -1.0, 1.0) * ROLL_MAX_DEG


## Bóng dưới chân: Vector2(độ đậm 0..1, bán kính m). Vector2.ZERO = không vẽ bóng
## (height < 0 là không có mặt đất bên dưới, hoặc cao quá SHADOW_MAX_HEIGHT).
static func shadow_params(height: float) -> Vector2:
	if height < 0.0 or height >= SHADOW_MAX_HEIGHT:
		return Vector2.ZERO
	var t := height / SHADOW_MAX_HEIGHT
	return Vector2(SHADOW_ALPHA_NEAR * (1.0 - t), lerpf(SHADOW_RADIUS_NEAR, SHADOW_RADIUS_FAR, t))


## Có nên để lại vòng lõm khi sự kiện (lướt) xảy ra ở độ cao này không.
static func dent_wanted(height: float) -> bool:
	return height >= 0.0 and height < DENT_MAX_HEIGHT


## Độ đậm 0..1 của vòng lõm theo tuổi (giây): mờ tuyến tính hết sau DENT_LIFETIME.
static func dent_alpha(age: float) -> float:
	return clampf(1.0 - age / DENT_LIFETIME, 0.0, 1.0)


## Mức chuyển màu vệt điện sang cam theo vạch nhiệt (spam Q): 0 = màu gốc, 1 = cam hoàn toàn.
static func heat_blend(stacks: float) -> float:
	return clampf(stacks / FlightController.MAX_HEAT, 0.0, 1.0)


## Độ sáng (0..1) của vệt điện: còn trên FLICKER_TIME giây thì sáng đều, sau đó chập chờn.
static func flicker_alpha(time_left: float, clock: float) -> float:
	if time_left > FLICKER_TIME:
		return 1.0
	return FLICKER_LOW if fmod(absf(clock) * FLICKER_HZ, 1.0) < 0.5 else 1.0


## Điểm trên vòng tròn bán kính `radius` vuông góc với hướng bay `forward`, tại góc `angle`.
static func spiral_offset(angle: float, forward: Vector3, radius: float) -> Vector3:
	var axis := forward.normalized()
	if axis.length_squared() < 0.5:  # Vector3.ZERO.normalized() trả về ZERO
		axis = Vector3.FORWARD
	var side := axis.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = axis.cross(Vector3.RIGHT)
	side = side.normalized()
	var lift := side.cross(axis).normalized()
	return (side * cos(angle) + lift * sin(angle)) * radius
