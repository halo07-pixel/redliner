class_name WallImpactTier
extends RefCounted
## Bảng bậc cho cú bay đâm tường (Phong Thăng), tra theo thành phần pháp tuyến v_n (m/s).
## Chỉ là dữ liệu + hàm tra cứu, giống `ImpactTier`: chỉnh cảm giác ở MỘT chỗ này.
## Phản ứng vật lý (trượt/nảy) vẫn do `Player` quyết (`FLIGHT_WALL_IMPACT_MIN`/`BOUNCE_MIN`).

enum Level { LIGHT, MEDIUM, HEAVY, CRASH }

## Dưới ngưỡng này không có hiệu ứng nào (trước đây là 10.5).
const MIN_SPEED := 8.0
const MEDIUM_FROM := 10.5
const HEAVY_FROM := 13.0
const CRASH_FROM := 16.0

## hit_stop: giây THỰC người chơi đứng khựng (cục bộ, không chạm Engine.time_scale).
## shake: (độ lệch đỉnh m, giây). chips: số mảnh đá văng khỏi tường.
## dust / sparks: tỉ lệ `amount_ratio` (0..1) của chùm hạt dựng sẵn ở mức tối đa.
## dust_scale: nhân kích thước hạt bụi.
const TABLE := {
	Level.LIGHT: {"hit_stop": 0.0, "shake": Vector2(0.025, 0.18), "chips": 3,
		"dust": 0.5, "dust_scale": 0.8, "sparks": 0.3, "power": 0.6},
	Level.MEDIUM: {"hit_stop": 0.04, "shake": Vector2(0.05, 0.28), "chips": 6,
		"dust": 0.75, "dust_scale": 1.0, "sparks": 0.6, "power": 0.85},
	Level.HEAVY: {"hit_stop": 0.07, "shake": Vector2(0.075, 0.38), "chips": 9,
		"dust": 1.0, "dust_scale": 1.0, "sparks": 1.0, "power": 1.1},
	Level.CRASH: {"hit_stop": 0.10, "shake": Vector2(0.10, 0.50), "chips": 12,
		"dust": 1.0, "dust_scale": 1.4, "sparks": 1.0, "power": 1.4},
}


## -1 nếu chưa đủ để có hiệu ứng.
static func level_for(impact_speed: float) -> int:
	if impact_speed >= CRASH_FROM:
		return Level.CRASH
	if impact_speed >= HEAVY_FROM:
		return Level.HEAVY
	if impact_speed >= MEDIUM_FROM:
		return Level.MEDIUM
	if impact_speed >= MIN_SPEED:
		return Level.LIGHT
	return -1


## Dictionary của bậc (kèm khóa "level"); rỗng nếu dưới `MIN_SPEED`.
static func for_speed(impact_speed: float) -> Dictionary:
	var level := level_for(impact_speed)
	if level < 0:
		return {}
	var row: Dictionary = (TABLE[level] as Dictionary).duplicate()
	row["level"] = level
	return row
