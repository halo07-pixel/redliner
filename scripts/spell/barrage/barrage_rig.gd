class_name BarrageRig
extends Node3D
## Hình ảnh và lịch bắn của Vạn Pháp Trận.
## Mọc: vòng lớn nhiều lớp đứng sau lưng, rồi đàn vòng nhỏ xoay tại chỗ. Xả: từng vòng tách ra, quay mặt vào địch,
## bay truy đuổi, dừng lơ lửng 6-8 m quanh mục tiêu rồi bắn một mũi tia THẬT (có thể trượt). Vòng lớn ở lại sau lưng tới hết đợt.
## Chỉ vẽ, hẹn giờ và kiểm va chạm; sát thương do bên nghe `bolt_hit` quyết (giai đoạn nối vào game dùng Hurtbox.hit).
## Gắn làm con của người thi triển (hệ tọa độ cục bộ: -z là phía trước).

signal bolt_hit(index: int, position: Vector3, damage: float, hurtbox: Object)
signal bolt_missed(index: int, position: Vector3)
signal all_fired
signal dismissed

const SHADER := preload("res://shaders/barrage_circle.gdshader")
const TEXTURE_PATH := "res://assets/spell/barrage_%d.png"
const GRAND_TEXTURE_PATH := "res://assets/spell/barrage_grand.png"

# Trạng thái chung và trạng thái từng vòng nhỏ.
const STATE_IDLE := 0
const STATE_HOLD := 1
const STATE_RELEASE := 2
const STATE_FADE := 3
const PHASE_HOLD := 0
const PHASE_PURSUE := 1
const PHASE_HOVER := 2
const PHASE_SPENT := 3

# Vòng lớn.
## Vòng lớn cách lưng nhân vật bao xa (m). Chỉnh sau khi chơi thử với camera thật (zoom 2-10 m).
const GRAND_DISTANCE := 3.0
const GRAND_REVEAL_TIME := 0.7
const GRAND_LAYER_DELAY := 0.12
const GRAND_HEAD_START := 0.4
const GRAND_INTENSITY: Array[float] = [0.6, 0.7, 0.8]
const GRAND_GLOW_NEAR := 0.16
const GRAND_GLOW_FAR := 0.06
const GRAND_BRIGHT_OUTER := 0.7
const GRAND_BRIGHT_INNER := 1.05
const SPARK_AMOUNT: Array[int] = [36, 60, 90]
const SPARK_LIFETIME := 3.5
const SPARK_SIZE := 0.1
const SPARK_SPEED := 0.45

# Vòng nhỏ.
const REVEAL_TIME := 0.7
const FADE_OUT_TIME := 0.8
const HOLD_BREATH_SPEED := 1.6
const HOLD_BREATH_AMOUNT := 0.14
const FLASH_DECAY := 4.0
const FIRE_FLASH := 1.6
const CENTER_HEIGHT := 1.5
const SPAWN_PAD := 0.1

# Bay truy đuổi.
const PURSUE_SPEED := 26.0
const SLOW_SPEED := 9.0
const SLOW_DISTANCE := 7.0
const LAUNCH_KICK := 0.55
const MAX_TURN_RATE := 6.5
const ARRIVE_RADIUS := 1.6
const MAX_PURSUE_TIME := 3.0
const FACE_RATE := 14.0
const HOVER_FOLLOW := 7.0
const HOVER_FIRE_DELAY := 0.12
const SPENT_LINGER := 0.18
const SPENT_FADE := 0.35
const TARGET_VELOCITY_SMOOTH := 8.0

# Tia và vụ nổ.
const BOLT_SPEED := 38.0
const BOLT_LENGTH := 1.8
const BOLT_WIDTH := 0.09
const BOLT_RANGE := 45.0
const HIT_MASK := 4  # layer Hurtbox của boss
const BURST_TIME := 0.35
const BURST_SIZE := 1.4

@export var tint: Color = Color(0.45, 0.8, 1.0)
@export var accent: Color = Color(0.95, 1.0, 1.0)
@export_flags_3d_physics var hit_mask: int = HIT_MASK


class Flyer extends RefCounted:
	var node: MeshInstance3D
	var plan: BarragePlan.Circle
	var phase: int = 0
	var gpos: Vector3 = Vector3.ZERO
	var velocity: Vector3 = Vector3.ZERO
	var hover_offset: Vector3 = Vector3.ZERO
	var age: float = 0.0
	var flash: float = 0.0
	var reveal_scale: float = 1.0


