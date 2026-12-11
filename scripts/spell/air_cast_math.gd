class_name AirCastMath
extends RefCounted
## Toán thuần của vòng phép cổ tay khi thi triển lúc đang bay (phương án A). Không đụng node:
## AirCastRig lấy trạng thái từ SpellCaster rồi hỏi các hàm này vị trí, cỡ, tốc độ quay, độ sáng của
## từng vòng. Hệ trục: gốc ở tâm nắm tay cầm gậy (Socket_HandRight), +Y chạy dọc thân gậy ra đầu gậy.
## Hằng số chỉ là điểm khởi đầu để chỉnh khi chơi thử (chưa xem được bằng mắt trong phiên viết).

const RING_COUNT := 4
## Từ cấp 2 trở lên có thêm vòng thứ tư.
const BASE_RINGS := 3
const EXTRA_RING_LEVEL := 2

## Bán kính khi nghỉ (m): 12-25 cm quanh bàn tay.
const RADII: Array[float] = [0.12, 0.17, 0.21, 0.25]
## Độ cao dọc thân gậy tính từ tâm nắm (m).
const HEIGHTS: Array[float] = [0.0, 0.07, 0.14, 0.21]
## Tốc độ quay (độ/giây), xen kẽ chiều.
const SPIN_DEG: Array[float] = [90.0, -130.0, 170.0, -210.0]

## Gồng: bán kính còn lại và độ cao còn lại khi gồng hết cỡ (siết sát vào gậy).
const SQUEEZE_RADIUS := 0.55
const SQUEEZE_HEIGHT := 0.6
const SPIN_CHARGE_GAIN := 1.5  # quay nhanh thêm tối đa 150% khi gồng
const SPIN_BEAT_GAIN := 2.5  # và thêm 250% ngay sau mỗi chữ đúng (tắt dần)

## Độ dài thân gậy tới đầu gậy (m): gậy ngắn baton.tscn có chỏm cầu ở y = 0,45.
const WAND_TIP := 0.48
const FUNNEL_SPACING := 0.07
## Phễu lúc bắn: vòng càng gần đầu gậy càng nhỏ (miệng phễu hướng ra đầu gậy).
const FUNNEL_RADII: Array[float] = [0.20, 0.16, 0.12, 0.08]

const BASE_INTENSITY := 0.9
const CHARGE_INTENSITY := 0.9
const FLASH_INTENSITY := 1.8
const APPEAR_TIME := 0.3
const APPEAR_MIN_SCALE := 0.35
const VISIBLE_EPSILON := 0.001


## Trạng thái tức thời của cả bộ vòng; tất cả 0..1 trừ level.
class State:
	extends RefCounted
	## Mọc ra (0 = chưa, 1 = đủ).
	var appear: float = 0.0
	## Còn lại sau khi tan (1 = nguyên, 0 = tan hết).
	var fade: float = 1.0
	var charge: float = 0.0
	var level: int = 1
	## Phễu lúc bắn: 0 = quanh tay, 1 = dồn ra đầu gậy.
	var funnel: float = 0.0
	## Quay nhanh thêm sau mỗi chữ đúng, tắt dần.
	var spin_boost: float = 0.0
	## Độ sáng bừng từng vòng khi đến lượt chữ đúng, tắt dần.
	var flash: Array[float] = [0.0, 0.0, 0.0, 0.0]
	## Vòng thứ tư mọc dần sau khi lên cấp.
	var extra: float = 0.0


static func ring_count(level: int) -> int:
	return RING_COUNT if level >= EXTRA_RING_LEVEL else BASE_RINGS


## Chữ đúng thứ `beat_index` (từ 0) làm vòng nào bừng sáng: lần lượt từng vòng.
static func ring_for_beat(beat_index: int, count: int) -> int:
	return posmod(maxi(beat_index, 0), maxi(count, 1))


## 0..1 theo thời gian từ lúc bắt đầu thi triển.
static func appear_for_time(t: float) -> float:
	return smoothstep(0.0, APPEAR_TIME, t)


static func radius(i: int, s: State) -> float:
	var r := RADII[i] * lerpf(1.0, SQUEEZE_RADIUS, clampf(s.charge, 0.0, 1.0))
	r = lerpf(r, FUNNEL_RADII[i], clampf(s.funnel, 0.0, 1.0))
	return r * (APPEAR_MIN_SCALE + (1.0 - APPEAR_MIN_SCALE) * clampf(s.appear, 0.0, 1.0))


static func height(i: int, s: State) -> float:
	var h := HEIGHTS[i] * lerpf(1.0, SQUEEZE_HEIGHT, clampf(s.charge, 0.0, 1.0))
	var count := ring_count(s.level)
	var tip := WAND_TIP - FUNNEL_SPACING * float(count - 1 - i)
	return lerpf(h, tip, clampf(s.funnel, 0.0, 1.0))


## Độ/giây (có dấu): xen kẽ chiều giữa các vòng, nhanh dần khi gồng và sau mỗi chữ đúng.
static func spin_speed(i: int, s: State) -> float:
	var boost := 1.0 + SPIN_CHARGE_GAIN * clampf(s.charge, 0.0, 1.0) + SPIN_BEAT_GAIN * clampf(s.spin_boost, 0.0, 1.0)
	return SPIN_DEG[i] * boost


static func intensity(i: int, s: State) -> float:
	var base := BASE_INTENSITY + CHARGE_INTENSITY * clampf(s.charge, 0.0, 1.0) + FLASH_INTENSITY * clampf(s.flash[i], 0.0, 1.0)
	var value := base * clampf(s.appear, 0.0, 1.0) * clampf(s.fade, 0.0, 1.0)
	if i >= BASE_RINGS:
		value *= clampf(s.extra, 0.0, 1.0)
	return value


static func ring_visible(i: int, s: State) -> bool:
	if i >= ring_count(s.level):
		return false
	if i >= BASE_RINGS and s.extra <= VISIBLE_EPSILON:
		return false
	return s.appear > VISIBLE_EPSILON and s.fade > VISIBLE_EPSILON
