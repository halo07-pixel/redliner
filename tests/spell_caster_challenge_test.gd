extends "res://tests/test_base.gd"
## Test SpellCaster + mini game RUNE. Chạy: godot --headless -s tests/spell_caster_challenge_test.gd

const START := 1_000_000

var _now: int = START
var _log: Array = []
var _caster: SpellCaster
var _challenge: CastChallenge


func _initialize() -> void:
	await process_frame
	await _test_all_z()
	await _test_success()
	await _test_ready_hold()
	await _test_fizzle()
	await _test_cancel()
	await _test_denied()
	await _test_rig()
	await _test_barrage()
	await _test_player_scene()
	for child in root.get_children():
		child.queue_free()
	await process_frame
	await process_frame
	print("SpellCaster challenge test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(1 if _failures > 0 else 0)


## Che do toan Z: chuoi gui cho mini game doi het thanh Z, do dai giu nguyen; giu phim khong tinh hai lan.
func _test_all_z() -> void:
	await _setup()
	var tmp_caster := SpellCaster.new()
	_check(tmp_caster.all_z, "mac dinh bat toan Z")
	tmp_caster.free()
	_caster.all_z = true
	var started: Array = []
	_challenge.started.connect(func(keys: PackedInt32Array) -> void: started.append(keys))
	var skill := _skill(&"a", "ZXV")
	_check(_caster.begin(skill), "bat dau duoc (toan Z)")
	_check(started == [PackedInt32Array([KEY_Z, KEY_Z, KEY_Z])], "mini game nhan ZZZ: %s" % [started])
	_check(skill.sequence == "ZXV", "du lieu phep khong bi sua")
	_log.clear()
	_type([KEY_X])
	_check(_count("beat") == 0, "bam X khi can Z: khong tinh")
	_type([KEY_Z])
	_check(_count("beat") == 1, "Z dau tinh")
	_now += 100_000
	_challenge.feed(KEY_Z, true, _now)
	_challenge.feed(KEY_Z, true, _now + 1_000)
	_check(_count("beat") == 2, "giu Z (bam lap khong nha) chi tinh mot lan: %d" % _count("beat"))
	_challenge.feed(KEY_Z, false, _now + 2_000)
	_now += 100_000
	_challenge.feed(KEY_Z, true, _now)
	_challenge.feed(KEY_Z, false, _now)
	_check(_count("beat") == 3, "nha roi bam lai thi tinh tiep")
	_caster.tick(0.7)
	_caster.tick(0.2)
	_check(_count("released") == 1, "go du ZZZ thi ban")

	await _setup()
	_caster.all_z = true
	_caster.set_all_z(false)
	started.clear()
	_challenge.started.connect(func(keys: PackedInt32Array) -> void: started.append(keys))
	_caster.begin(_skill(&"b", "ZXV"))
	_check(started == [PackedInt32Array([KEY_Z, KEY_X, KEY_V])], "set_all_z(false) tra ve chuoi goc: %s" % [started])

	await _setup()
	_caster.all_z = true
	var bad := _skill(&"c", "ZQ")
	_check(not _caster.begin(bad), "chuoi goc loi van bi tu choi khi bat toan Z")


func _test_success() -> void:
	await _setup()
	var skill := _skill(&"a", "ZXV")
	_check(_caster.begin(skill), "bat dau duoc")
	_check(_log.slice(0, 2) == [["phase", SpellCaster.Phase.CAST, 1], ["phase", SpellCaster.Phase.CHALLENGE, 1]], "CAST roi CHALLENGE ngay")
	_check(_challenge.is_running() and _caster.mana.current == 80.0, "go duoc ngay, da tru mana")
	_log.clear()
	_type([KEY_Z])
	_check(_log == [["beat"], ["phase", SpellCaster.Phase.CHARGE, 2], ["charge", 2]], "beat, len cap TRUOC charge_updated: %s" % [_log])
	_type([KEY_X, KEY_V])
	_check(_count("beat") == 3 and _caster.phase == SpellCaster.Phase.CHALLENGE, "go xong som thi doi cast_time")
	_caster.tick(0.7)
	_check(_caster.phase == SpellCaster.Phase.RELEASE, "du cast_time thi ban")
	_caster.tick(0.2)
	_check(_has(["released", 3]), "ban cap 3")
	_caster.tick(2.0)
	_caster.tick(2.0)
	_check(_caster.phase == SpellCaster.Phase.IDLE and is_equal_approx(_caster.cooldown_left(&"a"), 1.0), "hoi chieu thuong")

	await _setup()
	_caster.begin(skill)
	_caster.tick(0.7)
	_check(_caster.phase == SpellCaster.Phase.CHALLENGE, "chua go xong thi van cho go")
	_type([KEY_Z, KEY_X, KEY_V], 900_000)
	_check(_caster.phase == SpellCaster.Phase.RELEASE, "go xong sau cast_time thi ban ngay")
	_caster.tick(0.2)
	_check(_has(["released", 2]), "go vua phai la cap 2")


func _test_ready_hold() -> void:
	var skill := _skill(&"a", "ZX")
	skill.ready_hold = true
	await _setup(skill)
	_caster.try_cast_slot(0)
	_type([KEY_Z, KEY_X])
	_caster.tick(0.7)
	_check(_caster.phase == SpellCaster.Phase.READY and _count("released") == 0, "ready_hold: cho ngam")
	_caster.tick(1.0)
	_check(_caster.phase == SpellCaster.Phase.READY, "van cho")
	_check(not _caster.try_cast_slot(1), "bam o khac bi bo qua")
	_check(_caster.try_cast_slot(0) and _caster.phase == SpellCaster.Phase.RELEASE, "bam lai phim phep thi ban")

	await _setup(skill)
	_caster.try_cast_slot(0)
	_type([KEY_Z, KEY_X])
	_caster.tick(0.7)
	_caster.tick(skill.max_hold_time)
	_check(_caster.phase == SpellCaster.Phase.RELEASE, "het max_hold_time thi tu ban")

	await _setup(skill)
	_caster.try_cast_slot(0)
	_type([KEY_Z, KEY_X])
	_caster.tick(0.7)
	_caster.health.damaged.emit(5.0, null)
	_check(_caster.phase == SpellCaster.Phase.IDLE and _count("interrupted") == 1, "bi danh khi READY thi huy")


func _test_fizzle() -> void:
	await _setup()
	var skill := _skill(&"a", "ZXV")
	_caster.begin(skill)
	_log.clear()
	_challenge.tick(START + 2_000_000)
	_check(_caster.phase == SpellCaster.Phase.IDLE and _count("fizzled") == 1, "chu tat: phep hong")
	_check(_count("released") == 0 and _count("interrupted") == 0, "hong thi khong ban")
	_check(_caster.mana.current == 80.0, "khong hoan mana")
	_check(is_equal_approx(_caster.cooldown_left(&"a"), 2.0), "hoi chieu x2")
	_check(not _caster.begin(_skill(&"b", "VB")), "khoa thi trien 0.5 s")
	_caster.tick(0.6)
	_check(_caster.begin(_skill(&"b", "VB")), "het khoa thi dung phep khac duoc")


func _test_cancel() -> void:
	var cases: Array[Callable] = [
		func() -> void: _caster.health.damaged.emit(5.0, null),
		func() -> void: _caster.on_rolled(),
		func() -> void: _caster.on_knocked_down(),
		func() -> void: _caster.set_blocked(true),
		func() -> void:
			paused = true
			paused = false,
	]
	for i in cases.size():
		await _setup()
		_caster.begin(_skill(&"a", "ZXV"))
		cases[i].call()
		_check(_caster.phase == SpellCaster.Phase.IDLE and not _challenge.is_running(), "huy luot go, truong hop %d" % i)
		_check(_count("interrupted") == 1 and _count("fizzled") == 0, "huy khac hong, truong hop %d" % i)

	await _setup()
	_caster.begin(_skill(&"a", "ZX"))
	_type([KEY_Z, KEY_X])
	_caster.on_rolled()
	_caster.tick(1.0)
	_check(_count("released") == 0, "huy khi dang doi ban thi khong ban nua")
	var late := ChallengeResult.new()
	late.level = 3
	_challenge.finished.emit(late)
	_check(_caster.phase == SpellCaster.Phase.IDLE, "ket qua den tre bi bo")


func _test_denied() -> void:
	await _setup()
	_caster.mana.current = 5.0
	_check(not _caster.begin(_skill(&"a", "ZX")) and _count("denied") == 1, "thieu mana")
	await _setup()
	_check(not _caster.begin(_skill(&"a", "ZQ")) and _count("denied") == 1, "chuoi sai thi tu choi")
	_check(_caster.mana.current == 100.0, "tu choi truoc khi tru mana")
	await _setup()
	_caster.challenge = null
	_check(not _caster.begin(_skill(&"a", "ZX")) and _caster.mana.current == 100.0, "thieu node CastChallenge thi tu choi")


func _test_rig() -> void:
	await _setup()
	var rig := SpellRig.new()
	rig.caster = _caster
	_caster.get_parent().add_child(rig)
	await process_frame
	var skill := _skill(&"a", "ZXV")
	_caster.begin(skill)
	_check(rig._phase == SpellCaster.Phase.CHARGE, "rig coi CHALLENGE nhu CHARGE")
	rig._pulse_t = 99.0
	_type([KEY_Z])
	_check(rig._pulse_t == 0.0, "giat nhip moi chu dung")
	_challenge.tick(START + 9_000_000)
	_check(rig._failed and rig._fizzle, "hong thi tan va chop toi")
	_caster.tick(1.0)
	_caster.tick(2.0)
	_caster.begin(skill)
	_check(not rig._failed, "luot moi het chop toi")


func _test_barrage() -> void:
	var skill := _skill(&"b", "ZX")
	skill.effect_kind = SpellSkill.EffectKind.BARRAGE
	skill.ready_hold = true
	await _setup(skill)
	var rig := BarrageRig.new()
	_caster.barrage = rig
	_caster.get_parent().add_child(rig)
	await process_frame
	_check(_caster.try_cast_slot(0) and rig.is_busy(), "BARRAGE: vao mini game thi dung vong")
	_check(rig.circle_total() == BarragePlan.COUNTS[0], "BARRAGE: cap 1 co %d vong" % BarragePlan.COUNTS[0])
	_type([KEY_Z, KEY_X])
	_caster.tick(0.7)
	_check(_caster.phase == SpellCaster.Phase.READY, "BARRAGE: ready_hold cho ngam")
	var level := _caster.level
	_check(rig.circle_total() == BarragePlan.COUNTS[level - 1], "BARRAGE: so vong khop cap %d: %d" % [level, rig.circle_total()])
	_log.clear()
	_check(_caster.try_cast_slot(0) and _caster.phase == SpellCaster.Phase.RELEASE, "BARRAGE: bam lai thi xa")
	_caster.tick(0.2)
	_check(_count("released") == 0 and not _caster.beam_hitbox, "BARRAGE: khong ban tia")
	_check(_caster.phase == SpellCaster.Phase.RELEASE, "BARRAGE: van RELEASE den release_time")
	var target := Health.new()
	target.max_health = 100.0
	var hurtbox := Hurtbox.new()
	hurtbox.health = target
	_caster.get_parent().add_child(target)
	_caster.get_parent().add_child(hurtbox)
	await process_frame
	rig.bolt_hit.emit(0, Vector3.ZERO, BarragePlan.damage_per_bolt(level), hurtbox)
	_check(is_equal_approx(target.current, 100.0 - BarragePlan.damage_per_bolt(level)), "BARRAGE: moi bolt_hit tru dung sat thuong: %s" % target.current)
	rig.bolt_hit.emit(1, Vector3.ZERO, 8.0, null)
	rig.bolt_hit.emit(2, Vector3.ZERO, 8.0, self)
	_check(target.current > 90.0, "BARRAGE: collider khong phai Hurtbox bi bo qua")

	await _setup(skill)
	rig = BarrageRig.new()
	_caster.barrage = rig
	_caster.get_parent().add_child(rig)
	await process_frame
	_caster.try_cast_slot(0)
	_caster.health.damaged.emit(5.0, null)
	rig._process(BarrageRig.FADE_OUT_TIME + 0.1)
	_check(_caster.phase == SpellCaster.Phase.IDLE and not rig.is_busy(), "BARRAGE: bi danh thi vong tan")

	await _setup(skill)
	rig = BarrageRig.new()
	_caster.barrage = rig
	_caster.get_parent().add_child(rig)
	await process_frame
	_caster.try_cast_slot(0)
	_challenge.tick(START + 2_000_000)
	rig._process(BarrageRig.FADE_OUT_TIME + 0.1)
	_check(_count("fizzled") == 1 and not rig.is_busy(), "BARRAGE: hong thi vong tan")

	await _setup(skill)
	var spell_rig := SpellRig.new()
	spell_rig.caster = _caster
	_caster.get_parent().add_child(spell_rig)
	await process_frame
	_caster.begin(skill)
	_check(not spell_rig._active and not spell_rig.visible, "BARRAGE: SpellRig khong ve vong tia")
	_caster.tick(0.7)
	_caster.begin(_skill(&"c", "ZX"))
	_check(not spell_rig._active, "BARRAGE: dang niem thi khong bat dau phep khac")


## Nối dây thật trong player.tscn: bấm ô 1, gõ chuỗi, phép bắn ra.
func _test_player_scene() -> void:
	var player: Node = load("res://scenes/player/player.tscn").instantiate()
	root.add_child(player)
	var inv := player.get_node("Inventory") as Inventory
	var baton_idx: int = inv.bag.find(load("res://data/items/baton.tres"))
	if baton_idx >= 0:
		inv.quick_transfer(&"bag", baton_idx)
	await process_frame
	await process_frame
	var caster: SpellCaster = player.get_node("Spell")
	caster.set_rune_enabled(true)
	_check(caster.challenge != null and player.has_node("ChallengeHud") and player.has_node("ChallengeAudio"), "player.tscn da noi mini game")
	if caster.challenge == null:
		return
	_check(caster.barrage != null and caster.lock_on != null, "player.tscn noi BarrageRig va LockOn vao Spell")
	_check(caster.skill_bar.book.skill_for(&"arcane_barrage_grand") != null, "catalog co Van Phap Tran")
	var shots: Array = []
	caster.released.connect(func(level: int, _yaw: float) -> void: shots.append(level))
	_check(caster.try_cast_slot(0) and caster.phase == SpellCaster.Phase.CHALLENGE, "o 1 vao mini game")
	_check(player.get_node("ChallengeHud").is_showing(), "HUD hien chu")
	for key in RuneSequence.keys_for(RuneSequence.effective(caster.active_skill.sequence, caster.all_z)):
		caster.challenge.feed(key, true, Time.get_ticks_usec())
		caster.challenge.feed(key, false, Time.get_ticks_usec())
	caster.tick(1.0)
	caster.tick(0.2)
	_check(shots == [3], "go xong thi ban: %s" % [shots])
	player.queue_free()
	await process_frame


# ------------------------------------------------------------ tiện ích
func _setup(slot_skill: SpellSkill = null) -> void:
	for child in root.get_children():
		child.queue_free()
	await process_frame
	_now = START
	var holder := Node.new()
	root.add_child(holder)
	_challenge = CastChallenge.new()
	_challenge.clock = func() -> int: return _now
	_caster = SpellCaster.new()
	_caster.rune_enabled = true
	_caster.challenge = _challenge
	_caster.all_z = false  # test cu go chuoi goc; che do toan Z co _test_all_z rieng
	_caster.mana = Mana.new()
	_caster.health = Health.new()
	if slot_skill:
		var book := SpellBook.new()
		book.catalog.assign([slot_skill])
		var bar := SkillBar.new()
		bar.book = book
		holder.add_child(book)
		holder.add_child(bar)
		book.learn(slot_skill.id)
		_caster.skill_bar = bar
	for node in [_challenge, _caster.mana, _caster.health, _caster]:
		holder.add_child(node)
	await process_frame
	if slot_skill:
		_caster.skill_bar.assign(0, slot_skill.id)
	_caster.set_physics_process(false)
	_caster.mana.set_physics_process(false)
	_caster.mana.current = 100.0
	_log = []
	_caster.phase_changed.connect(func(p: int, l: int) -> void: _log.append(["phase", p, l]))
	_caster.charge_updated.connect(func(_p: float, l: int) -> void: _log.append(["charge", l]))
	_caster.released.connect(func(l: int, _y: float) -> void: _log.append(["released", l]))
	_caster.beat.connect(func() -> void: _log.append(["beat"]))
	_caster.fizzled.connect(func() -> void: _log.append(["fizzled"]))
	_caster.interrupted.connect(func() -> void: _log.append(["interrupted"]))
	_caster.denied.connect(func(_r: String) -> void: _log.append(["denied"]))


func _skill(id: StringName, sequence: String) -> SpellSkill:
	var skill := SpellSkill.new()
	skill.id = id
	skill.sequence = sequence
	skill.challenge = ChallengeProfile.new()
	skill.stamina_cost = 0.0
	skill.mana_cost = 20.0
	skill.cooldown = 1.0
	return skill


## Gõ lần lượt, mỗi phím cách phím trước `step` µs.
func _type(keys: Array, step: int = 100_000) -> void:
	for key in keys:
		_now += step
		_challenge.feed(key, true, _now)
		_challenge.feed(key, false, _now)


func _count(kind: String) -> int:
	return _log.filter(func(entry: Array) -> bool: return entry[0] == kind).size()


func _has(wanted: Array) -> bool:
	return _log.has(wanted)
