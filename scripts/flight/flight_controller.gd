class_name FlightController
extends Node
## Luật của phép bay: thời gian, hút mana, nhiệt và giá lướt, lý do kết thúc.
## Không đụng vật lý (player.gd + FlightMotion lo) và không biết giao diện (chỉ phát signal).

enum Reason { TIMEOUT, NO_MANA, LANDED, TOGGLED, INTERRUPTED, DEAD }

## Thời gian bay (giây) theo cấp gõ 1/2/3.
const DURATIONS: Array[float] = [6.0, 8.0, 10.0]
const HOVER_DRAIN := 4.0
## Tăng tốc (giữ Q): tổng mana/s giảm dần từ START xuống END trong RAMP giây.
const BOOST_DRAIN_START := 14.0
const BOOST_DRAIN_END := 8.0
const BOOST_DRAIN_RAMP := 2.0
const DASH_BASE_COST := 8.0
const DASH_COST_PER_HEAT := 4.0
const DASH_MIN_INTERVAL := 0.3
const MAX_HEAT := 4.0
const HEAT_COOL_TIME := 1.5
const _EPSILON := 0.001

signal started(duration: float)
signal time_changed(left: float, total: float)
signal ended(reason: int)
signal dashed
## Số vạch nhiệt còn lại (có phần lẻ đang nguội).
signal heat_changed(stacks: float)
## Không lướt được: lý do bằng tiếng Việt.
signal denied(reason: String)

@export var mana: Mana
@export var health: Health

var time_left: float = 0.0
var duration: float = 0.0
var heat: float = 0.0

var _flying: bool = false
var _dash_wait: float = 0.0
var _boosting: bool = false
var _boost_time: float = 0.0


func _ready() -> void:
	if health:
		health.died.connect(func() -> void: stop(Reason.DEAD))


## Nối với `buff_released` của SpellCaster: phép bay gõ xong thì cất cánh.
func on_buff_released(_skill: SpellSkill, level: int) -> void:
	start(level)


func is_flying() -> bool:
	return _flying


func start(level: int) -> bool:
	if _flying or (health and health.is_dead):
		return false
	_flying = true
	duration = DURATIONS[clampi(level - 1, 0, DURATIONS.size() - 1)]
	time_left = duration
	_dash_wait = 0.0
	_boosting = false
	_set_heat(0.0)
	started.emit(duration)
	time_changed.emit(time_left, duration)
	return true


func stop(reason: int) -> void:
	if not _flying:
		return
	_flying = false
	_boosting = false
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
	time_left = maxf(time_left - delta, 0.0)
	time_changed.emit(time_left, duration)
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
