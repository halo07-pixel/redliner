extends SceneTree
## Test AimAssist: lọc mục tiêu trong nón 10-15°, ưu tiên gần tâm nhất, ưu tiên LockOn, bỏ qua mục tiêu chết.
## Chạy: godot --headless --path . -s tests/aim_assist_test.gd

var _failures: int = 0


func _initialize() -> void:
	await process_frame
	_test_pick_point()
	await _test_find_target_scene()
	for child in root.get_children():
		child.queue_free()
	await process_frame
	print("aim_assist_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _test_pick_point() -> void:
	var origin := Vector3.ZERO
	var dir := Vector3.FORWARD  # (0, 0, -1)

	_check(AimAssist.pick_point(origin, dir, []) == -1, "mang rong -> -1")
	_check(AimAssist.pick_point(origin, Vector3.ZERO, [Vector3(0, 0, -5)]) == -1, "huong 0 -> -1")

	# Điểm lệch 20° (ngoài nón 12.5°) và điểm xa 40m (ngoài 35m) bị bỏ qua.
	var wide := Vector3(sin(deg_to_rad(20.0)) * 10.0, 0.0, -cos(deg_to_rad(20.0)) * 10.0)
	var far := Vector3(0.0, 0.0, -40.0)
	var near_zero := Vector3(0.0, 0.0, -0.01)
	_check(AimAssist.pick_point(origin, dir, [wide, far, near_zero]) == -1, "bo qua ngoai non, qua xa, qua gan")

	# Điểm 1: gần hơn (6m) nhưng lệch 10°; Điểm 2: xa hơn (16m) nhưng lệch 2° -> chọn điểm gần tâm hơn.
	var p1 := Vector3(sin(deg_to_rad(10.0)) * 6.0, 0.0, -cos(deg_to_rad(10.0)) * 6.0)
	var p2 := Vector3(-sin(deg_to_rad(2.0)) * 16.0, 0.0, -cos(deg_to_rad(2.0)) * 16.0)
	_check(AimAssist.pick_point(origin, dir, [p1, p2]) == 1, "uu tien muc tieu gan tam hon")

	# Cùng góc (0°) -> chọn điểm gần hơn.
	_check(AimAssist.pick_point(origin, dir, [Vector3(0, 0, -15), Vector3(0, 0, -8)]) == 1, "cung goc -> chon gan hon")


func _test_find_target_scene() -> void:
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.5, 4)
	root.add_child(cam)
	cam.current = true
	cam.look_at(Vector3(0, 1.5, -10), Vector3.UP)

	var dead := _make_target(Vector3(0, 0, -10), true)
	var center := _make_target(Vector3(0.8, 0, -12), false)
	var side := _make_target(Vector3(-3.5, 0, -8), false)
	var lock_on := LockOn.new()
	lock_on.origin = cam
	root.add_child(lock_on)
	await process_frame

	var chosen := AimAssist.find_target(cam, self, lock_on)
	_check(chosen == center, "bo qua muc tieu chet, chon muc tieu trong non gan tam: %s" % chosen)

	# Khi LockOn đang khóa `side` (dù lệch xa tâm hơn), LockOn vẫn ưu tiên số 1.
	lock_on.target = side
	_check(AimAssist.find_target(cam, self, lock_on) == side, "LockOn luon uu tien hon AimAssist")

	for n in [cam, dead, center, side, lock_on]:
		n.queue_free()


func _make_target(pos: Vector3, is_dead: bool) -> Node3D:
	var n := Node3D.new()
	n.add_to_group(&"lock_target")
	var hp := Health.new()
	hp.name = "Health"
	hp.max_health = 100.0
	n.add_child(hp)
	root.add_child(n)
	n.global_position = pos
	if is_dead:
		hp.take_damage(999.0)
	return n


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)
