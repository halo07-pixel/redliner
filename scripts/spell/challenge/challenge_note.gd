class_name ChallengeNote
extends Resource
## Một nốt của mini game nhập nhịp. Thời gian tính bằng giây từ lúc bắt đầu lượt.

enum Type { TAP, HOLD, MASH }

@export var type: Type = Type.TAP
## Phím theo `physical_keycode`.
@export var key: int = KEY_NONE
## Phím thứ hai, chỉ dùng cho MASH (bấm luân phiên với `key`).
@export var alt_key: int = KEY_NONE
## Thời điểm phải bấm.
@export var time: float = 0.0
## HOLD: giữ bao lâu. MASH: khoảng thời gian được bấm. TAP: 0.
@export var duration: float = 0.0
## MASH: số lần bấm luân phiên cần đạt.
@export var press_count: int = 0
## Lớp vòng phép (0 = ngoài cùng).
@export var ring: int = 0
## Vị trí trên vòng, tính bằng độ.
@export var angle: float = 0.0


func end_time() -> float:
	return time + duration
