extends SceneTree
## Test BossProjectile: quét va chạm chống xuyên khiên ở tốc độ cao,
## bị Barrier (Thất Tinh Kết Giới) chặn khi bay từ phía trước (±70°), xuyên qua khi bay từ sau lưng,
## và tự hủy khi đụng tường/mặt đất StaticBody3D.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/boss_projectile_test.gd

var _failures: int = 0
var _holder: Node3D
var _health: Health
var _barrier: Barrier
var _hurtbox: Hurtbox


func _initialize() -> void:
	await process_frame
	await _test_direct_hit_without_barrier()
	await _test_blocked_by_barrier_front_high_speed()
	await _test_bypass_barrier_from_behind()
	await _test_despawn_on_wall()
	await _cleanup()
	print("boss_projectile_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _setup() -> void:
	await _cleanup()
	_holder = Node3D.new()
	root.add_child(_holder)
	_health = Health.new()
	_health.max_health = 100.0
	_barrier = Barrier.new()
	_barrier.set_facing(Vector3.FORWARD)
	_hurtbox = Hurtbox.new()
	_hurtbox.collision_layer = 2
	_hurtbox.collision_mask = 0
	_hurtbox.monitoring = false
	_hurtbox.health = _health
	_hurtbox.barrier = _barrier
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	col.shape = cap
	col.position = Vector3(0.0, 0.9, 0.0)
	_hurtbox.add_child(col)
	_holder.add_child(_health)
	_holder.add_child(_barrier)
	_holder.add_child(_hurtbox)
	await physics_frame


func _cleanup() -> void:
	if is_instance_valid(_holder):
		_holder.queue_free()
		_holder = null
		await process_frame
		await process_frame


func _wait_physics(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _test_direct_hit_without_barrier() -> void:
	await _setup()
	var proj := BossProjectile.new()
	_holder.add_child(proj)
	proj.launch(Vector3(0.0, 1.0, -5.0), Vector3(0.0, 0.0, 1.0), 25.0, 22.0, 5.0, 0.35, Color.CYAN)
	await _wait_physics(20)
	_check(is_equal_approx(_health.current, 78.0), "khong bat khien: dan trung tru dung 22 mau")
	_check(not is_instance_valid(proj), "dan tu huy sau khi trung")


func _test_blocked_by_barrier_front_high_speed() -> void:
	await _setup()
	_barrier.raise(1)
	_barrier.set_facing(Vector3.FORWARD)
	# Toc do cao 90 m/s (~1.5 m moi khung 60Hz) de kiem tra ray sweep chong xuyen khien.
	var proj := BossProjectile.new()
	_holder.add_child(proj)
	proj.launch(Vector3(0.0, 1.0, -6.0), Vector3(0.0, 0.0, 1.0), 90.0, 25.0, 5.0, 0.35, Color.CYAN)
	await _wait_physics(10)
	_check(is_equal_approx(_health.current, 100.0), "dan toc do cao tu phia truoc bi Barrier chan tron ven")
	_check(_barrier.knockback_blocked(), "Barrier bao knockback_blocked khi chan dan")
	_check(is_equal_approx(_barrier.model.hp, 15.0), "Barrier giam dung 25 HP (40 -> 15)")
	_check(not is_instance_valid(proj), "dan huy sau khi cham khien")


func _test_bypass_barrier_from_behind() -> void:
	await _setup()
	_barrier.raise(1)
	_barrier.set_facing(Vector3.FORWARD)
	var proj := BossProjectile.new()
	_holder.add_child(proj)
	proj.launch(Vector3(0.0, 1.0, 6.0), Vector3(0.0, 0.0, -1.0), 30.0, 20.0, 5.0, 0.35, Color.ORANGE)
	await _wait_physics(20)
	_check(is_equal_approx(_health.current, 80.0), "dan tu sau lung xuyen qua cung ±70°, tru dung 20 mau")
	_check(not _barrier.knockback_blocked(), "Barrier khong chan don tu sau lung")


func _test_despawn_on_wall() -> void:
	await _setup()
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var wcol := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 4.0, 0.5)
	wcol.shape = box
	wall.add_child(wcol)
	wall.position = Vector3(0.0, 1.0, -2.5)
	_holder.add_child(wall)
	await physics_frame

	var proj := BossProjectile.new()
	_holder.add_child(proj)
	proj.launch(Vector3(0.0, 1.0, -5.0), Vector3(0.0, 0.0, 1.0), 30.0, 20.0, 5.0, 0.35, Color.CYAN)
	await _wait_physics(18)
	_check(is_equal_approx(_health.current, 100.0), "dan dung tuong StaticBody3D khong trung nguoi choi")
	_check(not is_instance_valid(proj), "dan tu huy khi dung tuong")


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)
