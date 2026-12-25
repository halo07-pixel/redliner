extends "res://tests/test_base.gd"
## Hư Không Khôi: hồ sơ/chiêu, ra sân sau hợp thể, chiêu hút, gục thì đấu lại từ hợp thể.
## godot --headless --path . --fixed-fps 60 -s tests/void_boss_test.gd

var _director: ArenaDirector
var _overlay: MatchOverlay
var _player: CharacterBody3D
var _health: Health


func _initialize() -> void:
	_run.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _sky() -> Color:
	return (_director.lighting_rig.world_environment.environment.sky.sky_material as ProceduralSkyMaterial).sky_horizon_color


func _dist() -> float:
	var to := _director.boss.global_position - _player.global_position
	to.y = 0.0
	return to.length()


func _reach_void() -> void:
	for member in _director.active_bosses():
		member.health.take_damage(99999.0, _player)
	_director.fusion.skip()
	await _wait(3)


func _attack(id: StringName) -> BossAttack:
	for a in _director.boss.attacks:
		if a.id == id:
			return a
	return null


## Cho Boss tung chiêu hút với người chơi ở cách `dist` mét; trả về khoảng cách ngay trước cú nổ.
## Tắt AI và hồi máu để Boss không đánh gục người chơi giữa hai lượt đo (Respawner sẽ dời chỗ).
func _calm() -> void:
	_director.boss.set_ai_enabled(false)
	_health.reset()
	await _wait(120)


func _pull_from(dist: float, id: StringName = VoidTraits.PULL_ID) -> float:
	var boss := _director.boss
	boss.set_ai_enabled(false)
	boss.global_position = Vector3(0.0, 0.1, 0.0)
	boss.velocity = Vector3.ZERO
	_player.global_position = Vector3(0.0, 0.1, dist)
	_player.velocity = Vector3.ZERO
	await _wait(10)
	_health.reset()
	boss.set_ai_enabled(true)
	var attack := _attack(id)
	boss._state = Boss.State.CHASE
	boss._start_attack(attack, _player, _player.global_position - boss.global_position)
	await _wait(int((attack.hit_times[0] / boss._time_scale) * 60.0) - 4)
	return _dist()


