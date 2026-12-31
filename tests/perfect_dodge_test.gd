extends "res://tests/test_base.gd"
## Né hoàn hảo: lăn sát đòn thì Boss chậm + được Nộ; lăn sớm, không lăn, nhịp sát thương nhỏ
## hoặc đòn đã bật từ trước thì không. Đòn trúng lúc Boss đang chậm không được làm Boss đứng hình.

var _player: CharacterBody3D
var _boss: Boss
var _count := 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


## Chờ hết hồi chiêu rồi đặt người chơi trước mặt Boss (Boss quay mặt về +Z).
func _reset() -> void:
	_boss.hitbox.deactivate()
	await _frames(130)
	_player.get_node("Stamina").restore(100.0)
	_player.get_node("Health").heal(1000.0)
	_boss.global_position = Vector3(0.0, 0.0, -1.9)
	_boss.body.rotation.y = PI
	_player.global_position = Vector3.ZERO
	_player.get_node("Body").rotation.y = 0.0
	_boss._configure_hitbox(_boss.attacks[0])
	_boss.hitbox.damage = 20.0
	await _frames(3)


func _roll() -> void:
	Input.action_press("roll")
	await _frames(1)
	Input.action_release("roll")


func _run() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _frames(10)
	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	_player = director.player as CharacterBody3D
	_boss = director.boss as Boss
	var dodge: PerfectDodge = _player.get_node("PerfectDodge")
	var health: Health = _player.get_node("Health")
	var hurtbox: Hurtbox = _player.get_node("Hurtbox")
	var rage: Rage = _player.get_node("Rage")
	dodge.perfect_dodged.connect(func(_slow: float) -> void: _count += 1)

	# Lăn thoát khỏi vùng đòn ngay trước khi nó bật.
	await _reset()
	var hp := health.current
	var rage_before := rage.current
	await _roll()
	await _frames(8)
	_boss.hitbox.activate()
	await _frames(3)
	_check(_count == 1, "lăn sát đòn: né hoàn hảo (%d)" % _count)
	_check(is_equal_approx(health.current, hp), "không mất máu")
	_check(is_equal_approx(rage.current, rage_before + PerfectDodge.RAGE_GAIN), "được thêm Nộ (%.0f)" % rage.current)
	_check(is_equal_approx(_boss._hit_stop.current_scale(), PerfectDodge.SLOW_SCALE), "Boss bị làm chậm")
	_check(not get_nodes_in_group(&"dodge_ghost").is_empty(), "có bóng ở lại")

	# Chém trúng lúc đang chậm: khựng đúng nhịp rồi về lại chậm, không đứng hình cả quãng.
	_boss.apply_hit_stop(0.1, 0.05)
	_check(is_equal_approx(_boss._hit_stop.current_scale(), 0.05), "khựng vẫn mạnh hơn chậm")
	await _frames(12)
	_check(is_equal_approx(_boss._hit_stop.current_scale(), PerfectDodge.SLOW_SCALE),
			"hết khựng về lại chậm (%.2f)" % _boss._hit_stop.current_scale())
	await _frames(60)
	_check(is_equal_approx(_boss._hit_stop.current_scale(), 1.0), "hết chậm về tốc độ thường")
	_check(get_nodes_in_group(&"dodge_ghost").is_empty(), "bóng tự tan")

	# Lăn quá sớm.
	_count = 0
	await _reset()
	await _roll()
	await _frames(int(PerfectDodge.WINDOW * 60.0) + 6)
	_boss.hitbox.activate()
	await _frames(3)
	_check(_count == 0, "lăn sớm không tính")

	# Đòn đi xuyên khung né.
	await _reset()
	hp = health.current
	await _roll()
	await _frames(4)
	hurtbox.hit(20.0, Vector3.ZERO, _boss)
	_check(_count == 1 and is_equal_approx(health.current, hp), "đòn xuyên khung né: né hoàn hảo (%d)" % _count)

	# Nhịp sát thương nhỏ.
	_count = 0
	await _reset()
	await _roll()
	await _frames(4)
	hurtbox.hit(3.5, Vector3.ZERO, _boss)
	_check(_count == 0, "nhịp nhỏ không tính")

	# Không lăn thì ăn đòn.
	await _reset()
	hp = health.current
	_boss.hitbox.activate()
	await _frames(3)
	_check(_count == 0 and health.current < hp, "đứng yên thì ăn đòn (%.0f -> %.0f)" % [hp, health.current])

	# Đòn đã bật từ trước cú lăn.
	await _reset()
	_player.global_position = Vector3(0.0, 0.0, 6.0)
	_boss.hitbox.activate()
	await _frames(2)
	_player.global_position = Vector3.ZERO
	health.set_invulnerable(false)
	await _roll()
	await _frames(12)
	_check(_count == 0, "đòn bật từ trước không tính (%d)" % _count)

	world.queue_free()
	await _frames(2)
	print("perfect_dodge_test: ", "PASS" if _failures == 0 else "%d FAIL" % _failures)
	quit(1 if _failures > 0 else 0)
