extends SceneTree
## Test DestructibleProp: nhận sát thương từ Hurtbox/apply_impact (không vào lock_target),
## vỡ thành mảnh vật lý RigidBody3D khi hết máu, và ArenaDirector.reset_encounter khôi phục lại.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/destructible_prop_test.gd

var _failures: int = 0


func _initialize() -> void:
	await process_frame
	await _test_prop_shatter_and_restore()
	print("destructible_prop_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _test_prop_shatter_and_restore() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await physics_frame
	await physics_frame

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)

	var props := get_nodes_in_group(&"destructible_prop")
	_check(props.size() == 10, "TWILIGHT_RUINS co 10 DestructibleProp: 6 tru + 4 tuong vo (%d)" % props.size())
	if props.is_empty():
		world.queue_free()
		return

	var prop := props[0] as DestructibleProp
	_check(prop.is_intact(), "Tru ban dau con nguyen ven")
	_check(not prop.is_in_group(&"lock_target"), "DestructibleProp khong vao lock_target")
	_check(prop.hurtbox != null and prop.hurtbox.collision_layer == 4, "Hurtbox nam tren layer 4 EnemyHurtbox")

	# Đánh qua Hurtbox giống đòn đánh Player.
	prop.hurtbox.hit(999.0, Vector3.ZERO, director.player)
	await physics_frame
	_check(not prop.is_intact(), "Tru vo sau khi nhan sat thuong du lon")
	_check(prop._debris.size() == prop.shard_count, "Sinh du %d manh vo RigidBody3D" % prop.shard_count)
	if not prop._debris.is_empty():
		var first_debris := prop._debris[0]
		_check(first_debris is RigidBody3D and first_debris.linear_velocity.length() > 1.0,
			"Manh vo la RigidBody3D co van toc vang")

	# Reset trận đấu -> khôi phục lại đủ 6 trụ nguyên vẹn.
	director.reset_encounter()
	await physics_frame
	await physics_frame
	var restored := get_nodes_in_group(&"destructible_prop")
	var intact_count := 0
	for n in restored:
		if n is DestructibleProp and (n as DestructibleProp).is_intact():
			intact_count += 1
	_check(intact_count == 10, "reset_encounter khoi phuc du 10 cong trinh nguyen ven (%d)" % intact_count)

	world.queue_free()
	await process_frame
	await process_frame


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)
