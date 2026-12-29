extends "res://tests/test_base.gd"
## Test Milestone 2B: catalog 8 phép, logic 5 phép nguyên tố (NOVA, STRIKE, SLASH, PRISON, SIPHON),
## SpellRig bỏ qua 5 phép mới, SoundSynth SFX và ArenaDirector.reset_encounter dọn sạch hiệu ứng.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/elemental_spells_test.gd


func _initialize() -> void:
	await _test_catalog_and_player_wiring()
	await _test_elemental_gameplay()
	print("elemental_spells_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _test_catalog_and_player_wiring() -> void:
	var player := load("res://scenes/player/player.tscn").instantiate() as Node3D
	root.add_child(player)
	await process_frame
	var inv := player.get_node("Inventory") as Inventory
	var baton_idx: int = inv.bag.find(load("res://data/items/baton.tres"))
	if baton_idx >= 0:
		inv.quick_transfer(&"bag", baton_idx)
	await process_frame

	var book := player.get_node_or_null("SpellBook") as SpellBook
	var bar := player.get_node_or_null("SkillBar") as SkillBar
	var caster := player.get_node_or_null("Spell") as SpellCaster
	var rig := player.get_node_or_null("SpellRig") as SpellRig
	var arsenal := player.get_node_or_null("ElementalArsenal") as ElementalArsenal
	var fx := player.get_node_or_null("ElementalSpellFx") as ElementalSpellFx
	var audio := player.get_node_or_null("CombatAudio") as CombatAudio

	_check(book != null and bar != null and caster != null, "co SpellBook, SkillBar, SpellCaster")
	_check(arsenal != null and fx != null, "player.tscn co ElementalArsenal va ElementalSpellFx")
	_check(caster.elemental == arsenal, "SpellCaster noi ElementalArsenal")
	_check(audio != null and audio.elemental == arsenal, "CombatAudio noi ElementalArsenal")

	if book:
		_check(book.catalog.size() == 8, "catalog co du 8 phep (got %d)" % book.catalog.size())
		var errs := RuneSequence.catalog_errors(book.catalog)
		_check(errs.is_empty(), "catalog_errors rong cho 8 phep: %s" % ", ".join(errs))
		for id: StringName in [
			&"arcane_barrage", &"arcane_barrage_grand",
			&"fire_nova", &"thunder_strike", &"crescent_slash", &"frost_prison", &"spirit_siphon", &"void_singularity"
		]:
			_check(book.is_known(id), "da hoc phep %s" % id)

	if bar:
		_check(bar.id_at(2) == &"fire_nova" and bar.id_at(3) == &"thunder_strike" and bar.id_at(4) == &"crescent_slash",
			"o 3/4/5 mac dinh fire_nova, thunder_strike, crescent_slash")

	if caster and rig and book:
		var nova := book.skill_for(&"fire_nova")
		_check(nova != null and nova.duration_for(1) == 3.0, "SpellSkill.duration_for doc duoc thoi gian")
		_check(caster.begin(nova) and caster.phase == SpellCaster.Phase.CAST, "bat dau niem fire_nova (mac dinh nap giu)")
		_check(not rig._active and not rig.visible, "SpellRig bo qua 5 EffectKind moi")
		caster.cancel()

	for kind: int in [
		SpellSkill.EffectKind.NOVA,
		SpellSkill.EffectKind.STRIKE,
		SpellSkill.EffectKind.SLASH,
		SpellSkill.EffectKind.PRISON,
		SpellSkill.EffectKind.SIPHON,
	]:
		var wav := SoundSynth.make_elemental_sound(kind)
		_check(wav != null and wav.data.size() > 0 and wav.mix_rate == SoundSynth.MIX_RATE, "SoundSynth tao WAV cho kind %d" % kind)

	player.queue_free()
	await process_frame
	await process_frame


func _test_elemental_gameplay() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _wait_physics(4)

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	director.reset_encounter()
	await _wait_physics(2)

	var player := director.player
	var inv := player.get_node("Inventory") as Inventory
	var baton_idx: int = inv.bag.find(load("res://data/items/baton.tres"))
	if baton_idx >= 0:
		inv.quick_transfer(&"bag", baton_idx)
	var boss := director.boss
	var book := player.get_node("SpellBook") as SpellBook
	var arsenal := player.get_node("ElementalArsenal") as ElementalArsenal
	var lock_on := player.get_node("LockOn") as LockOn
	var p_health := player.get_node("Health") as Health
	var p_stamina := player.get_node("Stamina") as Stamina

	# 1. NOVA: no tuc thi + dot san 3s (moi 0.5s)
	player.global_position = Vector3(0.0, 0.1, 0.0)
	boss.global_position = Vector3(0.0, 0.1, -4.5)
	boss.health.reset()
	await _wait_physics(2)
	var nova := book.skill_for(&"fire_nova")
	arsenal.execute(nova, 1, 0.0, 0.0)
	var hp_after_nova := boss.health.current
	_check(is_equal_approx(boss.health.max_health - hp_after_nova, 45.0), "NOVA cap 1 gay 45 sat thuong no")
	await _step_arsenal(arsenal, 1.55)
	var burn_dmg := hp_after_nova - boss.health.current
	_check(is_equal_approx(burn_dmg, 18.0), "NOVA dot 3 nhip * 6 = 18 sat thuong (got %.1f)" % burn_dmg)
	arsenal.clear_active()

	# 2. STRIKE: khoa Boss dang bay + tia phu cap 3
	director.set_dummy_enabled(true)
	await _wait_physics(2)
	var dummy := director.get_dummy()
	boss.health.reset()
	lock_on._set_target(boss)
	var strike_targets: Array[Vector3] = []
	var strike_cb := func(kind: int, _lvl: int, _orig: Vector3, tgt: Vector3, _sk: SpellSkill) -> void:
		if kind == SpellSkill.EffectKind.STRIKE:
			strike_targets.append(tgt)
	arsenal.elemental_triggered.connect(strike_cb)
	boss.global_position = Vector3(0.0, 3.5, -10.0)
	dummy.global_position = boss.global_position + Vector3(cos(0.35), 0.0, sin(0.35)) * 4.5
	dummy.reset_stats()
	await _wait_physics(1)
	boss.global_position = Vector3(0.0, 3.5, -10.0)
	boss.velocity = Vector3.ZERO
	var strike := book.skill_for(&"thunder_strike")
	arsenal.execute(strike, 3, 0.0, 0.0)
	_check(strike_targets.size() == 1 and is_equal_approx(strike_targets[0].y, 3.5), "STRIKE giu nguyen cao do y khi Boss bay (got %s)" % [strike_targets])
	_check(is_equal_approx(boss.health.max_health - boss.health.current, 165.0), "STRIKE cap 3 gay 165 sat thuong chinh")
	await _step_arsenal(arsenal, 0.2)
	_check(is_equal_approx(dummy.total_damage, 35.0), "STRIKE cap 3 tia phu gay 35 sat thuong (got %.1f)" % dummy.total_damage)
	arsenal.elemental_triggered.disconnect(strike_cb)
	director.set_dummy_enabled(false)
	lock_on._set_target(null)
	arsenal.clear_active()

	# 3. SLASH: cap 3 ban 2 luoi kiem khi, moi luoi danh Boss 1 lan (2 * 80 = 160)
	boss.global_position = Vector3(0.0, 0.1, -6.0)
	boss.health.reset()
	await _wait_physics(2)
	var slash_waves: Array[int] = []
	var slash_cb := func(_orig: Vector3, _vel: Vector3, _w: float, _roll: float, _mr: float, _sk: SpellSkill) -> void:
		slash_waves.append(1)
	arsenal.slash_wave_spawned.connect(slash_cb)
	var slash := book.skill_for(&"crescent_slash")
	arsenal.execute(slash, 3, 0.0, 0.0)
	await _step_arsenal(arsenal, 0.55)
	_check(slash_waves.size() == 2, "SLASH cap 3 ban 2 luoi kiem khi (got %d)" % slash_waves.size())
	_check(is_equal_approx(boss.health.max_health - boss.health.current, 160.0), "SLASH cap 3 trung 2 lan = 160 (got %.1f)" % (boss.health.max_health - boss.health.current))
	arsenal.slash_wave_spawned.disconnect(slash_cb)
	arsenal.clear_active()

	# 4. PRISON: gay sat thuong + chill Boss 0.65x
	boss.global_position = Vector3(0.0, 0.1, -8.0)
	boss.health.reset()
	lock_on._set_target(boss)
	await _wait_physics(2)
	var chill_events: Array[bool] = []
	boss.chill_changed.connect(func(active: bool) -> void: chill_events.append(active))
	var base_speed := boss._speed()
	var prison := book.skill_for(&"frost_prison")
	arsenal.execute(prison, 2, 0.0, 0.0)
	_check(is_equal_approx(boss.health.max_health - boss.health.current, 65.0), "PRISON cap 2 gay 65 sat thuong")
	_check(is_equal_approx(boss._speed(), base_speed * 0.65), "PRISON lam cham Boss 0.65x")
	_check(chill_events == [true], "Boss phat chill_changed(true)")
	lock_on._set_target(null)
	arsenal.clear_active()

	# 5. SIPHON: hoi HP + Stamina trong vong va rut mau dich
	player.global_position = Vector3(0.0, 0.1, 0.0)
	boss.global_position = Vector3(0.0, 0.1, -3.5)
	boss.health.reset()
	p_health.take_damage(50.0, boss)
	p_stamina.try_use(60.0)
	var hp_before := p_health.current
	var stam_before := p_stamina.current
	await _wait_physics(2)
	var siphon := book.skill_for(&"spirit_siphon")
	arsenal.execute(siphon, 2, 0.0, 0.0)
	await _step_arsenal(arsenal, 1.05)
	_check(is_equal_approx(p_health.current - hp_before, 8.0), "SIPHON cap 2 hoi 2 * 4 = 8 HP (got %.1f)" % (p_health.current - hp_before))
	_check(p_stamina.current >= stam_before + 17.5, "SIPHON hoi Stamina (got +%.1f)" % (p_stamina.current - stam_before))
	_check(is_equal_approx(boss.health.max_health - boss.health.current, 12.0), "SIPHON cap 2 rut 2 * 6 = 12 mau Boss")

	# 6. ArenaDirector.reset_encounter don sach hieu ung dang chay
	arsenal.execute(nova, 1, 0.0, 0.0)
	_check(arsenal.active_count() >= 2, "co vung chay/tran phap dang hoat dong")
	director.reset_encounter()
	_check(arsenal.active_count() == 0, "reset_encounter don sach ElementalArsenal")

	world.queue_free()
	await process_frame
	await process_frame


func _step_arsenal(_arsenal: ElementalArsenal, seconds: float) -> void:
	var frames := int(ceil(seconds * 60.0))
	await _wait_physics(frames)


func _wait_physics(frames: int) -> void:
	for _i in frames:
		Engine.time_scale = 1.0
		await physics_frame
	Engine.time_scale = 1.0
