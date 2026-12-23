extends SceneTree
## Cú lướt của 3 Boss: điều kiện, hướng, hồi chiêu, bị làm chậm, mép sàn, hiệu ứng và âm thanh.
## godot --headless --path . --fixed-fps 60 -s tests/boss_dash_test.gd

var _failed: int = 0
var _boss: Boss
var _player: Node3D
var _dirs: Array[Vector3] = []


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failed += 1
		printerr("FAIL: ", label)


func _stage(id: String, dist: float, phase: int = 1) -> void:
	_boss.apply_profile(load("res://data/boss/profiles/%s.tres" % id) as BossProfile)
	_boss.tactics.reset()
	_boss._clear_boss_hazards()
	_boss._clear_chill()
	_boss._chill_left = 0.0
	_boss.hitbox.deactivate()
	_boss._phase = phase
	_boss._aerial_mode = false
	_boss._state = Boss.State.CHASE
	_boss.global_position = Vector3.ZERO
	_boss.velocity = Vector3.ZERO
	_boss.body.rotation.y = 0.0
	_player.global_position = Vector3(0.0, 0.0, -dist)
	_caster().phase = SpellCaster.Phase.IDLE
	_dirs.clear()


func _caster() -> SpellCaster:
	return _player.get_node("Spell") as SpellCaster


func _step(seconds: float) -> float:
	var fastest := 0.0
	for i in int(round(seconds * 60.0)):
		_boss._think_left = 100.0
		_boss.tactics.punish_cd = 100.0
		_boss._reposition_cd = 100.0
		await physics_frame
		fastest = maxf(fastest, Vector2(_boss.velocity.x, _boss.velocity.z).length())
	return fastest


