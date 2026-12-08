class_name Barrier
extends Node
## Kết giới phòng thủ gắn vào người chơi: giữ một WardModel, hút sát thương và báo bằng signal.
## Chỗ chặn duy nhất là `intercept`; Hurtbox (giai đoạn nối vào game) gọi hàm này trước khi trừ máu.
## Hình ảnh nằm ở WardRig, chỉ nghe signal của node này.

signal raised(level: int)
signal upgraded(level: int)
## Hút một đòn: `absorbed` là phần kết giới nhận, `overflow` là phần đi xuyên (vỡ), `direction` là hướng đòn tới (toàn cục).
signal hit_absorbed(absorbed: float, overflow: float, direction: Vector3)
signal broken
signal expired

var model: WardModel = null


func is_up() -> bool:
	return model != null and model.active()


func raise(level: int = 1) -> void:
	model = WardModel.new(level)
	raised.emit(model.level)


## Gia cố bằng rune. Không có kết giới hoặc cấp không cao hơn thì bỏ qua.
func upgrade(level: int) -> void:
	if model == null or not model.active() or level <= model.level:
		return
	model.upgrade(level)
	upgraded.emit(model.level)


## Nhận sát thương `damage` từ hướng `direction`; trả về phần dư đi xuyên.
func intercept(damage: float, direction: Vector3 = Vector3.ZERO) -> float:
	if not is_up():
		return damage
	var overflow := model.absorb(damage)
	hit_absorbed.emit(damage - overflow, overflow, direction)
	if model.broken:
		broken.emit()
	return overflow


func knockback_blocked() -> bool:
	return model != null and model.knockback_blocked()


func _physics_process(delta: float) -> void:
	tick(delta)


## Tách khỏi _physics_process để test.
func tick(delta: float) -> void:
	if model == null or not model.active():
		return
	model.tick(delta)
	if model.expired:
		expired.emit()
