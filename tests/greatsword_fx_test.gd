extends "res://tests/test_base.gd"
## Hiệu ứng nặng của đại kiếm: vệt theo lưỡi kiếm chỉ có quanh lúc chém, hộp quét trúng hai bên,
## tiếng vung phát trước lúc chạm, đòn kết nứt đất đúng lúc kiếm chạm đất và khựng lâu hơn.

var _player: CharacterBody3D
var _combat: PlayerCombat
var _fx: GreatswordFX
var _log: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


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
	sphere.radius = 0.2
	shape.shape = sphere
	hurtbox.add_child(shape)
	holder.add_child(hurtbox)
	root.add_child(holder)
	holder.global_position = at
	return health


func _swing(step: int) -> void:
	_player.get_node("Stamina").restore(100.0)
	_combat._start_swing(step)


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
	_combat = _player.get_node("Combat")
	_fx = _player.get_node("GreatswordFx")
	var animator := _player.get_node("Animator")
	var inventory: Inventory = _player.get_node("Inventory")
	var sword: ItemData = load("res://data/items/greatsword.tres")
	inventory.quick_transfer(&"bag", inventory.bag.find(sword))
	await _frames(30)
	_fx.whoosh.connect(func(step: int) -> void: _log.append(["whoosh", step, _combat._gs_time]))
	_combat.heavy_smashed.connect(func(o: Vector3, _d: Vector3, _p: float) -> void:
		_log.append(["slam", o, _combat._gs_time]))

	var at := _player.global_position
	var side := _dummy(at + Vector3(1.6, 1.0, -0.8))
	var far := _dummy(at + Vector3(0.0, 1.0, -3.2))
	_swing(0)
	await _frames(8)
	_check(_fx.trail_point_count() == 0, "đang lấy đà: chưa có vệt")
	await _frames(14)
	_check(_fx.trail_point_count() > 3, "quanh lúc chém: có vệt (%d điểm)" % _fx.trail_point_count())
	_check(not _player.get_node("Body/Hitbox/Swing").visible, "không còn vòng cung ngang")
	await _frames(30)
	_check(side.current < 1000.0, "đòn quét trúng mục tiêu lệch bên 1,6 m")
	_check(far.current == 1000.0, "không trúng mục tiêu cách 3,2 m")
	_check(_fx.trail_point_count() == 0, "vệt tắt hẳn")
	var shape_node: CollisionShape3D = _player.get_node("Body/Hitbox/Shape")
	_check(shape_node.shape is SphereShape3D and shape_node.position == Vector3.ZERO, "xong đòn: hitbox trở lại quả cầu")
	_check(_log.size() == 1 and _log[0][0] == "whoosh" and _log[0][2] < 0.30, "tiếng vung phát trước lúc chạm: %s" % str(_log))
	side.get_parent().queue_free()
	far.get_parent().queue_free()
	await _frames(60)

	# Đòn kết chém hụt: nứt đất lúc kiếm chạm đất, không phải lúc bật hitbox.
	_log.clear()
	_swing(2)
	await _frames(80)
	var slams := _log.filter(func(e: Array) -> bool: return e[0] == "slam")
	_check(slams.size() == 1 and slams[0][2] >= 0.54 and slams[0][2] < 0.60, "nứt đất ở ~0,55 s: %s" % str(slams))
	var reach: float = _player.global_position.z - (slams[0][1] as Vector3).z if slams.size() == 1 else 0.0
	_check(reach > 1.7 and reach < 2.2, "nứt đất ngay chỗ mũi kiếm (%.2f m)" % reach)
	await _frames(40)

	# Đòn kết trúng: khựng 0,14 s.
	var front := _dummy(_player.global_position + Vector3(0.0, 1.0, -1.6))
	_swing(2)
	var stopped := 0
	for i in 90:
		await _frames(1)
		stopped += 1 if animator.is_hit_stopped() else 0
	_check(front.current < 1000.0 and stopped >= 8, "đòn kết trúng thì khựng (%d khung)" % stopped)

	# Huỷ đòn giữa lấy đà: không vệt, không tiếng, không nứt đất.
	await _frames(40)
	_log.clear()
	_swing(2)
	await _frames(10)
	_combat.cancel_swing()
	await _frames(50)
	_check(_log.is_empty() and _fx.trail_point_count() == 0, "đã huỷ: không vệt, tiếng, nứt đất: %s" % str(_log))

	print("greatsword_fx_test: ", "PASS" if _failures == 0 else "%d FAIL" % _failures)
	quit(1 if _failures > 0 else 0)
