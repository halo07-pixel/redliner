extends "res://tests/test_base.gd"
## Khoảnh khắc kết trận: bảng hiện trễ (hủy được), % máu khi thua, Boss phụ Hỗn Chiến gục có zoom + tia nổ.
## godot --headless --path . --fixed-fps 60 -s tests/finisher_test.gd

var _world: Node
var _director: ArenaDirector
var _overlay: MatchOverlay
var _player_health: Health


func _initialize() -> void:
	_run.call_deferred()


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _fresh() -> void:
	_director.reset_encounter()
	await _wait(0.1)


func _win() -> void:
	_director.boss.health.take_damage(99999.0, _director.player)


func _run() -> void:
	_world = load("res://scenes/world.tscn").instantiate()
	root.add_child(_world)
	await _wait(0.2)
	_director = _world.get_node("ArenaDirector") as ArenaDirector
	_overlay = _world.get_node("GameUi/MatchOverlay") as MatchOverlay
	_player_health = _director.player.get_node("Health") as Health
	_director.set_boss_ai_enabled(false)

	await _fresh()
	var rig: CameraRig = (_world.get_node("CinematicCamera") as CinematicCamera).camera_rig
	_win()
	await _wait(CinematicCamera.DEATH_ZOOM_IN)
	_check(rig.fov_zoom < -6.0, "don ket lieu: zoom khong bi impact frame huy (%.2f)" % rig.fov_zoom)
	await _fresh()
	_win()
	await _wait(MatchOverlay.VICTORY_DELAY - 0.2)
	_check(not _overlay.is_open(), "thang: bang chua hien truoc do tre")
	await _wait(0.4)
	_check(_overlay.is_open(), "thang: bang hien sau do tre")

	await _fresh()
	_win()
	await _wait(0.5)
	await _fresh()
	await _wait(MatchOverlay.VICTORY_DELAY)
	_check(not _overlay.is_open(), "reset giua do tre thi bang khong hien muon")

	_win()
	await _wait(1.0)
	await _fresh()
	_win()
	await _wait(0.8)  # hẹn cũ (1.5 s) đã hết hạn, hẹn mới thì chưa
	_check(not _overlay.is_open(), "hen cu khong mo bang cua tran moi")

	await _fresh()
	_win()
	paused = true
	await create_timer(MatchOverlay.VICTORY_DELAY + 0.3, true).timeout
	_check(not _overlay.is_open(), "tam dung thi do tre cung dung")
	paused = false

	await _fresh()
	var boss := _director.boss
	boss.health.take_damage(boss.health.max_health * 0.655, _director.player)
	_player_health.take_damage(9999.0, boss)
	boss.health.take_damage(99999.0, _director.player)  # vùng cháy giết Boss sau khi người chơi đã gục
	await _wait(MatchOverlay.DEFEAT_DELAY - 0.2)
	_check(not _overlay.is_open(), "thua: bang chua hien truoc do tre")
	await _wait(0.4)
	_check(_overlay.is_open(), "thua: bang hien sau do tre")
	_check(_overlay._stats_label.text.contains("%s còn 35%% máu" % boss.display_name),
		"thua: ghi %% mau luc nguoi choi guc (%s)" % _overlay._stats_label.text)

	_director.set_mode(ArenaDirector.Mode.RAID)
	await _wait(0.3)
	await _fresh()
	var team := _director.active_bosses()
	var burst: Node = _director.impact_burst
	await _wait(2.0)
	var before := burst.get_child_count()
	team[2].health.take_damage(99999.0, _director.player)
	_check(burst.get_child_count() > before, "Boss phu guc co tia no")
	await _wait(CinematicCamera.DEATH_ZOOM_IN)
	_check(rig.fov_zoom < -4.0, "Boss phu guc thi camera zoom (%.2f)" % rig.fov_zoom)

	team[1].health.take_damage(team[1].health.max_health * 0.5, _director.player)
	_player_health.take_damage(9999.0, team[0])
	await _wait(MatchOverlay.DEFEAT_DELAY + 0.2)
	var text := _overlay._stats_label.text
	_check(text.contains("%s còn 100%% máu" % team[0].display_name) and text.contains("%s còn 50%% máu" % team[1].display_name)
		and text.contains("Đã hạ 1/3"), "Hon Chien thua: tung con va so da ha (%s)" % text)

	_world.queue_free()
	await process_frame
	await process_frame
	print("finisher_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)
