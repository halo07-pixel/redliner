class_name CollapsibleArch
extends Node3D
## Vòm thấp đánh sập được: 2 trụ đỡ là `DestructibleProp`, xà ngang đứng yên cho tới khi một trụ gãy.
## Sau `WINDUP` giây, trụ còn lại vỡ theo và xà rơi phẳng thành `PhysicsDebris` nặng, gây sát thương Boss.
## Trục X cục bộ chạy dọc xà. Khôi phục theo `ArenaBuilder.apply_theme` (trụ hỏng là dựng lại cả map).

signal collapsed(lintel: PhysicsDebris)

const SUPPORT_SIZE := Vector3(1.8, 7.4, 1.8)
const SUPPORT_HALF_SPAN := 5.0  ## Tâm trụ cách giữa vòm; khoảng thông thủy 8,2 m cho Boss đi lọt
const SUPPORT_HP := 60.0
const LINTEL_SIZE := Vector3(12.0, 1.6, 2.2)
const LINTEL_MASS := 120.0
const LINTEL_GAP := 0.04  ## Hở nhẹ trên đỉnh trụ để khối rơi không kẹt ngay từ đầu
const LINTEL_DAMAGE := 90.0
const LINTEL_POISE := 60.0
const LINTEL_DROP_SPEED := 2.0
const LINTEL_LIFE := 10.0
const LINTEL_FADE := 0.55
const LINTEL_HIT_LINGER := 0.35  ## Trúng Boss thì tan sớm, không nằm kê trên đầu Boss
const WINDUP := 0.35
const WINDUP_TILT := 0.045  ## rad, xà nghiêng về phía trụ gãy để báo trước

var _supports: Array[DestructibleProp] = []
var _lintel: StaticBody3D
var _material: Material
var _windup_left: float = 0.0
var _tilt_sign: float = 0.0
var _released: bool = false


func setup(supports: Array[DestructibleProp], material: Material) -> void:
	_supports = supports
	_material = material
	for i in supports.size():
		var side := -1.0 if i == 0 else 1.0
		supports[i].shattered.connect(func(_p: DestructibleProp, _o: Vector3) -> void: _trigger(side))
		supports[i].cleaved.connect(func(_p: DestructibleProp, _c: Vector3, _n: Vector3, _t: RigidBody3D) -> void: _trigger(side))


func has_collapsed() -> bool:
	return _released


func _ready() -> void:
	set_physics_process(false)
	_lintel = StaticBody3D.new()
	_lintel.name = "CollapsibleLintel"
	_lintel.collision_layer = 1
	_lintel.collision_mask = 0
	_lintel.position.y = SUPPORT_SIZE.y + LINTEL_SIZE.y * 0.5
	var mesh := BoxMesh.new()
	mesh.size = LINTEL_SIZE
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _material
	_lintel.add_child(mi)
	var shape := BoxShape3D.new()
	shape.size = LINTEL_SIZE
	var col := CollisionShape3D.new()
	col.shape = shape
	_lintel.add_child(col)
	add_child(_lintel)


func _trigger(side: float) -> void:
	if _released or _windup_left > 0.0:
		return
	_tilt_sign = -side
	_windup_left = WINDUP
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_windup_left -= delta
	_lintel.rotation.z = _tilt_sign * WINDUP_TILT * clampf(1.0 - _windup_left / WINDUP, 0.0, 1.0)
	if _windup_left <= 0.0:
		set_physics_process(false)
		_release()


func _release() -> void:
	_released = true
	var center := _lintel.global_position
	for support in _supports:
		if support.is_intact():
			support.shatter(center)

	var chunk := PhysicsDebris.new()
	chunk.configure_shape(LINTEL_SIZE, _material, LINTEL_MASS, true)
	chunk.set_slam_payload(LINTEL_DAMAGE, LINTEL_POISE)
	chunk.add_to_group(PhysicsDebris.GROUP_NO_GRASP)
	get_parent().add_child(chunk)
	chunk.global_transform = _lintel.global_transform.translated(Vector3.UP * LINTEL_GAP)
	chunk.linear_velocity = Vector3.DOWN * LINTEL_DROP_SPEED
	# Trụ đỡ đầu tiên chuyển tiếp cú chạm đất để ArenaDirector dựng hố nổ, rung và âm như khối trụ đổ.
	var relay := _supports[0]
	chunk.slammed.connect(func(pos: Vector3, strength: float, _heavy: bool) -> void:
		relay.debris_slammed.emit(pos, strength)
	)
	# Không gọi `fade_and_free` ngay: nó bật `_fading` từ lúc gọi và khối sẽ không bao giờ gây sát thương.
	var life := chunk.create_tween()
	life.tween_interval(LINTEL_LIFE)
	life.tween_callback(chunk.fade_and_free.bind(0.0, LINTEL_FADE))
	chunk.hit_enemy.connect(func(_hb: Hurtbox, pos: Vector3, _damage: float) -> void:
		life.kill()
		relay.debris_slammed.emit(pos, 1.0)
		chunk.fade_and_free(LINTEL_HIT_LINGER, LINTEL_FADE)
	)
	relay._register_prop_debris(chunk)

	_lintel.queue_free()
	_lintel = null
	collapsed.emit(chunk)
