extends SceneTree
## Test Perfect Parry (F): chặn sát thương không tốn HP kết giới trong 0.28 s đầu,
## phản đòn BossProjectile bay ngược về Boss (x1.6 tốc độ, x2 sát thương) và cộng Poise khi parry cận chiến.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/ward_parry_test.gd

var _failures: int = 0
var _parry_count: int = 0


func _initialize() -> void:
	await process_frame
	_test_ward_model_parry_window()
	await _test_projectile_reflect_and_melee_parry()
	print("ward_parry_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _test_ward_model_parry_window() -> void:
	var b := Barrier.new()
	root.add_child(b)
	b.parried.connect(func(_src: Node, _dmg: float) -> void: _parry_count += 1)
	b.raise(1, true)
	b.set_facing(Vector3.FORWARD)
	_check(b.in_parry_window(), "Moi dung ket gioi nam trong cua so Perfect Parry")
	var rem := b.intercept(35.0, Vector3(0.0, 0.0, -3.0))
	_check(rem == 0.0 and b.was_parried() and is_equal_approx(b.model.hp, 40.0),
		"Perfect Parry chan 100%% sat thuong va khong mat HP ket gioi")
	_check(_parry_count == 1, "Barrier phat signal parried")

	b.tick(WardModel.PARRY_WINDOW + 0.05)
	_check(not b.in_parry_window(), "Qua 0.28 s thi het cua so parry")
	var rem2 := b.intercept(20.0, Vector3(0.0, 0.0, -3.0))
	_check(rem2 == 0.0 and not b.was_parried() and is_equal_approx(b.model.hp, 20.0),
		"Sau cua so parry thi chan thuong (tru HP ket gioi)")
	b.queue_free()
	await process_frame


func _test_projectile_reflect_and_melee_parry() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await physics_frame
	await physics_frame

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	var player := director.player as Node3D
	var boss := director.boss as Boss
	var barrier := player.get_node("Barrier") as Barrier
	var p_hurt := player.get_node("Hurtbox") as Hurtbox

	player.global_position = Vector3(0.0, 0.0, 0.0)
	boss.global_position = Vector3(0.0, 0.0, -8.0)
	barrier.set_facing(Vector3.FORWARD)
	barrier.raise(1, true)

	# 1. Đạn Boss bắn vào mặt trước trong cửa sổ Parry -> phản ngược về Boss.
	var proj := BossProjectile.new()
	world.add_child(proj)
	proj.launch(Vector3(0.0, 1.0, -2.0), Vector3.BACK, 20.0, 25.0, 5.0, 0.35, Color.CYAN, boss, player)
	var boss_hp0 := boss.health.current
	for _i in 35:
		await physics_frame
		if boss.health.current < boss_hp0:
			break
	_check(not is_instance_valid(proj) or proj._reflected, "Dan Boss bi phan nguoc ve phia Boss")
	_check(boss.health.current < boss_hp0, "Dan phan don trung Boss gay sat thuong (%.1f -> %.1f)" % [boss_hp0, boss.health.current])

	# 2. Đòn cận chiến Boss trúng trong cửa sổ Parry -> cộng 60 Poise lên Boss.
	boss.set_ai_enabled(true)
	boss._think_left = 2.0
	barrier.raise(1, true)
	var poise0 := boss._poise
	boss.hitbox.damage = 30.0
	boss.hitbox.global_position = p_hurt.global_position
	boss.hitbox.activate()
	await physics_frame
	boss.hitbox.deactivate()
	_check(barrier.was_parried(), "Don can chien bi Perfect Parry")
	_check(boss._poise >= poise0 + 59.0 or boss._state == Boss.State.STAGGERED,
		"Parry can chien cong Poise manh len Boss (poise %.1f -> %.1f)" % [poise0, boss._poise])

	world.queue_free()
	await process_frame
	await process_frame


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)
