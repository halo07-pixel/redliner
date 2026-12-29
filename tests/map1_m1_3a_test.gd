extends SceneTree
## Kiểm thử M1.3a (Tường đá vỡ RUIN_WALL trên Map 1):
## - VisualKind.RUIN_WALL nằm ở cuối enum (= 2).
## - Map 1 (TWILIGHT_RUINS) có đủ 6 đại trụ + 4 tường vỡ (tổng 10).
## - Phá cả 4 tường cùng lúc nằm gọn trong MAX_ACTIVE_DEBRIS = 48 (và vượt quá vẫn bị chặn <= 48).
## - Bay Phong Thăng Q đâm trực diện phá được RUIN_WALL (42 HP) và reset_encounter() khôi phục đủ.
## Chạy: D:\Godot_v4.7.2-stable_win64_console.exe --headless --path . --fixed-fps 60 -s tests/map1_m1_3a_test.gd

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	await process_frame
	await _run_checks()
	_check(_checks >= 7, "Hoan thanh du cac buoc kiem tra (ran %d)" % _checks)
	print("map1_m1_3a_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _collect_map_props(pillars: Array[DestructibleProp], walls: Array[DestructibleProp]) -> void:
	pillars.clear()
	walls.clear()
	for n in get_nodes_in_group(&"destructible_prop"):
		var dp := n as DestructibleProp
		if dp == null or not is_instance_valid(dp):
			continue
		if dp.visual_kind == DestructibleProp.VisualKind.RUIN_WALL:
			walls.append(dp)
		elif dp.visual_kind == DestructibleProp.VisualKind.RUNE_PILLAR:
			pillars.append(dp)


func _run_checks() -> void:
	_check(int(DestructibleProp.VisualKind.RUNE_PILLAR) == 0
		and int(DestructibleProp.VisualKind.FROST_CRYSTAL) == 1
		and int(DestructibleProp.VisualKind.RUIN_WALL) == 2,
		"RUIN_WALL nam o cuoi enum VisualKind (=2)")

	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _wait_physics(4)

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	var player := director.player as CharacterBody3D
	var inv := player.get_node("Inventory") as Inventory
	var baton_idx: int = inv.bag.find(load("res://data/items/baton.tres"))
	if baton_idx >= 0:
		inv.quick_transfer(&"bag", baton_idx)
	var flight := player.get_node("Flight") as FlightController
	var mana := player.get_node("Mana") as Mana
	var p_health := player.get_node("Health") as Health
	mana.current = mana.max_mana

	var pillars: Array[DestructibleProp] = []
	var walls: Array[DestructibleProp] = []
	_collect_map_props(pillars, walls)
	_check(pillars.size() == 8 and walls.size() == 4,
		"Map 1 co 8 RUNE_PILLAR (%d) va 4 RUIN_WALL (%d)" % [pillars.size(), walls.size()])

	# 1. Bay Phong Thăng Q đâm vỡ RUIN_WALL
	if not walls.is_empty():
		var w0 := walls[0]
		var w_fwd := (w0.global_basis * Vector3.FORWARD).normalized()
		var hp_before := p_health.current
		flight.start(3)
		player.global_position = w0.global_position + w_fwd * 4.2 + Vector3.UP * 1.3
		player.velocity = -w_fwd * 17.5
		player._dash_left = 0.25
		await _wait_physics(16)
		_check(not w0.is_intact(), "Bay luot Phong Thang Q dam vo duoc RUIN_WALL (42 HP)")
		_check(player._state == player.State.FLY and is_equal_approx(p_health.current, hp_before),
			"Dam RUIN_WALL khong ragdoll va khong mat mau Player")
		flight.stop(FlightController.Reason.TOGGLED)
		director.reset_encounter()
		await _wait_physics(3)
		_collect_map_props(pillars, walls)

	# 2. Phá đồng thời cả 4 tường: số mảnh vỡ <= MAX_ACTIVE_DEBRIS (48)
	for w in walls:
		w.shatter(w.global_position + Vector3(0.0, 1.0, 1.5), 11.0)
	await _wait_physics(2)
	var deb_4walls := get_nodes_in_group(DestructibleProp.GROUP_PROP_DEBRIS).size()
	_check(deb_4walls > 0 and deb_4walls <= DestructibleProp.MAX_ACTIVE_DEBRIS,
		"Pha ca 4 tuong cung luc giu manh vo trong tran MAX_ACTIVE_DEBRIS=%d (got %d)" % [DestructibleProp.MAX_ACTIVE_DEBRIS, deb_4walls])

	# 3. Phá thêm 4 đại trụ: tổng mảnh vỡ toàn sân vẫn bị ép <= MAX_ACTIVE_DEBRIS (48)
	for i in mini(4, pillars.size()):
		pillars[i].shatter(pillars[i].global_position + Vector3(0.0, 1.0, 1.5), 11.0)
	await _wait_physics(2)
	var deb_total := get_nodes_in_group(DestructibleProp.GROUP_PROP_DEBRIS).size()
	_check(deb_total <= DestructibleProp.MAX_ACTIVE_DEBRIS,
		"Pha them tru tong manh vo van khong vuot MAX_ACTIVE_DEBRIS=%d (got %d)" % [DestructibleProp.MAX_ACTIVE_DEBRIS, deb_total])

	# 4. Reset khôi phục đủ 4 tường nguyên vẹn
	director.reset_encounter()
	await _wait_physics(3)
	_collect_map_props(pillars, walls)
	var restored_walls := 0
	for w in walls:
		if w.is_intact() and is_equal_approx(w.health.current, w.health.max_health):
			restored_walls += 1
	_check(restored_walls == 4, "reset_encounter khoi phuc du 4 RUIN_WALL (%d/4)" % restored_walls)

	world.queue_free()
	await process_frame
	await process_frame


func _wait_physics(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)
	else:
		print("PASS: ", msg)
