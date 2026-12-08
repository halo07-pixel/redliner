class_name ChallengeProfile
extends Resource
## Độ khó mini game theo tầng phép. Chỉ đọc lúc chạy.

## Mỗi chữ sống bao lâu (giây); tắt hẳn mà chưa bấm thì phép hỏng.
@export var glyph_lifetime: float = 1.6

@export_group("Cấp theo tốc độ")
## Thời gian bấm trung bình (phần của `glyph_lifetime`) tối đa để đạt cấp 3 và cấp 2.
@export var level3_ratio: float = 0.35
@export var level2_ratio: float = 0.65
## Từ số lỗi này trở lên thì tối đa cấp 1.
@export var mistakes_cap: int = 3

@export_group("Phạt")
## Mỗi lần bấm nhầm, chữ đang hiện mất bấy nhiêu phần của `glyph_lifetime`.
@export var mistake_penalty: float = 0.3
## Phép hỏng: hồi chiêu nhân lên và khóa thi triển (M5 dùng).
@export var fizzle_cooldown_multiplier: float = 2.0
@export var fizzle_lock_time: float = 0.5
