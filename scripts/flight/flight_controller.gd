class_name FlightController
extends Node
## Luật của phép bay: thời gian, hút mana, nhiệt và giá lướt, gia hạn, lý do kết thúc.
## Không đụng vật lý (player.gd + FlightMotion lo) và không biết giao diện (chỉ phát signal).

enum Reason { TIMEOUT, NO_MANA, LANDED, TOGGLED, INTERRUPTED, DEAD }

## Thời gian bay (giây) theo cấp gõ 1/2/3.
const DURATIONS: Array[float] = [12.0, 16.0, 20.0]
const TAKEOFF_MANA_COST := 10.0
const HOVER_DRAIN := 4.0
## Tăng tốc (giữ Q): tổng mana/s giảm dần từ START xuống END trong RAMP giây.
const BOOST_DRAIN_START := 14.0
const BOOST_DRAIN_END := 8.0
const BOOST_DRAIN_RAMP := 2.0
const DASH_BASE_COST := 8.0
const DASH_COST_PER_HEAT := 4.0
const DASH_MIN_INTERVAL := 0.3
## Gia hạn: còn từng này phần thời gian thì phải gõ chuỗi; cấp 3 cộng nhiều hơn.
const SUSTAIN_THRESHOLD := 0.35
const SUSTAIN_SEQUENCE := "VBG"
const SUSTAIN_BONUS_TOP := 16.0
const SUSTAIN_BONUS := 10.0
const SUSTAIN_RETRY := 1.0
const MAX_TIME := 20.0
const MAX_HEAT := 4.0
const HEAT_COOL_TIME := 1.5
const _EPSILON := 0.001

signal started(duration: float)
signal time_changed(left: float, total: float)
signal ended(reason: int)
## Tới ngưỡng gia hạn (đúng một lần mỗi chu kỳ), và vừa được cộng `seconds` giây.
signal sustain_requested
signal extended(seconds: float)
signal dashed
## Số vạch nhiệt còn lại (có phần lẻ đang nguội).
signal heat_changed(stacks: float)
## Không lướt được: lý do bằng tiếng Việt.
signal denied(reason: String)

@export var mana: Mana
@export var health: Health
## Lượt gõ gia hạn riêng (chỉ dùng khi `timed_mode = true`). Không gán thì không gia hạn.
@export var sustain: CastChallenge
@export var sustain_profile: ChallengeProfile
## Mặc định false: bay tự do trừ mana liên tục, không hết giờ và không gõ gia hạn VBG.
@export var timed_mode: bool = false

var time_left: float = 0.0
var duration: float = 0.0
var heat: float = 0.0

var _flying: bool = false
var _dash_wait: float = 0.0
var _boosting: bool = false
var _boost_time: float = 0.0
var _sustaining: bool = false
var _sustain_requested: bool = false
var _retry_left: float = 0.0
## Túi đồ đang mở: không cho gõ gia hạn.
var _blocked: bool = false
## Đang thi triển phép khác: hoãn chuỗi gia hạn.
var _casting: bool = false


func _ready() -> void:
	if health:
		health.died.connect(func() -> void: stop(Reason.DEAD))
		health.damaged.connect(func(_amount: float, _source: Node) -> void: _interrupt_sustain())
	if sustain:
		sustain.finished.connect(_on_sustain_finished)


## Menu tạm dừng không dừng đồng hồ thực của mini game, nên phải hủy lượt gõ.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_interrupt_sustain()


## Nối với `opened` của InventoryUI.
func set_blocked(value: bool) -> void:
	_blocked = value
	if value:
		_interrupt_sustain()


## Nối với `casting_changed` của SpellCaster.
func on_casting_changed(active: bool, _speed: float) -> void:
	_casting = active


func is_sustaining() -> bool:
	return _sustaining


## Nối với `buff_released` của SpellCaster: phép bay gõ xong thì cất cánh.
func on_buff_released(_skill: SpellSkill, level: int) -> void:
	start(level)


func is_flying() -> bool:
	return _flying


## Cất cánh bằng bấm đôi Space: kiểm tra mana tối thiểu và trừ phí cất cánh rồi bắt đầu bay.
func try_takeoff() -> bool:
	if _flying or _blocked or (health and health.is_dead):
		return false
	if mana and not mana.try_use(TAKEOFF_MANA_COST):
		denied.emit("Hết mana.")
		return false
	return start(3)


