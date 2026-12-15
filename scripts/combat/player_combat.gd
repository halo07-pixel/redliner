class_name PlayerCombat
extends Node
## Người chơi đánh (chuột trái): cần đang mặc món có `damage` > 0 ở tay (xem Loadout.main_weapon).
## Chỉ bật Hitbox trong `active_time` rồi chờ hết `cooldown`; animation vung gậy do Animator phát khi nhận signal `attacked`, kèm một
## vệt cung sáng (swing, shader swing_arc) báo vùng đánh.

signal attacked

@export var hitbox: Hitbox
@export var loadout: Loadout
@export var health: Health
@export var stamina: Stamina
@export var attack_stamina_cost: float = 20.0
## Node xoay mặt nhân vật (Body); khi đánh thì quay về hướng camera nhìn.
@export var body: Node3D
@export var camera_rig: Node
@export var swing: Node3D
@export var cooldown: float = 0.5
@export var active_time: float = 0.25
## Màu và độ dài đuôi vệt cung theo từng đòn (luân phiên, khớp clip attack_a/attack_b).
@export var swing_tints: Array[Color] = [Color(1.0, 0.85, 0.4), Color(0.55, 0.9, 1.0)]
@export var swing_trails: Array[float] = [4.5, 3.2]

var blocked: bool = false
var _casting: bool = false
var _spell_selected: bool = false
var _flying: bool = false
var _yaw: float = 0.0
var _cooldown_left: float = 0.0
var _active_left: float = 0.0
var _swing_count: int = 0


func _ready() -> void:
	if camera_rig and camera_rig.has_signal(&"yaw_changed"):
		camera_rig.connect(&"yaw_changed", _on_yaw_changed)
	if swing:
		swing.visible = false


## Nối với signal `opened` của InventoryUI để không đánh khi đang mở bảng túi đồ.
func set_blocked(value: bool) -> void:
	blocked = value


## Nối với `casting_changed` của SpellCaster: đang thi triển / nạp / bắn phép thì không vung gậy.
func on_casting_changed(active: bool, _speed: float) -> void:
	_casting = active


## Nối với `flight_changed` của Player: đang bay thì không vung gậy.
func set_flying(value: bool) -> void:
	_flying = value


## Nối với `selected_slot_changed` của SpellCaster: đang chọn phép thì chuột trái dùng cho phép.
func set_spell_selected(slot: int) -> void:
	_spell_selected = slot >= 0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"attack"):
		# Chuột chưa khóa thì cú click này chỉ để camera bắt lại chuột, không tính là đánh.
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		try_attack()


func try_attack() -> bool:
	if blocked or _casting or _spell_selected or _flying or _cooldown_left > 0.0:
		return false
	if health and health.is_dead:
		return false
	var item: ItemData = loadout.main_weapon() if loadout else null
	if item == null or hitbox == null:
		return false
	if stamina and not stamina.try_use(attack_stamina_cost):
		return false
	hitbox.damage = loadout.stat(StatModifier.Stat.MELEE_DAMAGE, item.damage)
	if body:
		body.rotation.y = _yaw
	hitbox.activate()
	if swing:
		swing.visible = true
		swing.set_instance_shader_parameter(&"progress", 0.0)
		var variant := _swing_count % swing_tints.size()
		swing.set_instance_shader_parameter(&"tint", Vector3(swing_tints[variant].r, swing_tints[variant].g, swing_tints[variant].b))
		swing.set_instance_shader_parameter(&"flip", float(_swing_count % 2))
		swing.set_instance_shader_parameter(&"trail", swing_trails[variant % swing_trails.size()])
	_swing_count += 1
	_cooldown_left = cooldown
	_active_left = active_time
	attacked.emit()
	return true


func _physics_process(delta: float) -> void:
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	if _active_left > 0.0:
		_active_left -= delta
		if swing:
			swing.set_instance_shader_parameter(&"progress", 1.0 - maxf(_active_left, 0.0) / active_time)
		if _active_left <= 0.0:
			hitbox.deactivate()
			if swing:
				swing.visible = false


func _on_yaw_changed(yaw: float) -> void:
	_yaw = yaw
