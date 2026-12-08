extends SceneTree
## Test kỹ năng phép: dữ liệu SpellSkill, đường cong, và máy trạng thái SpellCaster (không cần cảnh).
## Chạy: godot --headless -s tests/spell_test.gd
## Thoát với mã 0 nếu đạt hết, 1 nếu có lỗi.

var _failures: int = 0
var _released_level: int = 0
var _interrupted: int = 0
var _denied: int = 0
var _phases: Array[int] = []


func _initialize() -> void:
	_test_skill()
	_test_curves()
	_test_caster()
	_test_mana()
	await _test_loadout()
	_test_data_files()
	print("spell_test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(0 if _failures == 0 else 1)


func _test_skill() -> void:
	var skill := SpellSkill.new()
	_check(skill.level_count() == 3, "mac dinh co 3 cap")
	_check(skill.level_for_time(0.0) == 1 and skill.level_for_time(1.0) == 1, "duoi moc 1: cap 1")
	_check(skill.level_for_time(1.1) == 2 and skill.level_for_time(2.0) == 2, "qua moc 1: cap 2")
	_check(skill.level_for_time(2.3) == 3 and skill.level_for_time(99.0) == 3, "qua moc 2: cap 3")
	_check(is_equal_approx(skill.progress_for_time(1.15), 0.5), "tien do nap 1.15/2.3 = 0.5")
	_check(skill.progress_for_time(9.0) == 1.0, "tien do khong vuot 1")
	_check(skill.damage_for(1) == 30.0 and skill.damage_for(3) == 130.0, "sat thuong theo cap")
	_check(skill.damage_for(99) == 130.0 and skill.damage_for(0) == 30.0, "cap ngoai khoang bi kep")
	_check(skill.length_for(2) == 20.0 and skill.width_for(2) == 2.2, "tam va do rong theo cap")


func _test_curves() -> void:
	_check(SpellCurves.segment(0.5, 0.0, 1.0) == 0.5, "segment giua doan")
	_check(SpellCurves.segment(-1.0, 0.0, 1.0) == 0.0 and SpellCurves.segment(2.0, 0.0, 1.0) == 1.0, "segment bi kep")
	_check(SpellCurves.segment(0.1, 0.5, 0.0) == 0.0 and SpellCurves.segment(0.6, 0.5, 0.0) == 1.0, "doan do dai 0")
	_check(is_equal_approx(SpellCurves.ease_out_back(1.0), 1.0) and SpellCurves.ease_out_back(0.0) == 0.0, "ease_out_back hai dau")
	var peak := 0.0
	for i in 101:
		peak = maxf(peak, SpellCurves.ease_out_back(i / 100.0))
	_check(peak > 1.0, "ease_out_back vot qua 1")
	_check(SpellCurves.ease_out_cubic(0.0) == 0.0 and SpellCurves.ease_out_cubic(1.0) == 1.0, "ease_out_cubic hai dau")
	_check(SpellCurves.ease_in_out(0.5) == 0.5, "ease_in_out o giua")
	_check(SpellCurves.decay_pulse(-1.0) == 0.0 and SpellCurves.decay_pulse(0.0) == 1.0, "xung bat dau o 1")
	_check(SpellCurves.decay_pulse(2.0) < SpellCurves.decay_pulse(0.5), "xung tat dan")


func _make_caster() -> SpellCaster:
	var caster := SpellCaster.new()
	var stamina := Stamina.new()
	stamina.name = "Stamina"
	var health := Health.new()
	health.name = "Health"
	var mana := Mana.new()
	mana.name = "Mana"
	# Node thêm vào root trong _initialize chưa chạy _ready: đặt đầy tay.
	stamina.current = stamina.max_stamina
	mana.current = mana.max_mana
	health.current = health.max_health
	caster.stamina = stamina
	caster.health = health
	caster.mana = mana
	root.add_child(stamina)
	root.add_child(mana)
	root.add_child(health)
	root.add_child(caster)
	caster.released.connect(func(level: int, _yaw: float) -> void: _released_level = level)
	caster.denied.connect(func(_reason: String) -> void: _denied += 1)
	caster.interrupted.connect(func() -> void: _interrupted += 1)
	caster.phase_changed.connect(func(phase: int, _level: int) -> void: _phases.append(phase))
	return caster


func _test_caster() -> void:
	var skill := SpellSkill.new()
	var caster := _make_caster()

	# Đường đi đầy đủ: nạp tới cấp 3 rồi nhả.
	_check(caster.begin(skill), "bat dau duoc")
	_check(caster.phase == SpellCaster.Phase.CAST, "pha thi trien")
	_check(is_equal_approx(caster.stamina.current, 75.0), "tru 25 the luc")
	_check(not caster.begin(skill), "dang ban thi khong bat dau lai")
	caster.tick(0.7)
	_check(caster.phase == SpellCaster.Phase.CHARGE, "het thi trien thi nap (van giu phim)")
	caster.tick(1.2)
	_check(caster.level == 2, "giu 1.2 giay: cap 2")
	caster.tick(1.2)
	_check(caster.level == 3, "giu 2.4 giay: cap 3")
	caster.set_held(false)
	caster.tick(0.01)
	_check(caster.phase == SpellCaster.Phase.RELEASE, "nha phim thi ban")
	_check(_released_level == 0, "chua ban ngay (con do don luc)")
	caster.tick(0.2)
	_check(_released_level == 3, "ban o cap 3 sau fire_delay")
	caster.tick(1.0)
	_check(caster.phase == SpellCaster.Phase.RECOVER, "het release thi hoi")
	caster.tick(0.5)
	_check(caster.phase == SpellCaster.Phase.IDLE, "hoi xong ve IDLE")
	_check(not caster.begin(skill), "dang hoi chieu thi chua dung lai")
	caster.tick(0.7)
	_check(_phases.has(SpellCaster.Phase.CAST) and _phases.has(SpellCaster.Phase.RECOVER), "da phat du cac pha")

	# Bấm nhanh rồi nhả khi đang thi triển: vẫn bắn (cấp 1) sau khi thi triển xong.
	_released_level = 0
	_check(caster.begin(skill), "bat dau lan hai")
	caster.set_held(false)
	caster.tick(0.7)
	_check(caster.phase == SpellCaster.Phase.RELEASE and caster.level == 1, "nha som: ban cap 1")
	caster.tick(0.2)
	_check(_released_level == 1, "ban cap 1")
	caster.cancel()
	caster.tick(0.7)

	# Hủy giữa chừng.
	_interrupted = 0
	_check(caster.begin(skill), "bat dau lan ba")
	caster.tick(0.2)
	caster.cancel()
	_check(caster.phase == SpellCaster.Phase.IDLE and _interrupted == 1, "huy: ve IDLE va bao interrupted")
	_check(not caster.begin(skill), "vua huy thi cho mot chut")
	caster.tick(0.6)

	# Bị đánh khi đang nạp thì mất phép.
	_check(caster.begin(skill), "bat dau lan bon")
	caster.tick(0.7)
	caster.health.take_damage(10.0)
	_check(caster.phase == SpellCaster.Phase.IDLE, "bi danh khi nap: mat phep")
	caster.tick(0.6)

	# Bị chặn / hết thể lực / không có kỹ năng.
	caster.set_blocked(true)
	_check(not caster.begin(skill), "tui do mo thi khong dung")
	caster.set_blocked(false)
	caster.set_crouching(true)
	_check(not caster.begin(skill), "dang ngoi thi khong dung")
	_check(_denied == 1, "bi chan do tui do thi im lang, ngoi thi moi bao ly do")
	caster.set_crouching(false)
	_denied = 0
	_check(not caster.begin(null), "khong co ky nang")
	_check(_denied == 1, "khong cam gay: bao ly do qua signal denied")
	caster.stamina.drain(100.0)
	_check(not caster.begin(skill), "het the luc")
	caster.on_knocked_down()
	caster.on_recovered()
	caster.on_rolled()
	_check(not caster.begin(skill), "vua lan thi bi khoa ngan")


func _test_mana() -> void:
	var skill := SpellSkill.new()
	skill.mana_cost = 40.0
	skill.stamina_cost = 10.0
	var caster := _make_caster()
	caster.mana.current = caster.mana.max_mana
	caster.stamina.current = caster.stamina.max_stamina
	_denied = 0
	_check(caster.begin(skill), "du mana thi bat dau")
	_check(is_equal_approx(caster.mana.current, 60.0), "tru 40 mana")
	_check(is_equal_approx(caster.stamina.current, 90.0), "tru 10 the luc")
	caster.cancel()
	caster.tick(1.0)
	caster.mana.current = 10.0
	caster.stamina.current = 100.0
	_check(not caster.begin(skill), "thieu mana thi khong bat dau")
	_check(_denied == 1, "thieu mana bao ly do qua denied")
	_check(caster.mana.current == 10.0, "thieu mana khong bi tru")
	_check(caster.stamina.current == 100.0, "thieu mana khong mat the luc")
	_check(caster.phase == SpellCaster.Phase.IDLE, "thieu mana van IDLE")


func _test_loadout() -> void:
	var skill := SpellSkill.new()
	var baton := ItemData.new()
	baton.id = &"baton"
	baton.socket = &"hand_right"
	baton.damage = 10.0
	baton.enables_casting = true
	baton.equip_slots = [&"hand_right", &"hand_left"]
	baton.skill = skill
	var amulet := ItemData.new()
	amulet.id = &"amulet"
	amulet.socket = &"head"
	var boost := StatModifier.new()
	boost.stat = StatModifier.Stat.SPELL_DAMAGE
	boost.op = StatModifier.Op.MULTIPLY
	boost.value = 2.0
	amulet.modifiers = [boost]
	var inv := Inventory.new()
	inv.starting_items = [baton, amulet]
	root.add_child(inv)
	var loadout := Loadout.new()
	loadout.inventory = inv
	root.add_child(loadout)
	var hitbox := Hitbox.new()
	root.add_child(hitbox)
	await process_frame

	var caster := _make_caster()
	caster.loadout = loadout
	caster.beam_hitbox = hitbox
	_check(caster.equipped_skill() == null, "chua mac gay: khong co ky nang")
	_denied = 0
	_check(not caster.begin(caster.equipped_skill()), "chua mac gay: khong niem duoc")
	_check(_denied == 1, "chua mac gay: bao ly do")

	_check(inv.move(&"bag", 0, &"equip", &"hand_right"), "mac gay")
	_check(caster.equipped_skill() == skill, "mac gay: co ky nang cua gay")
	_fire_once(caster, skill)
	_check(is_equal_approx(hitbox.damage, 30.0), "sat thuong phep cap 1 khong co chi so: 30")

	_check(inv.move(&"bag", 1, &"equip", &"head"), "mac bua tang sat thuong phep x2")
	_fire_once(caster, skill)
	_check(is_equal_approx(hitbox.damage, 60.0), "SPELL_DAMAGE nhan vao sat thuong phep: 60")

	_check(inv.move(&"equip", &"hand_right", &"bag", 0), "thao gay")
	_check(caster.equipped_skill() == null, "thao gay: het ky nang")


func _fire_once(caster: SpellCaster, skill: SpellSkill) -> void:
	caster.stamina.current = caster.stamina.max_stamina
	caster.mana.current = caster.mana.max_mana
	caster.tick(2.0)
	caster.begin(skill)
	caster.set_held(false)
	caster.tick(0.7)
	caster.tick(0.2)
	caster.cancel()
	caster.tick(1.0)


func _test_data_files() -> void:
	var baton := load("res://data/items/baton.tres") as ItemData
	_check(baton != null, "doc duoc data/items/baton.tres")
	if baton == null:
		return
	var skill := baton.skill
	_check(skill != null, "gay co ky nang phep")
	if skill == null:
		return
	_check(skill.damage_levels.size() == skill.level_count(), "so cap sat thuong khop so cap")
	_check(skill.beam_length_levels.size() == skill.level_count(), "so cap tam khop")
	_check(skill.beam_width_levels.size() == skill.level_count(), "so cap do rong khop")
	_check(skill.knockback_levels.size() == skill.level_count(), "so cap day lui khop")
	_check(skill.release_time > skill.fire_delay, "release_time lon hon fire_delay")


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		printerr("LOI: ", message)
