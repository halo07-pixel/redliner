extends "res://tests/test_base.gd"
## 8 brazier trên vành thềm Map 1: số lượng, vị trí, va chạm, đèn/lửa, dựng lại khi đổi theme.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/map1_brazier_test.gd

const EXPECTED_COUNT := 8
const EXPECTED_RADIUS := 44.0
const MIN_ANGLE_FROM_LANE_DEG := 20.0  ## Lối bậc thềm (bội 90°) và cổng vòm (45° + bội 90°)
const MIN_PROP_CLEARANCE := 6.0


func _initialize() -> void:
	create_timer(120.0).timeout.connect(func() -> void:
		printerr("TIMEOUT map1_brazier_test")
		quit(1)
	)
	await process_frame
	await _run_all()
	print("map1_brazier_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _run_all() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _wait_physics(4)
	var arena := world.get_node("Arena") as ArenaBuilder
	var director := world.get_node("ArenaDirector") as ArenaDirector

	_check_braziers(world as Node3D, arena)

	director.apply_theme(load("res://data/world/frost_sanctum.tres") as ArenaTheme)
	await _wait_physics(2)
	_check(_braziers(arena).is_empty(), "Theme khac khong co brazier")
	director.apply_theme(load("res://data/world/twilight_ruins.tres") as ArenaTheme)
	await _wait_physics(2)
	_check_braziers(world as Node3D, arena)

	world.queue_free()
	await process_frame


func _check_braziers(world: Node3D, arena: ArenaBuilder) -> void:
	var list := _braziers(arena)
	_check(list.size() == EXPECTED_COUNT, "du %d brazier (%d)" % [EXPECTED_COUNT, list.size()])
	var props: Array[Node] = []
	for child in arena._built_root.get_children():
		if child is DestructibleProp:
			props.append(child)
	var space := world.get_world_3d().direct_space_state

	for body in list:
		var flat := body.position - arena.center
		_check(absf(Vector2(flat.x, flat.z).length() - EXPECTED_RADIUS) < 0.1, "%s o r = 44" % body.name)
		_check(absf(body.position.y - ArenaBuilder.TWILIGHT_TERRACE_HEIGHT) < 0.01, "%s dung tren them" % body.name)
		var deg := fposmod(rad_to_deg(atan2(flat.z, flat.x)), 45.0)
		_check(minf(deg, 45.0 - deg) >= MIN_ANGLE_FROM_LANE_DEG, "%s tranh loi bac va cong vom" % body.name)
		_check(body.collision_layer == 1 and body.collision_mask == 0, "%s layer 1, mask 0" % body.name)

		var from := body.global_position + Vector3(3.0, 1.0, 0.0)
		var query := PhysicsRayQueryParameters3D.create(from, body.global_position + Vector3(0.0, 1.0, 0.0), 1)
		_check(space.intersect_ray(query).get("collider") == body, "%s chan duoc tia layer 1" % body.name)

		var lights := body.find_children("*", "OmniLight3D", false, false)
		_check(lights.size() == 1 and not (lights[0] as OmniLight3D).shadow_enabled, "%s 1 den khong bong" % body.name)
		_check(body.find_children("*", "GPUParticles3D", false, false).size() == 2, "%s co lua va tan lua" % body.name)

		for prop in props:
			_check(body.position.distance_to((prop as Node3D).position) >= MIN_PROP_CLEARANCE,
				"%s cach cong trinh pha huy du xa" % body.name)

	var live := 0
	for tween in arena._torch_tweens:
		if tween.is_valid() and tween.is_running():
			live += 1
	_check(live == arena._torch_tweens.size() and live >= EXPECTED_COUNT, "tween chap chon con song (%d)" % live)


func _braziers(arena: ArenaBuilder) -> Array[StaticBody3D]:
	var out: Array[StaticBody3D] = []
	for child in arena._built_root.get_children():
		if child is StaticBody3D and String(child.name).begins_with("Brazier_"):
			out.append(child)
	return out


func _wait_physics(frames: int) -> void:
	for i in frames:
		await physics_frame