func _run() -> void:
	var world: Node = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await _wait(30)
	_director = world.get_node("ArenaDirector") as ArenaDirector
	_overlay = world.get_node("GameUi/MatchOverlay") as MatchOverlay
	_player = _director.player as CharacterBody3D
	_health = _player.get_node("Health") as Health
	_director.set_boss_ai_enabled(false)
	var profile := ArenaDirector.VOID_PROFILE

	_director.set_mode(ArenaDirector.Mode.RAID)
	await _wait(20)
	var sky := _sky()
	await _reach_void()
	var boss := _director.boss
	_check(_director.void_phase and boss.profile == profile and boss.display_name == "Hư Không Khôi", "Boss hop the ra san")
	_check(boss.health.max_health == profile.max_health and boss.health.current == profile.max_health, "mau day, khong nhan he so doi")
	_check(boss.squad == null and _director.active_bosses().size() == 1, "dau don")
	_check(boss.lose_radius == ArenaDirector.RAID_LOSE_RADIUS, "ban kinh mat dau cua san mo")
	var bars := _director.boss_bar.get_parent().get_children().filter(func(n: Node) -> bool: return n is BossBar)
	var extras := _director.get_children().filter(func(n: Node) -> bool: return n is BossFX or n is BossAudio)
	_check(bars.size() == 1 and extras.is_empty(), "don thanh mau va FX cua doi (%d, %d)" % [bars.size(), extras.size()])
	_check(_director.fusion.get_child_count() == 0 and not _sky().is_equal_approx(sky), "bo loi, giu san tim")
	_check(_dist() >= ArenaDirector.VOID_SPAWN_MIN_DIST - 0.5, "khong hien sat nguoi choi (%.1f)" % _dist())
	var red := boss.danger_color()
	_check(red.r > 0.8 and red.g < 0.3 and red.b < 0.3 and boss.glow_color.b > 0.8, "vung bao do, than tim")
	_check(_director.player != null and boss.get_children().any(func(n: Node) -> bool: return n is VoidTraits), "co VoidTraits")
	var meshes := boss._meshes  # không tính mesh của BossPad
	_check(not meshes.is_empty() and meshes.all(func(m: MeshInstance3D) -> bool: return m.material_overlay is ShaderMaterial),
		"vien hu khong hien ca khi dung yen")
	_check(boss._overlay.next_pass is ShaderMaterial, "vien con khi than loe sang")

	# Bộ chiêu: đủ 6, clip nào cũng có trong model.
	var anim := boss.model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	_check(boss.attacks.size() == 6, "6 chieu (%d)" % boss.attacks.size())
	for a in boss.attacks:
		_check(anim.has_animation(a.clip), "%s: thieu clip %s" % [a.id, a.clip])

	# Chiêu hút: kéo trong tầm, không lồng vào thân, ngoài tầm thì không; đòn khác không kéo.
	var near := await _pull_from(10.0)
	_check(near < 4.0 and near >= VoidTraits.PULL_STOP - 0.1, "keo vao (10 -> %.1f)" % near)
	await _wait(30)
	_check(_health.current < _health.max_health, "dung yen thi trung cu no")
	await _calm()
	var far := await _pull_from(VoidTraits.PULL_RADIUS + 3.0)
	_check(far > VoidTraits.PULL_RADIUS + 2.0, "ngoai tam thi khong keo (%.1f)" % far)
	await _calm()
	var other := await _pull_from(10.0, &"void_fan")
	_check(other > 9.5, "chieu khac khong keo (%.1f)" % other)
	await _calm()
	_check(VoidTraits.PULL_SPEED < 5.0, "cham hon di bo")
	_director.boss.set_ai_enabled(true)
	_director.boss._start_attack(_attack(VoidTraits.PULL_ID), _player, Vector3.BACK)
	_health.take_damage(9999.0, null)
	_player.global_position = Vector3(0.0, 0.1, 10.0)
	await _wait(40)
	_check(_dist() > 9.5, "khong keo nguoi da guc (%.1f)" % _dist())
	_director.reset_encounter()
	await _wait(5)
	_director.set_mode(ArenaDirector.Mode.RAID)
	await _wait(10)
	await _reach_void()

	# Gục: bảng thua ghi đúng, đấu lại bắt đầu từ Hư Không Khôi.
	_director.set_boss_ai_enabled(false)
	_director.boss.health.take_damage(500.0, _player)
	_health.reset()
	_health.take_damage(9999.0, null)
	await create_timer(MatchOverlay.DEFEAT_DELAY + 0.3).timeout
	_check(_overlay.is_open() and _overlay._rematch_btn.text == "Đấu lại Hư Không Khôi", "nut dau lai (%s)" % _overlay._rematch_btn.text)
	_check(_overlay._stats_label.text.contains("Hư Không Khôi còn") and not _overlay._stats_label.text.contains("Đã hạ"),
		"bang thua (%s)" % _overlay._stats_label.text)
	var old := _director.boss
	_overlay._on_rematch_pressed()
	await _wait(10)
	boss = _director.boss
	_check(boss != old and boss.profile == profile and boss.health.current == profile.max_health, "dau lai: Boss hop the day mau")
	_check(_director.void_phase and _director.state != ArenaDirector.MatchState.DEFEAT and _director.active_bosses().size() == 1,
		"khong phai ha lai 3 Boss")
	_check(_health.current == _health.max_health and not _health.invulnerable, "nguoi choi day mau")
	_check(not _sky().is_equal_approx(sky), "san van tim")
	_check(not _director.fusion.running and _director.fusion.get_child_count() == 0, "khong chay lai chuoi")

	# Thắng rồi đấu lại: về Hỗn Chiến đầu.
	_director.boss.health.take_damage(99999.0, _player)
	_check(_director.state == ArenaDirector.MatchState.VICTORY, "ha thi thang")
	await create_timer(MatchOverlay.VICTORY_DELAY + 0.3).timeout
	_check(_overlay._rematch_btn.text == "Đấu lại", "nut sau khi thang (%s)" % _overlay._rematch_btn.text)
	_overlay._on_rematch_pressed()
	await _wait(20)
	_check(not _director.void_phase and _director.active_bosses().size() == 3 and _sky().is_equal_approx(sky),
		"choi lai tu dau sau khi thang")

	# Chọn Boss khác giữa chuỗi hợp thể: không gọi Boss tím.
	for member in _director.active_bosses():
		member.health.take_damage(99999.0, _player)
	_director.select_boss(1)
	await _wait(10)
	_check(not _director.void_phase and _director.boss.profile != profile and _director.mode == ArenaDirector.Mode.BOSS_RUSH,
		"chon Boss giua chuoi")
	_director.set_mode(ArenaDirector.Mode.RAID)
	await _wait(10)
	for member in _director.active_bosses():
		member.health.take_damage(99999.0, _player)
	_director.set_mode(ArenaDirector.Mode.BOSS_RUSH)
	await _wait(10)
	_check(not _director.void_phase and _director.boss.profile != profile, "doi che do giua chuoi")

	world.queue_free()
	await process_frame
	await process_frame
	print("void_boss_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)
