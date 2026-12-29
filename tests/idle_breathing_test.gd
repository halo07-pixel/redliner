extends SceneTree
## Test IdleBreathing & IdleBreathingRig:
## - Clip idle tĩnh (không tự thở), IdleBreathing gắn vào Skeleton3D trước FlightPose.
## - Chỉ thở khi ở Idle thuần (1.5 deg mỗi xương Spine & Chest, chu kỳ ~4.0 s).
## - Tắt / ramp về 0 mượt khi di chuyển, đánh, bay, lăn, ngã/ragdoll, không kẹt góc thở.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/idle_breathing_test.gd

var _failures: int = 0


func _initialize() -> void:
	await process_frame
	await _run_all()
	print("idle_breathing_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _run_all() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _wait_physics(6)

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	var player := director.player as CharacterBody3D
	var inv := player.get_node("Inventory") as Inventory
	var baton_idx: int = inv.bag.find(load("res://data/items/baton.tres"))
	if baton_idx >= 0:
		inv.quick_transfer(&"bag", baton_idx)
	var anim := player.get_node("Animator")
	var skel: Skeleton3D = player.find_children("*", "Skeleton3D", true, false)[0]
	var breath := skel.get_node_or_null("IdleBreathing") as IdleBreathing
	var flight_pose := skel.get_node_or_null("FlightPose") as FlightPose

	_check(breath != null, "IdleBreathing duoc gan vao Skeleton3D")
	_check(flight_pose != null, "FlightPose van ton tai tren Skeleton3D")
	if breath == null or flight_pose == null:
		world.queue_free()
		return
	_check(breath.get_index() < flight_pose.get_index(), "IdleBreathing dung truoc FlightPose trong Skeleton3D")

	# 1. Clip idle tĩnh: kiểm tra các keyframe trong clip idle giữ nguyên giá trị (không tự thở).
	var idle_clip: Animation = anim._anim_player.get_animation(&"idle")
	var static_ok := true
	for i in idle_clip.get_track_count():
		if idle_clip.track_get_type(i) == Animation.TYPE_ROTATION_3D and idle_clip.track_get_key_count(i) >= 2:
			var q0: Quaternion = idle_clip.track_get_key_value(i, 0)
			var q1: Quaternion = idle_clip.track_get_key_value(i, idle_clip.track_get_key_count(i) - 1)
			if not q0.is_equal_approx(q1):
				static_ok = false
	_check(static_ok, "Clip idle tinh hoan toan (khong tho dup)")

	# 2. Đứng yên ở Idle -> weight tăng lên 1.0, góc thở dao động sin ~±1.5 deg trong 4 giây.
	await _wait_physics(60)
	_check(is_equal_approx(breath.get_weight(), 1.0), "Trong Idle weight ramp len 1.0 (w=%.3f)" % breath.get_weight())
	var min_deg := 99.0
	var max_deg := -99.0
	for _i in 240:  # 4.0s ở 60 fps
		await physics_frame
		var d := breath.get_current_angle_deg()
		min_deg = minf(min_deg, d)
		max_deg = maxf(max_deg, d)
	_check(max_deg > 1.40 and max_deg <= 1.52, "Bien do tho duong ~1.5 deg (max=%.3f)" % max_deg)
	_check(min_deg < -1.40 and min_deg >= -1.52, "Bien do tho am ~-1.5 deg (min=%.3f)" % min_deg)

	# 3. Đang đứng yên nhưng tung đòn đánh -> is_pure_idle = false, weight giảm xuống.
	var w_before_atk := breath.get_weight()
	anim.on_attacked()
	await _wait_physics(4)
	_check(not anim.is_pure_idle(), "Khi danh is_pure_idle = false")
	_check(breath.get_weight() < w_before_atk, "Weight giam khi danh (%.3f < %.3f)" % [breath.get_weight(), w_before_atk])
	await _wait_physics(45)
	_check(anim.is_pure_idle(), "Sau khi danh xong quay lai Idle")
	await _wait_physics(20)
	_check(breath.get_weight() > 0.9, "Weight hoi phuc sau khi ket thuc danh")

	# 4. Chuyển sang di chuyển -> weight ramp mượt về 0.0.
	for _i in 25:
		player.velocity = Vector3(0.0, 0.0, -3.5)
		await physics_frame
	_check(not anim.is_pure_idle(), "Khi di chuyen is_pure_idle = false")
	_check(breath.get_weight() < 0.05, "Di chuyen -> weight ramp ve 0 (w=%.3f)" % breath.get_weight())
	player.velocity = Vector3.ZERO
	await _wait_physics(30)

	# 5. Chuyển nhanh sang Bay -> IdleBreathing tắt, FlightPose chạy không kẹt góc.
	var flight := player.get_node("Flight") as FlightController
	_check(flight.start(1), "Bat dau bay thanh cong")
	await _wait_physics(22)
	_check(not breath.active and is_equal_approx(breath.get_weight(), 0.0), "Khi bay IdleBreathing tat han")
	_check(flight_pose.active, "FlightPose hoat dong khi bay")
	flight.stop(FlightController.Reason.TOGGLED)
	for _i in 120:
		await physics_frame
		if player.is_on_floor() and anim.is_pure_idle():
			break
	await _wait_physics(25)
	_check(anim.is_pure_idle() and breath.get_weight() > 0.9, "Ha canh ve Idle thi tho hoat dong lai (w=%.3f)" % breath.get_weight())

	# 6. Chuyển nhanh sang Ragdoll -> tắt ngay lập tức, sau đứng dậy hồi phục bình thường.
	player.ragdoll(Vector3(2.0, 1.5, 2.0))
	await _wait_physics(3)
	_check(not breath.active and is_equal_approx(breath.get_weight(), 0.0), "Ragdoll tat tho ngay lap tuc (khong ket goc)")
	for _i in 180:
		await physics_frame
		if player._state == player.State.NORMAL:
			break
	await _wait_physics(25)
	_check(player._state == player.State.NORMAL and anim.is_pure_idle(), "Sau ragdoll ve State.NORMAL + Idle")
	_check(breath.get_weight() > 0.9, "Sau ragdoll tho hoat dong binh thuong (w=%.3f)" % breath.get_weight())

	world.queue_free()
	await process_frame
	await process_frame


func _wait_physics(n: int) -> void:
	for _i in n:
		await physics_frame


func _check(ok: bool, msg: String) -> void:
	if ok:
		print("PASS: ", msg)
	else:
		_failures += 1
		print("FAIL: ", msg)
