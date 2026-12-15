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
const CIRCLE_SHADER := preload("res://shaders/spell_circle.gdshader")
const BEAM_SHADER := preload("res://shaders/spell_beam.gdshader")
const TEXTURE_PATH := "res://assets/spell/barrage_%d.png"
const CORE_ART := preload("res://assets/spell/ring_core.png")
const SEAL_ART := preload("res://assets/spell/ring_seal.png")

# Trạng thái chung và trạng thái từng vòng nhỏ.
const STATE_IDLE := 0
const STATE_HOLD := 1
const STATE_RELEASE := 2
const STATE_FADE := 3
const PHASE_HOLD := 0
const PHASE_PURSUE := 1
const PHASE_HOVER := 2
const PHASE_SPENT := 3

# Vòng cổ ngữ chính trước ngực (thay cho vòng lớn sau lưng).
const CORE_OFFSET_Z := -0.68
const CORE_RADII: Array[float] = [0.68, 1.12]
const CORE_Z: Array[float] = [0.0, -0.32]
const CORE_SPINS_DEG: Array[float] = [68.0, -42.0]
const CORE_AIR_SCALE := 0.72

# Vòng nhỏ & quỹ đạo xoay quanh người.
const REVEAL_TIME := 0.38
const FADE_OUT_TIME := 0.55
const HOLD_BREATH_SPEED := 2.4
const HOLD_BREATH_AMOUNT := 0.22
const FLASH_DECAY := 4.5
const FIRE_FLASH := 1.6
const CENTER_HEIGHT := 1.45
const HALO_RADIUS_GROUND := Vector2(1.55, 2.75)
const HALO_RADIUS_AIR := Vector2(1.9, 3.1)
const HALO_HEIGHT_GROUND := Vector2(1.4, 3.2)
const HALO_HEIGHT_AIR := Vector2(0.8, 2.4)
const HALO_ORBIT_SPEED := 18.0

# Bay truy đuổi.
const PURSUE_SPEED := 32.0
const SLOW_SPEED := 12.0
const SLOW_DISTANCE := 6.0
const LAUNCH_KICK := 0.45
const MAX_TURN_RATE := 9.0
const ARRIVE_RADIUS := 1.8
const MAX_PURSUE_TIME := 2.4
const FACE_RATE := 16.0
const HOVER_FOLLOW := 9.0
const HOVER_FIRE_DELAY := 0.03
const SPENT_LINGER := 0.14
const SPENT_FADE := 0.28
const TARGET_VELOCITY_SMOOTH := 8.0

# Tia và vụ nổ (dùng spell_beam.gdshader thay BoxMesh thô).
const BOLT_SPEED := 42.0
const BOLT_LENGTH := 2.4
const BOLT_RADIUS := 0.065
const BOLT_RANGE := 45.0
const HIT_MASK := 4  # layer Hurtbox của boss
const BURST_TIME := 0.32
const BURST_SIZE := 1.45

@export var tint: Color = Color(0.45, 0.82, 1.0)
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
	var spawn_age: float = 0.0
	var orbit_angle: float = 0.0
	var orbit_radius: float = 1.8
	var orbit_height: float = 2.0
	var orbit_speed: float = 16.0
	var flash: float = 0.0


var _flyers: Array[Flyer] = []
var _materials: Array[ShaderMaterial] = []
var _core_nodes: Array[MeshInstance3D] = []
var _core_mats: Array[ShaderMaterial] = []
var _core_angles: Array[float] = [0.0, 45.0]
var _bolt_mesh: CylinderMesh
var _bolt_material: ShaderMaterial
var _bolts: Array[Dictionary] = []
var _bursts: Array[Dictionary] = []
var _age: float = 0.0
var _level: int = 1
var _seed: int = 0
var _state: int = STATE_IDLE
var _airborne: bool = false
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
	_bolt_mesh = CylinderMesh.new()
	_bolt_mesh.top_radius = BOLT_RADIUS * 0.45
	_bolt_mesh.bottom_radius = BOLT_RADIUS
	_bolt_mesh.height = BOLT_LENGTH
	_bolt_mesh.radial_segments = 10
	_bolt_mesh.rings = 1
	_bolt_material = ShaderMaterial.new()
	_bolt_material.shader = BEAM_SHADER
	_bolt_material.set_shader_parameter("intensity", 4.2)
	_bolt_material.set_shader_parameter("core_power", 1.1)
	_bolt_material.set_shader_parameter("scroll_speed", 30.0)
	_bolt_material.set_shader_parameter("progress", 1.0)
	_bolt_material.set_shader_parameter("fade", 1.0)
	_apply_colors()


func _apply_colors() -> void:
	for m in _materials:
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("accent", accent)
	for cm in _core_mats:
		cm.set_shader_parameter("tint", tint)
		cm.set_shader_parameter("accent", accent)
	if _bolt_material:
		_bolt_material.set_shader_parameter("tint", tint)
		_bolt_material.set_shader_parameter("core_color", accent)


