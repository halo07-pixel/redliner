class_name GroundPhysicsFx
extends Node3D
## Tương tác vật lý mặt đất (tham chiếu 1.mp4 + Small Magic):
## - Ground Gouge Trail: quét rãnh đất dọc đường tia/chém sát sàn, bật tung đá vụn RigidBody3D
##   và để lại vết cháy/nứt tự mờ.
## - Impact Crater: dựng vành đá lồi quanh tâm nổ, hất tung mảnh vỡ và phát radial impulse.
## Kiểm soát pool cứng (MAX_CHUNKS = 48, MAX_SCARS = 24) để giữ ổn định 60-144 FPS.

const MAX_CHUNKS := 48
const MAX_SCARS := 24
const CHUNK_LIFE := 6.5
const CHUNK_FADE := 0.45
const SCAR_LIFE := 10.0
const SCAR_FADE := 1.8
const SCAR_LIFT := 0.053  # nắp trên của viền đấu trường phủ sàn ở 0,05 m; thấp hơn là bị che
## Vệt cày mảnh khi lết kiếm: pool riêng để không đẩy mất vết chém.
const MAX_DRAG_MARKS := 48
const DRAG_LIFE := 3.5
const DRAG_WIDTH := 0.16

const DRAG_SHADER_CODE := """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float alpha = 1.0;
uniform float heat = 1.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	float grain = hash(floor(UV * vec2(9.0, 24.0)));
	float x = abs(UV.x - 0.5) * 2.0 + (grain - 0.5) * 0.45;
	float groove = 1.0 - smoothstep(0.15, 0.85, x);
	float core = 1.0 - smoothstep(0.0, 0.22, x);
	ALBEDO = vec3(0.015, 0.012, 0.012) + vec3(1.0, 0.32, 0.12) * core * heat * step(0.45, grain) * 1.6;
	ALPHA = clamp(groove * (0.55 + 0.3 * grain) * alpha, 0.0, 1.0);
}
"""

const SCAR_SHADER_CODE := """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 glow_color : source_color = vec4(1.0, 0.5, 0.15, 1.0);
uniform float heat = 1.0;
uniform float alpha = 1.0;
uniform float is_ring = 1.0;
void fragment() {
	vec2 c = UV - vec2(0.5);
	float r = length(c) * 2.0;
	float ang = atan(c.y, c.x);
	float ring_cracks = pow(max(0.0, cos(ang * 7.0 + r * 6.0)), 6.0) * smoothstep(0.15, 0.85, r) * (1.0 - smoothstep(0.85, 1.0, r));
	float jagged = sin(c.y * 34.0) * 0.06 + cos(c.y * 62.0) * 0.03;
	float seam_dist = abs(c.x + jagged);
	float trail_cracks = pow(max(0.0, cos(c.y * 24.0 + abs(c.x) * 14.0)), 5.0) * (1.0 - smoothstep(0.06, 0.42, seam_dist));
	float cracks = is_ring > 0.5 ? ring_cracks : trail_cracks;
	float mask = is_ring > 0.5
		? (1.0 - smoothstep(0.62, 1.0, r)) * (0.45 + 0.55 * smoothstep(0.25, 0.72, r))
		: (1.0 - smoothstep(0.18, 0.48, abs(c.x))) * (1.0 - smoothstep(0.38, 0.5, abs(c.y)));
	float rim_hot = is_ring > 0.5
		? smoothstep(0.55, 0.78, r) * (1.0 - smoothstep(0.82, 0.96, r))
		: (1.0 - smoothstep(0.06, 0.24, seam_dist)) * (1.0 - smoothstep(0.36, 0.5, abs(c.y)));
	float center_seam = is_ring > 0.5 ? 0.0 : (1.0 - smoothstep(0.0, 0.09, seam_dist)) * (1.0 - smoothstep(0.36, 0.5, abs(c.y)));
	vec3 dark_scorch = vec3(0.02, 0.015, 0.025);
	vec3 hot_col = mix(glow_color.rgb, vec3(1.0, 0.42, 0.48), center_seam * 0.5);
	vec3 ember = hot_col * (cracks * 2.2 + rim_hot * 1.45 + center_seam * 4.2) * heat;
	ALBEDO = dark_scorch * (1.0 - cracks * 0.4 * heat) + ember;
	float grain = fract(sin(dot(floor(UV * 46.0), vec2(127.1, 311.7))) * 43758.5453);
	float ember_light = max(ember.r, max(ember.g, ember.b));
	float blend = mix(0.55 + 0.25 * grain, 0.96, clamp(ember_light, 0.0, 1.0));
	ALPHA = clamp(mask * alpha * blend * mix(1.0, smoothstep(0.25, 0.75, grain + mask * 0.6), 0.6), 0.0, 1.0);
}
"""