var _flyers: Array[Flyer] = []
var _materials: Array[ShaderMaterial] = []
var _grand_material: ShaderMaterial
var _grand: Node3D
var _grand_layers: Array[MeshInstance3D] = []
var _sparks: CPUParticles3D
var _bolt_mesh: BoxMesh
var _bolt_material: StandardMaterial3D
var _bolts: Array[Dictionary] = []
var _bursts: Array[Dictionary] = []
var _age: float = 0.0
var _level: int = 1
var _seed: int = 0
var _state: int = STATE_IDLE
var _launch_times: PackedFloat32Array = PackedFloat32Array()
var _release_clock: float = 0.0
var _next_launch: int = 0
var _target_getter: Callable
var _target_pos: Vector3 = Vector3.ZERO
var _target_vel: Vector3 = Vector3.ZERO
var _fade_age: float = 0.0


func _ready() -> void:
	for v in BarragePlan.VARIANTS:
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("art", ArtTextures.load_mipped(TEXTURE_PATH % v))
		_materials.append(m)
	_grand_material = ShaderMaterial.new()
	_grand_material.shader = SHADER
	_grand_material.set_shader_parameter("art", ArtTextures.load_mipped(GRAND_TEXTURE_PATH))
	_grand_material.set_shader_parameter("glow_near", GRAND_GLOW_NEAR)
	_grand_material.set_shader_parameter("glow_far", GRAND_GLOW_FAR)
	_bolt_mesh = BoxMesh.new()
	_bolt_mesh.size = Vector3(BOLT_WIDTH, BOLT_WIDTH, BOLT_LENGTH)
	_bolt_material = StandardMaterial3D.new()
	_bolt_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bolt_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_bolt_material.albedo_color = Color(accent.r, accent.g, accent.b, 1.0)
	_bolt_material.emission_enabled = true
	_bolt_material.emission = tint
	_bolt_material.emission_energy_multiplier = 3.0
	_apply_colors()


func _apply_colors() -> void:
	for m in _materials:
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("accent", accent)
	_grand_material.set_shader_parameter("tint", tint)
	_grand_material.set_shader_parameter("accent", accent)


# ------------------------------------------------------------------ dựng
## Dựng vòng lớn rồi đàn vòng nhỏ cho `level` (1..3). Gọi lại thì dựng lại.
func summon(level: int, seed_value: int) -> void:
	clear()
	_level = clampi(level, 1, BarragePlan.COUNTS.size())
	_seed = seed_value
	_apply_colors()
	_build_grand()
	var circles := BarragePlan.layout(BarragePlan.circle_count(_level), seed_value)
	for i in circles.size():
		_flyers.append(_build_circle(i, circles[i]))
	_age = 0.0
	_fade_age = 0.0
	_state = STATE_HOLD


func _build_grand() -> void:
	_grand = Node3D.new()
	_grand.position = Vector3(0.0, BarragePlan.grand_center_height(_level), GRAND_DISTANCE)
	_grand.rotation.y = PI  # mặt quay ra phía trước
	add_child(_grand)
	var diameter := BarragePlan.grand_diameter(_level)
	var count := BarragePlan.grand_layer_count(_level)
	for i in count:
		var node := MeshInstance3D.new()
		var quad := QuadMesh.new()
		var side := diameter * BarragePlan.grand_layer_scale(i)
		quad.size = Vector2(side, side)
		node.mesh = quad
		node.material_override = _grand_material
		node.position = Vector3(0.0, 0.0, BarragePlan.grand_layer_offset(i))
		_grand.add_child(node)
		node.set_instance_shader_parameter("reveal", 0.0)
		node.set_instance_shader_parameter("seed", float(i) * 0.31)
		var k := float(i) / float(maxi(count - 1, 1))
		node.set_instance_shader_parameter("brightness", lerpf(GRAND_BRIGHT_OUTER, GRAND_BRIGHT_INNER, k) * GRAND_INTENSITY[_level - 1])
		_grand_layers.append(node)
	_build_sparks(diameter)


