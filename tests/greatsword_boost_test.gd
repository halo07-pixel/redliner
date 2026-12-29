extends "res://tests/test_base.gd"
## Đại kiếm tăng tốc: lướt ~6 m (khung né giữ nguyên thời lượng), giữ sprint ngay sau lướt thì chạy bứt,
## buông thì phanh; không bay được; camera tụt/hạ rồi trả về.

var _player: CharacterBody3D
var _braked: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _flat_speed() -> float:
	return Vector2(_player.velocity.x, _player.velocity.z).length()


## Lướt tới trước; trả về [quãng đường, số khung bất tử].
func _dash() -> Array:
	var health: Health = _player.get_node("Health")
	var from := _player.global_position
	var immune := 0
	Input.action_press("move_forward")
	Input.action_press("roll")
	for i in 45:
		await _frames(1)
		if i == 6:
			Input.action_release("roll")
			Input.action_release("move_forward")
		immune += 1 if health.invulnerable else 0
	await _frames(30)
	return [_player.global_position.distance_to(from), immune]


func _run() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600, 1, 600)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position.y = -0.5
	root.add_child(floor_body)
	_player = load("res://scenes/player/player.tscn").instantiate()
	root.add_child(_player)
	await _frames(30)
	_player.rush_braked.connect(func() -> void: _braked += 1)
	var rig: CameraRig = _player.get_node("CameraRig")
	var stamina: Stamina = _player.get_node("Stamina")
	var inventory: Inventory = _player.get_node("Inventory")
	var sword: ItemData = load("res://data/items/greatsword.tres")
	inventory.quick_transfer(&"bag", inventory.bag.find(load("res://data/items/baton.tres")))
	await _frames(5)
	_check(stamina.max_stamina == 100.0, "thể lực mặc định 100")

	var plain: Array = await _dash()
	await _frames(60)
	inventory.quick_transfer(&"bag", inventory.bag.find(sword))
	await _frames(30)
	var boost: Array = await _dash()
	_check(boost[0] > plain[0] + 1.5 and boost[0] < 7.5, "lướt bứt xa hơn lăn (%.2f so %.2f m)" % [boost[0], plain[0]])
	_check(absi(boost[1] - plain[1]) <= 2 and boost[1] > 10, "khung né giữ nguyên (%d so %d khung)" % [boost[1], plain[1]])

	# Chỉ giữ Shift (không lướt): chạy thường.
	await _frames(60)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(60)
	_check(not _player.is_rushing() and absf(_flat_speed() - 8.0) < 0.3, "Shift không: chạy 8 m/s (%.2f)" % _flat_speed())

	# Lướt khi đang giữ Shift: vào chạy bứt.
	Input.action_press("roll")
	await _frames(2)
	_check(rig.back_offset > 0.4, "lướt: camera tụt lại (%.2f)" % rig.back_offset)
	await _frames(4)
	Input.action_release("roll")
	await _frames(60)
	_check(_player.is_rushing() and absf(_flat_speed() - 11.5) < 0.3, "chạy bứt 11,5 m/s (%.2f)" % _flat_speed())
	_check(absf(rig.back_offset) < 0.01 and rig.height_drop > 0.2, "camera đuổi kịp và hạ thấp")
	_check(rig.fov_boost > 9.0 and rig.fov_boost < 11.0, "FOV chạy bứt (%.1f)" % rig.fov_boost)
	var before := stamina.current
	await _frames(60)
	_check(before - stamina.current > 13.0, "chạy bứt tốn 15 thể lực/s (%.1f)" % (before - stamina.current))

	Input.action_release("sprint")
	await _frames(30)
	_check(not _player.is_rushing() and _braked == 1, "buông Shift: phanh một lần (%d)" % _braked)
	_check(rig.height_drop < 0.01, "camera trở lại độ cao cũ")
	Input.action_press("sprint")
	await _frames(30)
	_check(not _player.is_rushing(), "bấm lại Shift muộn: không tự bứt")
	Input.action_release("sprint")
	Input.action_release("move_forward")

	# Không bay được khi cầm đại kiếm; tháo ra thì bay, mặc lại giữa trời thì rơi.
	await _frames(60)
	_check(not _player._try_double_space_flight(), "đại kiếm: không cất cánh")
	inventory.move(&"equip", &"hand_right", &"bag", inventory.bag.find(null))
	await _frames(30)
	_check(_player._try_double_space_flight(), "tháo kiếm: cất cánh được")
	await _frames(30)
	_check(_player.is_flying(), "đang bay")
	inventory.quick_transfer(&"bag", inventory.bag.find(sword))
	await _frames(5)
	_check(not _player.is_flying(), "mặc đại kiếm giữa trời: ngừng bay")

	rig.set_shake_scale(0.0)
	_check(rig.shake_scale == 0.0, "thanh rung về 0 được")

	print("greatsword_boost_test: ", "PASS" if _failures == 0 else "%d FAIL" % _failures)
	quit(1 if _failures > 0 else 0)
