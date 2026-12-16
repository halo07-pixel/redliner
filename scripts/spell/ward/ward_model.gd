class_name WardModel
extends RefCounted
## Số liệu thuần của kết giới Thất Tinh: số layer, lượng hấp thụ chia đều theo layer, thời gian, cung chắn.
## Không có node, test được không cần cảnh. Giá trị là khởi điểm để chỉnh sau khi chơi thử.

const LAYERS: Array[int] = [1, 3, 7]
const ABSORB: Array[float] = [40.0, 90.0, 160.0]
const DURATION: Array[float] = [5.0, 7.0, 9.0]
## Bảy hình ward_0..6; cấp 2 dùng ba hình rải đều, cấp 1 chỉ một hình.
const ART_COUNT := 7
const ART_BY_LEVEL: Array[Array] = [[0], [0, 3, 6], [0, 1, 2, 3, 4, 5, 6]]
## Các layer xếp song song theo chiều sâu, cách nhau đoạn này (mét).
const LAYER_GAP := 0.2
## Chỉ chặn đòn từ cung ±ARC_HALF_DEG độ phía trước (xét trên mặt phẳng ngang).
const ARC_HALF_DEG := 70.0
const PARRY_WINDOW := 0.28
const EPSILON := 0.0001

var level: int = 1
var hp: float = 0.0
var max_hp: float = 0.0
var time_left: float = 0.0
var age: float = 0.0
var parry_enabled: bool = false
var broken: bool = false
var expired: bool = false


func _init(start_level: int = 1, enable_parry: bool = false) -> void:
	parry_enabled = enable_parry
	_fill(start_level)


static func layers_for(lv: int) -> int:
	return LAYERS[clampi(lv, 1, LAYERS.size()) - 1]


static func absorb_for(lv: int) -> float:
	return ABSORB[clampi(lv, 1, ABSORB.size()) - 1]


static func duration_for(lv: int) -> float:
	return DURATION[clampi(lv, 1, DURATION.size()) - 1]


## Lượng hấp thụ của MỘT layer (tổng chia đều).
static func layer_hp_for(lv: int) -> float:
	return absorb_for(lv) / float(layers_for(lv))


## Chỉ số hình ward_N dùng cho từng layer, từ trong ra ngoài.
static func art_indices(lv: int) -> Array[int]:
	var result: Array[int] = []
	result.assign(ART_BY_LEVEL[clampi(lv, 1, ART_BY_LEVEL.size()) - 1])
	return result


## Khoảng lùi về phía sau của layer thứ `slot` (0 = trong cùng, sát người) so với layer trong cùng.
static func layer_depth(slot: int) -> float:
	return LAYER_GAP * float(maxi(slot, 0))


func active() -> bool:
	return not broken and not expired


func remaining_ratio() -> float:
	return clampf(hp / max_hp, 0.0, 1.0) if max_hp > 0.0 else 0.0


## Số layer còn sáng: layer ngoài cùng vỡ trước, mỗi layer vỡ khi lượng hấp thụ còn lại tụt dưới ranh giới của nó.
func layers_left() -> int:
	if not active():
		return 0
	return clampi(ceili(hp / layer_hp_for(level) - EPSILON), 1, layers_for(level))


## Số layer đã vỡ so với tổng `total`.
func layer_broken_count(total: int) -> int:
	return maxi(total - layers_left(), 0)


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
	age += delta
	time_left -= delta
	if time_left <= 0.0:
		time_left = 0.0
		expired = true


## Gia cố bằng rune: chỉ lên cấp, không hạ; đầy lại máu và giờ.
func upgrade(new_level: int) -> void:
	if new_level <= level or not active():
		return
	_fill(new_level)


## Đòn từ hướng `to_source` (vector từ người chơi tới nguồn đòn) có nằm trong cung chắn phía `facing` không.
## Chỉ xét mặt phẳng ngang. Không biết hướng (vector gần 0) thì coi như từ chính diện.
static func arc_blocks(to_source: Vector3, facing: Vector3) -> bool:
	var source := Vector3(to_source.x, 0.0, to_source.z)
	var front := Vector3(facing.x, 0.0, facing.z)
	if source.length() < EPSILON or front.length() < EPSILON:
		return true
	return source.angle_to(front) <= deg_to_rad(ARC_HALF_DEG)


func in_parry_window() -> bool:
	return parry_enabled and active() and age <= PARRY_WINDOW


func _fill(lv: int) -> void:
	level = clampi(lv, 1, LAYERS.size())
	max_hp = absorb_for(level)
	hp = max_hp
	time_left = duration_for(level)
	age = 0.0