var _scar_shader: Shader
var _rock_mat: StandardMaterial3D
var _chunks: Array[PhysicsDebris] = []
var _scars: Array[Dictionary] = []
var _drag_shader: Shader
var _drag_marks: Array[Dictionary] = []


func _ready() -> void:
	top_level = true
	add_to_group(&"ground_physics_fx")
	_scar_shader = Shader.new()
	_scar_shader.code = SCAR_SHADER_CODE
	_drag_shader = Shader.new()
	_drag_shader.code = DRAG_SHADER_CODE
	_rock_mat = StandardMaterial3D.new()
	_rock_mat.albedo_color = Color(0.26, 0.25, 0.28)
	_rock_mat.roughness = 0.88
	_rock_mat.metallic = 0.04
	set_process(false)


func spawn_gouge_trail(from: Vector3, to: Vector3, width: float, tint: Color, seed_val: int = 1) -> void:
	if not is_inside_tree():
		return
	var diff := to - from
	var total_len := diff.length()
	if total_len < 0.4:
		return
	var dir := diff / total_len
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	if flat_dir.length_squared() < 0.001:
		flat_dir = Vector3.FORWARD
	else:
		flat_dir = flat_dir.normalized()
	var side := Vector3(-flat_dir.z, 0.0, flat_dir.x)

	var space := get_world_3d().direct_space_state if get_world_3d() else null
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val + 91
	var step_dist := 1.45
	var steps := mini(int(total_len / step_dist) + 1, 16)
	var first_hit := Vector3.INF
	var last_hit := Vector3.INF
	var normal_sum := Vector3.ZERO
	var hit_count := 0

	for i in steps:
		var pt := from + dir * minf(float(i) * step_dist, total_len)
		var hit := _sample_floor_hit(space, pt, 2.7)
		if hit.is_empty():
			continue
		var ground := hit["position"] as Vector3
		var surf_n := hit["normal"] as Vector3
		if not first_hit.is_finite():
			first_hit = ground
		last_hit = ground
		normal_sum += surf_n
		hit_count += 1
		var half_w := clampf(width * 0.45, 0.5, 2.2)
		for s: float in [-1.0, 1.0]:
			var off: Vector3 = side * (s * rng.randf_range(0.18, half_w))
			var vel: Vector3 = (side * s * rng.randf_range(2.2, 5.2)) + flat_dir * rng.randf_range(1.2, 3.6) + surf_n * rng.randf_range(4.2, 7.6)
			_spawn_rock_chunk(ground + off + surf_n * 0.16, rng.randf_range(0.24, 0.48), vel, rng)

	if first_hit.is_finite() and last_hit.is_finite():
		var mid := (first_hit + last_hit) * 0.5
		var mid_hit := _sample_floor_hit(space, mid + Vector3.UP * 1.2, 2.8)
		var trail_n := (mid_hit["normal"] as Vector3) if not mid_hit.is_empty() else (normal_sum / float(maxi(hit_count, 1))).normalized()
		if not mid_hit.is_empty():
			mid = mid_hit["position"] as Vector3
		var seg_vec := last_hit - first_hit
		var seg_xz := Vector3(seg_vec.x, 0.0, seg_vec.z)
		var aim_xz := seg_xz.normalized() if seg_xz.length_squared() > 0.001 else flat_dir
		var seg_len := maxf(first_hit.distance_to(last_hit), 1.8)
		_spawn_scar(mid, Vector2(clampf(width * 0.72, 0.9, 3.2), seg_len), atan2(-aim_xz.x, -aim_xz.z), tint, false, 0, 2.0, null, trail_n)


