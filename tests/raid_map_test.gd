extends SceneTree
## Sân Hỗn Chiến r = 75 m: đổi map khi vào/thoát, 3 cụm che chắn, Boss đi tới được mép sân.
## godot --headless --path . --fixed-fps 60 -s tests/raid_map_test.gd

const EDGE := 68.0  ## bán kính đặt người chơi sát mép sân
const REACH := 14.0
const TIME_LIMIT := 45.0

var _failed: int = 0


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failed += 1
		printerr("FAIL: ", label)


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _walls() -> int:
	return get_nodes_in_group(&"destructible_prop").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()).size()


func _run() -> void:
	var world: Node = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await _wait(30)
	var director := world.get_node("ArenaDirector") as ArenaDirector
	var arena := director.arena_builder
	var start: ArenaTheme = arena.theme
	var props := _walls()
	director.set_boss_ai_enabled(false)

	director.set_mode(ArenaDirector.Mode.RAID)
	await _wait(5)
	_check(arena.theme == ArenaDirector.RAID_THEME and is_equal_approx(arena.active_radius(), 75.0), "vao Hon Chien la san 75 m")
	_check(_walls() == props + 9, "them 3 cum che chan (%d -> %d)" % [props, _walls()])
	_check(director.active_bosses().all(func(b: Boss) -> bool: return b.lose_radius == ArenaDirector.RAID_LOSE_RADIUS), "Boss khong bo cuoc")
	director.reset_encounter()
	await _wait(5)
	_check(arena.theme == ArenaDirector.RAID_THEME, "dau lai van o san Hon Chien")

	director.set_mode(ArenaDirector.Mode.BOSS_RUSH)
	await _wait(5)
	_check(arena.theme == start and _walls() == props, "thoat thi ve map cu")
	director.set_mode(ArenaDirector.Mode.RAID)
	await _wait(3)
	director.select_boss(1, false)
	await _wait(5)
	_check(arena.theme == start and director.boss.lose_radius < ArenaDirector.RAID_LOSE_RADIUS, "chon 1 Boss cung ve map cu")

	# Người chơi đứng sát mép 3 phía (gần các cụm che chắn và giữa chúng): mỗi Boss phải mò tới được.
	director.set_mode(ArenaDirector.Mode.RAID)
	await _wait(120)  # AI còn tắt: không con nào đang nhảy đòn
	for b in director.active_bosses():
		var cap := (b.get_node("Collision") as CollisionShape3D).shape as CapsuleShape3D
		_check(is_equal_approx(cap.height, Boss.BASE_CAPSULE_HEIGHT * b.profile.model_scale / 1.6), "%s co capsule rieng" % b.display_name)
		_check(absf(b.global_position.y - arena.center.y) < 0.15, "%s dung tren san (y = %.2f)" % [b.display_name, b.global_position.y])
	director.set_boss_ai_enabled(true)
	var player := get_first_node_in_group(&"player") as Node3D
	var health := player.get_node("Health") as Health
	for angle: float in [PI * 0.5, 0.0, PI * 4.0 / 3.0]:
		director.reset_encounter()
		await _wait(5)
		var center := arena.center
		player.global_position = center + Vector3(cos(angle), 0.0, sin(angle)) * EDGE + Vector3.UP * 0.6
		player.process_mode = Node.PROCESS_MODE_DISABLED
		var team := director.active_bosses()
		for b in team:
			b._state = Boss.State.CHASE  # người chơi đứng ngoài detect_radius, ép vào trận
			b.engaged.emit()
		var closest := {}
		for i in int(TIME_LIMIT * 60.0):
			await physics_frame
			health.reset()
			for b in team:
				var flat := b.global_position - player.global_position
				flat.y = 0.0
				closest[b.display_name] = minf(closest.get(b.display_name, INF), flat.length())
			if closest.values().all(func(d: float) -> bool: return d < REACH):
				break
		print("goc %.0f: gan nhat %s" % [rad_to_deg(angle), closest])
		_check(closest.size() == 3 and closest.values().all(func(d: float) -> bool: return d < REACH), "ca 3 Boss toi duoc mep san o goc %.0f" % rad_to_deg(angle))

	print("raid_map_test: ", "OK" if _failed == 0 else "%d FAIL" % _failed)
	quit(0 if _failed == 0 else 1)
