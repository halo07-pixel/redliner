class_name Hurtbox
extends Area3D
## Vùng nhận đòn, trỏ tới một Health. Đặt collision_layer riêng cho từng phe (người chơi = 2, boss = 4);
## Hitbox chỉ quét layer của phe đối diện nên không tự đánh phe mình.

## impulse: vận tốc đẩy lùi (mặt phẳng ngang) do Hitbox tính; bên nhận tự quyết có dùng hay không.
signal hit_received(damage: float, impulse: Vector3, source: Node)
## Đòn đi xuyên khung né (đang bất tử): không mất máu, chỉ báo để tính né hoàn hảo.
signal evaded(damage: float, source: Node)

@export var health: Health
## Hệ số nhân sát thương riêng của vùng Hurtbox này (vd: 1.5 cho lõi yếu điểm trên ngực Boss Khổng Lồ).
@export var damage_scale: float = 1.0
## Kết giới chắn đòn trước khi trừ máu (chỉ người chơi gán; boss để trống).
@export var barrier: Barrier
## Đỡ kiếm bằng đại kiếm (chỉ người chơi gán; boss để trống).
@export var sword_guard: SwordGuard


func _ready() -> void:
	monitoring = false  # chỉ để Hitbox thấy mình, tự nó không quét ai


func hit(damage: float, impulse: Vector3 = Vector3.ZERO, source: Node = null) -> void:
	if health and health.invulnerable:
		evaded.emit(damage, source)
		return  # né được: không trừ máu, không bị đẩy lùi
	if sword_guard and sword_guard.is_guarding():
		var origin := (source as Node3D).global_position if source is Node3D else Vector3.INF
		damage = sword_guard.intercept(damage, origin, Vector3.ZERO, impulse, source)
	elif barrier:
		var origin := (source as Node3D).global_position if source is Node3D else Vector3.INF
		damage = barrier.intercept(damage, origin, Vector3.ZERO, impulse)
	damage *= damage_scale
	var filter_owner := health.get_parent() if health else get_parent()
	if filter_owner and filter_owner.has_method(&"filter_incoming_damage"):
		damage = float(filter_owner.call(&"filter_incoming_damage", damage, source, self))
	if health:
		health.take_damage(damage, source)
	hit_received.emit(damage, impulse, source)


## Như `hit`, nhưng đánh dấu đòn là NHỊP sát thương lặp (xem `Health.last_damage_is_tick`):
## sát thương và đẩy lùi y hệt `hit`, chỉ khác là FX không coi nó như một cú đánh.
func hit_tick(damage: float, impulse: Vector3 = Vector3.ZERO, source: Node = null) -> void:
	if health:
		health.last_damage_is_tick = true
	hit(damage, impulse, source)
	if health:
		health.last_damage_is_tick = false
