class_name HurtOverlay
extends CanvasLayer
## Phản hồi khi người chơi bị đánh: viền đỏ theo sát thương, vệt chỉ hướng đòn tới, nhịp đỏ khi máu thấp.
## Chỉ nghe signal của `Health`; "Giảm nháy" thì chớp nhẹ hơn và không đập theo nhịp.

const SHADER := preload("res://shaders/hurt_overlay.gdshader")
const FLASH_BY_LEVEL: Array[float] = [0.4, 0.6, 0.8]  ## theo ImpactTier
const TICK_FLASH := 0.2  ## Sát thương theo nhịp (vùng băng, cháy)
const FLASH_FADE_TIME := 0.45
const DIR_TIME := 0.9
const DIR_ALPHA := 0.9
const LOW_HEALTH_FRACTION := 0.3
const LOW_HEALTH_EDGE := 0.3
const LOW_HEALTH_PULSE := 0.12
const LOW_HEALTH_RATE := 5.0
const REDUCED_SCALE := 0.45

@export var player: Node3D

var flash: float = 0.0
var direction: float = 0.0  ## 1 -> 0 trong DIR_TIME
var dir_angle: float = 0.0
var low_health: bool = false
var _source_at: Vector3
var _health: Health
var _reduced: bool = false
var _rect: ColorRect
var _material: ShaderMaterial
var _clock: float = 0.0


func _ready() -> void:
	layer = 0
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_rect = ColorRect.new()
	_rect.material = _material
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.visible = false
	add_child(_rect)
	if player:
		_health = player.get_node_or_null(^"Health") as Health
	if _health:
		_health.damaged.connect(_on_damaged)
		_health.changed.connect(_on_changed)


func set_reduced_flashes(enabled: bool) -> void:
	_reduced = enabled


func _on_damaged(amount: float, source: Node) -> void:
	if _health.last_damage_is_tick:
		flash = maxf(flash, TICK_FLASH)
		return
	flash = maxf(flash, FLASH_BY_LEVEL[ImpactTier.level_for(amount)])
	var from := source as Node3D
	if from != null and from != player:
		_source_at = from.global_position
		direction = 1.0


func _on_changed(current: float, maximum: float) -> void:
	low_health = current > 0.0 and current <= maximum * LOW_HEALTH_FRACTION
	if current >= maximum:
		flash = 0.0
		direction = 0.0


func _process(delta: float) -> void:
	_clock += delta
	flash = maxf(flash - delta / FLASH_FADE_TIME, 0.0)
	direction = maxf(direction - delta / DIR_TIME, 0.0)
	var scale := REDUCED_SCALE if _reduced else 1.0
	var edge := flash * scale
	if low_health:
		var pulse := 0.0 if _reduced else LOW_HEALTH_PULSE * sin(_clock * LOW_HEALTH_RATE)
		edge = maxf(edge, LOW_HEALTH_EDGE * scale + pulse)
	_rect.visible = edge > 0.0 or direction > 0.0
	if not _rect.visible:
		return
	if direction > 0.0:
		dir_angle = screen_angle(_source_at)
	_material.set_shader_parameter(&"edge", edge)
	_material.set_shader_parameter(&"dir_angle", dir_angle)
	_material.set_shader_parameter(&"dir_strength", sqrt(direction) * DIR_ALPHA * scale)


## Góc của một điểm quanh người chơi so với hướng camera đang nhìn (tính lại mỗi khung khi xoay).
func screen_angle(at: Vector3) -> float:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not is_instance_valid(player):
		return 0.0
	var to := at - player.global_position
	var forward := -camera.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := forward.cross(Vector3.UP)
	return atan2(to.dot(right), to.dot(forward))
