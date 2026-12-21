extends "res://tests/test_base.gd"
## Mảnh vỡ đã hẹn giờ tan vẫn phải gây sát thương và nhấc/ném được cho tới khi thật sự tan.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/debris_fade_test.gd

var _world: Node
var _arena: ArenaBuilder
var _director: ArenaDirector


func _initialize() -> void:
	create_timer(180.0).timeout.connect(func() -> void:
		printerr("TIMEOUT debris_fade_test")
		quit(1)
	)
	await process_frame
	_world = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(_world)
	await _wait(4)
	_arena = _world.get_node("Arena") as ArenaBuilder
	_director = _world.get_node("ArenaDirector") as ArenaDirector
	_director.set_boss_ai_enabled(false)

	await _cleaved_top_hurts_boss()
	await _thrown_debris_hurts_boss()
	await _held_debris_lives_and_releases()
	await _sooner_deadline_wins()

	_world.queue_free()
	await process_frame
	print("debris_fade_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _cleaved_top_hurts_boss() -> void:
	var prop: DestructibleProp = null
	for child in _arena._built_root.get_children():
		if child is DestructibleProp and child.visual_kind == DestructibleProp.VisualKind.RUNE_PILLAR:
			prop = child
			break
	var boss := _director.boss as Boss
	boss.global_position = prop.global_position + Vector3(3.0, 0.1, 0.0)
	await _wait(20)
	var health := boss.get_node("Health") as Health
	var before := health.current
	prop.cleave(prop.global_position + Vector3.UP * 3.0, Vector3.RIGHT, Vector3.RIGHT * 9.0)
	await _wait(240)
	_check(health.current < before, "than tru do gay sat thuong Boss (%.0f -> %.0f)" % [before, health.current])


func _thrown_debris_hurts_boss() -> void:
	var boss := _director.boss as Boss
	boss.global_position = _arena.center + Vector3(0.0, 0.1, 0.0)
	await _wait(20)
	var chunk := _spawn_chunk(boss.global_position + Vector3(8.0, 2.5, 0.0))
	chunk.fade_and_free(8.0)
	chunk.set_kinetic_held(true)
	_check(chunk.collision_layer == 0 and chunk.gravity_scale == 0.0, "manh da hen gio van giu duoc bang Tu Luc")
	chunk.set_kinetic_held(false)
	chunk.arm_projectile(40.0, 10.0)
	chunk.linear_velocity = Vector3(-22.0, 1.5, 0.0)
	var health := boss.get_node("Health") as Health
	var before := health.current
	await _wait(90)
	_check(health.current < before, "manh nem gay sat thuong Boss (%.0f -> %.0f)" % [before, health.current])


func _held_debris_lives_and_releases() -> void:
	var chunk := _spawn_chunk(_arena.center + Vector3(10.0, 2.0, 10.0))
	chunk.fade_and_free(0.5)
	chunk.set_kinetic_held(true)
	await _wait(120)
	_check(is_instance_valid(chunk), "dang cam thi khong het han")
	if not is_instance_valid(chunk):
		return
	chunk.set_kinetic_held(false)
	await _wait(int((PhysicsDebris.RELEASED_LIFE - 0.5) * 60.0))
	_check(is_instance_valid(chunk), "tha ra van song gan het RELEASED_LIFE")
	await _wait(90)
	_check(not is_instance_valid(chunk), "tha ra roi thi cuoi cung cung tan")


func _sooner_deadline_wins() -> void:
	var chunk := _spawn_chunk(_arena.center + Vector3(-10.0, 2.0, 10.0))
	chunk.fade_and_free(5.0)
	chunk.fade_and_free(0.3)
	chunk.fade_and_free(5.0)
	await _wait(10)
	_check(is_instance_valid(chunk) and chunk.collision_layer == PhysicsDebris.DEBRIS_LAYER, "chua toi han thi con va cham")
	await _wait(90)
	_check(not is_instance_valid(chunk), "han som hon thang")


func _spawn_chunk(at: Vector3) -> PhysicsDebris:
	var chunk := PhysicsDebris.new()
	chunk.configure_shape(Vector3(0.7, 0.7, 0.7), null, 16.0, false, true, 5)
	_arena._built_root.add_child(chunk)
	chunk.global_position = at
	return chunk


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame
