extends "res://tests/test_base.gd"
## Vết Nứt và Tàn Ảnh của Hư Không Khôi, cùng hình ảnh riêng (mảnh tinh thể, xoáy hút).
## godot --headless --path . --fixed-fps 60 -s tests/void_skills_test.gd

const FAR := Vector3(30.0, 0.1, 30.0)

var _director: ArenaDirector
var _player: CharacterBody3D
var _health: Health
var _boss: Boss
var _traits: VoidTraits
var _struck: Array[StringName] = []


func _initialize() -> void:
	_run.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _attack(id: StringName) -> BossAttack:
	for a in _boss.attacks:
		if a.id == id:
			return a
	return null


func _zones(kind: VoidZone.Kind) -> Array:
	return get_nodes_in_group(&"boss_hazard").filter(func(n: Node) -> bool:
		return n is VoidZone and (n as VoidZone).kind == kind and not n.is_queued_for_deletion())


func _void_boss() -> void:
	for member in _director.active_bosses():
		member.health.take_damage(99999.0, _player)
	_director.fusion.skip()
	await _wait(3)
	_boss = _director.boss
	_boss.set_ai_enabled(false)
	_traits = _boss.get_children().filter(func(n: Node) -> bool: return n is VoidTraits)[0]
	_boss.attack_struck.connect(func(a: BossAttack) -> void: _struck.append(a.id))


func _fresh() -> void:
	_traits.skills.clear()
	_boss.global_position = Vector3(0.0, 0.1, 0.0)
	_boss.velocity = Vector3.ZERO
	_boss.body.global_rotation = Vector3.ZERO
	_player.global_position = FAR
	_player.velocity = Vector3.ZERO
	_health.reset()
	await _wait(3)


func _strike(id: StringName) -> void:
	_boss.attack_struck.emit(_attack(id))
	await _wait(2)


## Chờ tới ngay trước khi vùng nổ, đặt người chơi vào `at`, trả lượng máu mất.
func _lose_at(zone: VoidZone, at: Vector3) -> float:
	while zone.age < zone.delay - 0.1:
		await physics_frame
	_health.reset()
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	await _wait(12)
	var lost := _health.max_health - _health.current
	_player.global_position = FAR
	return lost


