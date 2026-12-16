extends SceneTree
## Test phép Hư Không Hố Đen (BLACK_HOLE = 8): nằm trong SpellBook,
## hút Boss nhẹ, nuốt BossProjectile bay ngang vùng ảnh hưởng và phát nổ khi hết giờ.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/black_hole_test.gd

var _failures: int = 0


func _initialize() -> void:
	await process_frame
	await _test_black_hole_interactions()
	print("black_hole_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _test_black_hole_interactions() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await physics_frame
	await physics_frame

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	var player := director.player as Node3D
	var boss := director.boss as Boss
	var book := player.get_node("SpellBook") as SpellBook
	var arsenal := player.get_node("ElementalArsenal") as ElementalArsenal

	var void_skill := book.skill_for(&"void_singularity")
	_check(void_skill != null and void_skill.effect_kind == SpellSkill.EffectKind.BLACK_HOLE,
		"SpellBook co phep void_singularity (BLACK_HOLE)")
	if void_skill == null:
		world.queue_free()
		return

	player.global_position = Vector3(0.0, 0.0, 2.0)
	boss.global_position = Vector3(0.0, 0.0, -14.0)
	var start_boss_z := boss.global_position.z

	# Bắn đạn Boss hướng ngang gần tâm Hố Đen (tại (0, 1.5, -10)).
	var proj := BossProjectile.new()
	world.add_child(proj)
	proj.launch(Vector3(0.0, 1.5, -12.0), Vector3.BACK, 8.0, 20.0, 4.0, 0.35, Color.ORANGE, boss, player)

	# Gọi Hố Đen tại phía trước Player.
	arsenal.execute(void_skill, 2, 0.0, 0.0)
	_check(arsenal.active_count() == 1, "ElementalArsenal dang giu 1 Ho Den")

	var boss_hp0 := boss.health.current
	for _i in 35:
		await physics_frame

	_check(not is_instance_valid(proj), "Ho Den nuot BossProjectile bay ngang tam")
	_check(boss.health.current < boss_hp0, "Ho Den gay sat thuong nhip len Boss")
	_check(boss.global_position.z > start_boss_z, "Ho Den hut Boss ve phia tam (%.2f -> %.2f)" % [start_boss_z, boss.global_position.z])

	arsenal.clear_active()
	_check(arsenal.active_count() == 0, "clear_active don sach Ho Den")

	world.queue_free()
	await process_frame
	await process_frame


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)
