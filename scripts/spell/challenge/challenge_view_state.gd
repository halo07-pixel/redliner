class_name ChallengeViewState
extends RefCounted
## Phần tính toán dùng chung của hiển thị mini game: nốt nào đang hiện, ở đâu. Không chấm điểm.

const MAX_VISIBLE := 3
## Góc hiển thị được dồn lên cung này để nốt không chui xuống đất (dữ liệu nốt giữ nguyên).
const ARC_START := -30.0
const ARC_SPAN := 240.0
const HOLD_SWEEP := 120.0
const DEFAULT_APPROACH := 0.9

var pattern: ChallengePattern
var next_index: int = 0


func begin(value: ChallengePattern) -> void:
	pattern = value
	next_index = 0


func advance(judged_index: int) -> void:
	next_index = judged_index + 1


func clear() -> void:
	pattern = null
	next_index = 0


## Các nốt sắp tới đã bước vào thời gian co vòng.
func visible_indices(elapsed: float) -> Array[int]:
	var indices: Array[int] = []
	if pattern == null:
		return indices
	for i in range(next_index, pattern.notes.size()):
		if indices.size() >= MAX_VISIBLE or pattern.notes[i].time - elapsed > _approach() + 0.001:
			break
		indices.append(i)
	return indices


## 0 = vòng vừa hiện, 1 = đúng lúc phải bấm.
func approach_ratio(index: int, elapsed: float) -> float:
	return clampf(1.0 - (pattern.notes[index].time - elapsed) / _approach(), 0.0, 1.0)


func _approach() -> float:
	return pattern.approach_time if pattern.approach_time > 0.0 else DEFAULT_APPROACH


static func display_angle(degrees: float) -> float:
	return ARC_START + fposmod(degrees, 360.0) / 360.0 * ARC_SPAN


## Cung của nốt HOLD: x = góc đầu, y = độ quét (dấu cho biết chiều), luôn hướng lên đỉnh vòng.
static func hold_arc(shown_angle: float) -> Vector2:
	return Vector2(shown_angle, HOLD_SWEEP if shown_angle < 90.0 else -HOLD_SWEEP)
