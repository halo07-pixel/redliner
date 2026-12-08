class_name ChallengeResult
extends RefCounted
## Kết quả một lượt gõ chuỗi.

## 0 = hỏng, 1..3 = cấp phép.
var level: int = 0
var mistakes: int = 0
## Số chữ đã gõ đúng và độ dài chuỗi.
var typed: int = 0
var total: int = 0
## Thời gian bấm trung bình, tính theo phần của `glyph_lifetime` (0..1).
var average_ratio: float = 0.0
