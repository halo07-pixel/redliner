extends "res://tests/test_base.gd"
## Chuỗi hợp thể Hỗn Chiến: xác nằm lại, phân rã cùng lúc, sân ngả tím, bỏ qua được, reset trả màu.
## godot --headless --path . --fixed-fps 60 -s tests/fusion_test.gd

var _world: Node
var _director: ArenaDirector
var _overlay: MatchOverlay
var _health: Health
var _mana: Mana
var _env: Environment


func _initialize() -> void:
	_run.call_deferred()


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _sky() -> Color:
	return (_env.sky.sky_material as ProceduralSkyMaterial).sky_horizon_color


func _floor_color() -> Color:
	for node in _director.arena_builder.find_children("*", "MeshInstance3D", true, false):
		var mat := (node as MeshInstance3D).material_override as StandardMaterial3D
		if mat and not mat.emission_enabled and mat.albedo_texture:
			return mat.albedo_color
	return Color.BLACK


func _is_purple(c: Color) -> bool:
	return c.b > c.g + 0.05 and c.r > c.g + 0.02


func _kill_all() -> Array[Boss]:
	var team := _director.active_bosses()
	for member in team:
		member.health.take_damage(99999.0, _director.player)
	return team


func _in_void() -> bool:
	return _director.state == ArenaDirector.MatchState.FIGHTING and _director.void_phase \
		and _director.boss.profile == ArenaDirector.VOID_PROFILE


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event)


func _fresh() -> void:
	_director.reset_encounter()
	await _wait(0.2)


