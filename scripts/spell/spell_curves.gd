class_name SpellCurves
extends RefCounted
## Các đường cong easing dùng cho hoạt ảnh vòng phép (hàm thuần, kiểm thử được).


## Tiến độ 0..1 của đoạn [start, start + duration] tại thời điểm t.
static func segment(t: float, start: float, duration: float) -> float:
	if duration <= 0.0:
		return 1.0 if t >= start else 0.0
	return clampf((t - start) / duration, 0.0, 1.0)


static func ease_out_cubic(x: float) -> float:
	var k := 1.0 - clampf(x, 0.0, 1.0)
	return 1.0 - k * k * k


static func ease_in_cubic(x: float) -> float:
	var k := clampf(x, 0.0, 1.0)
	return k * k * k


static func ease_in_out(x: float) -> float:
	var k := clampf(x, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)


## Vọt quá 1 một chút rồi về 1 (cảm giác "bung ra có lực").
static func ease_out_back(x: float, overshoot: float = 1.70158) -> float:
	var k := clampf(x, 0.0, 1.0) - 1.0
	return 1.0 + (overshoot + 1.0) * k * k * k + overshoot * k * k


## Xung ngắn: 0 -> 1 rất nhanh rồi tắt dần về 0 (x = thời gian từ lúc kích, tính bằng giây).
static func decay_pulse(x: float, rate: float = 6.0) -> float:
	if x < 0.0:
		return 0.0
	return exp(-x * rate)
