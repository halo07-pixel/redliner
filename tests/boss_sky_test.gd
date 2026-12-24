extends SceneTree
## Thiên Khôi khó hơn: lướt né, lượn khó đoán, áp sát khi bay, bổ nhào đón đầu và đáp đúng vòng báo,
## loạt đạn nối bổ nhào ở giai đoạn 2.
## godot --headless --path . --fixed-fps 60 -s tests/boss_sky_test.gd

var _failed: int = 0
var _boss: Boss
var _player: Node3D


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failed += 1
		printerr("FAIL: ", label)


func _profile(id: String) -> BossProfile:
	return load("res://data/boss/profiles/%s.tres" % id) as BossProfile


## Đặt Boss ở gốc (bay thì ở độ cao 4.4), người chơi phía trước cách `dist`.
func _stage(dist: float, aerial: bool, id: String = "sky_sovereign") -> void:
	_boss.apply_profile(_profile(id))
	_boss.hitbox.deactivate()
	_boss._phase = 2 if aerial else 1
	_boss._aerial_mode = aerial
	_boss._state = Boss.State.AERIAL if aerial else Boss.State.CHASE
	_boss.global_position = Vector3(0.0, 4.4 if aerial else 0.0, 0.0)
	_boss.velocity = Vector3.ZERO
	_boss.body.rotation.y = 0.0
	_player.global_position = Vector3(0.0, 0.0, -dist)
	_caster().phase = SpellCaster.Phase.IDLE


func _caster() -> SpellCaster:
	return _player.get_node("Spell") as SpellCaster


func _step(seconds: float) -> void:
	for i in int(round(seconds * 60.0)):
		# Khoá đòn đánh để chỉ còn việc di chuyển.
		_boss._think_left = 100.0
		_boss.tactics.punish_cd = 100.0
		await physics_frame


func _flat_speed() -> float:
	return Vector2(_boss.velocity.x, _boss.velocity.z).length()


func _run() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 17
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(160.0, 1.0, 160.0)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position.y = -0.5
	root.add_child(floor_body)
	_player = load("res://scenes/player/player.tscn").instantiate() as Node3D
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(_player)
	_player.global_position = Vector3(0.0, 0.0, -30.0)
	_boss = load("res://scenes/enemy/boss.tscn").instantiate() as Boss
	root.add_child(_boss)
	await process_frame

	for aerial: bool in [false, true]:
		var where := "tren khong" if aerial else "duoi dat"
		_stage(10.0, aerial)
		await _step(0.3)
		_check(_boss.tactics.dodge_cd == 0.0, "khong niem thi khong ne " + where)
		_caster().phase = SpellCaster.Phase.CHARGE
		await _step(0.15)
		_check(_boss.tactics.dodge_cd == 0.0, "chua du tre phan ung " + where)
		await _step(0.2)
		_check(_flat_speed() > 11.0 and absf(_boss.velocity.x) > absf(_boss.velocity.z) * 3.0,
			"luot ngang %s (%s)" % [where, _boss.velocity])
		await _step(0.6)
		_check(_flat_speed() < 9.0 and _boss.tactics.dodge_cd > 1.5, "het luot thi hoi " + where)
		await _step(1.0)
		_check(_flat_speed() < 9.0 and _boss.tactics.dodge_cd < 1.6, "dang hoi thi khong ne tiep " + where)
		await _step(1.6)
		_check(_boss.tactics.dodge_cd > 1.0, "het hoi thi ne lai " + where)

	_stage(10.0, false)
	_boss.apply_chill(0.5, 5.0)
	_caster().phase = SpellCaster.Phase.CHARGE
	await _step(0.5)
	_check(_boss.tactics.dodge_cd == 0.0, "bi lam cham thi khong ne")

	_stage(10.0, false, "iron_warden")
	_caster().phase = SpellCaster.Phase.CHARGE
	await _step(0.5)
	_check(_boss.tactics.dodge_cd == 0.0, "Boss khac khong ne")

	# Đổi chiều lượn: nhịp không đều, trong khoảng cho phép, độ cao thay đổi.
	_stage(10.0, true)
	var gaps: Array[float] = []
	var heights := {}
	var last := 0.0
	var since := 0.0
	for i in 60 * 30:
		var now := _boss.tactics.orbit(_boss, 1.0 / 60.0, 7)
		since += 1.0 / 60.0
		if now != last:
			if last != 0.0:
				gaps.append(since)
			since = 0.0
			last = now
			heights[snappedf(_boss.tactics.orbit_height, 0.01)] = true
	_check(gaps.size() > 5 and gaps.min() >= 1.19 and gaps.max() <= 3.04, "nhip doi chieu %s..%s" % [gaps.min(), gaps.max()])
	_check(gaps.max() - gaps.min() > 0.5, "nhip phai khong deu")
	_check(heights.size() > 3 and heights.keys().min() >= -1.0 and heights.keys().max() <= 1.4, "do cao doi")

	# Đang bay bị thả diều: sau 2.5 s thì lao tới nhanh hơn hẳn.
	_stage(60.0, true)
	_boss.tactics.dodge_cd = 100.0  # chỉ đo phần bay áp sát, cú lướt có test riêng
	await _step(1.5)
	var slow := _flat_speed()
	await _step(1.8)
	_check(_flat_speed() > slow + 2.0 and _flat_speed() <= BossTactics.AIR_KITE_SPEED + 0.1,
		"ap sat khi bi tha dieu (%.1f -> %.1f)" % [slow, _flat_speed()])

	await _test_skills()

	print("boss_sky_test: ", "OK" if _failed == 0 else "%d FAIL" % _failed)
	quit(0 if _failed == 0 else 1)


