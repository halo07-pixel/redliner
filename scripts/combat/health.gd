class_name Health
extends Node
## Máu của một nhân vật. Chỉ giữ số liệu và phát signal; ai nghe (UI, animation, AI) tự phản ứng.

signal changed(current: float, maximum: float)
## amount: lượng máu thật sự bị trừ (đã chặn ở mức máu còn lại).
signal damaged(amount: float, source: Node)
signal died

@export var max_health: float = 100.0

var current: float = 0.0
var is_dead: bool = false
## Đang bất tử (khung né của lăn): đòn trúng không trừ máu. Bên ngoài bật qua `set_invulnerable`.
var invulnerable: bool = false
## Nhân với mọi sát thương nhận vào (boss dễ bị đánh hơn lúc hồi chiêu).
var damage_multiplier: float = 1.0
## Đúng trong lúc signal `damaged` của đòn đang phát nếu đòn là NHỊP sát thương lặp (vùng cháy, hút, hố đen),
## do `Hurtbox.hit_tick` đặt. Bên nghe FX dùng để không kích hit-stop/rung như một cú đánh. Tự về `false` sau đòn.
var last_damage_is_tick: bool = false


func _ready() -> void:
	current = max_health
	changed.emit(current, max_health)


## Trả về lượng máu thật sự bị trừ (0 nếu đã chết hoặc amount <= 0).
func take_damage(amount: float, source: Node = null) -> float:
	if is_dead or invulnerable or amount <= 0.0:
		return 0.0
	amount *= damage_multiplier
	var dealt := minf(amount, current)
	current -= dealt
	damaged.emit(dealt, source)
	changed.emit(current, max_health)
	if current <= 0.0:
		is_dead = true
		died.emit()
	return dealt


func set_invulnerable(value: bool) -> void:
	invulnerable = value


func heal(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	current = minf(current + amount, max_health)
	changed.emit(current, max_health)


## Hồi sinh: đầy máu, hết trạng thái chết.
func reset() -> void:
	is_dead = false
	current = max_health
	changed.emit(current, max_health)


func fraction() -> float:
	return current / max_health if max_health > 0.0 else 0.0