func _run() -> void:
	var world: Node = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await _wait(30)
	_director = world.get_node("ArenaDirector") as ArenaDirector
	_player = _director.player as CharacterBody3D
	_health = _player.get_node("Health") as Health
	_director.set_boss_ai_enabled(false)
	_director.set_mode(ArenaDirector.Mode.RAID)
	await _wait(20)
	await _void_boss()

	# Hình ảnh: 3 mảnh quay, lõi, xoáy chỉ hiện khi hút.
	var fx := _traits.fx
	_check(fx.shards.size() == 3 and fx.core != null, "3 manh va loi")
	var before := fx.shards[0].global_position
	await create_timer(0.3).timeout
	_check(fx.shards[0].global_position.distance_to(before) > 0.2, "manh tinh the quay")
	_check(not fx.motes[0].visible, "khong hut thi khong co xoay")

	# Chiêu thật phải phát attack_struck (dậm và bổ).
	for id: StringName in [&"void_slam", &"void_dive"]:
		await _fresh()
		_struck.clear()
		_player.global_position = Vector3(0.0, 0.1, -10.0)
		_boss.set_ai_enabled(true)
		_boss._state = Boss.State.CHASE
		_boss._start_attack(_attack(id), _player, _player.global_position - _boss.global_position)
		for i in 240:
			await physics_frame
			if not _struck.is_empty():
				break
		_boss.set_ai_enabled(false)
		_boss._state = Boss.State.CHASE
		_check(_struck == [id], "%s phat attack_struck (%s)" % [id, _struck])
		_check(not _zones(VoidZone.Kind.RIFT).is_empty(), "%s de lai khe" % id)

	# Khe: số lượng theo chiêu, báo đỏ, nổ sau 2 s đúng một lần, chỉ trong bán kính.
	await _fresh()
	await _strike(&"void_slam")
	var rifts := _zones(VoidZone.Kind.RIFT)
	_check(rifts.size() == 1 and _zones(VoidZone.Kind.ECHO).is_empty(), "giai doan 1: 1 khe, khong tan anh")
	var rift := rifts[0] as VoidZone
	_check(absf(rift.global_position.z + 3.5) < 0.1, "khe truoc mat Boss (%s)" % rift.global_position)
	_check(rift.has_node("Crack") and rift.get_children().any(func(n: Node) -> bool: return n is Telegraph), "co vet nut va vung bao")
	await _wait(60)
	_check(not rift.done, "chua no sau 1 s")
	var lost := await _lose_at(rift, rift.global_position)
	_check(is_equal_approx(lost, VoidSkills.RIFT_DAMAGE), "dung trong khe mat %.1f" % lost)
	_check(rift.done and rift.has_node("Spikes"), "no thi phun cot")
	await _wait(60)
	_check(not is_instance_valid(rift), "khe tu don")

	await _fresh()
	await _strike(&"void_slam")
	rift = _zones(VoidZone.Kind.RIFT)[0]
	lost = await _lose_at(rift, rift.global_position + Vector3(VoidSkills.RIFT_RADIUS + 0.6, 0.0, 0.0))
	_check(lost == 0.0, "ngoai ban kinh khong mat mau (%.1f)" % lost)
	_check(rift.contains(rift.global_position + Vector3.UP * 2.0) and not rift.contains(rift.global_position + Vector3.UP * 4.0),
		"nhay cao thi thoat")

	await _fresh()
	await _strike(&"void_lunge")
	_check(_zones(VoidZone.Kind.RIFT).size() == 2, "lao de 2 khe")
	await _strike(&"void_dive")
	_check(_zones(VoidZone.Kind.RIFT).size() == 5, "bo them 3 khe")
	await _strike(&"void_dive")
	_check(_zones(VoidZone.Kind.RIFT).size() == VoidSkills.MAX_RIFTS, "toi da 6 khe (%d)" % _zones(VoidZone.Kind.RIFT).size())
	await _fresh()
	await _strike(&"void_fan")
	await _strike(&"void_sweep")
	_check(_zones(VoidZone.Kind.RIFT).is_empty() and _zones(VoidZone.Kind.ECHO).is_empty(), "quat va quet giai doan 1: khong co gi")

	# Giai đoạn 2: tàn ảnh.
	_boss._phase = 2
	await _fresh()
	await _strike(&"void_sweep")
	var echoes := _zones(VoidZone.Kind.ECHO)
	_check(echoes.size() == 1, "quet co tan anh")
	var echo := echoes[0] as VoidZone
	_check(echo.is_line and echo.has_node("Ghost"), "dai quet va bong")
	var sweep := _attack(&"void_sweep")
	_check(is_equal_approx(echo.damage, sweep.damage * VoidSkills.ECHO_DAMAGE_SCALE), "sat thuong 60%")
	var ratio := _boss.model.scale.x / 1.6
	_check(is_equal_approx(echo.width, sweep.telegraph_width * ratio) and is_equal_approx(echo.length, sweep.telegraph_length * ratio),
		"dung kich thuoc don goc")
	var at := echo.global_position
	_boss.global_position = Vector3(20.0, 0.1, 0.0)
	_boss.body.global_rotation.y = PI
	await _wait(5)
	_check(echo.global_position.is_equal_approx(at), "tan anh dung yen tai cho cu")
	await _strike(&"void_slam")
	_check(_zones(VoidZone.Kind.RIFT).is_empty() and _zones(VoidZone.Kind.ECHO).size() == 1, "dang cho tan anh thi khong mo them")
	lost = await _lose_at(echo, at + Vector3(0.0, 0.0, -echo.length * 0.5))
	_check(is_equal_approx(lost, echo.damage), "don lap trung (%.1f)" % lost)

	# Đòn có cả hai thì luân phiên; khe đang chờ thì không mở tàn ảnh.
	await _fresh()
	await _strike(&"void_sweep")
	await _fresh()
	await _strike(&"void_slam")
	_check(_zones(VoidZone.Kind.RIFT).size() == 1 and _zones(VoidZone.Kind.ECHO).is_empty(), "sau tan anh toi luot khe")
	await _strike(&"void_sweep")
	_check(_zones(VoidZone.Kind.ECHO).is_empty(), "dang cho khe thi khong co tan anh")
	await _fresh()
	await _strike(&"void_slam")
	_check(_zones(VoidZone.Kind.ECHO).size() == 1 and _zones(VoidZone.Kind.RIFT).is_empty(), "roi toi luot tan anh")
	echo = _zones(VoidZone.Kind.ECHO)[0]
	_check(not echo.is_line and is_equal_approx(echo.radius, _attack(&"void_slam").telegraph_radius * ratio), "tan anh tron")

	# Xoáy khi hút.
	await _fresh()
	_boss.set_ai_enabled(true)
	_player.global_position = Vector3(0.0, 0.1, 10.0)
	_boss._state = Boss.State.CHASE
	_boss._start_attack(_attack(VoidTraits.PULL_ID), _player, Vector3.BACK)
	await _wait(20)
	await process_frame
	await process_frame
	_check(_traits.pulling and fx.motes[0].visible, "hut thi co xoay")
	_boss.set_ai_enabled(false)
	_boss._state = Boss.State.CHASE

	# Sụp Đổ: sang giai đoạn 2 thì tung đúng một lần: hút, nổ, 3 sóng, 3 vùng băng, sân tối rồi sáng.
	var skills := _traits.skills
	await _fresh()
	await _strike(&"void_slam")
	_boss._state = Boss.State.CHASE
	_boss.phase_changed.emit(2)
	await _wait(5)
	_check(skills.collapse_due and (_boss._attack == null or _boss._attack.id != &"void_collapse"), "AI tat thi chua tung")
	_player.global_position = Vector3(0.0, 0.1, 12.0)
	_boss.set_ai_enabled(true)
	_boss._state = Boss.State.CHASE
	await _wait(3)
	_check(_boss._state == Boss.State.ATTACK and _boss._attack.id == &"void_collapse", "sang giai doan 2 thi tung")
	_check(_traits.pulling and _zones(VoidZone.Kind.RIFT).is_empty() and _zones(VoidZone.Kind.ECHO).is_empty(), "hut, don vung cu")
	_boss.trigger_stagger(0.3)
	await _wait(30)
	_check(skills.collapse_due and _boss._attack.id == &"void_collapse" and _boss._state == Boss.State.ATTACK, "bi ngat thi tung lai")
	var env := root.find_world_3d().environment
	var exposure := env.tonemap_exposure
	_struck.clear()
	var rings := {}
	var fields := {}
	var darkest := exposure
	for i in 420:
		_health.reset()
		_player.global_position = FAR
		await physics_frame
		darkest = minf(darkest, env.tonemap_exposure)
		for n in get_nodes_in_group(&"boss_hazard"):
			if n is BossHazard and n.kind == BossHazard.Kind.SHOCKWAVE_RING:
				rings[n.get_instance_id()] = i
			elif n is BossHazard and n.kind == BossHazard.Kind.CHILL_FIELD:
				fields[n.get_instance_id()] = n.color
		if _struck.has(&"void_collapse") and _boss._state != Boss.State.ATTACK:
			break
	_boss.set_ai_enabled(false)
	_boss._state = Boss.State.CHASE
	_check(rings.size() == 3, "3 song (%d)" % rings.size())
	_check(fields.size() == VoidSkills.FIELD_COUNT and fields.values().all(func(c: Color) -> bool: return c.is_equal_approx(_boss.danger_color())),
		"3 vung bang do (%d)" % fields.size())
	_check(darkest < exposure * 0.8 and is_equal_approx(env.tonemap_exposure, exposure), "toi roi sang lai (%.2f)" % darkest)
	_check(not skills.collapse_due, "chi mot lan")
	var total := VoidSkills.COLLAPSE.damage * 1.75 + VoidSkills.RING_DAMAGE * VoidSkills.EXTRA_RINGS
	_check(total < _health.max_health, "trung het van song (%.0f)" % total)

	# Boss gục hoặc chơi lại: vùng chờ biến mất.
	await _fresh()
	await _strike(&"void_slam")
	_boss.health.take_damage(99999.0, _player)
	await _wait(3)
	_check(_zones(VoidZone.Kind.RIFT).is_empty() and _zones(VoidZone.Kind.ECHO).is_empty(), "Boss guc thi het vung")
	_check(not fx.visible, "Boss guc thi tat hinh")
	_director.reset_encounter()
	await _wait(5)
	_director.set_mode(ArenaDirector.Mode.RAID)
	await _wait(10)
	await _void_boss()
	await _fresh()
	await _strike(&"void_slam")
	_director.reset_encounter()
	await _wait(3)
	_check(get_nodes_in_group(&"boss_hazard").is_empty(), "choi lai thi het vung")

	world.queue_free()
	await process_frame
	await process_frame
	print("void_skills_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)