func start(level: int = 3) -> bool:
	if _flying or (health and health.is_dead):
		return false
	_flying = true
	if timed_mode:
		duration = DURATIONS[clampi(level - 1, 0, DURATIONS.size() - 1)]
		time_left = duration
	else:
		duration = 0.0
		time_left = 99.0
	_dash_wait = 0.0
	_boosting = false
	_sustain_requested = false
	_retry_left = 0.0
	_set_heat(0.0)
	started.emit(duration)
	time_changed.emit(time_left, duration)
	return true


func stop(reason: int) -> void:
	if not _flying:
		return
	_flying = false
	_boosting = false
	_sustaining = false
	if sustain:
		sustain.abort()
	time_left = 0.0
	_set_heat(0.0)
	ended.emit(Reason.DEAD if health and health.is_dead else reason)


## Trừ mana và trả true nếu được lướt.
func try_dash() -> bool:
	if not _flying or _dash_wait > 0.0:
		return false
	var cost := DASH_BASE_COST + DASH_COST_PER_HEAT * ceilf(heat - _EPSILON)
	if mana and not mana.try_use(cost):
		denied.emit("Hết mana.")
		return false
	_dash_wait = DASH_MIN_INTERVAL
	_set_heat(minf(heat + 1.0, MAX_HEAT))
	dashed.emit()
	return true


## Player gọi mỗi khung: đang thật sự tăng tốc (giữ Q sau cú lướt) hay không.
func set_boost_held(held: bool) -> void:
	if held and not _boosting:
		_boost_time = 0.0
	_boosting = held and _flying


func _physics_process(delta: float) -> void:
	tick(delta)


## Tách khỏi _physics_process để test được.
func tick(delta: float) -> void:
	if not _flying:
		return
	_dash_wait = maxf(_dash_wait - delta, 0.0)
	if heat > 0.0:
		_set_heat(maxf(heat - delta / HEAT_COOL_TIME, 0.0))
	if mana and not mana.try_use(_drain_rate() * delta):
		stop(Reason.NO_MANA)
		return
	if _boosting:
		_boost_time += delta
	if timed_mode:
		time_left = maxf(time_left - delta, 0.0)
		_update_sustain(delta)
		time_changed.emit(time_left, duration)
		# Đang gõ gia hạn thì chưa rơi vì hết giờ.
		if time_left <= 0.0 and not _sustaining:
			stop(Reason.TIMEOUT)


func _update_sustain(delta: float) -> void:
	_retry_left = maxf(_retry_left - delta, 0.0)
	if sustain == null or _sustaining or _blocked or _casting or _retry_left > 0.0:
		return
	if time_left <= 0.0 or time_left > duration * SUSTAIN_THRESHOLD:
		return
	_sustaining = true
	if not _sustain_requested:
		_sustain_requested = true
		sustain_requested.emit()
	sustain.start(SUSTAIN_SEQUENCE, sustain_profile)


func _on_sustain_finished(result: ChallengeResult) -> void:
	if not _sustaining:
		return
	_sustaining = false
	if result.level <= 0:
		_retry_later()
		return
	var bonus := SUSTAIN_BONUS_TOP if result.level >= 3 else SUSTAIN_BONUS
	time_left = minf(time_left + bonus, MAX_TIME)
	duration = maxf(duration, time_left)
	_sustain_requested = false
	extended.emit(bonus)
	time_changed.emit(time_left, duration)


## Bị đánh, mở túi, tạm dừng: bỏ lượt đang gõ, vẫn bay.
func _interrupt_sustain() -> void:
	if not _sustaining:
		return
	_sustaining = false
	sustain.abort()
	_retry_later()


## Hỏng hoặc bị ngắt: thử lại sau 1 s; đã hết giờ thì rơi luôn.
func _retry_later() -> void:
	_retry_left = SUSTAIN_RETRY
	if time_left <= 0.0:
		stop(Reason.TIMEOUT)


func _drain_rate() -> float:
	if not _boosting:
		return HOVER_DRAIN
	var ramp := clampf(_boost_time / BOOST_DRAIN_RAMP, 0.0, 1.0)
	return lerpf(BOOST_DRAIN_START, BOOST_DRAIN_END, ramp)


func _set_heat(value: float) -> void:
	if value == heat:
		return
	heat = value
	heat_changed.emit(heat)
