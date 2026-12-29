extends "res://tests/test_base.gd"
## Kiểm thử bảng bậc đâm tường (WallImpactTier), khựng cục bộ của Player, mảnh đá văng và trần mảnh vỡ.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/wall_impact_tier_test.gd


func _initialize() -> void:
	await process_frame
	_check_table()
	await _check_world()
	print("wall_impact_tier_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _check_table() -> void:
	_check(WallImpactTier.level_for(7.9) == -1 and WallImpactTier.for_speed(7.9).is_empty(),
		"Duoi 8.0 m/s khong co hieu ung")
	_check(WallImpactTier.level_for(8.0) == WallImpactTier.Level.LIGHT, "8.0 -> LIGHT")
	_check(WallImpactTier.level_for(10.5) == WallImpactTier.Level.MEDIUM, "10.5 -> MEDIUM")
	_check(WallImpactTier.level_for(13.0) == WallImpactTier.Level.HEAVY, "13.0 -> HEAVY")
	_check(WallImpactTier.level_for(16.0) == WallImpactTier.Level.CRASH, "16.0 -> CRASH")
	var prev := {}
	var ok := true
	for level in [WallImpactTier.Level.LIGHT, WallImpactTier.Level.MEDIUM, WallImpactTier.Level.HEAVY, WallImpactTier.Level.CRASH]:
		var row: Dictionary = WallImpactTier.TABLE[level]
		if float(row["hit_stop"]) > 0.10:
			ok = false
		if not prev.is_empty():
			if float(row["hit_stop"]) < float(prev["hit_stop"]) or (row["shake"] as Vector2).x < (prev["shake"] as Vector2).x \
					or int(row["chips"]) < int(prev["chips"]) or float(row["dust"]) < float(prev["dust"]) \
					or float(row["sparks"]) < float(prev["sparks"]):
				ok = false
		prev = row
	_check(ok, "Bang bac tang dan theo toc do va hit-stop <= 0.10 s")
	_check(int((WallImpactTier.TABLE[WallImpactTier.Level.CRASH] as Dictionary)["chips"]) <= WallChipSpawner.MAX_WALL_CHIPS,
		"So manh CRASH <= MAX_WALL_CHIPS")


func _check_world() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _wait_physics(4)
	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	var arena := world.get_node("Arena") as ArenaBuilder
	var player := director.player as CharacterBody3D
	var inv := player.get_node("Inventory") as Inventory
	var baton_idx: int = inv.bag.find(load("res://data/items/baton.tres"))
	if baton_idx >= 0:
		inv.quick_transfer(&"bag", baton_idx)
	var health := player.get_node("Health") as Health
	var flight := player.get_node("Flight") as FlightController
	var mana := player.get_node("Mana") as Mana
	mana.current = mana.max_mana
	director.boss.global_position = arena.center + Vector3(0.0, 0.0, -35.0)

	var solid_wall := StaticBody3D.new()
	solid_wall.collision_layer = 1
	solid_wall.collision_mask = 0
	var wcol := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(12.0, 6.0, 1.5)
	wcol.shape = wbox
	solid_wall.add_child(wcol)
	world.add_child(solid_wall)
	solid_wall.global_position = arena.center + Vector3(12.0, 3.0, -6.0)
	await _wait_physics(2)

	var log := {"count": 0, "speed": 0.0}
	player.flight_wall_impacted.connect(func(_p: Vector3, _n: Vector3, sp: float) -> void:
		log["count"] = int(log["count"]) + 1
		log["speed"] = sp)

	# CRASH: lướt thẳng 17.5 m/s -> khựng đúng thời gian, trả vận tốc nảy, không ragdoll/mất máu
	flight.start(3)
	var hp_before := health.current
	player._flight_wall_cd = 0.0
	player.global_position = arena.center + Vector3(12.0, 3.0, -3.2)
	player.velocity = Vector3(0.0, 0.0, -17.5)
	player._dash_left = 0.25
	var held_frames := 0
	var released_vz := 0.0
	var seen_hold := false
	for _f in 30:
		await physics_frame
		if player._wall_hold_left > 0.0:
			seen_hold = true
			held_frames += 1
			if player.velocity != Vector3.ZERO:
				_check(false, "Dang khung phai giu van toc = 0")
		elif seen_hold:
			released_vz = player.velocity.z
			break
	_check(int(log["count"]) >= 1 and float(log["speed"]) >= WallImpactTier.CRASH_FROM,
		"Luot thang tuong tinh la CRASH (count=%d, v=%.2f)" % [int(log["count"]), float(log["speed"])])
	_check(seen_hold and held_frames >= 4 and held_frames <= 8,
		"Khung cuc bo ~0.10 s (%d khung @60Hz)" % held_frames)
	_check(released_vz > 2.5, "Sau khung tra van toc nay ra ngoai tuong (vz=%.2f)" % released_vz)
	_check(player._state == player.State.FLY and is_equal_approx(health.current, hp_before),
		"Khong ragdoll, khong mat mau khi dam tuong")
	_check(is_equal(Engine.time_scale, 1.0), "Engine.time_scale giu nguyen 1.0")

	# Mảnh đá văng khỏi tường tĩnh, spam 20 cú CRASH vẫn <= 48 mảnh prop_debris và <= MAX_WALL_CHIPS
	var max_live := 0
	var max_chips := 0
	var spawned_total := 0
	for i in 20:
		spawned_total += WallChipSpawner.spawn(world, arena.center + Vector3(12.0, 3.0, -5.2),
			Vector3.BACK, 12, 1.4, WallChipSpawner.DEFAULT_TINT, 100 + i)
		await physics_frame
		max_live = maxi(max_live, get_nodes_in_group(DestructibleProp.GROUP_PROP_DEBRIS).size())
		max_chips = maxi(max_chips, get_nodes_in_group(WallChipSpawner.GROUP_WALL_CHIP).size())
	_check(spawned_total > 0, "Tuong tinh co manh da van ra (spawned=%d)" % spawned_total)
	_check(max_live <= DestructibleProp.MAX_ACTIVE_DEBRIS and max_chips <= WallChipSpawner.MAX_WALL_CHIPS,
		"Spam CRASH giu prop_debris <= %d (max=%d) va wall_chip <= %d (max=%d)" % [
			DestructibleProp.MAX_ACTIVE_DEBRIS, max_live, WallChipSpawner.MAX_WALL_CHIPS, max_chips])

	# Mảnh tường không đẩy mảnh vỡ công trình ra: đầy ngân sách thì không sinh thêm
	var before_shards := get_nodes_in_group(DestructibleProp.GROUP_PROP_DEBRIS).size()
	var dummy: Array[RigidBody3D] = []
	for i in maxi(DestructibleProp.MAX_ACTIVE_DEBRIS - before_shards, 0):
		var rb := RigidBody3D.new()
		rb.add_to_group(DestructibleProp.GROUP_PROP_DEBRIS)
		world.add_child(rb)
		dummy.append(rb)
	var added := WallChipSpawner.spawn(world, arena.center, Vector3.UP, 12, 1.0, WallChipSpawner.DEFAULT_TINT, 7)
	_check(added == 0 and get_nodes_in_group(DestructibleProp.GROUP_PROP_DEBRIS).size() <= DestructibleProp.MAX_ACTIVE_DEBRIS,
		"Day ngan sach 48 thi khong sinh them manh tuong (added=%d)" % added)
	for rb in dummy:
		rb.queue_free()

	# Animator: cú khựng mạnh không bị cú nhẹ nâng scale lên
	var animator := player.get_node("Animator")
	animator.apply_hit_stop(0.2, 0.05)
	animator.apply_hit_stop(0.05, 0.5)
	_check(is_equal(float(animator._hit_stop_scale), 0.05) and float(animator._hit_stop_left) >= 0.19,
		"Hit-stop manh hon thang, cu nhe khong nang scale (scale=%.2f)" % float(animator._hit_stop_scale))

	flight.stop(FlightController.Reason.TOGGLED)
	solid_wall.queue_free()
	world.queue_free()
	await process_frame
	await process_frame


func is_equal(a: float, b: float) -> bool:
	return is_equal_approx(a, b)


func _wait_physics(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _prints_pass() -> bool:
	return true
