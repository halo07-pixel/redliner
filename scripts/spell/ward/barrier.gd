class_name Barrier
extends Node3D
## Kết giới phòng thủ gắn vào người chơi: giữ một WardModel, chắn đòn từ cung phía trước và báo bằng signal.
## Chỗ chặn duy nhất là `intercept`; Hurtbox (giai đoạn nối vào game) gọi hàm này trước khi trừ máu.
## Hình ảnh nằm ở WardRig, chỉ nghe signal và hỏi `facing_direction`.

signal raised(level: int)
signal upgraded(level: int)
## Hút một đòn trong cung chắn: `absorbed` là phần kết giới nhận, `overflow` là phần đi xuyên (vỡ),
## `direction` là hướng từ người chơi tới nguồn đòn (toàn cục, đơn vị; ZERO nếu không biết).
signal hit_absorbed(absorbed: float, overflow: float, direction: Vector3)
signal broken
signal expired

var model: WardModel = null

var _facing: Vector3 = Vector3.ZERO
var _last_blocked: bool = false


func is_up() -> bool:
	return model != null and model.active()


func raise(level: int = 1) -> void:
	model = WardModel.new(level)
	_last_blocked = false
	raised.emit(model.level)


## Gia cố bằng rune. Không có kết giới hoặc cấp không cao hơn thì bỏ qua.
func upgrade(level: int) -> void:
	if model == null or not model.active() or level <= model.level:
		return
	model.upgrade(level)
	upgraded.emit(model.level)


## Hướng chắn (nằm ngang, toàn cục). Chủ nhân gọi mỗi khi đổi hướng nhìn.
func set_facing(direction: Vector3) -> void:
	var flat := Vector3(direction.x, 0.0, direction.z)
	_facing = flat.normalized() if flat.length() > WardModel.EPSILON else Vector3.ZERO


## Hướng chắn hiện tại; chưa đặt thì lấy hướng -z của node, ngoài cây thì -z toàn cục.
func facing_direction() -> Vector3:
	if _facing != Vector3.ZERO:
		return _facing
	if is_inside_tree():
		var flat := -global_basis.z
		flat.y = 0.0
		if flat.length() > WardModel.EPSILON:
			return flat.normalized()
	return Vector3.FORWARD


## Nhận sát thương `damage`; trả về phần dư đi xuyên qua (đòn ngoài cung thì trả nguyên `damage`).
## Hướng đòn lấy từ `from_position` (vị trí toàn cục của nguồn, `Vector3.INF` nếu không có),
## không có thì từ `impulse` (đẩy lùi chạy ra xa nguồn nên nguồn nằm ngược chiều), không có cả hai thì coi như chính diện.
## `facing` (nếu khác ZERO) thắng hướng đã đặt bằng `set_facing`.
func intercept(damage: float, from_position: Vector3 = Vector3.INF, facing: Vector3 = Vector3.ZERO, impulse: Vector3 = Vector3.ZERO) -> float:
	_last_blocked = false
	if not is_up():
		return damage
	var to_source := _direction_to_source(from_position, impulse)
	var front := facing if facing != Vector3.ZERO else facing_direction()
	if not WardModel.arc_blocks(to_source, front):
		return damage
	var overflow := model.absorb(damage)
	_last_blocked = damage - overflow > 0.0
	hit_absorbed.emit(damage - overflow, overflow, to_source.normalized() if to_source != Vector3.ZERO else Vector3.ZERO)
	if model.broken:
		broken.emit()
	return overflow


## Đòn gần nhất có thật sự bị chặn (đã hút ít nhất một phần) không. Người chơi chỉ bỏ đẩy lùi khi đòn bị chặn.
func knockback_blocked() -> bool:
	return _last_blocked


func _physics_process(delta: float) -> void:
	tick(delta)


## Tách khỏi _physics_process để test.
func tick(delta: float) -> void:
	if model == null or not model.active():
		return
	model.tick(delta)
	if model.expired:
		expired.emit()


func _direction_to_source(from_position: Vector3, impulse: Vector3) -> Vector3:
	if from_position.is_finite():
		var origin := global_position if is_inside_tree() else position
		return from_position - origin
	if impulse != Vector3.ZERO:
		return -impulse
	return Vector3.ZERO
