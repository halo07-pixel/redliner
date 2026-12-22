extends SceneTree
## Đợt 3 mục 3: trụ băng để sống lâu thì thả vùng băng dưới chân người chơi.
## godot --headless --path . --fixed-fps 60 -s tests/boss_frost_pulse_test.gd

var _failed: int = 0
var _boss: Boss
var _player: Node3D


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failed += 1
		printerr("FAIL: ", label)


func _step(seconds: float) -> void:
	for i in int(seconds * 60.0):
		# Khoá đòn đánh để chỉ còn trụ băng tác động lên người chơi.
		_boss._think_left = 100.0
		_boss.tactics.punish_cd = 100.0
		_boss.tactics.kite_time = 0.0
		_boss.global_position = Vector3.ZERO
		await physics_frame


func _crystals() -> Array:
	return _boss._active_hazards.filter(func(h: BossHazard) -> bool: return h.kind == BossHazard.Kind.FROST_CRYSTAL)


func _fields() -> Array:
	return _boss._active_hazards.filter(func(h: BossHazard) -> bool: return h.kind == BossHazard.Kind.CHILL_FIELD)


func _summon() -> void:
	_boss._clear_boss_hazards()
	await physics_frame
	await physics_frame
	_boss.tactics.pulse_cd = 0.0
	var summon := load("res://data/boss/frost_summon.tres") as BossAttack
	_boss._spawn_attack_hazards(summon, summon.damage, _player)


func _run() -> void:
	_player = load("res://scenes/player/player.tscn").instantiate() as Node3D
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(_player)
	_player.global_position = Vector3(0.0, 0.0, -30.0)
	_boss = load("res://scenes/enemy/boss.tscn").instantiate() as Boss
	root.add_child(_boss)
	await process_frame
	_boss.apply_profile(load("res://data/boss/profiles/frost_warden.tres") as BossProfile)
	_boss._state = Boss.State.CHASE
	var health := _player.get_node("Health") as Health

	await _summon()
	_check(_crystals().size() == 2, "trieu 2 tru bang")
	await _step(1.0)
	_check(_fields().is_empty(), "vua trieu thi chua tha vung bang")
	await _step(2.5)
	_check(_fields().is_empty(), "tru con non thi chua tha vung bang")
	var hp := health.current
	await _step(0.6)
	var fields := _fields()
	_check(fields.size() == 1, "hai tru chin chi tha mot vung (%d)" % fields.size())
	if fields.size() == 1:
		var d: Vector3 = fields[0].global_position - _player.global_position
		_check(Vector2(d.x, d.z).length() < 0.1, "vung bang nam duoi chan nguoi choi")
		_check(fields[0].max_radius == BossTactics.PULSE_RADIUS, "ban kinh nho")
		_check(_boss._build_ai_context(_player, 10.0).active_hazards == 2, "vung bang khong chiem cho trieu hoi")
	await _step(0.8)
	_check(health.current < hp, "dung yen thi mat mau (%s -> %s)" % [hp, health.current])
	await _step(2.2)
	_check(_fields().is_empty(), "vung bang tu tan")
	await _step(1.2)
	_check(_fields().size() == 1, "tru con song thi tha tiep")

	# Nhảy/bay: vùng băng vẫn nằm trên mặt đất.
	await _summon()
	_player.global_position = Vector3(0.0, 6.0, -30.0)
	for hz in _crystals():
		hz._age = BossTactics.CRYSTAL_MATURE
	await _step(0.1)
	_check(_fields().size() == 1 and _fields()[0].global_position.y < 0.2, "vung bang o mat dat")
	_player.global_position = Vector3(0.0, 0.0, -30.0)

	# Phá hết trụ thì hết vùng băng.
	await _summon()
	for hz in _crystals():
		hz._age = BossTactics.CRYSTAL_MATURE
		hz._health.take_damage(999.0, _player)
	_boss.tactics.pulse_cd = 0.0
	await _step(0.2)
	_check(_fields().is_empty(), "pha tru thi khong con vung bang")

	_boss.tactics.pulse_cd = 3.0
	_boss.apply_profile(load("res://data/boss/profiles/frost_warden.tres") as BossProfile)
	_check(_boss.tactics.pulse_cd == 0.0 and _boss.tactics.pulse_field == null, "doi ho so thi xoa nhip")

	print("boss_frost_pulse_test: ", "OK" if _failed == 0 else "%d FAIL" % _failed)
	quit(0 if _failed == 0 else 1)
