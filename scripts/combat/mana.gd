class_name Mana
extends Node
## Mana: tốn khi thi triển phép (và bay về sau); sau `regen_delay` giây không dùng thì tự hồi.
## Khác Stamina: không đủ thì từ chối hẳn và không trừ gì. Chỉ phát signal, không biết giao diện.

signal changed(current: float, maximum: float)

@export var max_mana: float = 100.0
@export var regen_rate: float = 8.0
@export var regen_delay: float = 1.5
## Có thì chỉ số tối đa/hồi lấy từ trang bị: (gốc + cộng) × nhân (xem Loadout).
@export var loadout: Loadout

var current: float = 0.0
var _delay_left: float = 0.0
var _base_max_mana: float = 0.0
var _base_regen_rate: float = 0.0


func _ready() -> void:
	_base_max_mana = max_mana
	_base_regen_rate = regen_rate
	if loadout:
		loadout.changed.connect(_on_loadout_changed)
		max_mana = loadout.stat(StatModifier.Stat.MAX_MANA, _base_max_mana)
		regen_rate = loadout.stat(StatModifier.Stat.MANA_REGEN, _base_regen_rate)
	current = max_mana
	changed.emit(current, max_mana)


func _process(delta: float) -> void:
	tick(delta)


## Tách khỏi _process để test được.
func tick(delta: float) -> void:
	if _delay_left > 0.0:
		_delay_left -= delta
		return
	if current < max_mana:
		current = minf(current + regen_rate * delta, max_mana)
		changed.emit(current, max_mana)


## Đủ mana thì trừ và trả true; thiếu thì trả false, không đổi gì.
func try_use(cost: float) -> bool:
	if cost <= 0.0:
		return true
	if current < cost:
		return false
	current -= cost
	_delay_left = regen_delay
	changed.emit(current, max_mana)
	return true


## Hoàn lại mana (vd phép fizzle). Không vượt tối đa; số âm bị bỏ qua.
func refund(amount: float) -> void:
	if amount <= 0.0:
		return
	current = minf(current + amount, max_mana)
	changed.emit(current, max_mana)


## Gọi khi Loadout đổi (mũ cộng mana tối đa, ...). Mana hiện tại bị cắt nếu vượt mức mới.
func apply_stats(new_max: float, new_regen_rate: float) -> void:
	max_mana = maxf(new_max, 0.0)
	regen_rate = maxf(new_regen_rate, 0.0)
	current = minf(current, max_mana)
	changed.emit(current, max_mana)


func _on_loadout_changed() -> void:
	apply_stats(
		loadout.stat(StatModifier.Stat.MAX_MANA, _base_max_mana),
		loadout.stat(StatModifier.Stat.MANA_REGEN, _base_regen_rate),
	)
