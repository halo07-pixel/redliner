class_name ImpactTier
extends RefCounted
## Bảng ba mức tác động (nhẹ / vừa / nặng) dùng chung cho phản hồi khi đánh trúng boss:
## hit-stop, rung camera, chớp trắng và giật lùi. Chỉnh cảm giác ở MỘT chỗ này.
## Chỉ là dữ liệu + hàm tra cứu, không có trạng thái và không chạm vào logic game.

enum Level { LIGHT, MEDIUM, HEAVY }

## Sát thương tối thiểu để vào mức vừa / nặng (dưới MEDIUM_FROM là nhẹ).
const MEDIUM_FROM := 15.0
const HEAVY_FROM := 30.0

## Mỗi mức: hit_stop = (time_scale, giây THỰC), shake = (độ lệch đỉnh m, giây),
## flash = độ sáng chớp trắng 0..1, knockback = vận tốc giật lùi (m/s).
const TABLE := {
	Level.LIGHT: {"hit_stop": Vector2(0.1, 0.04), "shake": Vector2(0.012, 0.15), "flash": 0.45, "knockback": 1.2},
	Level.MEDIUM: {"hit_stop": Vector2(0.1, 0.07), "shake": Vector2(0.025, 0.2), "flash": 0.7, "knockback": 2.2},
	Level.HEAVY: {"hit_stop": Vector2(0.08, 0.12), "shake": Vector2(0.05, 0.3), "flash": 1.0, "knockback": 3.5},
}


static func level_for(damage: float) -> Level:
	if damage >= HEAVY_FROM:
		return Level.HEAVY
	if damage >= MEDIUM_FROM:
		return Level.MEDIUM
	return Level.LIGHT


static func for_damage(damage: float) -> Dictionary:
	return TABLE[level_for(damage)]
