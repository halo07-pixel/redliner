class_name ChallengeProfile
extends Resource
## Tham số sinh một pattern theo tầng phép. Chỉ đọc lúc chạy.

@export_group("Số nốt và nhịp")
@export var note_count_min: int = 2
@export var note_count_max: int = 3
## Khoảng nghỉ từ cuối nốt trước tới nốt sau, đổi dần từ đầu tới cuối lượt.
@export var interval_start: float = 0.7
@export var interval_end: float = 0.7
@export var approach_time: float = 0.9
@export var ring_count: int = 1

@export_group("HOLD và MASH")
@export var hold_count: int = 0
@export var hold_duration_min: float = 0.5
@export var hold_duration_max: float = 0.8
@export var mash_count: int = 0
@export var mash_duration: float = 1.2
@export var mash_presses: int = 6

@export_group("Chấm điểm")
@export var perfect_window: float = 0.06
@export var good_window: float = 0.12
@export var miss_window: float = 0.18
@export var stray_penalty: float = 0.05
@export var mash_good_ratio: float = 0.7
@export var fizzle_below: float = 0.35
@export var level2_at: float = 0.6
@export var level3_at: float = 0.85
