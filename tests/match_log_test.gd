extends "res://tests/test_base.gd"
## Log trận: chỉ ghi khi thắng/thua, đúng số, nối thêm dòng.
## godot --headless --path . --fixed-fps 60 -s tests/match_log_test.gd

const PATH := "user://match_log_test.csv"


func _initialize() -> void:
	_run.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _rows() -> Array:
	var rows := []
	var file := FileAccess.open(PATH, FileAccess.READ)
	while file and not file.eof_reached():
		var line := file.get_csv_line()
		if line.size() > 1:
			rows.append(line)
	return rows


func _run() -> void:
	DirAccess.remove_absolute(PATH)
	var world: Node = load("res://scenes/world.tscn").instantiate()
	var log_node := world.get_node("MatchLog") as MatchLog
	log_node.log_path = PATH
	root.add_child(world)
	await _wait(30)
	var director := world.get_node("ArenaDirector") as ArenaDirector
	var player := director.player as CharacterBody3D
	var health := player.get_node("Health") as Health
	var mana := player.get_node("Mana") as Mana
	director.set_boss_ai_enabled(false)
	director.set_mode(ArenaDirector.Mode.BOSS_RUSH)
	await _wait(10)

	director.boss.health.take_damage(10.0, player)
	director.boss.health.take_damage(99999.0, player)
	_check(not FileAccess.file_exists(PATH), "headless mac dinh khong ghi")
	log_node.write_headless = true

	director.reset_encounter()
	await _wait(10)
	director.boss.health.take_damage(100.0, player)
	director.reset_encounter()
	await _wait(10)
	_check(not FileAccess.file_exists(PATH), "choi lai giua chung khong ghi")

	director.boss.health.take_damage(100.0, player)  # vào trận
	health.take_damage(12.0, director.boss)
	var bolt := BossProjectile.new()
	root.add_child(bolt)
	bolt.source = director.boss
	health.take_damage(5.0, bolt)
	bolt.free()
	health.take_damage(3.0, null)
	_check(mana.try_use(40.0), "tieu mana")
	var name := director.boss.display_name
	var left := ceili(director.boss.health.fraction() * 100.0)
	health.take_damage(9999.0, director.boss)
	var rows := _rows()
	_check(rows.size() == 2 and Array(rows[0]) == Array(MatchLog.HEADER), "tieu de + 1 dong (%d)" % rows.size())
	if rows.size() == 2:
		var row: PackedStringArray = rows[1]
		_check(row[1] == "BOSS_RUSH" and row[2] == "thua" and row[4] == "100", "che do, ket qua (%s)" % row)
		_check(row[5] == "%s %d%%" % [name, left], "mau con lai (%s)" % row[5])
		_check(row[6] == str(roundi(health.max_health)), "tong nhan (%s)" % row[6])
		_check(row[7] == "%s %d; Khác 3" % [name, roundi(health.max_health) - 3], "theo boss (%s)" % row[7])
		_check(row[8] == "40" and row[9] == str(roundi(mana.max_mana)), "mana (%s/%s)" % [row[8], row[9]])

	director.reset_encounter()
	await _wait(10)
	director.boss.health.take_damage(99999.0, player)
	rows = _rows()
	_check(rows.size() == 3 and rows[2][2] == "thang" and rows[2][5] == "" and rows[2][6] == "0",
		"tran sau noi them, dem lai (%s)" % [rows])

	DirAccess.remove_absolute(PATH)
	world.queue_free()
	await process_frame
	await process_frame
	print("match_log_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)
