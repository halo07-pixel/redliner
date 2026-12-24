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
	_test_depth_rules()
	await _test_boss()
	await _test_depth()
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


	# Không còn khoảng đứng an toàn: tầm nào tới 12 m cũng có đòn cắt ngang ở giai đoạn 1.
	for list: Array in [iron, frost, sky]:
		for k in 241:
			var d := k * 0.05
			_check(BossAI.choose_interrupt(list, _ctx(d, 1), null, 0, 0.5) != null, "co don cat ngang o %.2f m" % d)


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
	_check(boss._state == Boss.State.ATTACK and boss.tactics.punish_cd > 0.0, "niem phep bi cat ngang")

	boss.hitbox.deactivate()
	boss._state = Boss.State.CHASE
	await _step(boss, 1.0)
	_check(boss._state == Boss.State.CHASE, "dang hoi thi khong cat ngang lien tiep")
	boss.tactics.punish_cd = 0.2
	player.global_position = boss.global_position - boss.body.global_basis.z * 8.0
	await _step(boss, 0.8)
	_check(boss._state == Boss.State.ATTACK, "het hoi thi cat ngang lai")
	boss.hitbox.deactivate()
	boss._state = Boss.State.CHASE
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


func _test_depth_rules() -> void:
	var from := Vector3.ZERO
	var at := Vector3(0.0, 0.0, -10.0)
	_check(is_zero_approx(BossAI.lead_yaw(from, at, Vector3.ZERO, 20.0, 0.6, 0.35)), "dung yen thi khong don dau")
	for vel: Vector3 in [Vector3(5.0, 0.0, 0.0), Vector3(-5.0, 0.0, 0.0)]:
		var yaw := BossAI.lead_yaw(from, at, vel, 20.0, 0.6, 0.35)
		var aimed := Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, yaw)
		_check(signf(aimed.x) == signf(vel.x), "don dau dung phia muc tieu chay")
		_check(is_equal_approx(absf(yaw), atan(1.5 / 10.0)), "don 60%% quang chay (%s)" % yaw)
	_check(is_equal_approx(absf(BossAI.lead_yaw(from, at, Vector3(80.0, 0.0, 0.0), 10.0, 0.6, 0.35)), 0.35), "goc don bi chan")
	for id: String in ["iron_warden", "frost_warden", "sky_sovereign"]:
		var closers := BossAI.gap_closers((load("res://data/boss/profiles/%s.tres" % id) as BossProfile).attacks)
		_check(not closers.is_empty(), "%s co don ap sat" % id)


func _test_depth() -> void:
	var player := root.get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	var boss: Boss = null
	for node in root.get_children():
		if node is Boss:
			boss = node
	boss.apply_profile(load("res://data/boss/profiles/iron_warden.tres") as BossProfile)
	(player.get_node("Spell") as SpellCaster).phase = SpellCaster.Phase.IDLE

	# Đòn trễ: tới mốc trúng gốc vẫn chưa đánh, nhưng cuối cùng vẫn đánh.
	var slam := _attack("slam")
	player.global_position = boss.global_position - boss.body.global_basis.z * 2.0
	boss._start_attack(slam, player, -boss.body.global_basis.z * 2.0)
	boss._delay_windup()
	for i in int(slam.hit_times[0] * 60.0) + 3:
		await physics_frame
	_check(boss._next_hit == 0, "don tre chua trung o moc goc")
	for i in 60:
		await physics_frame
	_check(boss._next_hit == 1, "don tre van trung sau do")
	_check(is_equal_approx(boss.tactics.windup_factor, 1.0), "het gio tay thi tro lai nhip thuong")
	_check(not boss.tactics.can_delay(_attack("jump_slam")) and not boss.tactics.can_delay(_attack("boulder_throw")),
		"don nhay va nem xa khong tre")

	# Thả diều: ở xa 20 m (ngoài tầm lao) Boss tăng tốc, vào tầm thì dùng đòn áp sát.
	boss._state = Boss.State.CHASE
	boss.hitbox.deactivate()
	boss.tactics.punish_cd = 100.0
	boss.tactics.kite_time = 0.0
	var away := -boss.body.global_basis.z
	player.global_position = boss.global_position + away * 20.0
	await _step(boss, 1.0)
	var normal_speed := Vector2(boss.velocity.x, boss.velocity.z).length()
	_check(boss._state == Boss.State.CHASE and normal_speed > 1.0, "dang duoi binh thuong")
	boss.tactics.kite_time = BossTactics.KITE_TIME
	player.global_position = boss.global_position + away * 20.0
	await _step(boss, 0.6)
	var fast_speed := Vector2(boss.velocity.x, boss.velocity.z).length()
	_check(fast_speed > normal_speed * 1.4 and fast_speed <= BossTactics.KITE_MAX_SPEED + 0.1,
		"tha dieu thi tang toc (%.1f -> %.1f)" % [normal_speed, fast_speed])
	player.global_position = boss.global_position + away * 10.0
	await _step(boss, 0.1)
	_check(boss._state == Boss.State.ATTACK and boss._attack.dash_speed > 0.0, "vao tam thi lao vao")

	# Đạn thật: người chơi chạy sang phải thì viên đạn lệch sang phải, đứng yên thì bắn thẳng.
	boss._state = Boss.State.CHASE
	var bolt := _attack("frost_bolt")
	player.global_position = boss.global_position + away * 12.0
	var side := away.cross(Vector3.UP).normalized()
	var drift: Array[float] = []
	for vel: Vector3 in [Vector3.ZERO, side * 6.0]:
		player.velocity = vel
		var before := root.get_children()
		boss._fire_projectiles(bolt, 1.0)
		for node in root.get_children():
			if node is BossProjectile and not before.has(node):
				drift.append((node as BossProjectile).velocity.normalized().dot(side))
				node.free()
	_check(drift.size() == 2 and absf(drift[0]) < 0.01 and drift[1] > 0.15, "dan don dau %s" % [drift])
