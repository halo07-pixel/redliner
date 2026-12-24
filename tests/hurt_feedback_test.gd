extends SceneTree
## Phản hồi khi bị đánh (viền đỏ, hướng đòn, máu thấp, rung theo độ mạnh) và vệt báo xung phong.
## godot --headless --path . --fixed-fps 60 -s tests/hurt_feedback_test.gd

var _failed: int = 0


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failed += 1
		printerr("FAIL: ", label)


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _run() -> void:
	var world: Node = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await _wait(30)
	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_mode(ArenaDirector.Mode.BOSS_RUSH)
	director.set_boss_ai_enabled(false)
	var player := get_first_node_in_group(&"player") as Node3D
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var hurt := world.get_node("HurtOverlay") as HurtOverlay
	var health := player.get_node("Health") as Health
	var rig := player.get_node("CameraRig") as CameraRig
	var motion := player.get_node("MotionFx") as MotionFx
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position = player.global_position + Vector3(0.0, 3.0, 6.0)
	cam.current = true
	await _wait(2)

	var source := Node3D.new()
	root.add_child(source)
	for pair: Array in [[Vector3(0, 0, -5), 0.0], [Vector3(5, 0, 0), PI / 2], [Vector3(-5, 0, 0), -PI / 2], [Vector3(0, 0, 5), PI]]:
		source.global_position = player.global_position + pair[0]
		_check(absf(angle_difference(hurt.screen_angle(source.global_position), pair[1])) < 0.05, "huong %s -> %.2f" % [pair[0], hurt.screen_angle(source.global_position)])

	health.take_damage(5.0, source)
	var light := hurt.flash
	_check(light > 0.0 and hurt.direction == 1.0, "bi danh thi chop va chi huong")
	_check(player.get_node_or_null("UI/DamageFlash") == null, "khong con lop do phu ca man hinh")
	await _wait(80)
	_check(hurt.flash == 0.0 and hurt.direction == 0.0, "tu tat")
	health.take_damage(35.0, source)
	_check(hurt.flash > light, "don nang chop dam hon")
	await _wait(80)
	health.last_damage_is_tick = true
	health.take_damage(4.0, source)
	_check(is_equal_approx(hurt.flash, HurtOverlay.TICK_FLASH) and hurt.direction == 0.0, "nhip chi chop nhe")
	health.last_damage_is_tick = false
	_check(not hurt.low_health, "mau con cao")
	health.take_damage(health.current - 20.0, source)
	await _wait(80)
	_check(hurt.low_health and hurt._rect.visible, "mau thap thi vien con lai")
	health.reset()
	await _wait(2)
	_check(not hurt.low_health and not hurt._rect.visible, "hoi mau thi tat")
	var menu := player.get_node("UI/PauseMenu")
	menu.reduce_flashes_changed.emit(true)
	_check(hurt._reduced, "nghe cong tac giam nhay")

	# Rung theo độ mạnh; sát thương theo nhịp không rung.
	var shakes: Array[float] = []
	for amount: float in [5.0, 35.0]:
		rig._trauma = 0.0
		motion._on_damaged(amount, null)
		shakes.append(rig.get_trauma())
	_check(shakes[1] > shakes[0], "don nang rung manh hon %s" % [shakes])
	rig._trauma = 0.0
	health.last_damage_is_tick = true
	motion._on_damaged(5.0, null)
	_check(rig.get_trauma() == 0.0, "nhip khong rung")
	health.last_damage_is_tick = false

	# Xung phong: có vệt trên đất và tiếng, hướng đứng yên ở nhịp cuối.
	var boss: Boss = director.boss
	var cues: Array[StringName] = []
	boss.tactical_cue.connect(func(c: StringName) -> void: cues.append(c))
	boss.process_mode = Node.PROCESS_MODE_DISABLED
	boss.global_position = player.global_position + Vector3(0.0, 0.0, -20.0)
	boss.velocity = Vector3.ZERO
	boss._state = Boss.State.CHASE
	boss.body.rotation.y = PI
	boss.tactics.reset()
	var ctx := BossAI.Context.new()
	var flat := Vector3(0.0, 0.0, 20.0)
	_check(boss.tactics.dodge(boss, 0.016, ctx, flat), "bat dau xung phong")
	var line: MeshInstance3D = boss._telegraph._line_outer
	_check(line.visible and line.scale.z > 5.0 and cues.has(&"charge"), "co vet va tieng (%s)" % [cues])
	var floor_top := 0.0
	for mesh: MeshInstance3D in world.get_node("Arena/BuiltArena").find_children("*", "MeshInstance3D", false, false):
		if mesh.mesh is CylinderMesh and (mesh.mesh as CylinderMesh).top_radius > 8.0:
			floor_top = maxf(floor_top, (mesh.global_transform * mesh.mesh.get_aabb()).end.y)
	var underside := (line.global_transform * line.mesh.get_aabb()).position.y
	_check(floor_top > 0.0 and underside > floor_top + 0.01, "vet nam tren san (%.3f > %.3f)" % [underside, floor_top])
	_check((-boss._telegraph.global_basis.z).z > 0.99, "vet chi ve phia nguoi choi")
	for i in 16:
		boss.tactics.dodge(boss, 0.016, ctx, flat)
	var side := Vector3(10.0, 0.0, 20.0)
	while boss.tactics.dash.winding():
		boss.tactics.dodge(boss, 0.016, ctx, side)
	_check(absf(boss.velocity.x) < 0.01 and boss.velocity.z > 19.0, "huong da chot, ne ngang la thoat (%s)" % boss.velocity)
	_check(not line.visible, "lao roi thi tat vet")
	boss.tactics.reset()
	boss.tactics.dodge(boss, 0.016, ctx, flat)
	boss.tactics.dash.cancel()
	_check(not line.visible, "huy thi tat vet")

	print("hurt_feedback_test: ", "OK" if _failed == 0 else "%d FAIL" % _failed)
	quit(0 if _failed == 0 else 1)