func _box(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 17
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	root.add_child(body)
	return body


func _fields() -> int:
	return _boss._active_hazards.filter(func(h: Node) -> bool: return is_instance_valid(h)).size()


func _run() -> void:
	var floor_body := _box(Vector3(160.0, 1.0, 160.0), Vector3(0.0, -0.5, 0.0))
	_player = load("res://scenes/player/player.tscn").instantiate() as Node3D
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(_player)
	_player.global_position = Vector3(0.0, 0.0, -30.0)
	_boss = load("res://scenes/enemy/boss.tscn").instantiate() as Boss
	root.add_child(_boss)
	var fx := BossFX.new()
	root.add_child(fx)
	fx.bind_boss(_boss)
	var audio := BossAudio.new()
	root.add_child(audio)
	audio.bind_boss(_boss)
	_boss.dashed.connect(func(dir: Vector3, _t: float) -> void: _dirs.append(dir))
	await process_frame

	# Thiết Khôi: xa thì khuỵu rồi xung phong thẳng.
	_stage("iron_warden", 20.0)
	var speed := await _step(0.25)
	_check(speed < 0.5 and _dirs.is_empty(), "khuyu truoc khi lao (%.1f)" % speed)
	speed = await _step(0.2)
	_check(is_equal_approx(speed, BossDash.IRON_SPEED) and _dirs.size() == 1 and _dirs[0].z < -0.99, "xung phong thang (%.1f %s)" % [speed, _dirs])
	_check(get_nodes_in_group(&"boss_dash_ghost").size() > 0, "co bong mo")
	_check(audio._pool.any(func(p: AudioStreamPlayer3D) -> bool: return p.stream == audio._dash), "co tieng luot")
	await _step(0.5)
	_check(_boss.global_position.z < -5.0 and _boss.global_position.z > -(20.0 - BossDash.STOP_DIST) - 2.0, "ap sat nhung khong xuyen qua (%s)" % _boss.global_position)
	_check(_boss.tactics.dodge_cd > 3.0, "vao hoi chieu")
	_stage("frost_warden", 4.0)
	await _step(0.55)
	_check(_dirs.size() == 1 and Vector2(_boss.velocity.x, _boss.velocity.z).length() < 9.0, "het luot thi phanh (%s)" % _boss.velocity)
	_stage("iron_warden", 9.0)
	_caster().phase = SpellCaster.Phase.CHARGE
	await _step(0.8)
	_check(_dirs.is_empty(), "gan thi khong xung phong, niem phep khong ne ngang")

	# Hỗn Chiến hết lượt thì không xung phong.
	var squad := BossSquad.new()
	squad.join(_boss)
	var others: Array[Boss] = []
	for i in 2:
		var other := load("res://scenes/enemy/boss.tscn").instantiate() as Boss
		other.process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(other)
		other.global_position = Vector3(30.0 + i * 8.0, 0.0, 30.0)
		other._state = Boss.State.ATTACK
		squad.join(other)
		others.append(other)
	_stage("iron_warden", 20.0)
	await _step(0.8)
	_check(_dirs.is_empty(), "het luot thi khong xung phong")
	_boss.squad = null
	for other in others:
		other.free()

	# Lan can thấp chắn đường thì không xung phong; tường mọc giữa chừng thì dừng.
	var rail := _box(Vector3(12.0, 0.9, 0.6), Vector3(0.0, 0.45, -8.0))
	await physics_frame
	_stage("iron_warden", 20.0)
	await _step(0.8)
	_check(_dirs.is_empty(), "lan can thap chan thi khong xung phong")
	rail.position.y = -10.0
	await physics_frame
	_stage("iron_warden", 20.0)
	await _step(0.4)
	rail.position = Vector3(0.0, 0.45, -4.0)
	await _step(0.2)
	_check(_dirs.size() == 1 and _boss.tactics.dodge_left == 0.0, "dam lan can thi dung luot (%.2f)" % _boss.tactics.dodge_left)
	rail.queue_free()
	await physics_frame

	# Băng Vệ: áp sát thì lướt lùi; niệm thì lướt ngang; giai đoạn 2 để lại vùng băng.
	_stage("frost_warden", 4.0)
	speed = await _step(0.35)
	_check(speed > 17.0 and _dirs.size() == 1 and _dirs[0].z > 0.99, "luot lui (%s)" % [_dirs])
	_check(_fields() == 0, "giai doan 1 khong de lai bang")
	_stage("frost_warden", 10.0, 2)
	_caster().phase = SpellCaster.Phase.CHARGE
	await _step(0.35)
	_check(_dirs.size() == 1 and absf(_dirs[0].x) > 0.99, "luot ngang (%s)" % [_dirs])
	_check(_fields() == 1 and _boss.tactics.hazard_count(_boss) == 0, "de lai vung bang, khong tinh vao gioi han trieu hoi")
	await _step(1.0)
	_check(_dirs.size() == 1, "dang hoi khong luot lai")

	# Thiên Khôi: xa đủ lâu thì lướt áp sát; giai đoạn 2 lướt đôi zíc zắc.
	_stage("sky_sovereign", 18.0)
	await _step(0.8)
	_check(_dirs.is_empty(), "chua du lau")
	await _step(0.5)
	_check(_dirs.size() == 1 and _dirs[0].z < -0.7, "luot ap sat (%s)" % [_dirs])
	_stage("sky_sovereign", 24.0, 2)
	await _step(1.8)
	_check(_dirs.size() == 2 and _dirs[0].x * _dirs[1].x < 0.0 and _dirs[1].z < -0.7, "luot doi zic zac (%s)" % [_dirs])
	_stage("sky_sovereign", 10.0, 2)
	_caster().phase = SpellCaster.Phase.CHARGE
	await _step(1.0)
	_check(_dirs.size() == 2 and _dirs[0].x * _dirs[1].x < 0.0, "ne doi (%s)" % [_dirs])

	# Choáng cắt cú lướt đôi đang dở.
	_stage("sky_sovereign", 10.0, 2)
	_caster().phase = SpellCaster.Phase.CHARGE
	await _step(0.35)
	_boss.trigger_stagger(0.2)
	await _step(1.0)
	_check(_dirs.size() == 1 and _boss.tactics.dodge_left == 0.0, "choang cat cu luot (%d)" % _dirs.size())

	# Bị làm chậm thì cả ba không lướt.
	for id: String in ["iron_warden", "frost_warden", "sky_sovereign"]:
		_stage(id, 20.0 if id == "iron_warden" else 4.0)
		_caster().phase = SpellCaster.Phase.CHARGE
		_boss.apply_chill(0.5, 5.0)
		await _step(1.2)
		_check(_dirs.is_empty(), "lam cham thi khong luot " + id)

	# Sàn hẹp: không lướt ra ngoài mép.
	(floor_body.get_child(0) as CollisionShape3D).shape.size = Vector3(4.0, 1.0, 4.0)
	await physics_frame
	_stage("frost_warden", 4.0)
	await _step(0.5)
	_check(_dirs.is_empty(), "khong luot ra khoi san (%s)" % [_dirs])

	print("boss_dash_test: ", "OK" if _failed == 0 else "%d FAIL" % _failed)
	quit(0 if _failed == 0 else 1)