func _build_sparks(diameter: float) -> void:
	_sparks = CPUParticles3D.new()
	_sparks.amount = SPARK_AMOUNT[_level - 1]
	_sparks.lifetime = SPARK_LIFETIME
	_sparks.preprocess = 0.0
	_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_sparks.emission_ring_axis = Vector3(0.0, 0.0, 1.0)
	_sparks.emission_ring_height = 0.3
	_sparks.emission_ring_radius = diameter * 0.46
	_sparks.emission_ring_inner_radius = diameter * 0.26
	_sparks.direction = Vector3(0.0, 1.0, 0.0)
	_sparks.spread = 180.0
	_sparks.initial_velocity_min = SPARK_SPEED * 0.3
	_sparks.initial_velocity_max = SPARK_SPEED
	_sparks.gravity = Vector3.ZERO
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 0))
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.25, Color(1, 1, 1, 1))
	gradient.add_point(0.75, Color(1, 1, 1, 1))
	_sparks.color_ramp = gradient
	var quad := QuadMesh.new()
	quad.size = Vector2(SPARK_SIZE, SPARK_SIZE)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_color = accent
	var glow := GradientTexture2D.new()
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1.0, 0.5)
	glow.width = 32
	glow.height = 32
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.set_color(1, Color(1, 1, 1, 0))
	glow.gradient = ramp
	material.albedo_texture = glow
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material = material
	_sparks.mesh = quad
	_grand.add_child(_sparks)
	_sparks.emitting = true


func _build_circle(i: int, plan: BarragePlan.Circle) -> Flyer:
	var f := Flyer.new()
	f.plan = plan
	var node := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(plan.size, plan.size)
	node.mesh = quad
	node.material_override = _materials[plan.variant]
	node.position = plan.position
	add_child(node)
	node.set_instance_shader_parameter("reveal", 0.0)
	node.set_instance_shader_parameter("seed", float(i) * 0.137)
	node.set_instance_shader_parameter("brightness", plan.brightness)
	# Mặt vòng hướng về người thi triển rồi nghiêng theo tilt.
	node.look_at(Vector3(0.0, CENTER_HEIGHT, 0.0), Vector3.UP)
	node.rotate_object_local(Vector3.RIGHT, plan.tilt.x)
	node.rotate_object_local(Vector3.BACK, plan.tilt.z)
	f.node = node
	return f


# ------------------------------------------------------------------ điều khiển
## Ngắm xong: xả. `target_getter` trả về điểm đích (hệ tọa độ toàn cục), được hỏi mỗi khung.
func unleash(target_getter: Callable) -> void:
	if _state != STATE_HOLD:
		return
	_target_getter = target_getter
	_target_pos = _read_target()
	_target_vel = Vector3.ZERO
	_launch_times = BarragePlan.launch_times(_flyers.size(), _seed + 1)
	_release_clock = 0.0
	_next_launch = 0
	_state = STATE_RELEASE


## Hủy hoặc xả xong: tan dần.
func dismiss() -> void:
	if _state == STATE_IDLE or _state == STATE_FADE:
		return
	_state = STATE_FADE
	_fade_age = 0.0
	if _sparks:
		_sparks.emitting = false


func clear() -> void:
	for f in _flyers:
		f.node.queue_free()
	_flyers.clear()
	_grand_layers.clear()
	if _grand:
		_grand.queue_free()
		_grand = null
		_sparks = null
	for b in _bolts:
		(b["node"] as Node).queue_free()
	_bolts.clear()
	for b in _bursts:
		(b["node"] as Node).queue_free()
	_bursts.clear()
	_state = STATE_IDLE


func is_busy() -> bool:
	return _state != STATE_IDLE


func circle_total() -> int:
	return _flyers.size()


# ------------------------------------------------------------------ mỗi khung
func _process(delta: float) -> void:
	if _state == STATE_IDLE:
		return
	_age += delta
	if _state == STATE_FADE:
		_fade_age += delta
	if _state == STATE_RELEASE:
		_update_target(delta)
		_launch_due(delta)
	_update_grand()
	for i in _flyers.size():
		_update_flyer(i, _flyers[i], delta)
	_update_bolts(delta)
	_update_bursts(delta)
	if _state == STATE_RELEASE and _all_spent() and _bolts.is_empty():
		all_fired.emit()
		dismiss()
	if _state == STATE_FADE and _fade_age >= FADE_OUT_TIME and _bolts.is_empty() and _bursts.is_empty():
		clear()
		dismissed.emit()