## Một đoạn vệt cày mảnh giữa hai điểm trên sàn.
func add_drag_mark(from: Vector3, to: Vector3, normal: Vector3 = Vector3.UP) -> void:
	var along := (to - from).slide(normal)
	if not is_inside_tree() or along.length_squared() < 0.0025:
		return
	while _drag_marks.size() >= MAX_DRAG_MARKS:
		_free_node(_drag_marks.pop_front())
	var material := ShaderMaterial.new()
	material.shader = _drag_shader
	var plane := PlaneMesh.new()
	plane.size = Vector2(DRAG_WIDTH, along.length() * 1.15)
	var mark := MeshInstance3D.new()
	mark.top_level = true
	mark.mesh = plane
	mark.material_override = material
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mark)
	var forward := along.normalized()
	mark.global_transform = Transform3D(Basis(forward.cross(normal).normalized(), normal, -forward),
			(from + to) * 0.5 + normal * SCAR_LIFT)
	_drag_marks.append({"node": mark, "mat": material, "age": 0.0})
	set_process(true)


func drag_mark_count() -> int:
	return _drag_marks.size()


func _free_node(entry: Dictionary) -> void:
	var node := entry.get("node") as Node
	if is_instance_valid(node):
		node.queue_free()


func _age_drag_marks(delta: float) -> void:
	for i in range(_drag_marks.size() - 1, -1, -1):
		var mark: Dictionary = _drag_marks[i]
		mark["age"] = float(mark["age"]) + delta
		var age: float = mark["age"]
		if age >= DRAG_LIFE:
			_free_node(mark)
			_drag_marks.remove_at(i)
			continue
		var material := mark["mat"] as ShaderMaterial
		material.set_shader_parameter(&"heat", clampf(1.0 - age / 0.6, 0.0, 1.0))
		material.set_shader_parameter(&"alpha", clampf((DRAG_LIFE - age) / 1.2, 0.0, 1.0))