func set_airborne(value: bool) -> void:
	_airborne = value


# ------------------------------------------------------------------ dựng
## Dựng vòng cổ ngữ trước ngực và đàn vòng nhỏ cho `level` (1..3).
## Khi đang gồng và lên cấp cao hơn, chỉ BỔ SUNG thêm vòng mới mượt mà (không xóa dựng lại nên hết khựng).
func summon(level: int, seed_value: int) -> void:
	var target_level := clampi(level, 1, BarragePlan.COUNTS.size())
	if _state == STATE_HOLD and not _flyers.is_empty() and target_level > _level:
		_level = target_level
		_seed = seed_value
		var more := BarragePlan.layout(BarragePlan.circle_count(_level), seed_value)
		var start_idx := _flyers.size()
		for i in range(start_idx, more.size()):
			var f := _build_circle(i, more[i], more.size())
			f.spawn_age = _age + float(i - start_idx) * 0.025
			f.flash = 0.9
			_flyers.append(f)
		for existing in _flyers:
			existing.flash = maxf(existing.flash, 0.55)
		return
	clear()
	_level = target_level
	_seed = seed_value
	_apply_colors()
	_build_core()
	var circles := BarragePlan.layout(BarragePlan.circle_count(_level), seed_value)
	for i in circles.size():
		var f := _build_circle(i, circles[i], circles.size())
		f.spawn_age = float(i) * 0.03
		_flyers.append(f)
	_age = 0.0
	_fade_age = 0.0
	_state = STATE_HOLD


func _build_core() -> void:
	var arts: Array[Texture2D] = [CORE_ART, SEAL_ART]
	for i in arts.size():
		var quad := QuadMesh.new()
		quad.size = Vector2(2.0, 2.0)
		var node := MeshInstance3D.new()
		node.mesh = quad
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		mat.shader = CIRCLE_SHADER
		mat.set_shader_parameter("art", arts[i])
		mat.set_shader_parameter("tint", tint)
		mat.set_shader_parameter("accent", accent)
		mat.set_shader_parameter("intensity", 0.85)
		mat.set_shader_parameter("reveal", 0.0)
		mat.set_shader_parameter("dissolve", 0.0)
		mat.set_shader_parameter("seed", float(i) * 2.1)
		node.material_override = mat
		add_child(node)
		node.position = Vector3(0.0, CENTER_HEIGHT, CORE_OFFSET_Z + CORE_Z[i])
		node.visible = false
		_core_nodes.append(node)
		_core_mats.append(mat)
		_core_angles[i] = float(i) * 45.0


func _build_circle(i: int, plan: BarragePlan.Circle, total_count: int) -> Flyer:
	var f := Flyer.new()
	f.plan = plan
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed * 9973 + i * 313 + 7
	var side := -1.0 if i % 2 == 0 else 1.0
	var spread_t := float(i) / float(maxi(total_count - 1, 1))
	# Xếp vòng vệ tinh sang 2 bên cánh & hơi cao khi bay để thoáng tâm ngắm giữa màn hình.
	var az_min := deg_to_rad(30.0 if _airborne else 18.0)
	var az_max := deg_to_rad(125.0)
	f.orbit_angle = side * lerpf(az_min, az_max, fmod(spread_t * 1.7 + rng.randf() * 0.25, 1.0))
	var rr: Vector2 = HALO_RADIUS_AIR if _airborne else HALO_RADIUS_GROUND
	var hh: Vector2 = HALO_HEIGHT_AIR if _airborne else HALO_HEIGHT_GROUND
	f.orbit_radius = lerpf(rr.x, rr.y, float(plan.depth_layer) / 2.0) + rng.randf_range(-0.2, 0.2)
	f.orbit_height = rng.randf_range(hh.x, hh.y)
	f.orbit_speed = deg_to_rad(HALO_ORBIT_SPEED * rng.randf_range(0.6, 1.3)) * (-side)

	var node := MeshInstance3D.new()
	var quad := QuadMesh.new()
	var sz := clampf(plan.size * 0.55, 0.65, 1.45)
	quad.size = Vector2(sz, sz)
	node.mesh = quad
	node.material_override = _materials[plan.variant]
	add_child(node)
	node.set_instance_shader_parameter("reveal", 0.0)
	node.set_instance_shader_parameter("seed", float(i) * 0.137)
	node.set_instance_shader_parameter("brightness", plan.brightness * 0.95)
	f.node = node
	_place_held_flyer(i, f)
	return f