func _update_grand() -> void:
	for i in _grand_layers.size():
		var rev := clampf((_age - float(i) * GRAND_LAYER_DELAY) / GRAND_REVEAL_TIME, 0.0, 1.0)
		rev = ease(rev, -1.8) if rev < 1.0 else 1.0
		if _state == STATE_FADE:
			rev = minf(rev, 1.0 - clampf(_fade_age / FADE_OUT_TIME, 0.0, 1.0))
		var node := _grand_layers[i]
		node.set_instance_shader_parameter("reveal", rev)
		node.set_instance_shader_parameter("spin", _age * BarragePlan.grand_layer_spin(i))


func _update_flyer(i: int, f: Flyer, delta: float) -> void:
	var node := f.node
	f.flash = maxf(f.flash - FLASH_DECAY * delta, 0.0)
	var rev := clampf((_age - GRAND_HEAD_START - f.plan.delay) / REVEAL_TIME, 0.0, 1.0)
	rev = ease(rev, -1.8) if rev < 1.0 else 1.0
	var breath := 0.0
	match f.phase:
		PHASE_HOLD:
			if _age > GRAND_HEAD_START + REVEAL_TIME + SPAWN_PAD:
				breath = HOLD_BREATH_AMOUNT * (0.5 + 0.5 * sin(_age * HOLD_BREATH_SPEED + float(i)))
		PHASE_PURSUE:
			_pursue(f, delta)
		PHASE_HOVER:
			_hover(i, f, delta)
		PHASE_SPENT:
			f.age += delta
			_follow_hover(f, delta)
			_face_target(f, delta)
			rev = 1.0 - clampf((f.age - SPENT_LINGER) / SPENT_FADE, 0.0, 1.0)
	if _state == STATE_FADE:
		rev = minf(rev, 1.0 - clampf((_fade_age - f.plan.delay * 0.4) / FADE_OUT_TIME, 0.0, 1.0))
	node.visible = rev > 0.002
	node.set_instance_shader_parameter("reveal", rev)
	node.set_instance_shader_parameter("spin", _age * f.plan.spin)
	node.set_instance_shader_parameter("flash", f.flash + breath)



func _launch_due(_delta: float) -> void:
	_release_clock += _delta
	while _next_launch < _launch_times.size() and _release_clock >= _launch_times[_next_launch]:
		_launch(_next_launch)
		_next_launch += 1


func _launch(i: int) -> void:
	var f := _flyers[i]
	f.gpos = f.node.global_position
	var out := (f.gpos - to_global(Vector3(0.0, CENTER_HEIGHT, 0.0))).normalized()
	f.velocity = (out + Vector3.UP * 0.3).normalized() * PURSUE_SPEED * LAUNCH_KICK
	var toward := to_global(Vector3.ZERO) - _target_pos
	f.hover_offset = BarragePlan.hover_offset(i, _seed, toward)
	f.age = 0.0
	f.phase = PHASE_PURSUE


func _pursue(f: Flyer, delta: float) -> void:
	f.age += delta
	var hover_point := _target_pos + f.hover_offset
	var to_point := hover_point - f.gpos
	var dist := to_point.length()
	if dist <= ARRIVE_RADIUS or f.age >= MAX_PURSUE_TIME:
		f.phase = PHASE_HOVER
		f.age = 0.0
		return
	var speed := lerpf(SLOW_SPEED, PURSUE_SPEED, clampf(dist / SLOW_DISTANCE, 0.0, 1.0))
	f.velocity = BarragePlan.steer(f.velocity, to_point, speed, MAX_TURN_RATE, delta)
	f.gpos += f.velocity * delta
	f.node.global_position = f.gpos
	_face_target(f, delta)


func _hover(i: int, f: Flyer, delta: float) -> void:
	f.age += delta
	_follow_hover(f, delta)
	_face_target(f, delta)
	if f.age >= HOVER_FIRE_DELAY:
		_fire(i, f)
		f.phase = PHASE_SPENT
		f.age = 0.0


func _follow_hover(f: Flyer, delta: float) -> void:
	var hover_point := _target_pos + f.hover_offset
	f.gpos = f.gpos.lerp(hover_point, 1.0 - exp(-HOVER_FOLLOW * delta))
	f.node.global_position = f.gpos


