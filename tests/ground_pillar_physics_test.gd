extends SceneTree
## Test Đợt 1B: DestructibleProp 3 tầng (Chip, Cleave giữ Stump + TopChunk đổ đè, Shatter),
## BossProjectile phá cột, GroundPhysicsFx (Gouge Trail, Crater, pool cap 48/24) & Reset sạch.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/ground_pillar_physics_test.gd

var _failures: int = 0


func _initialize() -> void:
	await process_frame
	await _test_pillar_tiers_and_ground_pool()
	print("ground_pillar_physics_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _test_pillar_tiers_and_ground_pool() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await physics_frame
	await physics_frame

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	var boss := director.boss as Boss
	var gp := world.get_node("GroundPhysicsFx") as GroundPhysicsFx

	var props := get_nodes_in_group(&"destructible_prop")
	_check(props.size() == 10, "Co 10 DestructibleProp tren san Map 1: 6 tru + 4 tuong vo (%d)" % props.size())
	if props.size() < 2:
		world.queue_free()
		return

	# 1. Tầng 1 Chip (không vỡ hẳn, có signal chipped và vết nứt)
	var p0 := props[0] as DestructibleProp
	var chip_hits := [0]
	p0.chipped.connect(func(_p: DestructibleProp, _pos: Vector3, _col: Color) -> void: chip_hits[0] += 1)
	p0.apply_impact(20.0, p0.global_position + Vector3(0.0, 2.0, 2.0), 8.0, Color.CYAN)
	await physics_frame
	_check(p0.is_intact() and chip_hits[0] == 1 and p0._crack_count == 1,
		"Tang 1 Chip giu tru nguyen ven, phat chipped va khac vet nut")

	# 2. Tầng 2 Cleave (cắt đôi: giữ gốc Stump + phần trên PhysicsDebris đổ sập)
	var p1 := props[1] as DestructibleProp
	var cleave_hits := [0]
	p1.cleaved.connect(func(_p: DestructibleProp, _pos: Vector3, _n: Vector3, _top: RigidBody3D) -> void: cleave_hits[0] += 1)
	var top_chunk := p1.cleave(p1.global_position + Vector3(0.0, 3.0, 0.0), Vector3(0.4, 0.9, 0.0), Vector3(9.0, 0.0, 0.0), Color.ORANGE)
	_check(not p1.is_intact() and cleave_hits[0] == 1, "Tang 2 Cleave danh dau tru khong con nguyen ven")
	_check(top_chunk != null and top_chunk is PhysicsDebris and top_chunk.is_heavy_section,
		"Cleave sinh khoi than tren PhysicsDebris nang")
	_check(top_chunk != null and top_chunk.collision_layer == PhysicsDebris.DEBRIS_LAYER,
		"PhysicsDebris nam dung layer 7 (bit 64)")
	for _i in 18:
		await physics_frame
	_check(gp.scar_count() > 0 or top_chunk.global_position.y < p1.prop_size.y,
		"Khoi than tren do xuong theo trong luc Jolt")

	# 3. BossProjectile bắn trúng cột làm giảm máu cột
	var p2 := props[2] as DestructibleProp
	var hp_before := p2.health.current
	var proj := BossProjectile.new()
	world.add_child(proj)
	proj.launch(p2.global_position + Vector3(0.0, 2.0, 3.0), Vector3.FORWARD, 24.0, 25.0, 6.0, 0.35, Color.CYAN, boss, director.player)
	for _i in 15:
		await physics_frame
		if p2.health.current < hp_before:
			break
	_check(p2.health.current < hp_before, "BossProjectile trung DestructibleProp gay sat thuong len tru (%.1f -> %.1f)" % [hp_before, p2.health.current])

	# 4. GroundPhysicsFx: Rãnh đá (Gouge) + Crater + Trần pool cứng 48/24
	gp.spawn_gouge_trail(Vector3(-4.0, 0.8, 0.0), Vector3(6.0, 0.8, 0.0), 2.0, Color.CYAN, 5)
	_check(gp.chunk_count() > 0 and gp.scar_count() > 0,
		"spawn_gouge_trail sinh da vun (%d) va vet seo (%d)" % [gp.chunk_count(), gp.scar_count()])
	for i in 28:
		gp.spawn_crater(Vector3(float(i % 5) * 3.0 - 6.0, 0.2, float(i / 5) * 2.0 - 6.0), 2.5, 0.9, Color.ORANGE, i + 1)
	_check(gp.chunk_count() <= GroundPhysicsFx.MAX_CHUNKS,
		"Tran pool manh da giu <= %d (got %d)" % [GroundPhysicsFx.MAX_CHUNKS, gp.chunk_count()])
	_check(gp.scar_count() <= GroundPhysicsFx.MAX_SCARS,
		"Tran pool vet seo giu <= %d (got %d)" % [GroundPhysicsFx.MAX_SCARS, gp.scar_count()])

	# 5. Reset trận đấu dọn sạch mảnh vỡ, vết sẹo và khôi phục cả trụ bị chip lẫn trụ bị cleave
	director.reset_encounter()
	await physics_frame
	await physics_frame
	_check(gp.chunk_count() == 0 and gp.scar_count() == 0, "reset_encounter don sach GroundPhysicsFx")
	var all_intact_full := true
	for n in get_nodes_in_group(&"destructible_prop"):
		var pr := n as DestructibleProp
		if not pr.is_intact() or pr.health.current < pr.health.max_health:
			all_intact_full = false
	_check(all_intact_full, "reset_encounter khoi phuc du 10 cong trinh nguyen mau 100%")

	world.queue_free()
	await process_frame
	await process_frame


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)
