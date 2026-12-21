extends SceneTree
## Đợt 1 "Boss thông minh hơn": nối đòn (follow_up) và cắt ngang khi Player niệm phép.
## godot --headless --path . --fixed-fps 60 -s tests/boss_tactics_test.gd

var _failed: int = 0


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failed += 1
		printerr("FAIL: ", label)


func _attack(id: String) -> BossAttack:
	return load("res://data/boss/%s.tres" % id) as BossAttack


func _ctx(dist: float, phase: int) -> BossAI.Context:
	var ctx := BossAI.Context.new()
	ctx.flat_dist = dist
	ctx.phase = phase
	return ctx


func _run() -> void:
	_test_rules()
	await _test_boss()
	print("boss_tactics_test: ", "OK" if _failed == 0 else "%d FAIL" % _failed)
	quit(0 if _failed == 0 else 1)


func _test_rules() -> void:
	var iron := (load("res://data/boss/profiles/iron_warden.tres") as BossProfile).attacks
	var frost := (load("res://data/boss/profiles/frost_warden.tres") as BossProfile).attacks
	var sky := (load("res://data/boss/profiles/sky_sovereign.tres") as BossProfile).attacks
	for pair in [["lunge", "sweep"], ["sweep", "slam"], ["sky_slash", "sky_dive"], ["frost_bolt", "frost_fan"]]:
		_check(_attack(pair[0]).follow_up == _attack(pair[1]), "%s noi sang %s" % pair)
	var slam := _attack("slam")
	_check(BossAI.can_chain(slam, iron, _ctx(2.0, 1)), "Thiet Khoi noi quet -> dap")
	_check(not BossAI.can_chain(slam, frost, _ctx(2.0, 1)), "Bang Ve khong co dap, khong duoc noi")
	_check(not BossAI.can_chain(slam, iron, _ctx(9.0, 1)), "ngoai tam thi khong noi")
	var fan := _attack("frost_fan")
	_check(not BossAI.can_chain(fan, frost, _ctx(8.0, 1)), "giai doan 1 chua noi sang chieu giai doan 2")
	_check(BossAI.can_chain(fan, frost, _ctx(8.0, 2)), "giai doan 2 noi bang tien -> quat bang")
	for list: Array in [iron, frost, sky]:
		for dist in [2.0, 6.0, 11.0]:
			for i in 40:
				var a := BossAI.choose_interrupt(list, _ctx(dist, 2), null, 0, float(i) / 40.0)
				_check(a != null and a.skill_kind == BossAttack.SkillKind.ATTACK and a.damage > 0.0 and not a.is_jump(),
					"chieu cat ngang hop le o %s m" % dist)


func _step(boss: Boss, seconds: float) -> void:
	for i in int(seconds * 60.0):
		# Khoá đồng hồ suy nghĩ để chỉ còn phản ứng cắt ngang được quyền ra đòn.
		boss._think_left = 100.0
		await physics_frame


func _test_boss() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position.y = -0.5
	root.add_child(floor_body)
	var player := load("res://scenes/player/player.tscn").instantiate() as Node3D
	player.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(player)
	var boss := load("res://scenes/enemy/boss.tscn").instantiate() as Boss
	root.add_child(boss)
	await process_frame
	boss.apply_profile(load("res://data/boss/profiles/iron_warden.tres") as BossProfile)
	var caster := player.get_node("Spell") as SpellCaster
	player.global_position = -boss.body.global_basis.z * 8.0
	await _step(boss, 0.3)
	_check(boss._state == Boss.State.CHASE, "boss dang duoi (state %s)" % boss._state)

	await _step(boss, 0.5)
	_check(boss._state == Boss.State.CHASE, "khong niem thi khong cat ngang")
	player.global_position = boss.global_position - boss.body.global_basis.z * 8.0

	caster.phase = SpellCaster.Phase.CHARGE
	await _step(boss, 0.2)
	_check(boss._state == Boss.State.CHASE, "chua du tre phan ung thi chua ra don")
	await _step(boss, 0.3)
	_check(boss._state == Boss.State.ATTACK and boss._punish_cd > 0.0, "niem phep bi cat ngang")

	boss.hitbox.deactivate()
	boss._state = Boss.State.CHASE
	await _step(boss, 1.0)
	_check(boss._state == Boss.State.CHASE, "dang hoi thi khong cat ngang lien tiep")
	caster.phase = SpellCaster.Phase.IDLE

	var sweep := _attack("sweep")
	var slam := _attack("slam")
	player.global_position = boss.global_position - boss.body.global_basis.z * 2.0
	var chains := 0
	for i in 30:
		boss._start_attack(sweep, player, Vector3.FORWARD)
		boss._finish_attack(player, Vector3.FORWARD, 2.0)
		if boss._state == Boss.State.ATTACK and boss._attack == slam:
			chains += 1
			slam.follow_up = sweep
			boss._finish_attack(player, Vector3.FORWARD, 2.0)
			slam.follow_up = null
			_check(boss._state != Boss.State.ATTACK, "chi noi mot don")
	_check(chains > 5 and chains < 30, "noi don co xac suat (%d/30)" % chains)
