extends SceneTree
## Test vật liệu/hình ảnh: đá có normal + roughness map, đuốc có cột và lửa hạt,
## nhân vật và boss có viền sáng, mắt boss phát sáng mạnh hơn.
## Chạy: godot --headless --fixed-fps 60 -s tests/visual_materials_test.gd

var _world: Node
var _frame: int = 0
var _failures: int = 0


func _initialize() -> void:
	_world = load("res://scenes/world.tscn").instantiate()
	root.add_child(_world)


func _physics_process(_delta: float) -> bool:
	_frame += 1
	if _frame == 3:
		_test_arena()
		_test_player()
		_test_boss()
		_world.queue_free()
	elif _frame == 5:
		print("failures=", _failures)
		quit(1 if _failures > 0 else 0)
	return false


func _test_arena() -> void:
	var arena: ArenaBuilder = null
	for child in _world.get_children():
		if child is ArenaBuilder:
			arena = child
	_check(arena != null, "co ArenaBuilder")
	if arena == null:
		return
	var stone: StandardMaterial3D = arena._stone_material
	_check(stone.normal_enabled and stone.normal_texture != null, "da co normal map")
	_check(stone.roughness_texture != null and stone.roughness == 1.0, "da co roughness map")
	var torches := 0
	var torch_particles := 0
	var posts := 0
	for node in arena.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not mi.find_children("*", "OmniLight3D", false, false).is_empty():
			torches += 1
			torch_particles += mi.find_children("*", "GPUParticles3D", false, false).size()
		if mi.mesh is CylinderMesh and (mi.mesh as CylinderMesh).top_radius < 0.1:
			posts += 1
	_check(torches > 0, "co duoc (%d)" % torches)
	_check(torch_particles == torches * 2, "moi duoc co lua + tan lua (%d hat / %d duoc)" % [torch_particles, torches])
	_check(posts == torches, "moi duoc co cot sat (%d)" % posts)
	var ambient := arena.find_children("AmbientParticles", "GPUParticles3D", true, false)
	_check(ambient.size() == 1, "co he thong hat khi quyen toan san")


func _test_player() -> void:
	var model: Node3D = _world.get_node("Player/Body/Model")
	var rimmed := 0
	var total := 0
	for node in model.find_children("PlayerMesh", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for surface in mi.mesh.get_surface_count():
			total += 1
			var mat := mi.get_active_material(surface) as StandardMaterial3D
			if mat and mat.rim_enabled and mat.rim > 0.0:
				rimmed += 1
	_check(total > 0 and rimmed == total, "nhan vat (than + khop): moi be mat co rim (%d/%d)" % [rimmed, total])


func _test_boss() -> void:
	var model: Node3D = _world.get_node("Boss/Body/Model")
	var rimmed := 0
	var total := 0
	var glow_max := 0.0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for surface in mi.mesh.get_surface_count():
			total += 1
			var mat := mi.get_active_material(surface) as StandardMaterial3D
			if mat == null:
				continue
			if mat.rim_enabled:
				rimmed += 1
			if mat.emission_enabled:
				glow_max = maxf(glow_max, mat.emission_energy_multiplier)
				# vật liệu gốc trong glb không bị sửa (đã nhân đôi)
				var original := mi.mesh.surface_get_material(surface) as StandardMaterial3D
				_check(original == null or original.emission_energy_multiplier < mat.emission_energy_multiplier,
					"vat lieu goc cua mat boss khong bi sua")
	_check(total > 0 and rimmed == total, "boss: moi be mat co rim (%d/%d)" % [rimmed, total])
	_check(glow_max > 1.0, "mat boss phat sang manh hon (energy=%.2f)" % glow_max)


func _check(ok: bool, msg: String) -> void:
	if ok:
		print("PASS: ", msg)
	else:
		_failures += 1
		print("FAIL: ", msg)
