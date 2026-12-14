extends SceneTree
## Test TrainingDummy: nhóm lock_target, Hurtbox layer 4, đo DPS + tổng sát thương,
## tự hồi máu và reset sau 3.5 giây không giao chiến, và bật/tắt qua ArenaDirector.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/training_dummy_test.gd

var _failures: int = 0


func _initialize() -> void:
	await process_frame
	await _test_dummy_dps_and_reset()
	await _test_director_dummy_toggle()
	print("training_dummy_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _test_dummy_dps_and_reset() -> void:
	var scene := load("res://scenes/enemy/training_dummy.tscn") as PackedScene
	var dummy := scene.instantiate() as TrainingDummy
	root.add_child(dummy)
	await process_frame
	# Ngắt _process để chủ động tiến thời gian bằng tick() chính xác.
	dummy.set_process(false)

	_check(dummy.is_in_group(&"lock_target"), "TrainingDummy thuoc nhom lock_target")
	_check(dummy.hurtbox != null and dummy.hurtbox.collision_layer == 4, "Hurtbox cua Dummy nam o layer 4")
	_check(dummy.get_lock_point().y > 1.0, "co get_lock_point > 1 m")

	dummy.hurtbox.hit(50.0, Vector3.ZERO, null)
	_check(is_equal_approx(dummy.total_damage, 50.0), "nhan don 50 -> tong = 50")
	_check(is_equal_approx(dummy.current_dps, 50.0), "phat dau tien trong cua so 1s -> DPS = 50")
	_check(dummy.dps_label.text.contains("DPS: 50") and dummy.dps_label.text.contains("Tổng: 50"), "Label3D hien dung DPS va Tong")

	dummy.tick(1.0)
	dummy.hurtbox.hit(100.0, Vector3.ZERO, null)
	_check(is_equal_approx(dummy.total_damage, 150.0), "sau 1s danh them 100 -> tong = 150")
	_check(is_equal_approx(dummy.current_dps, 150.0), "sau 1s -> DPS = 150")

	dummy.tick(1.0)
	dummy.hurtbox.hit(50.0, Vector3.ZERO, null)
	_check(is_equal_approx(dummy.total_damage, 200.0), "sau 2s danh them 50 -> tong = 200")
	_check(is_equal_approx(dummy.current_dps, 100.0), "sau 2s -> DPS = 100")

	dummy.tick(2.0)
	_check(dummy.total_damage > 0.0, "chua qua 3.5s thi chua reset")
	dummy.tick(1.6)
	_check(is_equal_approx(dummy.total_damage, 0.0) and is_equal_approx(dummy.current_dps, 0.0),
		"qua 3.5s khong danh -> reset tong va DPS ve 0")
	_check(is_equal_approx(dummy.health.current, dummy.health.max_health), "sau reset tu hoi day mau")
	_check(dummy.dps_label.text == "DPS: 0 | Tổng: 0", "Label3D ve trang thai ban dau")

	dummy.queue_free()
	await process_frame
	await process_frame


func _test_director_dummy_toggle() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var director := world.get_node("ArenaDirector") as ArenaDirector
	var sandbox := world.get_node("GameUi/SandboxPanel") as SandboxPanel
	var dmg_nums := world.get_node("BossHud/DamageNumbers") as DamageNumbers
	director.set_boss_ai_enabled(false)

	_check(not director.dummy_enabled and director.get_dummy() == null, "ban dau tat Bia tap")
	director.set_dummy_enabled(true)
	await process_frame
	var dummy := director.get_dummy()
	_check(director.dummy_enabled and dummy != null, "bat Bia tap tao TrainingDummy trong world")
	if dummy:
		dummy.hurtbox.hit(60.0, Vector3.ZERO, director.player)
		_check(dmg_nums.get_child_count() > 0, "danh Bia tap hien so sat thuong noi")
	_check(sandbox._dummy_toggle.button_pressed, "SandboxPanel dong bo cong tac Bia tap")

	director.set_dummy_enabled(false)
	await process_frame
	_check(not director.dummy_enabled and director.get_dummy() == null, "tat Bia tap xoa TrainingDummy sach")

	world.queue_free()
	await process_frame
	await process_frame


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)
