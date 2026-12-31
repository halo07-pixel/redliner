class_name LocalHitStop
extends RefCounted
## Quản lý thời gian khựng cục bộ và rung lắc nhẹ trên node hình ảnh, không chạm Engine.time_scale.
## Có thêm kênh làm chậm kéo dài (né hoàn hảo) chạy song song: đòn trúng trong lúc chậm vẫn khựng
## đúng thời lượng của nó rồi quay lại chậm, không biến cả quãng chậm thành đứng hình.

const JITTER := 0.025

var left: float = 0.0
var scale: float = 1.0
var slow_left: float = 0.0
var slow_scale: float = 1.0
var _rest_pos: Vector3 = Vector3.ZERO


func bind_visual(visual: Node3D) -> void:
	_rest_pos = visual.position if visual else Vector3.ZERO


func trigger(duration: float, p_scale: float) -> void:
	if duration <= 0.0:
		return
	left = maxf(left, duration)
	scale = clampf(p_scale, 0.0, 1.0)


func slow(duration: float, p_scale: float) -> void:
	if duration <= 0.0:
		return
	slow_left = maxf(slow_left, duration)
	slow_scale = clampf(p_scale, 0.0, 1.0)


## Đang khựng hoặc đang chậm.
func active() -> bool:
	return left > 0.0 or slow_left > 0.0


## Tỉ lệ tốc độ hiện tại (1 = bình thường): lấy cái chậm hơn giữa khựng và làm chậm.
func current_scale() -> float:
	var value := slow_scale if slow_left > 0.0 else 1.0
	return minf(value, scale) if left > 0.0 else value


func step(delta: float, visual: Node3D) -> float:
	if not active():
		return delta
	var speed := current_scale()
	slow_left = maxf(slow_left - delta, 0.0)
	if left > 0.0:  # chỉ cú khựng mới rung; làm chậm thì mượt
		left = maxf(left - delta, 0.0)
		if visual:
			visual.position = _rest_pos + (Vector3(
				randf_range(-JITTER, JITTER), 0.0, randf_range(-JITTER, JITTER)) if left > 0.0 else Vector3.ZERO)
	return delta * speed
