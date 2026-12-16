extends SceneTree
## Kiểm thử M1.0: collision cho xà vòm (ArchLintel), trụ đuốc (TorchPost), lan can rìa ngoài
## (OuterParapet_*) và độ dài sương khối (volumetric_fog_length) >= 100 m.
## Chạy: D:\Godot_v4.7.2-stable_win64_console.exe --headless --path . --fixed-fps 60 -s tests/map1_m1_0_test.gd

var _failures: int = 0


func _initialize() -> void:
	await process_frame
	await _run_checks()
	print("map1_m1_0_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _run_checks() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await physics_frame
	await physics_frame

	var arena := world.get_node_or_null("Arena") as ArenaBuilder
	var built := arena.get_node_or_null("BuiltArena") as Node3D
	var world_env := world.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var lighting := world.get_node_or_null("LightingRig") as LightingRig
	_check(arena != null and built != null, "co Arena/BuiltArena")
	_check(world_env != null and world_env.environment != null, "co WorldEnvironment")

	var lintels := 0
	var torch_posts := 0
	var parapets := 0
	var first_lintel: StaticBody3D = null
	var first_torch: StaticBody3D = null
	for child in built.get_children():
		if child is StaticBody3D:
			var sb := child as StaticBody3D
			if String(sb.name).begins_with("ArchLintel"):
				lintels += 1
				if first_lintel == null:
					first_lintel = sb
				_check(sb.collision_layer == 1 and sb.collision_mask == 0, "ArchLintel dung layer 1, mask 0")
			elif String(sb.name).begins_with("TorchPost"):
				torch_posts += 1
				if first_torch == null:
					first_torch = sb
				_check(sb.collision_layer == 1 and sb.collision_mask == 0, "TorchPost dung layer 1, mask 0")
			elif String(sb.name).begins_with("OuterParapet_"):
				parapets += 1
				_check(sb.collision_layer == 1 and sb.collision_mask == 0, "OuterParapet dung layer 1, mask 0")

	_check(lintels == 4, "co du 4 xa vom ArchLintel co collision (%d)" % lintels)
	_check(torch_posts == 6, "co du 6 tru duoc TorchPost co collision (%d)" % torch_posts)
	_check(parapets == 24, "co du 24 doan lan can OuterParapet co collision (%d)" % parapets)

	# Raycast kiem chung Jolt Physics thuc su cham xa vom, tru duoc va lan can.
	var space := (world as Node3D).get_world_3d().direct_space_state
	if first_lintel:
		var lp := first_lintel.global_position
		var q_lintel := PhysicsRayQueryParameters3D.create(lp + Vector3.UP * 4.0, lp + Vector3.DOWN * 4.0, 1)
		var hit_lintel := space.intersect_ray(q_lintel)
		_check(not hit_lintel.is_empty() and hit_lintel.get("collider") == first_lintel,
			"Ray tren cao trung ArchLintel StaticBody3D")
	if first_torch:
		var tp := first_torch.global_position
		var q_torch := PhysicsRayQueryParameters3D.create(tp + Vector3.FORWARD * 2.0, tp + Vector3.BACK * 2.0, 1)
		var hit_torch := space.intersect_ray(q_torch)
		_check(not hit_torch.is_empty() and hit_torch.get("collider") == first_torch,
			"Ray ngang trung TorchPost StaticBody3D")

	var rim_ang := deg_to_rad(15.0)
	var rim_dir := Vector3(cos(rim_ang), 0.0, sin(rim_ang))
	var rim_from := arena.center + rim_dir * (arena.active_radius() - 3.0) + Vector3.UP * 1.0
	var rim_to := arena.center + rim_dir * (arena.active_radius() + 2.0) + Vector3.UP * 1.0
	var q_rim := PhysicsRayQueryParameters3D.create(rim_from, rim_to, 1)
	var hit_rim := space.intersect_ray(q_rim)
	_check(not hit_rim.is_empty() and String((hit_rim.get("collider") as Node).name).begins_with("OuterParapet_"),
		"Ray ra ria dau truong bi chan boi lan can OuterParapet")

	# Kiem tra do dai suong khoi ban dau va sau khi apply_theme.
	_check(world_env.environment.volumetric_fog_length >= 100.0,
		"volumetric_fog_length >= 100 m (got %.1f)" % world_env.environment.volumetric_fog_length)
	if lighting and arena.theme:
		lighting.apply_theme(arena.theme)
		_check(world_env.environment.volumetric_fog_length >= arena.active_radius() * 2.4 - 0.01,
			"LightingRig.apply_theme dong bo volumetric_fog_length >= 2.4x radius (%.1f)" % world_env.environment.volumetric_fog_length)

	world.queue_free()
	await process_frame
	await process_frame


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)
