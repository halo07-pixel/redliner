class_name Stamina
extends Node
## Thể lực: đánh, lăn và chạy đều tốn; sau `regen_delay` giây không dùng thì tự hồi.
## Hết thể lực (<= 0) thì không bắt đầu được hành động mới; hành động đang dở vẫn xong.

signal changed(current: float, maximum: float)

@export var max_stamina: float = 100.0
@export var regen_rate: float = 35.0
@export var regen_delay: float = 0.9

var current: float = 0.0
var _delay_left: float = 0.0


func _ready() -> void:
	current = max_stamina
	changed.emit(current, max_stamina)


func _process(delta: float) -> void:
	tick(delta)


## Tách khỏi _process để test được.
func tick(delta: float) -> void:
	if _delay_left > 0.0:
		_delay_left -= delta
		return
	if current < max_stamina:
		current = minf(current + regen_rate * delta, max_stamina)
		changed.emit(current, max_stamina)


## Còn chút thể lực là làm được (có thể xuống 0); hết hẳn thì từ chối.
func try_use(cost: float) -> bool:
	if current <= 0.0:
		return false
	_spend(cost)
	return true


## Trừ dần (vd khi chạy nước rút).
func drain(amount: float) -> void:
	if amount > 0.0 and current > 0.0:
		_spend(amount)


## Phục hồi thể lực trực tiếp (không quá max_stamina, dùng cho Trận Pháp Hồi Nguyên).
func restore(amount: float) -> void:
	if amount <= 0.0:
		return
	current = minf(current + amount, max_stamina)
	changed.emit(current, max_stamina)


func _spend(amount: float) -> void:
	current = maxf(current - amount, 0.0)
	_delay_left = regen_delay
	changed.emit(current, max_stamina)