func spawn_crater(pos: Vector3, radius: float, strength: float, tint: Color, seed_val: int = 1) -> void:
	if not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state if get_world_3d() else null
	var hit := _sample_floor_hit(space, pos + Vector3.UP * 0.8, 4.2)
	var floor_pt := Vector3.INF
	var floor_n := Vector3.UP
	if hit.is_empty():
		if pos.y <= 2.4:
			floor_pt = Vector3(pos.x, 0.0, pos.z)
		else:
			return
	else:
		floor_pt = hit["position"] as Vector3
		floor_n = hit["normal"] as Vector3
	var r := clampf(radius, 1.6, 8.5)
	var s := clampf(strength, 0.3, 1.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val + 211

	_spawn_scar(floor_pt, Vector2(r * 2.1, r * 2.1), rng.randf() * TAU, tint, true, int(roundf(6.0 + 2.0 * s)), r, rng, floor_n)
	var rock_count := clampi(int(roundf(5.0 + 4.0 * s)), 4, 10)
	for i in rock_count:
		var ang := TAU * float(i) / float(rock_count) + rng.randf_range(-0.22, 0.22)
		var radial := Vector3(cos(ang), 0.0, sin(ang))
		var tangent := radial.slide(floor_n)
		if tangent.length_squared() < 0.001:
			tangent = Vector3.RIGHT.slide(floor_n)
		tangent = tangent.normalized()
		var spawn_at := floor_pt + tangent * rng.randf_range(0.25, r * 0.65) + floor_n * 0.22
		var vel := tangent * rng.randf_range(3.5, 8.5 * s) + floor_n * rng.randf_range(4.5, 9.2 * s)
		_spawn_rock_chunk(spawn_at, rng.randf_range(0.28, 0.56), vel, rng)

	blast_nearby_debris(floor_pt, r * 1.45, 9.0 + 7.5 * s)


func blast_nearby_debris(origin: Vector3, radius: float, force: float) -> void:
	if not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group(&"physics_debris"):
		var rb := node as RigidBody3D
		if rb == null or not is_instance_valid(rb):
			continue
		if rb.has_method(&"is_kinetic_held") and bool(rb.call(&"is_kinetic_held")):
			continue
		var diff := rb.global_position - origin
		var dist := diff.length()
		if dist > radius:
			continue
		var dir := Vector3(diff.x, 0.0, diff.z)
		dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
		var falloff := clampf(1.0 - dist / maxf(radius, 0.1), 0.3, 1.0)
		rb.apply_central_impulse((dir * force + Vector3.UP * (force * 0.45)) * falloff * rb.mass * 0.42)


func clear_active() -> void:
	for c in _chunks:
		if is_instance_valid(c):
			c.queue_free()
	_chunks.clear()
	for entry in _scars:
		var node := entry.get("node") as Node
		if is_instance_valid(node):
			node.queue_free()
	_scars.clear()
	for mark in _drag_marks:
		_free_node(mark)
	_drag_marks.clear()
	set_process(false)


func chunk_count() -> int:
	_prune_chunks()
	return _chunks.size()


func scar_count() -> int:
	return _scars.size()


func _process(delta: float) -> void:
	_prune_chunks()
	_age_drag_marks(delta)
	for i in range(_scars.size() - 1, -1, -1):
		var s: Dictionary = _scars[i]
		s["age"] = float(s["age"]) + delta
		var age: float = s["age"]
		var node := s.get("node") as Node3D
		if age >= SCAR_LIFE or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_scars.remove_at(i)
			continue
		var mat := s["mat"] as ShaderMaterial
		var heat := clampf(1.0 - age / 2.2, 0.0, 1.0)
		var fade := 1.0 - clampf((age - (SCAR_LIFE - SCAR_FADE)) / SCAR_FADE, 0.0, 1.0)
		mat.set_shader_parameter(&"heat", heat)
		mat.set_shader_parameter(&"alpha", fade)
		if s.has("rim"):
			var rim := s["rim"] as Node3D
			if is_instance_valid(rim):
				var pop := clampf(age / 0.09, 0.0, 1.0)
				rim.scale = Vector3(1.0, SpellCurves.ease_out_back(pop, 1.1) * fade, 1.0)
	if _scars.is_empty() and _drag_marks.is_empty():
		set_process(false)


func _spawn_rock_chunk(at: Vector3, sz: float, vel: Vector3, rng: RandomNumberGenerator) -> void:
	_prune_chunks()
	while _chunks.size() >= MAX_CHUNKS:
		var oldest := _chunks.pop_front() as PhysicsDebris
		if is_instance_valid(oldest):
			oldest.queue_free()
	var chunk := PhysicsDebris.new()
	var box_sz := Vector3(sz, sz * rng.randf_range(0.65, 1.25), sz * rng.randf_range(0.75, 1.2))
	chunk.configure_shape(box_sz, _rock_mat, 6.5, false, true, rng.randi())
	add_child(chunk)
	chunk.global_position = at
	chunk.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
	chunk.linear_velocity = vel
	chunk.angular_velocity = Vector3(rng.randf_range(-8.0, 8.0), rng.randf_range(-8.0, 8.0), rng.randf_range(-8.0, 8.0))
	chunk.fade_and_free(CHUNK_LIFE, CHUNK_FADE)
	_chunks.append(chunk)


func _spawn_scar(at: Vector3, size: Vector2, yaw: float, tint: Color, is_ring: bool,
		rim_stones: int = 0, radius: float = 2.0, rng: RandomNumberGenerator = null,
		normal: Vector3 = Vector3.UP) -> void:
	while _scars.size() >= MAX_SCARS:
		var oldest: Dictionary = _scars.pop_front()
		var old_node := oldest.get("node") as Node
		if is_instance_valid(old_node):
			old_node.queue_free()

	var root_node := Node3D.new()
	root_node.top_level = true
	add_child(root_node)
	var up := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	var ref_fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var proj_fwd := ref_fwd.slide(up)
	if proj_fwd.length_squared() < 0.0001:
		proj_fwd = Vector3.RIGHT.slide(up)
	var fwd := proj_fwd.normalized()
	var right := fwd.cross(up).normalized()
	root_node.global_position = at + up * SCAR_LIFT
	root_node.global_basis = Basis(right, up, -fwd).orthonormalized()

	var mat := ShaderMaterial.new()
	mat.shader = _scar_shader
	mat.set_shader_parameter(&"glow_color", tint)
	mat.set_shader_parameter(&"heat", 1.0)
	mat.set_shader_parameter(&"alpha", 1.0)
	mat.set_shader_parameter(&"is_ring", 1.0 if is_ring else 0.0)

	var quad := PlaneMesh.new()
	quad.size = size
	var decal := MeshInstance3D.new()
	decal.mesh = quad
	decal.material_override = mat
	decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_node.add_child(decal)

	var entry := {"node": root_node, "mat": mat, "age": 0.0}
	if rim_stones > 0 and rng != null:
		var rim_root := Node3D.new()
		rim_root.scale = Vector3(1.0, 0.05, 1.0)
		root_node.add_child(rim_root)
		for i in rim_stones:
			var ang := TAU * float(i) / float(rim_stones) + rng.randf_range(-0.18, 0.18)
			var slab := MeshInstance3D.new()
			var stone := Vector3(rng.randf_range(0.42, 0.82), rng.randf_range(0.28, 0.54), rng.randf_range(0.34, 0.66))
			slab.mesh = PhysicsDebris.build_faceted_rock(stone, i * 31 + int(radius * 100.0))["mesh"]
			slab.material_override = _rock_mat
			slab.position = Vector3(cos(ang), 0.12, sin(ang)) * (radius * rng.randf_range(0.68, 0.92))
			slab.rotation = Vector3(sin(ang) * 0.55, -ang, -cos(ang) * 0.55)
			rim_root.add_child(slab)
		entry["rim"] = rim_root

	_scars.append(entry)
	set_process(true)


func _prune_chunks() -> void:
	for i in range(_chunks.size() - 1, -1, -1):
		if not is_instance_valid(_chunks[i]):
			_chunks.remove_at(i)


func _sample_floor(space: PhysicsDirectSpaceState3D, origin: Vector3, max_down: float) -> Vector3:
	var hit := _sample_floor_hit(space, origin, max_down)
	return hit["position"] as Vector3 if not hit.is_empty() else Vector3.INF


func _sample_floor_hit(space: PhysicsDirectSpaceState3D, origin: Vector3, max_down: float) -> Dictionary:
	if space == null:
		return {"position": Vector3(origin.x, 0.0, origin.z), "normal": Vector3.UP} if origin.y <= max_down else {}
	var q := PhysicsRayQueryParameters3D.create(origin, origin + Vector3.DOWN * max_down, 1 | 16)
	q.collide_with_areas = false
	q.collide_with_bodies = true
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return {}
	return {
		"position": hit["position"] as Vector3,
		"normal": (hit["normal"] as Vector3).normalized(),
	}