## Bổ nhào thật tới khi đáp; trả về (tâm vòng báo lúc bật nhảy, điểm đáp).
func _dive(height: float, player_vel: Vector3) -> Array[Vector3]:
	_stage(10.0, height > 0.0)
	_boss._phase = 2
	_boss.global_position = Vector3(0.0, height, 0.0)
	(_player as CharacterBody3D).velocity = player_vel
	var dive := load("res://data/boss/sky_dive.tres") as BossAttack
	_boss._start_attack(dive, _player, _player.global_position)
	var mark := Vector3.ZERO
	for i in 400:
		await physics_frame
		if not _boss._launched:
			mark = _boss._jump_point
		if _boss._landed:
			break
	(_player as CharacterBody3D).velocity = Vector3.ZERO
	return [mark, _boss.global_position]


func _test_skills() -> void:
	for height: float in [0.0, 4.4]:
		var r := await _dive(height, Vector3.ZERO)
		_check(absf(r[0].y) < 0.05, "vong bao nam tren dat (cao %.1f: %s)" % [height, r[0]])
		_check(r[0].distance_to(r[1]) < 0.5, "dap dung vong bao (cao %.1f lech %.2f)" % [height, r[0].distance_to(r[1])])
		_check(absf(r[0].x) < 0.05, "dung yen thi khong don dau")
		var moving := await _dive(height, Vector3(8.0, 0.0, 0.0))
		_check(moving[0].x > 2.0 and moving[0].x <= BossTactics.DIVE_LEAD_MAX + 0.05, "don dau phia nguoi choi chay (%s)" % moving[0])
		_check(moving[0].distance_to(moving[1]) < 0.5, "don dau van dap dung vong bao")
	_stage(10.0, false)
	var walker := _player as CharacterBody3D
	walker.velocity = Vector3(40.0, 0.0, 0.0)
	var flat := Vector3(0.0, 0.0, -10.0)
	var aim := _boss.tactics.jump_aim(load("res://data/boss/sky_dive.tres"), _player, flat)
	_check(is_equal_approx(aim.distance_to(flat), BossTactics.DIVE_LEAD_MAX), "don dau bi chan")
	_check(_boss.tactics.jump_aim(load("res://data/boss/jump_slam.tres"), _player, flat) == flat, "nhay dap khong don dau")
	walker.velocity = Vector3.ZERO

	var barrage := load("res://data/boss/sky_barrage.tres") as BossAttack
	for phase in [1, 2]:
		var chains := 0
		for i in 40:
			_stage(10.0, false)
			_boss._phase = phase
			_boss._start_attack(barrage, _player, Vector3(0.0, 0.0, -10.0))
			_boss._finish_attack(_player, Vector3(0.0, 0.0, -10.0), 10.0)
			if _boss._state == Boss.State.ATTACK and _boss._attack.id == &"sky_dive":
				chains += 1
		if phase == 1:
			_check(chains == 0, "giai doan 1 khong noi loat dan sang bo nhao (%d)" % chains)
		else:
			_check(chains > 15, "giai doan 2 noi loat dan sang bo nhao (%d/40)" % chains)

	_stage(10.0, true)
	_boss._start_attack(load("res://data/boss/sky_dive.tres"), _player, Vector3(0.0, 0.0, -10.0))
	_boss._finish_attack(_player, Vector3(0.0, 0.0, -10.0), 10.0)
	_check(is_equal_approx(_boss._aerial_land_left, 1.6), "nghi 1.6 s sau bo nhao")
