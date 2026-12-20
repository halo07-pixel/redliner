class_name FeedbackGate
extends RefCounted
## Gom các lần kích phản hồi (hit-stop, rung, tia lửa) rơi trong một cửa sổ ngắn thành MỘT lần.
## Lần đầu mở cửa sổ; trong cửa sổ chỉ cho qua lần MẠNH HƠN mọi lần đã qua (không gia hạn cửa sổ).
## Chỉ dùng ở phía FX, không đổi gameplay. Đồng hồ là khung vật lý nên tái lập được khi test.

const DEFAULT_WINDOW := 0.12  # giây

var window: float
var accepted: int = 0
var dropped: int = 0
var _open_until: float = -INF
var _strength: float = 0.0


func _init(p_window: float = DEFAULT_WINDOW) -> void:
	window = p_window


## `now` tính bằng giây (xem `now_seconds`), `strength` thường là lượng sát thương.
func allow(now: float, strength: float) -> bool:
	if now >= _open_until:
		_open_until = now + window
		_strength = strength
		accepted += 1
		return true
	if strength > _strength:
		_strength = strength
		accepted += 1
		return true
	dropped += 1
	return false


func reset() -> void:
	_open_until = -INF
	_strength = 0.0
	accepted = 0
	dropped = 0


static func now_seconds() -> float:
	return float(Engine.get_physics_frames()) / float(maxi(Engine.physics_ticks_per_second, 1))
