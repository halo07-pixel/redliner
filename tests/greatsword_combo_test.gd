extends "res://tests/test_base.gd"
## Combo đại kiếm: đòn chạm trễ theo clip (không phải lúc bấm), sát thương 1/1/2 lần, bấm sớm thì nối đòn,
## đứng khóa chân, lướt hoặc tháo kiếm thì hủy đòn, đánh trúng Boss sắt thật.

var _player: CharacterBody3D
var _tree: AnimationTree
var _combat: PlayerCombat
var _hits: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _click() -> void:
	var down := InputEventAction.new()
	down.action = &"attack"
	down.pressed = true
	_combat._unhandled_input(down)


func _active(shot: String) -> bool:
	return bool(_tree.get("parameters/%s/active" % shot))


## Bù phần đẩy lùi bằng cách đặt lại chỗ đứng của bia trước mỗi đòn.
func _dummy(at: Vector3) -> Health:
	var holder := Node3D.new()
	var health := Health.new()
	health.name = "Health"
	health.max_health = 1000.0
	holder.add_child(health)
	var hurtbox := Hurtbox.new()
	hurtbox.collision_layer = 4
	hurtbox.collision_mask = 0
	hurtbox.health = health
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.5
	shape.shape = sphere
	hurtbox.add_child(shape)
	holder.add_child(hurtbox)
	root.add_child(holder)
	holder.global_position = at
	health.damaged.connect(func(amount: float, _s: Node) -> void: _hits.append(amount))
	return health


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
	_combat = _player.get_node("Combat")
	var inventory: Inventory = _player.get_node("Inventory")
	var sword: ItemData = load("res://data/items/greatsword.tres")
	inventory.quick_transfer(&"bag", inventory.bag.find(sword))
	await _frames(30)
	var dummy := _dummy(_player.global_position + Vector3(0, 1, -1.8))

	# Đòn 1: chưa chạm ngay lúc bấm, chạm ở ~0,3 s.
	var from := _player.global_position
	_click()
	_check(_combat.is_swinging(), "bấm chuột: bắt đầu vung")
	await _frames(12)
	_check(_hits.is_empty(), "0,2 s: chưa chạm (đang lấy đà)")
	_check(_active("Slash1Shot"), "phát clip đòn 1")
	_click()  # bấm sớm
	await _frames(14)
	_check(_hits.size() == 1 and is_equal_approx(_hits[0], 18.0), "đòn 1 chạm, 18 sát thương: %s" % str(_hits))

	# Đòn 2 nối nhờ bấm sớm; đang đánh giữ phím đi ngang cũng không đi.
	Input.action_press("move_right")
	await _frames(14)
	_check(_active("Slash2Shot"), "bấm sớm: nối đòn 2")
	_check(absf(_player.global_position.x - from.x) < 0.15, "đang chém: khóa chân, lệch x %.2f" % absf(_player.global_position.x - from.x))
	Input.action_release("move_right")
	dummy.get_parent().global_position = _player.global_position + Vector3(0, 1, -1.8)
	await _frames(20)
	_check(_hits.size() == 2 and is_equal_approx(_hits[1], 18.0), "đòn 2 chạm, 18 sát thương: %s" % str(_hits))

	# Đòn kết: gấp đôi.
	_click()
	await _frames(20)
	dummy.get_parent().global_position = _player.global_position + Vector3(0, 1, -1.8)
	await _frames(35)
	_check(_hits.size() == 3 and is_equal_approx(_hits[2], 36.0), "đòn kết 36 sát thương: %s" % str(_hits))
	await _frames(60)
	_check(not _combat.is_swinging(), "đánh xong thì thôi")

	# Lướt hủy đòn đang lấy đà: không còn chạm.
	await _frames(60)
	dummy.get_parent().global_position = _player.global_position + Vector3(0, 1, -1.8)
	var before := _hits.size()
	_click()
	await _frames(8)
	Input.action_press("roll")
	await _frames(6)
	Input.action_release("roll")
	_check(not _combat.is_swinging(), "lướt: hủy đòn")
	await _frames(40)
	_check(_hits.size() == before, "đòn đã hủy không gây sát thương")
	_check(not _active("Slash1Shot"), "clip chém đã tắt")

	# Sau đòn hủy, đòn mới bắt đầu lại từ nhát 1; tháo kiếm giữa chừng thì hủy và cổ tay trả về như cũ.
	await _frames(60)
	_click()
	await _frames(14)
	_check(_active("Slash1Shot"), "sau khi hủy: bắt đầu lại từ đòn 1")
	var skeleton: Skeleton3D = _player.find_children("*", "Skeleton3D", true, false)[0]
	var socket := skeleton.find_bone("Socket_HandRight")
	inventory.move(&"equip", &"hand_right", &"bag", inventory.bag.find(null))
	await _frames(30)
	_check(not _combat.is_swinging() and not _active("Slash1Shot"), "tháo kiếm: hủy đòn")
	var rest := skeleton.get_bone_rest(socket).basis.get_rotation_quaternion()
	_check(skeleton.get_bone_pose_rotation(socket).angle_to(rest) < 0.02, "socket tay trả về tư thế gốc")

	# Boss sắt thật.
	inventory.quick_transfer(&"bag", inventory.bag.find(sword))
	dummy.get_parent().queue_free()
	await _frames(60)
	var boss: Node3D = load("res://scenes/enemy/boss.tscn").instantiate()
	boss.set("ai_enabled", false)
	boss.position = _player.global_position + Vector3(0, 0, -2.4)
	root.add_child(boss)
	await _frames(30)
	var boss_health: Health = boss.get_node("Health")
	var hp := boss_health.current
	_click()
	await _frames(40)
	_check(boss_health.current < hp, "Boss sắt mất máu (%.0f -> %.0f)" % [hp, boss_health.current])

	print("greatsword_combo_test: ", "PASS" if _failures == 0 else "%d FAIL" % _failures)
	quit(1 if _failures > 0 else 0)
