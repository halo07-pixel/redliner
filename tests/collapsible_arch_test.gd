extends "res://tests/test_base.gd"
## Vòm sập trên vành thềm Map 1: đứng yên, gãy một trụ thì xà rơi, gây sát thương Boss, dựng lại khi reset.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/collapsible_arch_test.gd

const EXPECTED_RADIUS := 42.0
const SETTLE_FRAMES := 180


func _initialize() -> void:
	create_timer(180.0).timeout.connect(func() -> void:
		printerr("TIMEOUT collapsible_arch_test")
		quit(1)
	)
	await process_frame
	await _run_all()
	print("collapsible_arch_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _run_all() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _wait_physics(4)
	var arena := world.get_node("Arena") as ArenaBuilder
	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)

	# Cả hai trụ (mỗi phía một lượt), cả hai kiểu gãy.
	for case: Array in [[0, false], [1, true]]:
		await _collapse_case(world, arena, director, case[0], case[1])
	await _ground_case(arena, director)

	world.queue_free()
	await process_frame


func _collapse_case(world: Node, arena: ArenaBuilder, director: ArenaDirector, index: int, use_cleave: bool) -> void:
	var tag := "tru %d %s" % [index, "che" if use_cleave else "vo"]
	var arch := arena._built_root.get_node_or_null("CollapsibleArch") as CollapsibleArch
	_check(arch != null, "%s: co CollapsibleArch" % tag)
	if arch == null:
		return
	var flat := arch.position - arena.center
	_check(absf(Vector2(flat.x, flat.z).length() - EXPECTED_RADIUS) < 0.1, "%s: vom o r = 42" % tag)
	var lintel := arch.get_node_or_null("CollapsibleLintel") as StaticBody3D
	_check(lintel != null and lintel.collision_layer == 1 and lintel.collision_mask == 0, "%s: xa layer 1, mask 0" % tag)
	await _wait_physics(30)
	_check(not arch.has_collapsed(), "%s: khong tu sap" % tag)

	var boss := director.boss as Boss
	boss.global_position = arch.global_position + Vector3(0.0, 0.1, 0.0)
	boss.velocity = Vector3.ZERO
	await _wait_physics(4)
	var health := boss.get_node("Health") as Health
	var before := health.current

	var chunks: Array[PhysicsDebris] = []
	arch.collapsed.connect(func(c: PhysicsDebris) -> void: chunks.append(c))
	var slams := [0]
	var supports := arch._supports
	supports[0].debris_slammed.connect(func(_p: Vector3, _s: float) -> void: slams[0] += 1)
	if use_cleave:
		supports[index].cleave(supports[index].global_position + Vector3.UP * 3.0, Vector3.UP, Vector3.RIGHT)
	else:
		supports[index].apply_impact(1000.0, supports[index].global_position + Vector3.FORWARD * 3.0)
	await _wait_physics(2)
	_check(not arch.has_collapsed(), "%s: co nhip bao truoc, chua roi ngay" % tag)
	_check(lintel.rotation.z * (1.0 if index == 0 else -1.0) > 0.0, "%s: xa nghieng ve tru gay" % tag)
	await _wait_physics(int(CollapsibleArch.WINDUP * 60.0) + 2)

	_check(arch.has_collapsed() and chunks.size() == 1, "%s: xa roi dung mot lan" % tag)
	_check(not supports[0].is_intact() and not supports[1].is_intact(), "%s: ca hai tru deu do" % tag)
	if chunks.size() == 1:
		var chunk := chunks[0]
		_check(chunk.is_in_group(DestructibleProp.GROUP_PROP_DEBRIS), "%s: xa tinh vao tran manh vo" % tag)
		_check(chunk.is_in_group(PhysicsDebris.GROUP_NO_GRASP), "%s: Tu Luc khong nhac xa" % tag)
		var grasp := director.player.get_node("KineticGrasp") as KineticGrasp
		var back := director.player.global_position
		director.player.global_position = chunk.global_position
		grasp.clear_held()
		grasp.try_grasp_or_launch()
		_check(not grasp.held_debris.has(chunk), "%s: bam E canh xa khong nhac duoc" % tag)
		grasp.clear_held()
		director.player.global_position = back

	var slams_at_hit := [-1]
	if chunks.size() == 1:
		chunks[0].hit_enemy.connect(func(_h: Hurtbox, _p: Vector3, _d: float) -> void: slams_at_hit[0] = slams[0])
	await _wait_physics(SETTLE_FRAMES)
	_check(slams_at_hit[0] > 0, "%s: trung Boss la co ho no/rung ngay" % tag)
	_check(health.current < before, "%s: xa roi trung Boss (%.0f -> %.0f)" % [tag, before, health.current])
	_check(get_nodes_in_group(DestructibleProp.GROUP_PROP_DEBRIS).size() <= DestructibleProp.MAX_ACTIVE_DEBRIS,
		"%s: manh vo <= 48" % tag)

	director.reset_encounter()
	director.set_boss_ai_enabled(false)
	await _wait_physics(4)
	var fresh := arena._built_root.get_node_or_null("CollapsibleArch") as CollapsibleArch
	_check(fresh != null and not fresh.has_collapsed() and fresh.get_node_or_null("CollapsibleLintel") != null,
		"%s: reset dung lai vom" % tag)


## Không có Boss bên dưới: xà chạm đất vẫn phải báo cho ArenaDirector.
func _ground_case(arena: ArenaBuilder, director: ArenaDirector) -> void:
	var arch := arena._built_root.get_node("CollapsibleArch") as CollapsibleArch
	(director.boss as Boss).global_position = arena.center + Vector3(0.0, 0.1, 0.0)
	var slams := [0]
	arch._supports[0].debris_slammed.connect(func(_p: Vector3, _s: float) -> void: slams[0] += 1)
	arch._supports[0].apply_impact(1000.0, arch._supports[0].global_position + Vector3.FORWARD * 3.0)
	await _wait_physics(SETTLE_FRAMES)
	_check(slams[0] > 0, "cham dat: co bao cho ArenaDirector")


func _wait_physics(frames: int) -> void:
	for i in frames:
		await physics_frame
