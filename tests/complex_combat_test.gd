extends SceneTree
## Kiểm thử phức hợp Đợt 2: Combo 3 đòn, Heavy Smash, Air Plunge, KineticGrasp (E),
## Xoay góc Trảm (R) + SLASH cleave/clash, BEAM clash, và Parry Riposte (F -> LMB).
## Chạy: D:\Godot_v4.7.2-stable_win64_console.exe --headless --path . --fixed-fps 60 -s tests/complex_combat_test.gd

var _failures: int = 0


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		push_error("FAIL: " + msg)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _wait_seconds(secs: float) -> void:
	var steps := maxi(int(ceil(secs * 60.0)), 1)
	await _frames(steps)


func _initialize() -> void:
	create_timer(20.0).timeout.connect(func() -> void:
		push_error("TIMEOUT complex_combat_test")
		quit(1)
	)
	await process_frame
	var world_scene := load("res://scenes/world.tscn") as PackedScene
	var world := world_scene.instantiate() as Node3D
	root.add_child(world)
	await _frames(10)

	var director := world.get_node_or_null("ArenaDirector") as ArenaDirector
	_check(director != null and is_instance_valid(director.player) and is_instance_valid(director.boss), "world co ArenaDirector + Player + Boss")
	if director == null or director.player == null or director.boss == null:
		quit(1)
		return
	director.set_boss_ai_enabled(false)

	var player := director.player as CharacterBody3D
	var inv := player.get_node("Inventory") as Inventory
	var baton_idx: int = inv.bag.find(load("res://data/items/baton.tres"))
	if baton_idx >= 0:
		inv.quick_transfer(&"bag", baton_idx)
	var boss := director.boss as Boss
	var combat := player.get_node("Combat") as PlayerCombat
	var barrier := player.get_node("Barrier") as Barrier
	var kinetic := player.get_node("KineticGrasp") as KineticGrasp
	var caster := player.get_node("Spell") as SpellCaster
	var stamina := player.get_node("Stamina") as Stamina
	var mana := player.get_node("Mana") as Mana
	var health := player.get_node("Health") as Health
	health.set_invulnerable(true)

	# 1. Combo 3 don + timeout reset + finisher day PhysicsDebris
	boss.global_position = Vector3(0.0, 0.0, -30.0)
	player.global_position = Vector3(0.0, 0.0, 0.0)
	combat._yaw = 0.0
	stamina.current = stamina.max_stamina
	var loose := PhysicsDebris.new()
	loose.configure_shape(Vector3(0.7, 0.7, 0.7), StandardMaterial3D.new(), 14.0, false)
	world.add_child(loose)
	loose.global_position = Vector3(0.0, 0.5, -1.5)
	await _frames(2)

	var combo_hits: Array[float] = []
	_check(combat.try_attack(), "don combo 1 thanh cong")
	_check(combat.combo_step == 1, "combo_step len 1")
	combo_hits.append(combat.hitbox.damage)
	await _wait_seconds(0.38)
	_check(combat.try_attack(), "don combo 2 thanh cong trong cua so 0.78s")
	_check(combat.combo_step == 2, "combo_step len 2")
	combo_hits.append(combat.hitbox.damage)
	await _wait_seconds(0.38)
	_check(combat.try_attack(), "don combo 3 thanh cong")
	_check(combat.combo_step == 0, "sau don 3 combo_step quay ve 0")
	combo_hits.append(combat.hitbox.damage)
	_check(combo_hits[1] > combo_hits[0] and combo_hits[2] > combo_hits[1], "sat thuong combo tang dan qua 3 nhip")
	_check(loose.armed_left > 0.0 and loose.linear_velocity.length() > 8.0, "don ket 3 hat vang manh da PhysicsDebris")
	loose.queue_free()

	await _wait_seconds(0.85)
	_check(combat.combo_step == 0, "qua 0.78s combo tu reset")

	# 2. Charged Heavy Smash: giu LMB >= 0.28s hoac try_heavy_smash + hat da + phan dan Boss
	combat._cooldown_left = 0.0
	stamina.current = stamina.max_stamina
	var smash_rock := PhysicsDebris.new()
	smash_rock.configure_shape(Vector3(0.7, 0.7, 0.7), StandardMaterial3D.new(), 12.0, false)
	world.add_child(smash_rock)
	smash_rock.global_position = Vector3(0.0, 0.5, -1.8)
	var proj := BossProjectile.new()
	world.add_child(proj)
	proj.launch(Vector3(0.0, 1.0, -3.4), Vector3.BACK, 2.8, 15.0, 4.0, 0.35, Color.CYAN, boss, player)
	await _frames(2)
	var smashed := [false]
	combat.heavy_smashed.connect(func(_o: Vector3, _d: Vector3, _p: float) -> void: smashed[0] = true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var press := InputEventAction.new()
	press.action = &"attack"
	press.pressed = true
	Input.parse_input_event(press)
	await _wait_seconds(0.34)
	_check(smashed[0], "giu chuot trai >= 0.28s tu kich hoat Heavy Smash")
	_check(smash_rock.linear_velocity.length() > 14.0 and smash_rock.armed_left > 0.0, "Heavy Smash phong manh da ve phia truoc")
	_check(is_instance_valid(proj) and proj._reflected, "Heavy Smash phan nguoc BossProjectile")
	var rel := InputEventAction.new()
	rel.action = &"attack"
	rel.pressed = false
	Input.parse_input_event(rel)
	smash_rock.queue_free()
	if is_instance_valid(proj):
		proj.queue_free()

	# 3. Air Plunge: thu khi dang bay (try_attack() van false, try_air_plunge() true -> dap tao ho sau)
	director.reset_encounter()
	await _frames(8)
	director.set_boss_ai_enabled(false)
	boss = director.boss as Boss
	var flight := player.get_node("Flight") as FlightController
	flight.start(3)
	player.global_position = Vector3(0.0, 5.2, -5.0)
	boss.global_position = Vector3(0.0, 0.0, -6.5)
	await _frames(4)
	_check(not combat.try_attack(), "dang bay -> try_attack() van tra false")
	_check(player.call(&"can_air_plunge"), "tren khong -> can_air_plunge() true")
	var plunge_hit := [false]
	player.connect(&"plunge_landed", func(_pos: Vector3, _spd: float) -> void: plunge_hit[0] = true)
	var boss_hp_before := boss.health.current
	_check(combat.try_air_plunge(), "Air Plunge kich hoat thanh cong")
	await _wait_seconds(0.65)
	_check(plunge_hit[0], "Air Plunge cham dat phat signal plunge_landed")
	_check(boss.health.current < boss_hp_before, "Air Plunge gay sat thuong AoE len Boss")
	_check(director.ground_physics._scars.size() > 0, "Air Plunge tao ho va vet dat lun")

	# 4. KineticGrasp (E): nhac 3 manh da & nem; rut manh tu cot; va Force Pulse
	combat._cooldown_left = 0.0
	mana.current = mana.max_mana
	player.global_position = Vector3(0.0, 0.0, 2.0)
	boss.global_position = Vector3(0.0, 0.0, -9.0)
	for k in 3:
		var kd := PhysicsDebris.new()
		kd.configure_shape(Vector3(0.65, 0.65, 0.65), StandardMaterial3D.new(), 12.0, false)
		world.add_child(kd)
		kd.global_position = player.global_position + Vector3(float(k - 1) * 1.8, 0.45, -2.5)
	await _frames(3)
	_check(kinetic.try_grasp_or_launch(), "E lan 1 nhac manh da thanh cong")
	_check(kinetic.held_count() == 3, "KineticGrasp giu du 3 manh da quanh nguoi")
	await _frames(6)
	var launched_cnt := [0]
	kinetic.launched.connect(func(c: int, _t: Vector3) -> void: launched_cnt[0] = c)
	_check(kinetic.try_grasp_or_launch(), "E lan 2 phong toan bo 3 manh da")
	_check(launched_cnt[0] == 3 and kinetic.held_count() == 0, "da phong het 3 manh da")
	await _frames(15)
	director.ground_physics.clear_active()
	for node in get_nodes_in_group(&"physics_debris"):
		if is_instance_valid(node):
			node.queue_free()
	await _frames(3)

	# Rut manh tu cot nguyen ven
	var prop := get_first_node_in_group(&"destructible_prop") as DestructibleProp
	_check(prop != null and prop.is_intact(), "co cot da nguyen ven de rut manh")
	if prop:
		player.global_position = prop.global_position + Vector3(0.0, 0.0, 3.5)
		await _frames(2)
		_check(kinetic.try_grasp_or_launch() and kinetic.held_count() == 1, "E canh cot rut duoc 1 manh da tu cot")
		kinetic.clear_held()
	await _frames(2)

	# Force Pulse danh vang dan Boss khi khong co da & xa cot
	player.global_position = Vector3(0.0, 0.0, 2.0)
	kinetic._cooldown_left = 0.0
	var fp_proj := BossProjectile.new()
	world.add_child(fp_proj)
	fp_proj.launch(Vector3(0.0, 1.2, -1.5), Vector3.BACK, 12.0, 18.0, 4.0, 0.35, Color.RED, boss, player)
	await _frames(2)
	_check(kinetic.try_grasp_or_launch() and fp_proj._reflected, "Force Pulse (E) hat nguoc BossProjectile")
	fp_proj.queue_free()

	# 5. Xoay goc Tram (R), SLASH cleave + projectile clash, BEAM clash
	_check(caster.select_slot(4), "chon o 5 Crescent Slash")
	_check(is_equal_approx(caster.slash_angle_deg, 0.0), "goc SLASH ban dau 0 do")
	caster.rotate_spell_mode(1)
	_check(is_equal_approx(caster.slash_angle_deg, 35.0), "R lan 1 xoay SLASH thanh 35 do")
	caster.rotate_spell_mode(1)
	_check(is_equal_approx(caster.slash_angle_deg, 90.0), "R lan 2 xoay SLASH thanh 90 do")
	var beam_proj := BossProjectile.new()
	world.add_child(beam_proj)
	beam_proj.launch(player.global_position + Vector3(0.0, 1.2, -4.0), Vector3.BACK, 8.0, 15.0, 3.0, 0.4, Color.ORANGE, boss, player)
	await _frames(2)
	var slash_skill := (player.get_node("SpellBook") as SpellBook).skill_for(&"crescent_slash")
	var arsenal := player.get_node("ElementalArsenal") as ElementalArsenal
	arsenal.execute(slash_skill, 2, 0.0, 0.0, 90.0, false)
	await _frames(14)
	_check(not is_instance_valid(beam_proj), "SLASH chem vo BossProjectile giua khong trung")

	# SLASH cleave DestructibleProp
	if prop and prop.is_intact():
		prop.health.current = prop.max_health * 0.4
		player.global_position = prop.global_position + Vector3(0.0, 0.0, 4.5)
		await _frames(2)
		arsenal.execute(slash_skill, 2, 0.0, 0.0, 35.0, false)
		await _frames(14)
		_check(not prop.is_intact(), "SLASH chem gay doi cot da DestructibleProp")

	# BEAM Clash hoan mana
	var beam_proj2 := BossProjectile.new()
	world.add_child(beam_proj2)
	player.global_position = Vector3(0.0, 0.0, 2.0)
	beam_proj2.launch(Vector3(0.0, 1.2, -3.5), Vector3.BACK, 6.0, 15.0, 3.0, 0.4, Color.BLUE, boss, player)
	mana.current = 50.0
	caster.select_slot(0)
	caster.reset_cooldowns()
	caster._cooldowns.clear()
	caster._yaw = 0.0
	await _frames(2)
	caster._fire((player.get_node("SpellBook") as SpellBook).skill_for(&"arcane_barrage"))
	await _frames(3)
	_check(not is_instance_valid(beam_proj2) and mana.current > 50.0, "BEAM cat dan Boss va hoan +5 mana")

	# 6. Parry Riposte: F -> LMB danh phan cong 2.2x + F -> LMB phep Overcharge
	caster.select_slot(-1)
	combat._cooldown_left = 0.0
	stamina.current = 5.0 # Khong du the luc danh thuong (20), nhung Riposte mien phi!
	barrier.raise(3, true)
	barrier.notify_parried_projectile(boss, 30.0)
	_check(barrier.has_riposte_window(), "sau Do chuan mo cua so Riposte")
	var riposte_ok := [false]
	combat.riposte_landed.connect(func(_o: Vector3, _d: Vector3) -> void: riposte_ok[0] = true)
	_check(combat.try_attack() and riposte_ok[0], "F -> LMB thuc hien Parry Riposte tuc thi & mien phi stamina")
	_check(not barrier.has_riposte_window(), "cua so Riposte da duoc tieu thu")

	# Riposte phep Overcharge
	barrier.raise(3, true)
	barrier.notify_parried_projectile(boss, 30.0)
	caster.select_slot(0)
	caster.reset_cooldowns()
	caster._enter(SpellCaster.Phase.IDLE)
	mana.current = mana.max_mana
	_check(caster.try_cast_slot(0), "F -> LMB chon phep thi trien ngay Riposte Overcharge")
	_check(caster.phase == SpellCaster.Phase.RELEASE and caster.level >= 2, "Riposte Overcharge nhay thang RELEASE >= cap 2")

	for child in root.get_children():
		child.queue_free()
	await _frames(3)
	print("complex_combat_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)
