class_name ChallengePattern
extends Resource
## Một lượt nhập: danh sách nốt (theo thứ tự thời gian) và thông số chấm điểm. Chỉ đọc lúc chạy.

@export var notes: Array[ChallengeNote] = []
## Bộ phím được tính khi chấm. Rỗng = bộ mặc định của `KeyPool`.
@export var keys: PackedInt32Array = PackedInt32Array()
## Vòng co lại trong bao lâu trước thời điểm bấm (phần hiển thị dùng).
@export var approach_time: float = 0.9

@export_group("Khung chấm (giây, mỗi phía)")
@export var perfect_window: float = 0.06
@export var good_window: float = 0.12
## Bấm lệch trong khung này nhưng ngoài Good thì MISS; ngoài khung này là phím lạc.
@export var miss_window: float = 0.18

@export_group("Điểm")
## Trừ vào độ chính xác mỗi lần bấm phím lạc.
@export var stray_penalty: float = 0.05
## MASH đạt tỉ lệ này (chưa đủ số lần) thì được GOOD.
@export var mash_good_ratio: float = 0.7
## Độ chính xác dưới mức này là FIZZLE (cấp 0).
@export var fizzle_below: float = 0.35
@export var level2_at: float = 0.6
@export var level3_at: float = 0.85
