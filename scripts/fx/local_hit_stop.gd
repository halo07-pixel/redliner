class_name LocalHitStop
extends RefCounted
## Quản lý thời gian khựng cục bộ và rung lắc nhẹ trên node hình ảnh, không chạm Engine.time_scale.

const JITTER := 0.025

var left: float = 0.0
var scale: float = 1.0
var _rest_pos: Vector3 = Vector3.ZERO


func bind_visual(visual: Node3D) -> void:
	_rest_pos = visual.position if visual else Vector3.ZERO


func trigger(duration: float, p_scale: float) -> void:
	if duration <= 0.0:
		return
	left = maxf(left, duration)
	scale = clampf(p_scale, 0.0, 1.0)


func step(delta: float, visual: Node3D) -> float:
	if left <= 0.0:
		return delta
	left = maxf(left - delta, 0.0)
	if visual:
		visual.position = _rest_pos + (Vector3(
			randf_range(-JITTER, JITTER), 0.0, randf_range(-JITTER, JITTER)) if left > 0.0 else Vector3.ZERO)
	return delta * scale
