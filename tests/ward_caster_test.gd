extends SceneTree
## Test ô phòng thủ F: WardCaster, Hurtbox gọi Barrier, Player bỏ đẩy lùi, HUD ô F, nối dây player.tscn.
## Chạy: godot --headless -s tests/ward_caster_test.gd

const START := 1_000_000
const FRONT := Vector3(0.0, 0.0, -5.0)
const SIDE := Vector3(5.0, 0.0, 0.0)

var _failures: int = 0
var _now: int = START
var _log: Array = []
var _holder: Node
var _mana: Mana
var _health: Health
var _barrier: Barrier
var _challenge: CastChallenge
var _ward: WardCaster


func _initialize() -> void:
	await process_frame
	await _test_use_and_reinforce()
	await _test_cooldown()
	await _test_denied()
	await _test_blocked_states()
	await _test_cancel_spell()
	await _test_abort_reinforce()
	await _test_hurtbox()
	await _test_hud()
	await _test_player_scene()
	for child in root.get_children():
		child.queue_free()
	await process_frame
	await process_frame
	print("WardCaster test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(1 if _failures > 0 else 0)


func _test_use_and_reinforce() -> void:
	await _setup()
	_check(_ward.try_use(), "F dung ket gioi")
	_check(_barrier.is_up() and _barrier.model.level == 1, "dung ngay cap 1")
	_check(is_equal_approx(_mana.current, 100.0 - WardCaster.MANA_COST), "tru mana 25")
	_check(_challenge.is_running() and _ward.is_reinforcing(), "mo luot go gia co")
	_check(not _ward.try_use() and is_equal_approx(_mana.current, 75.0), "F lan hai khi dang dung: bo qua, khong tru mana")
	_type([KEY_C, KEY_X, KEY_Z])
	_check(_barrier.model.level == 3 and not _ward.is_reinforcing(), "go nhanh: len cap 3")
	_check(_has(["upgraded", 3]), "phat upgraded cap 3")

	await _setup()
	_ward.try_use()
	_challenge.tick(START + 5_000_000)
	_check(_barrier.is_up() and _barrier.model.level == 1 and not _ward.is_reinforcing(), "go hong: giu cap 1")
	_check(is_equal_approx(_mana.current, 75.0), "go hong khong hoan mana")


func _test_cooldown() -> void:
	await _setup()
	_ward.try_use()
	_challenge.abort()
	_check(is_equal_approx(_ward.cooldown_left(), 0.0), "chua hoi chieu khi ket gioi con")
	_barrier.tick(WardModel.duration_for(1) + 0.1)
	_check(is_equal_approx(_ward.cooldown_left(), WardCaster.COOLDOWN), "het gio: hoi chieu 8 s")
	_mana.current = 100.0
	_check(not _ward.try_use(), "dang hoi chieu thi khong dung")
	_ward.tick(WardCaster.COOLDOWN - 1.0)
	_check(not _ward.try_use(), "con 1 s van chua dung duoc")
	_ward.tick(1.1)
	_check(_ward.try_use(), "het hoi chieu dung lai duoc")

	await _setup()
	_ward.try_use()
	_challenge.abort()
	_barrier.intercept(9999.0)
	_check(is_equal_approx(_ward.cooldown_left(), WardCaster.COOLDOWN), "vo ket gioi: hoi chieu 8 s")


func _test_denied() -> void:
	await _setup()
	_mana.current = 10.0
	_check(not _ward.try_use() and _count("denied") == 1 and not _barrier.is_up(), "thieu mana: tu choi, bao ly do")
	_check(is_equal_approx(_mana.current, 10.0), "thieu mana: khong tru gi")
	await _setup()
	_health.take_damage(9999.0)
	_check(not _ward.try_use() and not _barrier.is_up(), "da chet thi khong dung")


func _test_blocked_states() -> void:
	await _setup()
	_ward.on_knocked_down()
	_check(not _ward.try_use(), "nga thi khong dung")
	_ward.on_recovered()
	_check(_ward.try_use(), "dung day thi dung duoc")

	await _setup()
	_ward.on_ragdoll(Vector3.ZERO)
	_check(not _ward.try_use(), "ragdoll thi khong dung")
	_ward.on_recovered()
	_check(_ward.try_use(), "het ragdoll dung duoc")

	await _setup()
	_ward.on_rolled()
	_check(not _ward.try_use(), "dang lan thi khong dung")
	_ward.tick(WardCaster.ROLL_LOCK + 0.05)
	_check(_ward.try_use(), "lan xong dung duoc")

	await _setup()
	_ward.set_blocked(true)
	_check(not _ward.try_use(), "mo tui thi khong dung")
	_ward.set_blocked(false)
	_check(_ward.try_use(), "dong tui dung duoc")


func _test_cancel_spell() -> void:
	await _setup()
	var spell_challenge := CastChallenge.new()
	spell_challenge.clock = func() -> int: return _now
	var caster := SpellCaster.new()
	caster.rune_enabled = true
	caster.challenge = spell_challenge
	caster.mana = _mana
	caster.health = Health.new()
	_holder.add_child(spell_challenge)
	_holder.add_child(caster.health)
	_holder.add_child(caster)
	await process_frame
	var skill := SpellSkill.new()
	skill.id = &"s"
	skill.sequence = "ZX"
	skill.challenge = ChallengeProfile.new()
	skill.stamina_cost = 0.0
	skill.mana_cost = 20.0
	_ward.spell_caster = caster
	_check(caster.begin(skill) and caster.phase == SpellCaster.Phase.CHALLENGE, "phep dang niem")
	_check(_ward.try_use(), "F khi dang niem")
	_check(caster.phase == SpellCaster.Phase.IDLE and not spell_challenge.is_running(), "F huy phep dang niem")
	_check(_barrier.is_up() and is_equal_approx(_mana.current, 100.0 - 20.0 - WardCaster.MANA_COST), "ket gioi dung, phep khong hoan mana")


func _test_abort_reinforce() -> void:
	var cases: Array[Callable] = [
		func() -> void: _ward.on_rolled(),
		func() -> void: _ward.on_knocked_down(),
		func() -> void: _ward.on_ragdoll(Vector3.ZERO),
		func() -> void: _ward.set_blocked(true),
		func() -> void:
			paused = true
			paused = false,
	]
	for i in cases.size():
		await _setup()
		_ward.try_use()
		cases[i].call()
		_check(not _challenge.is_running() and not _ward.is_reinforcing(), "huy luot go gia co, truong hop %d" % i)
		_check(_barrier.is_up() and _barrier.model.level == 1, "ket gioi van con cap 1, truong hop %d" % i)


func _test_hurtbox() -> void:
	await _setup()
	var hurtbox := Hurtbox.new()
	hurtbox.health = _health
	hurtbox.barrier = _barrier
	_holder.add_child(hurtbox)
	var front := Node3D.new()
	var side := Node3D.new()
	_holder.add_child(front)
	_holder.add_child(side)
	front.position = FRONT
	side.position = SIDE
	var received: Array = []
	hurtbox.hit_received.connect(func(d: float, _i: Vector3, _s: Node) -> void: received.append(d))
	_barrier.raise(1)
	hurtbox.hit(30.0, Vector3(0.0, 0.0, 5.0), front)
	_check(_health.current == 100.0 and _barrier.knockback_blocked() and received == [0.0], "ket gioi hut tron 30, hit_received bao 0")
	hurtbox.hit(30.0, Vector3(0.0, 0.0, 5.0), front)
	_check(is_equal_approx(_health.current, 80.0), "vo: phan du 20 di xuyen: %s" % _health.current)
	_barrier.raise(1)
	hurtbox.hit(30.0, Vector3(-5.0, 0.0, 0.0), side)
	_check(is_equal_approx(_health.current, 50.0) and not _barrier.knockback_blocked(), "don tu suon di xuyen nguyen ven")
	_health.invulnerable = true
	var before := _barrier.model.hp
	hurtbox.hit(30.0, Vector3(0.0, 0.0, 5.0), front)
	_check(is_equal_approx(_barrier.model.hp, before), "khung bat tu uu tien: khong ton ket gioi")
	_health.invulnerable = false
	hurtbox.barrier = null
	hurtbox.hit(10.0, Vector3.ZERO, front)
	_check(is_equal_approx(_health.current, 40.0), "khong gan barrier: nhu cu (boss)")


func _test_hud() -> void:
	await _setup()
	var hud := WardSlotHud.new()
	hud.ward = _ward
	hud.mana = _mana
	_holder.add_child(hud)
	await process_frame
	var state := hud.slot_state()
	_check(state["usable"] and not state["up"] and is_equal_approx(state["cooldown"], 0.0), "HUD: san sang")
	_ward.try_use()
	_challenge.abort()
	state = hud.slot_state()
	_check(state["up"] and is_equal_approx(state["remaining"], 1.0), "HUD: dang dung, day thoi gian")
	_barrier.tick(WardModel.duration_for(1) * 0.5)
	_check(is_equal_approx(hud.slot_state()["remaining"], 0.5), "HUD: con mot nua thoi gian")
	_barrier.tick(WardModel.duration_for(1))
	state = hud.slot_state()
	_check(not state["up"] and is_equal_approx(state["cooldown"], 1.0), "HUD: het gio thi hoi chieu day")
	_mana.current = 5.0
	_check(not hud.slot_state()["usable"], "HUD: thieu mana thi mo")


## Nối dây thật trong player.tscn.
func _test_player_scene() -> void:
	var player: Node = load("res://scenes/player/player.tscn").instantiate()
	root.add_child(player)
	await process_frame
	await process_frame
	var events := InputMap.action_get_events("defense") if InputMap.has_action("defense") else []
	_check(events.size() == 1 and events[0] is InputEventKey and (events[0] as InputEventKey).physical_keycode == KEY_F, "action defense = phim F")
	var barrier := player.get_node_or_null("Barrier") as Barrier
	var ward := player.get_node_or_null("Ward") as WardCaster
	_check(barrier != null and ward != null and player.get_node_or_null("WardRig") is WardRig, "player.tscn co Barrier, Ward, WardRig")
	_check(player.get_node_or_null("BarrageRig") == null and player.get_node_or_null("Body/BarrageRig") != null, "BarrageRig nam duoi Body")
	_check(player.get_node_or_null("UI/WardSlotHud") is WardSlotHud, "co HUD o F")
	if barrier == null or ward == null:
		player.queue_free()
		return
	_check(ward.barrier == barrier and ward.mana != null and ward.challenge != null and ward.spell_caster != null, "Ward noi du day")
	var hurtbox := player.get_node("Hurtbox") as Hurtbox
	_check(hurtbox.barrier == barrier, "Hurtbox noi voi Barrier")
	var body := player.get_node("Body") as Node3D
	body.rotation.y = PI * 0.5
	await physics_frame
	await physics_frame
	var facing := barrier.facing_direction()
	_check(facing.distance_to(Vector3(-1.0, 0.0, 0.0)) < 0.01, "Player dat huong chan theo huong nhin: %s" % [facing])
	body.rotation.y = 0.0
	await physics_frame
	await physics_frame
	(player as CharacterBody3D).velocity = Vector3.ZERO
	barrier.raise(1)
	var source := Node3D.new()
	player.add_child(source)
	source.global_position = player.global_position + FRONT
	hurtbox.hit(10.0, Vector3(0.0, 0.0, 6.0), source)
	_check((player as CharacterBody3D).velocity.length() < 0.001, "don bi chan: khong day lui: %s" % [(player as CharacterBody3D).velocity])
	source.global_position = player.global_position + Vector3(0.0, 0.0, 5.0)
	hurtbox.hit(10.0, Vector3(0.0, 0.0, -6.0), source)
	_check(absf((player as CharacterBody3D).velocity.z + 6.0) < 0.5, "don tu sau luong: van day lui")
	player.queue_free()
	await process_frame


# ------------------------------------------------------------ tiện ích
func _setup() -> void:
	for child in root.get_children():
		child.queue_free()
	await process_frame
	_now = START
	_log = []
	_holder = Node.new()
	root.add_child(_holder)
	_mana = Mana.new()
	_health = Health.new()
	_barrier = Barrier.new()
	_challenge = CastChallenge.new()
	_challenge.clock = func() -> int: return _now
	_ward = WardCaster.new()
	_ward.barrier = _barrier
	_ward.mana = _mana
	_ward.health = _health
	_ward.challenge = _challenge
	_ward.profile = ChallengeProfile.new()
	for node in [_mana, _health, _barrier, _challenge, _ward]:
		_holder.add_child(node)
	await process_frame
	_mana.set_physics_process(false)
	_mana.set_process(false)
	_mana.current = 100.0
	_ward.set_physics_process(false)
	_barrier.set_physics_process(false)
	_barrier.upgraded.connect(func(l: int) -> void: _log.append(["upgraded", l]))
	_ward.denied.connect(func(_r: String) -> void: _log.append(["denied"]))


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


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)
