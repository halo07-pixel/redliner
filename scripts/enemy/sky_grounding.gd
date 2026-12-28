class_name SkyGrounding
extends RefCounted
## Đếm số nhát nhảy chém trúng Thiên Khôi khi đang bay; đủ HITS_REQUIRED thì ép rơi xuống đất trong GROUND_DURATION.

const HITS_REQUIRED := 2
const GROUND_DURATION := 3.0
const RESET_TIME := 12.0

var hits: int = 0
var _since_last: float = 0.0


func tick(delta: float) -> void:
	if hits <= 0:
		return
	_since_last += delta
	if _since_last >= RESET_TIME:
		reset()


func register_hit(is_sky_aerial: bool) -> float:
	if not is_sky_aerial:
		return 0.0
	hits += 1
	_since_last = 0.0
	if hits >= HITS_REQUIRED:
		hits = 0
		return GROUND_DURATION
	return 0.0


func reset() -> void:
	hits = 0
	_since_last = 0.0
