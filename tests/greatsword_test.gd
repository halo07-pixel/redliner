extends "res://tests/test_base.gd"
## Đại kiếm: mặc vào thì đổi bộ dáng (hai tay trên chuôi), Q thành lướt nhưng giữ quãng đường/khung né/stamina
## của lăn, khóa mục tiêu vẫn quay theo hướng chạy, tháo ra thì trở lại như cũ.

var _player: CharacterBody3D
var _tree: AnimationTree
var _skeleton: Skeleton3D


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _state() -> StringName:
	return (_tree.get("parameters/States/playback") as AnimationNodeStateMachinePlayback).get_current_node()


func _bone(n: String) -> Vector3:
	return (_skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone(n))).origin


func _hands_gap() -> float:
	return _bone("Socket_HandRight").distance_to(_bone("Socket_HandLeft"))


func _run() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position.y = -0.5
	root.add_child(floor_body)
	_player = load("res://scenes/player/player.tscn").instantiate()
	root.add_child(_player)
	await _frames(30)
	_tree = _player.get_node("Animator").find_children("*", "AnimationTree", true, false)[0]
	_skeleton = _player.find_children("*", "Skeleton3D", true, false)[0]
	var inventory: Inventory = _player.get_node("Inventory")
	var stamina: Stamina = _player.get_node("Stamina")
	var health: Health = _player.get_node("Health")
	var body: Node3D = _player.get_node("Body")
	var sword: ItemData = load("res://data/items/greatsword.tres")

	inventory.quick_transfer(&"bag", inventory.bag.find(load("res://data/items/baton.tres")))
	await _frames(15)
	_check(_state() == &"Idle", "đổi sang gậy: Idle thường, đang %s" % _state())
	_check(inventory.quick_transfer(&"bag", inventory.bag.find(sword)), "mặc được đại kiếm từ ba lô")
	await _frames(30)
	_check(_state() == &"HeavyIdle", "mặc kiếm: HeavyIdle, đang %s" % _state())
	_check(_hands_gap() > 0.45, "đứng vác vai 1 tay: tay trái buông tự nhiên (cách %.3f)" % _hands_gap())
	_check(_player.get_node("Loadout").main_weapon() == sword, "đại kiếm là vũ khí chính")

	Input.action_press("move_forward")
	await _frames(40)
	_check(_state() == &"HeavyMove", "chạy: HeavyMove, đang %s" % _state())
	_check(_hands_gap() > 0.45, "chạy kéo kiếm 1 tay: tay trái đánh đối trọng (cách %.3f)" % _hands_gap())

	var before := stamina.current
	var from := _player.global_position
	Input.action_press("roll")
	await _frames(8)
	Input.action_release("roll")
	_check(bool(_tree.get("parameters/DashShot/active")), "Q: phát clip lướt")
	_check(not bool(_tree.get("parameters/RollShot/active")), "Q: không phát clip lăn")
	_check(health.invulnerable, "Q: vẫn có khung né")
	_check(before - stamina.current > 20.0, "Q: vẫn tốn stamina (%.1f)" % (before - stamina.current))
	Input.action_release("move_forward")
	await _frames(40)
	var dist := _player.global_position.distance_to(from)
	_check(dist > 5.0 and dist < 7.5, "lướt bứt đi ~6 m + trớn (%.2f m)" % dist)
	_check(not health.invulnerable, "hết lướt thì hết khung né")

	# Né lùi (không bấm hướng)
	await _frames(40)
	Input.action_press("roll")
	await _frames(8)
	Input.action_release("roll")
	_check(bool(_tree.get("parameters/BackstepShot/active")), "Q không hướng: clip né lùi")
	await _frames(60)

	# Khóa mục tiêu rồi chạy ngang: thân quay theo hướng chạy; đứng yên thì quay về camera.
	var dummy := Node3D.new()
	root.add_child(dummy)
	_player.set_lock_target(dummy)
	await _frames(30)
	var camera_forward := -body.global_basis.z
	Input.action_press("move_right")
	await _frames(40)
	var velocity := Vector3(_player.velocity.x, 0, _player.velocity.z).normalized()
	_check((-body.global_basis.z).dot(velocity) > 0.95, "khóa + chạy: mặt theo hướng chạy")
	Input.action_release("move_right")
	await _frames(60)
	_check((-body.global_basis.z).dot(camera_forward) > 0.95, "khóa + đứng: mặt quay lại theo camera")
	_player.set_lock_target(null)

	_check(inventory.move(&"equip", &"hand_right", &"bag", inventory.bag.find(null)), "tháo được kiếm")
	await _frames(30)
	_check(_state() == &"Idle", "tháo kiếm: về Idle thường, đang %s" % _state())
	Input.action_press("roll")
	await _frames(8)
	Input.action_release("roll")
	_check(not bool(_tree.get("parameters/BackstepShot/active")), "tháo kiếm: không còn dáng đại kiếm")

	print("greatsword_test: ", "PASS" if _failures == 0 else "%d FAIL" % _failures)
	quit(1 if _failures > 0 else 0)
