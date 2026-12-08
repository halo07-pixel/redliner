class_name WardModel
extends RefCounted
## Số liệu thuần của kết giới Thất Tinh: số tầng vòng, lượng hấp thụ, thời gian, phần sát thương dư khi vỡ.
## Không có node, test được không cần cảnh. Giá trị là khởi điểm để chỉnh sau khi chơi thử.

const LAYERS: Array[int] = [3, 5, 7]
const ABSORB: Array[float] = [40.0, 90.0, 160.0]
const DURATION: Array[float] = [5.0, 7.0, 9.0]

var level: int = 1
var hp: float = 0.0
var max_hp: float = 0.0
var time_left: float = 0.0
var broken: bool = false
var expired: bool = false


func _init(start_level: int = 1) -> void:
	_fill(start_level)


static func layers_for(lv: int) -> int:
	return LAYERS[clampi(lv, 1, LAYERS.size()) - 1]


static func absorb_for(lv: int) -> float:
	return ABSORB[clampi(lv, 1, ABSORB.size()) - 1]


static func duration_for(lv: int) -> float:
	return DURATION[clampi(lv, 1, DURATION.size()) - 1]


func active() -> bool:
	return not broken and not expired


func remaining_ratio() -> float:
	return clampf(hp / max_hp, 0.0, 1.0) if max_hp > 0.0 else 0.0


## Số tầng còn sáng: tụt dần theo lượng hấp thụ còn lại.
func layers_left() -> int:
	if not active():
		return 0
	return maxi(1, ceili(layers_for(level) * remaining_ratio() - 0.0001))


## Nhận `damage`, trả về phần dư đi xuyên qua (0 nếu hấp thụ trọn).
func absorb(damage: float) -> float:
	if not active() or damage <= 0.0:
		return maxf(damage, 0.0)
	if damage < hp:
		hp -= damage
		return 0.0
	var overflow := damage - hp
	hp = 0.0
	broken = true
	return overflow


func tick(delta: float) -> void:
	if not active():
		return
	time_left -= delta
	if time_left <= 0.0:
		time_left = 0.0
		expired = true


## Gia cố bằng rune: chỉ lên cấp, không hạ; đầy lại máu và giờ.
func upgrade(new_level: int) -> void:
	if new_level <= level or not active():
		return
	_fill(new_level)


## Còn kết giới thì nhân vật không bị đẩy lùi, không giật animation.
func knockback_blocked() -> bool:
	return active()


func _fill(lv: int) -> void:
	level = clampi(lv, 1, LAYERS.size())
	max_hp = absorb_for(level)
	hp = max_hp
	time_left = duration_for(level)
