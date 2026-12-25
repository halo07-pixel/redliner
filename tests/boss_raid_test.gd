extends SceneTree
## Hỗn Chiến trên scene thật: 3 Boss, tối đa 2 con ra đòn, giãn nhau, hạ hết mới thắng.
## godot --headless --path . --fixed-fps 60 -s tests/boss_raid_test.gd

var _failed: int = 0
var _director: ArenaDirector
var _player: Node3D


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failed += 1
		printerr("FAIL: ", label)


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _bars() -> Array:
	return _director.boss_bar.get_parent().get_children().filter(func(n: Node) -> bool: return n is BossBar)


func _count(type: Variant) -> int:
	return _director.get_children().filter(func(n: Node) -> bool: return is_instance_of(n, type)).size()


func _attacking(team: Array[Boss]) -> int:
	return team.filter(func(b: Boss) -> bool: return b._state == Boss.State.ATTACK).size()


func _run() -> void:
	var world: Node = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await _wait(30)
	_director = world.find_children("*", "Node", true, false).filter(func(n: Node) -> bool: return n is ArenaDirector)[0]
	_player = get_first_node_in_group(&"player") as Node3D
	var health := _player.get_node("Health") as Health
	var solo_hp := _director.boss.health.max_health
	_check(_director.active_bosses().size() == 1 and _director.boss.squad == null, "binh thuong chi co 1 Boss")

	_director.set_mode(ArenaDirector.Mode.RAID)
	await _wait(5)
	var team := _director.active_bosses()
	_check(team.size() == 3 and team[0] == _director.boss, "Hon Chien co 3 Boss, boss la con dau")
	_check(team.map(func(b: Boss) -> String: return b.display_name).size() == 3
		and team[0].profile != team[1].profile and team[1].profile != team[2].profile, "3 ho so khac nhau")
	_check(is_equal_approx(team[0].health.max_health, solo_hp * 0.6) and team[0].health.current == team[0].health.max_health,
		"mau con 60%% (%s / %s)" % [team[0].health.max_health, solo_hp])
	_check(is_equal_approx(team[2].health.max_health, team[2].profile.max_health * 0.6), "Boss phu cung 60%")
	_check(_bars().size() == 3, "3 thanh mau (%d)" % _bars().size())
	_check(_count(BossFX) == 2 and _count(BossAudio) == 2, "Boss phu co FX va am thanh")
	var tops := _bars().map(func(b: Control) -> float: return b.offset_top)
	_check(tops[0] != tops[1] and tops[1] != tops[2], "thanh mau khong chong nhau")

	# Trận thật, người chơi đứng yên và được hồi máu liên tục.
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	var peak := 0
	var used := {}
	for i in 60 * 40:
		await physics_frame
		health.reset()
		peak = maxi(peak, _attacking(team))
		for b in team:
			if b._state == Boss.State.ATTACK:
				used[b] = true
	_check(peak == BossSquad.MAX_ATTACKERS, "toi da 2 con ra don cung luc (%d)" % peak)
	_check(used.size() == 3, "ca 3 con deu duoc danh (%d)" % used.size())
	_check(_director.state == ArenaDirector.MatchState.FIGHTING, "dang trong tran")

	# Hết lượt thì đòn cắt ngang, đòn nối và áp sát đều bị chặn.
	team[0]._state = Boss.State.ATTACK
	team[1]._state = Boss.State.ATTACK
	team[2]._state = Boss.State.CHASE
	_check(not team[2].has_turn() and team[0].has_turn(), "het luot cho con thu ba")
	var third := team[2]
	var flat := _player.global_position - third.global_position
	var ctx := third._build_ai_context(_player, 8.0)
	ctx.player_casting = true
	third.body.rotation.y = atan2(-flat.x, -flat.z)
	third.tactics.punish_cd = 0.0
	third.tactics.cast_seen = 1.0
	_check(not third.tactics.try_punish_cast(third, 0.1, ctx, _player, flat) and third._state == Boss.State.CHASE, "khong cat ngang khi het luot")
	_check(not third.tactics.try_gap_close(third, ctx, _player, flat), "khong ap sat khi het luot")
	var barrage := load("res://data/boss/sky_barrage.tres") as BossAttack
	third.tactics.chained = false
	third._phase = 2
	var chained := false
	for i in 30:
		chained = chained or third.tactics.try_chain(third, barrage, _player, flat, 8.0)
	_check(not chained, "khong noi don khi het luot")

	# Con chờ lượt vòng ra phía đối diện hai con đang đánh.
	var at := _player.global_position
	team[0].global_position = at + Vector3(5.0, 0.0, 3.0)
	team[1].global_position = at + Vector3(5.0, 0.0, -3.0)
	third.global_position = at + Vector3(0.0, 0.0, 6.0)
	var flank := third.squad.flank_velocity(third, _player, 5.0)
	_check(flank.x < -3.0, "vong sang phia doi dien (%s)" % flank)
	third.global_position = at + Vector3(-6.3, 0.0, 0.0)
	_check(third.squad.flank_velocity(third, _player, 5.0).is_zero_approx(), "toi cho thi dung")
	third.global_position = at + Vector3(2.0, 0.0, 0.0)
	_check(third.squad.flank_velocity(third, _player, 5.0).length() > 3.0, "dung cung phia thi phai di")
	team[0].global_position = at + Vector3(6.0, 0.0, 0.0)
	team[1].global_position = at + Vector3(-6.0, 0.0, 0.0)
	third.global_position = at + Vector3(4.24, 0.0, 4.24)
	_check(third.squad.flank_velocity(third, _player, 5.0).x < -2.0, "bi kep hai ben thi chan ngang")
	# Cả trên đất lẫn trên không đều dùng đường vòng khi hết lượt.
	team[0].global_position = at + Vector3(5.0, 0.0, 3.0)
	team[1].global_position = at + Vector3(5.0, 0.0, -3.0)
	for airborne in [false, true]:
		third.global_position = at + Vector3(0.0, 0.0, 9.0)
		third.velocity = Vector3.ZERO
		third._state = Boss.State.AERIAL if airborne else Boss.State.CHASE
		third._aerial_land_left = 0.0
		third._aerial_mode = airborne
		third._pending_enrage = false
		third._chill_left = 0.0
		third.tactics.dodge_cd = 99.0
		var rel := third.global_position - at
		rel.y = 0.0
		if airborne:
			third._tick_aerial(0.5, _player, -rel, rel.length())
		else:
			third._tick_chase(0.5, _player, -rel, rel.length())
		_check(third.velocity.x < -1.0, "con cho di vong, tren khong=%s (%s)" % [airborne, third.velocity])

	# Đứng chồng lên nhau thì đẩy giãn ra.
	_director.reset_encounter()
	await _wait(5)
	team = _director.active_bosses()
	_check(team.size() == 3 and _bars().size() == 3 and _count(BossFX) == 2, "reset khong nhan doi (%d, %d, %d)" % [team.size(), _bars().size(), _count(BossFX)])
	var a := team[0]
	var b := team[1]
	b.global_position = a.global_position + Vector3(1.0, 0.0, 0.0)
	_check(a.squad.separation(a).x < -1.0 and b.squad.separation(b).x > 1.0, "day hai con ra hai phia")
	b.global_position = a.global_position + Vector3(20.0, 0.0, 0.0)
	_check(a.squad.separation(a).x > -0.01, "du xa thi khong day")
	b.global_position = a.global_position + Vector3(1.0, 0.0, 0.0)
	a.velocity = Vector3.ZERO
	a._state = Boss.State.CHASE
	a._apply_move(Vector3.ZERO, 0.1)
	_check(a.velocity.x < -0.5, "luc day ap vao di chuyen")

	_director.set_boss_ai_enabled(false)
	_check(team.all(func(m: Boss) -> bool: return not m.ai_enabled), "tat AI ca doi")
	_director.set_boss_ai_enabled(true)

	# Hạ từng con: chỉ thắng khi cả 3 ngã; con sống sót nổi điên nhưng không mất máu.
	_check(team.all(func(m: Boss) -> bool: return m._phase == 1 and not m._pending_enrage), "chua ai nga thi chua noi dien")
	var hp := team.map(func(m: Boss) -> float: return m.health.current)
	for i in 3:
		team[i].health.invulnerable = false
		team[i]._armor_hp = 0.0
		team[i].health.take_damage(99999.0, _player)
		await _wait(3)
		if i < 2:
			_check(_director.state != ArenaDirector.MatchState.VICTORY, "con %d nga chua thang" % i)
		if i == 0:
			await _wait(240)
			health.reset()
			_check(team[1]._phase == 2 and team[2]._phase == 2, "con song vao phase 2 (%d, %d)" % [team[1]._phase, team[2]._phase])
			_check(team[1].health.current == hp[1] and team[2].health.current == hp[2], "bao thu khong cat mau")
			# Đánh tiếp đủ lâu: xác con đầu vẫn nằm lại chờ hợp thể.
			for f in 600:
				await physics_frame
				health.reset()
			_check(is_instance_valid(team[0]) and team[0].model.scale.length() > 0.5
				and team[1].squad.living().size() == 2, "xac nam lai, con 2 con danh tiep")
	_director.fusion.skip()
	_check(_director.state == ArenaDirector.MatchState.FIGHTING and _director.void_phase, "ha het thi hop the, chua thang")
	_director.boss.health.take_damage(99999.0, _player)
	_check(_director.state == ArenaDirector.MatchState.VICTORY, "ha Boss hop the thi thang")

	# Chơi lại: xác cũ được dọn, không vướng tham chiếu cũ.
	await _wait(600)
	_director.reset_encounter()
	await _wait(5)
	_check(not is_instance_valid(team[0]) and not is_instance_valid(team[2]), "choi lai don xac cu")
	team = _director.active_bosses()
	_check(team.size() == 3 and _bars().size() == 3, "choi lai sau khi thang (%d)" % team.size())
	_director.set_mode(ArenaDirector.Mode.BOSS_RUSH)
	await _wait(5)
	_check(_director.active_bosses().size() == 1 and _director.boss.squad == null and _bars().size() == 1
		and _count(BossFX) == 0, "thoat Hon Chien don sach")
	_check(is_equal_approx(_director.boss.health.max_health, solo_hp), "mau ve binh thuong")
	_director.set_mode(ArenaDirector.Mode.RAID)
	await _wait(3)
	_director.select_boss(2)
	await _wait(3)
	_check(_director.mode == ArenaDirector.Mode.BOSS_RUSH and _director.active_bosses().size() == 1, "chon 1 Boss thi thoat")

	print("boss_raid_test: ", "OK" if _failed == 0 else "%d FAIL" % _failed)
	quit(0 if _failed == 0 else 1)
