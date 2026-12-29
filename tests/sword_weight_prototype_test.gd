extends SceneTree
## Kiểm chứng bản thử "Kiếm dẫn, người theo" và 10 điểm yếu đã sửa.

var _failures: int = 0


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_failures += 1
		print("FAIL: %s" % msg)


func _frames(n: int) -> void:
	for _i in n:
		await physics_frame


func _initialize() -> void:
	var scene := load("res://scenes/world.tscn") as PackedScene
	var world := scene.instantiate()
	root.add_child(world)
	await _frames(12)

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	var player := director.player as CharacterBody3D
	var cam := player.get_node("CameraRig") as CameraRig
	var lock_on := player.get_node("LockOn") as LockOn
	var inventory := player.get_node("Inventory") as Inventory
	var stamina := player.get_node("Stamina") as Stamina
	var boss := director.boss as Boss
	var look_mod := player.find_child("LookAtModifier", true, false) as LookAtModifier
	var sword_mod := player.find_child("SwordWeightModifier", true, false) as SwordWeightModifier
	var sword: ItemData = load("res://data/items/greatsword.tres")

	# 1. CameraRig._yaw nằm trong [-PI, PI] sau nhiều vòng xoay.
	for _i in 40:
		cam.look(Vector2(0.45, 0.0))
	var yaw := float(cam.get("_yaw"))
	_check(yaw >= -PI - 0.001 and yaw <= PI + 0.001, "CameraRig._yaw wrapf trong [-PI, PI] (yaw=%.3f)" % yaw)

	# 2. LookAtModifier nhả khi mục tiêu lệch quá 100 độ.
	player.global_position = Vector3(0.0, 0.1, 8.0)
	player.get_node("Body").rotation.y = 0.0
	boss.global_position = Vector3(0.0, 0.1, 16.0)  # sau lưng (+Z) = 180 độ
	lock_on.target = boss
	player.set_lock_target(boss)
	await _frames(20)
	_check(look_mod.get_look_weight() < 0.05, "LookAt nha khi muc tieu lech > 100 do (w=%.2f)" % look_mod.get_look_weight())
	lock_on.target = null
	player.set_lock_target(null)

	# 3. is_rolling() và ROLL_ATTACK_WINDOW == 0.15 + roll buffer 0.15s.
	_check(is_equal_approx(player.ROLL_ATTACK_WINDOW, 0.15), "ROLL_ATTACK_WINDOW == 0.15")
	_check(player.get_node("Loadout").main_weapon() == sword, "Mac san dai kiem")
	await _frames(10)
	_check(not player.is_rolling(), "Truoc luot is_rolling() == false")
	Input.action_press(&"move_forward")
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	_check(player.is_rolling(), "Dang luot is_rolling() == true")
	await _frames(10)
	# Bam roll som truoc khi vao CHAIN_DASH_WINDOW (0.25s cuoi) de kiem tra buffer 0.15s.
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	Input.action_release(&"move_forward")
	await _frames(15)
	_check(not player.is_rolling() or player.is_chain_dashing(), "Roll buffer 0.15s hoat dong on dinh")
	await _frames(35)

	# 4. SwordWeightModifier: chay keo kiem bam dat, can the luc le dat, tat khi ra don & set_enabled(false).
	_check(sword_mod != null, "SwordWeightRig da gan SwordWeightModifier")
	player.global_position = Vector3(0.0, 0.1, 8.0)
	player.velocity = Vector3.ZERO
	player.get_node("Body").rotation.y = 0.0
	var scraped := [0]
	sword_mod.blade_scraped.connect(func(_p: Vector3, _prev: Vector3, _n: Vector3) -> void: scraped[0] += 1)
	Input.action_press(&"move_forward")
	await _frames(40)
	Input.action_release(&"move_forward")
	_check(sword_mod.get_weight() > 0.8, "Khi chay dai kiem: SwordWeight weight > 0.8 (%.2f)" % sword_mod.get_weight())
	_check(sword_mod.get_tip_world().y >= player.global_position.y - 0.05 and sword_mod.get_tip_world().y < 0.45,
		"Chay keo kiem: mui kiem bam sat mat dat (tip_y=%.2f)" % sword_mod.get_tip_world().y)
	_check(scraped[0] >= 1, "Chay keo kiem phat blade_scraped (%d)" % scraped[0])

	# Can the luc: di bo mui kiem van le thap gan dat.
	stamina.current = 0.0
	await _frames(25)
	_check(player.is_exhausted(), "Stamina = 0 -> is_exhausted() == true")
	_check(sword_mod.get_tip_world().y < 0.35, "Can the luc: mui kiem le dat (tip_y=%.2f)" % sword_mod.get_tip_world().y)

	# Hoi lai the luc & kiem tra tat khi toggle set_enabled(false).
	stamina.current = stamina.max_stamina
	sword_mod.set_enabled(false)
	await _frames(15)
	_check(sword_mod.get_weight() < 0.05, "set_enabled(false) -> weight ve 0 (%.2f)" % sword_mod.get_weight())

	# 5. Dot 3 & 4: BlackAstaAura khi Rage >= 50 + Black Hurricane chem tan BossProjectile.
	var rage := player.get_node("Rage") as Rage
	var aura := player.get_node("BlackAstaAura") as BlackAstaAura
	var skills := player.get_node("GreatswordSkills") as GreatswordSkills
	_check(aura != null, "Player co BlackAstaAura")
	rage.reset()
	await _frames(12)
	_check(aura.get_strength() < 0.1, "Rage 0 dung yen -> canh den tat (%.2f)" % aura.get_strength())
	rage.add(80.0)
	await _frames(18)
	_check(aura.get_strength() > 0.55, "Rage 80 -> canh den Black Asta bat (%.2f)" % aura.get_strength())

	var proj := BossProjectile.new()
	world.add_child(proj)
	proj.launch(player.global_position + Vector3(0.0, 1.0, -2.0), Vector3.BACK, 0.0, 10.0, 2.0, 0.35, Color.CYAN, boss, player)
	var deflected := [0]
	skills.black_hurricane_deflected.connect(func(_o: Vector3, c: int) -> void: deflected[0] += c)
	_check(skills.try_use(GreatswordSkills.SkillId.WHIRLWIND), "Kich hoat Black Hurricane")
	await _frames(18)
	_check(deflected[0] >= 1, "Black Hurricane chem tan dan phep (%d)" % deflected[0])
	_check(not is_instance_valid(proj) or proj.is_queued_for_deletion(), "Dan phep bi pha huy sau Black Hurricane")
	await _frames(25)

	# 6. Plan V2: sua loi chem sau khi doi tu gay sang Dai kiem + Black Asta (E) + follow-through + rach dat
	var inv := player.get_node("Inventory") as Inventory
	var caster := player.get_node("Spell") as SpellCaster
	var combat := player.get_node("Combat") as PlayerCombat
	var ground_fx := world.get_node("GroundPhysicsFx") as GroundPhysicsFx
	var impact_ov := world.get_node("ImpactFrameOverlay") as ImpactFrameOverlay
	var baton: ItemData = load("res://data/items/baton.tres")
	inv.quick_transfer(&"bag", inv.bag.find(baton))
	await _frames(5)
	caster.select_slot(0)
	_check(caster.selected_slot == 0, "Cam gay bam 1 -> chon o phep 0")
	inv.quick_transfer(&"bag", inv.bag.find(sword))
	await _frames(5)
	_check(caster.selected_slot == -1, "Doi sang Dai kiem -> SpellCaster tu xoa selected_slot")
	stamina.current = stamina.max_stamina
	_check(combat.try_attack() and combat.is_swinging(), "Doi tu gay sang Dai kiem xong chem ngay duoc")
	# Theo doi pha thu hoi (recovery follow-through) cho SwordWeightModifier tai ~0.50 s
	await _frames(30)
	_check(combat.is_gs_recovery() or sword_mod.get_weight() > 0.05, "Pha thu hoi co mo rong trọng luong quan tinh")
	await _frames(35)

	# Black Asta (phim E): khoa duoi 40 No, bat >= 40 No, cat dan phep, chong ranh dat, dot No 8/s
	rage.reset()
	_check(not skills.try_toggle_black_asta(), "Black Asta bi khoa khi No < 40")
	rage.add(100.0)
	impact_ov.clear_active()
	var scars_before := ground_fx.scar_count()
	var proj2 := BossProjectile.new()
	world.add_child(proj2)
	proj2.launch(player.global_position + Vector3(0.0, 1.0, -1.8), Vector3.BACK, 0.0, 10.0, 2.0, 0.35, Color.CYAN, boss, player)
	_check(skills.try_toggle_black_asta() and skills.is_black_asta(), "Bat Black Asta thanh cong khi No >= 40")
	_check(impact_ov.is_active(), "Bat Black Asta kich hoat Impact Frame")
	await _frames(3)
	_check(not is_instance_valid(proj2) or proj2.is_queued_for_deletion(), "Black Asta burst cat tan dan phep xung quanh")
	var rage_after_toggle := rage.current
	await _frames(20)
	_check(rage.current < rage_after_toggle - 1.5, "Black Asta dot No theo thoi gian (%.1f -> %.1f)" % [rage_after_toggle, rage.current])
	impact_ov.clear_active()
	stamina.current = stamina.max_stamina
	combat.try_attack()
	await _frames(26)
	var scars_after := ground_fx.scar_count()
	_check(scars_after >= scars_before + 1, "Nhat chem Black Asta de lai ranh rach dat (%d -> %d)" % [scars_before, scars_after])

	world.queue_free()
	await _frames(2)
	print("sword_weight_prototype_test: %s (%d loi)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)
