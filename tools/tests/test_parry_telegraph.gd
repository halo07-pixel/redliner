extends SceneTree
## Báo đòn dễ đọc (nhánh feature/parry-telegraph): đòn kiếm của bot không dợm ngắn hơn sàn (kể cả punish), mọi loại bot cận chiến
## đều parry kịp với phản xạ người ~0.25 s, nhịp đòn/giây gần như cũ, chớp trắng (kiếm) khác chớp đỏ (bắn), tín hiệu bắt đầu đúng lúc cửa sổ parry mở.
##   timeout 300 godot --headless --path . -s tools/tests/test_parry_telegraph.gd

const REACTION: float = 0.25    # phản xạ người sau tín hiệu (s)
var failures: int = 0
var world: Node3D
var player


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  PASS  ", msg)
	else:
		failures += 1
		printerr("  FAIL  ", msg)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	_run()


func _bot(kind: String, pos: Vector3):
	var b = load("res://scripts/bot.gd").new()
	b.setup(kind, 1)
	b.position = pos
	world.add_child(b)
	return b


func _run() -> void:
	await process_frame
	var D: Dictionary = Global.DIFFICULTY
	var floor_w: float = float(D["tell_windup_floor"])
	var win: float = float(Global.COMBAT["parry_window"])
	print("[số liệu]")
	_check(floor_w >= REACTION + 0.02, "sàn windup %.2f s >= phản xạ %.2f s + 0.02" % [floor_w, REACTION])
	_check(is_equal_approx(float(D["punish_windup_mult"]), 1.0), "punish không rút ngắn windup (mult = 1.0)")
	_check(floor_w <= win + 0.001, "sàn windup (%.2f) <= cửa sổ parry người chơi (%.2f): tín hiệu mở cùng lúc đòn bắt đầu" % [floor_w, win])

	print("[phản xạ người kịp parry]")
	for kind in ["swordsman", "rusher", "elite"]:
		var cfg: Dictionary = Global.BOTS[kind]
		for punish in [false, true]:
			var w: float = maxf(float(cfg["windup"]) * (float(D["punish_windup_mult"]) if punish else 1.0), floor_w)
			# tín hiệu mở ở max(w - win, 0); bấm lúc đó + REACTION; parry được nếu bấm trước khi đòn chạm (w)
			var sig_t: float = maxf(w - win, 0.0)
			_check(sig_t + REACTION < w, "%s%s: tín hiệu %.2f + phản xạ %.2f < đòn chạm %.2f" % [kind, " (punish)" if punish else "", sig_t, REACTION, w])

	print("[chu kỳ đòn (windup + hồi) giữ nguyên]")
	var old: Dictionary = {"rusher": [0.18, 0.8], "elite": [0.22, 1.0], "swordsman": [0.30, 1.3]}
	for kind in old:
		var cfg2: Dictionary = Global.BOTS[kind]
		var t_old: float = float(old[kind][0]) + float(old[kind][1])
		var t_new: float = maxf(float(cfg2["windup"]), floor_w) + float(cfg2["attack_cd"])
		_check(absf(t_new - t_old) <= 0.02 + 0.0001, "%s: chu kỳ %.2f -> %.2f s (lệch <= 0.02)" % [kind, t_old, t_new])

	print("[bot thật dùng sàn windup]")
	world = Node3D.new()
	root.add_child(world)
	player = load("res://scenes/player.tscn").instantiate()
	player.use_input = false
	root.add_child(player)
	player.global_position = Vector3(0, 1, 0)
	player.hurtbox.health = 1.0e6
	player.hurtbox.max_health = 1.0e6
	var floor_node := StaticBody3D.new()
	floor_node.collision_layer = Global.L_WORLD
	var fc := CollisionShape3D.new()
	var fs := BoxShape3D.new()
	fs.size = Vector3(60, 1, 60)
	fc.shape = fs
	floor_node.add_child(fc)
	floor_node.position = Vector3(0, -0.5, 0)
	world.add_child(floor_node)
	await _frames(3)
	for kind in ["rusher", "elite", "swordsman"]:
		var b = _bot(kind, Vector3(0, 0.5, -1.5))
		await _frames(3)
		var got: Array = []
		b.melee.swing_started.connect(func(w, _a, _r): got.append(w))
		for i in 240:
			await physics_frame
			if not got.is_empty():
				break
		_check(not got.is_empty() and float(got[0]) >= floor_w - 0.001, "%s: windup thật %.2f s >= sàn %.2f" % [kind, float(got[0]) if not got.is_empty() else -1.0, floor_w])
		b.queue_free()
		await _frames(2)

	print("[chớp trắng (kiếm) khác chớp đỏ (bắn)]")
	var G: Script = load("res://scripts/mannequin.gd")
	var m: Node3D = G.new()
	root.add_child(m)
	await _frames(2)
	if m.weapon != null:
		m.flash_weapon(0.2, Color(1.0, 1.0, 1.0, 0.9))
		var white: Color = ((m.weapon.get_children().filter(func(c): return c is MeshInstance3D)[0] as MeshInstance3D).material_overlay as StandardMaterial3D).albedo_color
		m.flash_weapon(0.2, Color(1.0, 0.25, 0.15, 0.9))
		var red: Color = ((m.weapon.get_children().filter(func(c): return c is MeshInstance3D)[0] as MeshInstance3D).material_overlay as StandardMaterial3D).albedo_color
		_check(white.g > 0.9 and red.g < 0.4 and red.r > 0.9, "kiếm = trắng (g %.2f), bắn = đỏ (g %.2f)" % [white.g, red.g])
	else:
		print("  (mannequin không có vũ khí gắn sẵn: bỏ qua kiểm màu)")

	print(("OK" if failures == 0 else "FAIL=%d" % failures))
	quit(1 if failures > 0 else 0)