func _run() -> void:
	_world = load("res://scenes/world.tscn").instantiate()
	root.add_child(_world)
	await _wait(0.2)
	_director = _world.get_node("ArenaDirector") as ArenaDirector
	_overlay = _world.get_node("GameUi/MatchOverlay") as MatchOverlay
	_health = _director.player.get_node("Health") as Health
	_mana = _director.player.get_node("Mana") as Mana
	_env = _director.lighting_rig.world_environment.environment
	_director.set_boss_ai_enabled(false)

	# Đấu đơn: thắng ngay, không hợp thể; xác tự tan rồi chơi lại vẫn thắng được.
	_director.boss.health.take_damage(99999.0, _director.player)
	_check(_director.state == ArenaDirector.MatchState.VICTORY and not _director.fusion.running, "dau don: thang ngay")
	await _wait(4.0)
	await _fresh()
	_director.boss.health.take_damage(99999.0, _director.player)
	_check(_director.state == ArenaDirector.MatchState.VICTORY, "choi lai sau khi xac tan van thang duoc")

	_director.set_mode(ArenaDirector.Mode.RAID)
	await _wait(0.5)
	var sky := _sky()
	var floor_color := _floor_color()
	_health.take_damage(40.0, null)
	_mana.try_use(500.0)
	var full := _director.active_bosses().map(func(m: Boss) -> float: return m.model.scale.x)
	var team := _kill_all()
	_check(_director.fusion.running and _director.state != ArenaDirector.MatchState.VICTORY, "ca 3 guc: vao hop the, chua thang")
	_check(_health.invulnerable, "bat tu trong luc hop the")
	var time := _director.elapsed_time
	await _wait(FusionSequence.GATHER_DELAY - 0.3)
	_check(team.all(func(m) -> bool: return is_instance_valid(m) and m.visible), "xac nam lai truoc khi phan ra")
	_check(_sky().is_equal_approx(sky), "chua doi mau som")
	await _wait(0.3 + FusionSequence.DISSOLVE_TIME * 0.5)
	var scales := range(team.size()).map(func(i: int) -> float: return team[i].model.scale.x / full[i])
	_check(scales.all(func(s: float) -> bool: return s < 0.9 and s > 0.0) and absf(scales[0] - scales[2]) < 0.01, "ca 3 cung phan ra (%s)" % [scales])
	await _wait(FusionSequence.TOTAL_TIME - FusionSequence.GATHER_DELAY - FusionSequence.DISSOLVE_TIME * 0.5 - 0.2)
	_check(_director.fusion.running and _director.elapsed_time - time < 0.1, "thoi gian tran khong tinh doan hop the")
	await _wait(0.5)
	_check(not _director.fusion.running and _in_void(), "het chuoi thi Boss hop the ra san")
	_check(_is_purple(_sky()) and _is_purple(_floor_color()), "troi va san nga tim (%s, %s)" % [_sky(), _floor_color()])
	_check(is_equal_approx(_health.current, _health.max_health) and is_equal_approx(_mana.current, _mana.max_mana), "hoi day mau va mana")
	_check(not _health.invulnerable, "het bat tu")
	_director.boss.health.take_damage(99999.0, _director.player)
	_check(_director.state == ArenaDirector.MatchState.VICTORY, "ha Boss hop the thi thang")
	await _wait(MatchOverlay.VICTORY_DELAY + 0.2)
	_check(_overlay.is_open(), "bang thang hien")

	await _fresh()
	_check(_sky().is_equal_approx(sky) and _floor_color().is_equal_approx(floor_color), "reset tra mau goc (%s)" % _sky())
	_check(_director.fusion.get_child_count() == 0, "reset don hinh hop the")

	# Enter bỏ qua; Space (nhảy) thì không.
	_kill_all()
	_press(KEY_SPACE)
	_check(_director.fusion.running, "Space khong bo qua")
	_press(KEY_ENTER)
	_check(not _director.fusion.running and _in_void(), "Enter bo qua")
	_check(_is_purple(_sky()), "bo qua van ra san tim")

	# Reset giữa chừng: không thắng muộn, hết bất tử, màu gốc.
	await _fresh()
	_kill_all()
	await _wait(FusionSequence.SHIFT_START + 1.0)
	await _fresh()
	await _wait(FusionSequence.TOTAL_TIME)
	_check(_director.state == ArenaDirector.MatchState.READY and not _health.invulnerable and _sky().is_equal_approx(sky),
		"reset giua chung huy chuoi")

	# Thoát Hỗn Chiến sau khi sân đã tím: theme mới không bị màu cũ đè.
	_kill_all()
	_director.fusion.skip()
	_director.set_mode(ArenaDirector.Mode.BOSS_RUSH)
	await _wait(0.3)
	var theme := _director.arena_builder.theme
	_check(_sky().is_equal_approx(theme.sky_horizon_color), "thoat Hon Chien giu dung mau theme (%s)" % _sky())

	# Người chơi gục trước khi con cuối ngã thì không hợp thể.
	_director.set_mode(ArenaDirector.Mode.RAID)
	await _wait(0.5)
	_health.take_damage(9999.0, null)
	_kill_all()
	_check(not _director.fusion.running and _director.state == ArenaDirector.MatchState.DEFEAT, "da guc thi khong hop the")

	# Hạ lệch giờ: con gục trước vẫn nằm đó chờ; đèn đuốc cũng ngả tím.
	await _fresh()
	team = _director.active_bosses()
	team[0].health.take_damage(99999.0, _director.player)
	await _wait(5.0)
	_health.reset()
	_check(is_instance_valid(team[0]) and team[0].visible and team[0].model.scale.x > 0.5, "xac con dau nam lai")
	var lights := _director.arena_builder.find_children("*", "OmniLight3D", true, false)
	var warm: Color = (lights[0] as OmniLight3D).light_color
	team[1].health.take_damage(99999.0, _director.player)
	team[2].health.take_damage(99999.0, _director.player)
	_director.fusion.skip()
	_check(not lights.is_empty() and lights.all(func(l: OmniLight3D) -> bool: return _is_purple(l.light_color))
		and not _is_purple(warm), "den duoc nga tim")

	_world.queue_free()
	await process_frame
	await process_frame
	print("fusion_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)
