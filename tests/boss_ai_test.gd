extends SceneTree
## Test AI chiến thuật (BossAI), kỹ năng hỗ trợ (BossHazard), Multi-Hurtbox,
## húc cột gây choáng, phản nổ Tinh thể băng và chế độ bay Phase 2 của Thiên Khôi.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/boss_ai_test.gd

var _failures: int = 0


func _initialize() -> void:
	await process_frame
	_test_boss_ai_context()
	await _test_multi_hurtbox_and_pillar_ram()
	await _test_frost_crystal_backlash_and_sky_aerial()
	print("boss_ai_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _test_boss_ai_context() -> void:
	var iron := load("res://data/boss/profiles/iron_warden.tres") as BossProfile
	var frost := load("res://data/boss/profiles/frost_warden.tres") as BossProfile
	var ctx := BossAI.Context.new()
	ctx.flat_dist = 10.0
	ctx.height_diff = 4.5
	ctx.player_flying = true
	ctx.phase = 1
	# Khi Player bay cao, Thiết Khôi phải chọn đòn anti_air (boulder_throw), bỏ slam/sweep mặt đất.
	for i in 10:
		var picked := BossAI.choose_skill(iron.attacks, ctx, null, 0, i / 10.0)
		_check(picked != null and (picked.anti_air or picked.projectile_count > 0 or picked.is_jump()),
			"Player bay cao -> BossAI chi chon don phong khong/tam xa (%s)" % (picked.id if picked else &"null"))

	# Boss đứng trong vùng cháy -> should_reposition = true và chọn frost_backstep.
	var rctx := BossAI.Context.new()
	rctx.flat_dist = 3.0
	rctx.in_player_zone = true
	rctx.reposition_cooldown = 0.0
	_check(BossAI.should_reposition(rctx), "Dung trong vung dot -> can reposition")
	var frost_pick := BossAI.choose_skill(frost.attacks, rctx, null, 0, 0.9)
	_check(frost_pick != null, "Bang Ve chon duoc chieu trong tam gan")


func _test_multi_hurtbox_and_pillar_ram() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await physics_frame
	await physics_frame

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	var boss := director.boss as Boss
	_check(boss._core_hurtbox != null, "Thiet Khoi co CoreHurtbox")

	var hp0 := boss.health.current
	boss.hurtbox.hit(100.0, Vector3.ZERO, director.player)
	var body_dmg := hp0 - boss.health.current

	var hp1 := boss.health.current
	boss._core_hurtbox.hit(100.0, Vector3.ZERO, director.player)
	var core_dmg := hp1 - boss.health.current
	_check(core_dmg > body_dmg * 1.4, "CoreHurtbox nhan sat thuong cao hon than (core=%.1f, body=%.1f)" % [core_dmg, body_dmg])

	# Dụ Thiết Khôi húc lunge vào DestructibleProp (Player đứng sau cột) -> cột vỡ và Boss bị STAGGERED.
	var prop := get_nodes_in_group(&"destructible_prop")[0] as DestructibleProp
	director.player.global_position = prop.global_position + Vector3(0.0, 0.0, -4.5)
	boss.global_position = prop.global_position + Vector3(0.0, 0.0, 3.8)
	boss.body.rotation.y = 0.0
	var lunge := load("res://data/boss/lunge.tres") as BossAttack
	boss.set_ai_enabled(true)
	boss._start_attack(lunge, director.player, Vector3(0.0, 0.0, -8.3))
	for _i in 95:
		await physics_frame
		if boss._state == Boss.State.STAGGERED:
			break
	_check(not prop.is_intact(), "Boss huc lunge lam vo cot da DestructibleProp")
	_check(boss._state == Boss.State.STAGGERED, "Huc cot khien Boss chuyen sang State.STAGGERED")

	world.queue_free()
	await process_frame
	await process_frame


func _test_frost_crystal_backlash_and_sky_aerial() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await physics_frame
	await physics_frame

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	director.select_boss(1, true)  # Băng Vệ
	await physics_frame
	await physics_frame

	var boss := director.boss as Boss
	var summon := load("res://data/boss/frost_summon.tres") as BossAttack
	boss._spawn_attack_hazards(summon, 22.0, director.player)
	await physics_frame
	_check(boss._count_hazards(BossHazard.Kind.FROST_CRYSTAL) == 2, "Bang Ve trieu hoi 2 Tinh The Bang")

	# Khi còn 2 trụ, sát thương bị giảm 40% (0.6x).
	var hp_before := boss.health.current
	boss.hurtbox.hit(100.0, Vector3.ZERO, director.player)
	var reduced := hp_before - boss.health.current
	_check(is_equal_approx(reduced, 60.0), "2 Tinh The Bang giam 40%% sat thuong (nhan %.1f)" % reduced)

	# Phá vỡ 1 Tinh Thể Băng -> phản nổ gây sát thương trực tiếp lên Băng Vệ!
	var hp_pre_break := boss.health.current
	var crystal := boss._active_hazards[0]
	crystal._hurtbox.hit(999.0, Vector3.ZERO, director.player)
	await physics_frame
	_check(boss.health.current < hp_pre_break, "Pha Vo Tinh The Bang gay sat thuong phan no len Bang Ve")

	# Thiên Khôi Phase 2 -> vào chế độ bay State.AERIAL.
	director.select_boss(2, true)
	await physics_frame
	await physics_frame
	boss = director.boss as Boss
	director.set_boss_ai_enabled(true)
	boss.force_phase_2()
	for _i in 140:
		await physics_frame
		if boss._state == Boss.State.AERIAL:
			break
	_check(boss._state == Boss.State.AERIAL, "Thien Khoi Phase 2 chuyen sang State.AERIAL bay chien dau")

	world.queue_free()
	await process_frame
	await process_frame


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)
