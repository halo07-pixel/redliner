class_name VoidZone
extends Node3D
## Vùng nổ trễ của Hư Không Khôi: khe nứt (RIFT) hoặc đòn lặp của tàn ảnh (ECHO).
## Báo đỏ đầy dần trong `delay` giây, nổ một lần, rồi nán lại `LINGER` giây cho hiệu ứng.

signal erupted

enum Kind { RIFT, ECHO }

const LINGER := 0.6
const HEIGHT_MIN := -1.0
const HEIGHT_MAX := 3.0  ## nhảy cao hơn hoặc đang bay thì thoát
const PUSH := 6.0
const LIFT := 3.0

var kind: Kind = Kind.RIFT
var boss: Boss
var damage := 22.0
var delay := 2.0
var is_line := false
var radius := 3.0
var length := 6.0
var width := 3.0
var age := 0.0
var done := false

var _telegraph: Telegraph


## Đặt vị trí và hướng (yaw, mặt trước = -Z) trước khi gọi; dải đi từ vị trí này ra phía trước.
func _ready() -> void:
	add_to_group(&"boss_hazard")
	_telegraph = Telegraph.new()
	add_child(_telegraph)
	_telegraph.set_color(boss.danger_color())
	_draw(0.0)


func _physics_process(delta: float) -> void:
	age += delta
	if done:
		if age >= delay + LINGER:
			queue_free()
		return
	if age < delay:
		_draw(age / delay)
		return
	done = true
	_telegraph.clear()
	_strike()
	erupted.emit()


## Điểm (toạ độ thế giới) có nằm trong vùng nổ không.
func contains(point: Vector3) -> bool:
	var local := (point - global_position).rotated(Vector3.UP, -global_rotation.y)
	if local.y < HEIGHT_MIN or local.y > HEIGHT_MAX:
		return false
	if is_line:
		return local.z <= 0.0 and local.z >= -length and absf(local.x) <= width * 0.5
	return Vector2(local.x, local.z).length() <= radius


func _draw(progress: float) -> void:
	if is_line:
		_telegraph.show_line(global_position, global_rotation.y, length, width, progress)
	else:
		_telegraph.show_circle(global_position, radius, progress)


func _strike() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null or not contains(player.global_position):
		return
	var hurt := player.get_node_or_null("Hurtbox") as Hurtbox
	if hurt == null:
		return
	var away := player.global_position - global_position
	away.y = 0.0
	var push := away.normalized() * PUSH if away.length_squared() > 0.001 else Vector3.ZERO
	hurt.hit(damage, push + Vector3.UP * LIFT, boss)