func _place_held_flyer(i: int, f: Flyer) -> void:
	var ang := f.orbit_angle + sin(_age * 1.1 + float(i)) * 0.12 + _age * f.orbit_speed * 0.35
	var bob := sin(_age * 2.2 + float(i) * 0.9) * 0.18
	var pos := Vector3(sin(ang) * f.orbit_radius, f.orbit_height + bob, -cos(ang) * f.orbit_radius * 0.72)
	f.node.position = pos
	# Hướng mặt vòng hướng ra phía trước (-Z) hơi chụm về mục tiêu.
	f.node.rotation = Vector3(f.plan.tilt.x * 0.25, -ang * 0.35, f.plan.tilt.z * 0.25)


# ------------------------------------------------------------------ điều khiển
## Ngắm xong: xả. `target_getter` trả về điểm đích (hệ tọa độ toàn cục), được hỏi mỗi khung.
func unleash(target_getter: Callable) -> void:
	if _state != STATE_HOLD:
		return
	_target_getter = target_getter
	_target_pos = _read_target()
	_target_vel = Vector3.ZERO
	_launch_times = BarragePlan.launch_times(_flyers.size(), _seed + 1)
	for idx in _launch_times.size():
		_launch_times[idx] *= 0.58
	_release_clock = 0.0
	_next_launch = 0
	_state = STATE_RELEASE


## Hủy hoặc xả xong: tan dần.
func dismiss() -> void:
	if _state == STATE_IDLE or _state == STATE_FADE:
		return
	_state = STATE_FADE
	_fade_age = 0.0


func clear() -> void:
	for f in _flyers:
		f.node.queue_free()
	_flyers.clear()
	for node in _core_nodes:
		node.queue_free()
	_core_nodes.clear()
	_core_mats.clear()
	for b in _bolts:
		(b["node"] as Node).queue_free()
	_bolts.clear()
	for b in _bursts:
		(b["node"] as Node).queue_free()
	_bursts.clear()
	_state = STATE_IDLE


func is_busy() -> bool:
	return _state == STATE_HOLD or _state == STATE_RELEASE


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
	_update_core(delta)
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


func _update_core(delta: float) -> void:
	var scale_air := CORE_AIR_SCALE if _airborne else 1.0
	var lvl_mul := 1.0 + 0.14 * float(_level - 1)
	for i in _core_nodes.size():
		var node := _core_nodes[i]
		var mat := _core_mats[i]
		var rev := clampf((_age - float(i) * 0.08) / 0.35, 0.0, 1.0)
		var dissolve := 0.0
		if _state == STATE_RELEASE:
			dissolve = clampf(_release_clock / 0.45, 0.0, 1.0)
		elif _state == STATE_FADE:
			dissolve = clampf(_fade_age / FADE_OUT_TIME, 0.0, 1.0)
		_core_angles[i] += CORE_SPINS_DEG[i] * (1.0 + 0.5 * float(_level - 1)) * delta
		var scl := CORE_RADII[i] * lvl_mul * scale_air * (0.4 + 0.6 * rev)
		var pos := Vector3(0.0, CENTER_HEIGHT, CORE_OFFSET_Z + CORE_Z[i] * scale_air)
		var rot := Basis(Vector3.BACK, deg_to_rad(_core_angles[i]))
		node.transform = Transform3D(rot.scaled(Vector3.ONE * maxf(scl, 0.01)), pos)
		node.visible = rev > 0.01 and dissolve < 0.99
		mat.set_shader_parameter("reveal", rev)
		mat.set_shader_parameter("dissolve", dissolve)
		mat.set_shader_parameter("intensity", 0.85 * lvl_mul * (1.0 - 0.3 * dissolve))


func _update_flyer(i: int, f: Flyer, delta: float) -> void:
	var node := f.node
	f.flash = maxf(f.flash - FLASH_DECAY * delta, 0.0)
	var rev := clampf((_age - f.spawn_age) / REVEAL_TIME, 0.0, 1.0)
	rev = ease(rev, -1.8) if rev < 1.0 else 1.0
	var breath := 0.0
	match f.phase:
		PHASE_HOLD:
			_place_held_flyer(i, f)
			if _age - f.spawn_age > REVEAL_TIME:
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
		rev = minf(rev, 1.0 - clampf(_fade_age / FADE_OUT_TIME, 0.0, 1.0))
	node.visible = rev > 0.002
	node.set_instance_shader_parameter("reveal", rev)
	node.set_instance_shader_parameter("spin", _age * f.plan.spin * 2.2)
	node.set_instance_shader_parameter("flash", f.flash + breath)



func _launch_due(_delta: float) -> void:
	_release_clock += _delta
	while _next_launch < _launch_times.size() and _release_clock >= _launch_times[_next_launch]:
		_launch(_next_launch)
		_next_launch += 1


func _launch(i: int) -> void:
	var f := _flyers[i]
	f.gpos = f.node.global_position
	f.node.top_level = true
	f.node.global_position = f.gpos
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
	node.top_level = true
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.global_position = origin
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	node.look_at(origin + dir, up)
	node.rotate_object_local(Vector3.RIGHT, PI * 0.5)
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
	node.top_level = true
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