func _face_target(f: Flyer, delta: float) -> void:
	var dir := _target_pos - f.gpos
	if dir.length() < 0.01:
		return
	if absf(dir.normalized().dot(Vector3.UP)) > 0.99:
		dir += Vector3.RIGHT * 0.05
	var want := Basis.looking_at(dir.normalized(), Vector3.UP).get_rotation_quaternion()
	var current := f.node.global_basis.orthonormalized().get_rotation_quaternion()
	f.node.global_basis = Basis(current.slerp(want, 1.0 - exp(-FACE_RATE * delta)))


func _all_spent() -> bool:
	if _next_launch < _flyers.size():
		return false
	for f in _flyers:
		if f.phase != PHASE_SPENT or f.age < SPENT_LINGER + SPENT_FADE:
			return false
	return true


# ------------------------------------------------------------------ mục tiêu
func _read_target() -> Vector3:
	if _target_getter.is_valid():
		return _target_getter.call()
	return to_global(Vector3(0.0, CENTER_HEIGHT, -12.0))


func _update_target(delta: float) -> void:
	var now := _read_target()
	if delta > 0.0:
		var instant := (now - _target_pos) / delta
		_target_vel = _target_vel.lerp(instant, clampf(TARGET_VELOCITY_SMOOTH * delta, 0.0, 1.0))
	_target_pos = now


# ------------------------------------------------------------------ tia và nổ
func _fire(index: int, f: Flyer) -> void:
	f.flash = FIRE_FLASH
	var origin := f.gpos
	var aim := BarragePlan.lead_point(origin, _target_pos, _target_vel, BOLT_SPEED, BarragePlan.lead_factor(_level))
	var dir := BarragePlan.aim_direction(origin, aim, BarragePlan.aim_error_deg(_level), index, _seed)
	var node := MeshInstance3D.new()
	node.mesh = _bolt_mesh
	node.material_override = _bolt_material
	add_child(node)
	node.global_position = origin
	node.look_at(origin + dir, Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT)
	_bolts.append({"node": node, "pos": origin, "dir": dir, "travelled": 0.0, "index": index})


func _update_bolts(delta: float) -> void:
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	for i in range(_bolts.size() - 1, -1, -1):
		var b: Dictionary = _bolts[i]
		var from: Vector3 = b["pos"]
		var step := BOLT_SPEED * delta
		var to := from + (b["dir"] as Vector3) * step
		var node: Node3D = b["node"]
		var hit := _raycast(space, from, to)
		if not hit.is_empty():
			var at: Vector3 = hit["position"]
			_finish_bolt(i, node, at)
			bolt_hit.emit(b["index"], at, BarragePlan.damage_per_bolt(_level), hit["collider"])
			continue
		b["pos"] = to
		b["travelled"] = float(b["travelled"]) + step
		node.global_position = to
		if to.y <= 0.0 or float(b["travelled"]) >= BOLT_RANGE:
			var ground := Vector3(to.x, maxf(to.y, 0.02), to.z)
			_finish_bolt(i, node, ground)
			bolt_missed.emit(b["index"], ground)


func _raycast(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	if space == null:
		return {}
	var query := PhysicsRayQueryParameters3D.create(from, to, hit_mask)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	return space.intersect_ray(query)


func _finish_bolt(i: int, node: Node, at: Vector3) -> void:
	node.queue_free()
	_bolts.remove_at(i)
	_spawn_burst(at)


func _spawn_burst(at: Vector3) -> void:
	var node := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(BURST_SIZE, BURST_SIZE)
	node.mesh = quad
	node.material_override = _materials[0]
	add_child(node)
	node.global_position = at
	node.set_instance_shader_parameter("reveal", 1.0)
	node.set_instance_shader_parameter("flash", 1.0)
	var cam := get_viewport().get_camera_3d()
	if cam:
		node.look_at(cam.global_position, Vector3.UP)
	_bursts.append({"node": node, "age": 0.0})


func _update_bursts(delta: float) -> void:
	for i in range(_bursts.size() - 1, -1, -1):
		var b: Dictionary = _bursts[i]
		b["age"] += delta
		var k: float = b["age"] / BURST_TIME
		var node: MeshInstance3D = b["node"]
		if k >= 1.0:
			node.queue_free()
			_bursts.remove_at(i)
			continue
		node.scale = Vector3.ONE * (0.4 + k * 1.2)
		node.set_instance_shader_parameter("flash", 1.0 - k)
		node.set_instance_shader_parameter("spin", k * 2.0)
		node.set_instance_shader_parameter("reveal", 1.0 - k * 0.6)
