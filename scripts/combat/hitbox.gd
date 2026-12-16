class_name Hitbox
extends Area3D
## Vùng gây đòn. Chỉ bật trong lúc đòn đang "trúng" (activate/deactivate); mỗi lần bật một Hurtbox
## chỉ bị trúng một lần. collision_mask = layer Hurtbox của phe đối diện.

signal hit_landed(hurtbox: Hurtbox)

@export var damage: float = 10.0
## Tốc độ đẩy lùi (m/s) theo hướng từ kẻ đánh tới mục tiêu.
@export var knockback: float = 5.0
## Lực hất lên theo trục Y (m/s) khi trúng đòn nặng.
@export var knockback_up: float = 0.0
## Kẻ gây đòn: để tính hướng đẩy lùi và báo nguồn sát thương.
@export var source: Node3D

var _already_hit: Array[Hurtbox] = []
var _already_hit_health: Array[Health] = []


func _ready() -> void:
	monitoring = false
	monitorable = false
	area_entered.connect(_on_area_entered)


func activate() -> void:
	_already_hit.clear()
	_already_hit_health.clear()
	monitoring = true


func deactivate() -> void:
	monitoring = false


func _on_area_entered(area: Area3D) -> void:
	var hurtbox := area as Hurtbox
	if hurtbox == null or _already_hit.has(hurtbox):
		return
	if hurtbox.health != null and _already_hit_health.has(hurtbox.health):
		return
	_already_hit.append(hurtbox)
	if hurtbox.health != null:
		_already_hit_health.append(hurtbox.health)
	var origin := source.global_position if source else global_position
	var direction := hurtbox.global_position - origin
	direction.y = 0.0
	direction = direction.normalized() if direction.length_squared() > 0.0001 else Vector3.ZERO
	var impulse := direction * knockback
	impulse.y = knockback_up
	hurtbox.hit(damage, impulse, source)
	hit_landed.emit(hurtbox)
