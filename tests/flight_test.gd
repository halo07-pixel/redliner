extends "res://tests/test_base.gd"
## Test phép bay: đồng hồ, mana, nhiệt/giá lướt (FlightController) và nối dây thật trong player.tscn.
## Chạy: godot --headless --fixed-fps 60 -s tests/flight_test.gd

const Reason := FlightController.Reason
const WIND_SLOT := 2

var _flight: FlightController
var _mana: Mana
var _health: Health
var _ended: Array = []
var _dashes: int = 0
var _denied: Array = []
var _player: CharacterBody3D
var _caster: SpellCaster
var _sustain: CastChallenge
var _requests: int = 0
var _extensions: Array = []
var _now: int = 1_000_000


func _initialize() -> void:
	await process_frame
	await _test_clock()
	await _test_mana_drain()
	await _test_dash_heat()
	await _test_boost_drain()
	await _test_sustain_request()
	await _test_sustain_bonus()
	await _test_sustain_fail()
	await _test_sustain_interrupts()
	await _test_sustain_scene()
	await _test_takeoff()
	await _test_move_and_dash()
	await _test_toggle_and_rules()
	await _test_landing()
	await _test_death()
	await _test_camera()
	await _clear()
	print("Flight test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(1 if _failures > 0 else 0)


# ------------------------------------------------------------ FlightController
func _test_clock() -> void:
	for level in [1, 2, 3]:
		await _setup()
		_check(_flight.start(level) and is_equal_approx(_flight.time_left, [12.0, 16.0, 20.0][level - 1]), "thoi gian cap %d" % level)
	_check(not _flight.start(1), "dang bay thi khong bat dau lai")
	_flight.tick(19.9)
	_check(_flight.is_flying(), "chua het gio")
	_flight.tick(0.2)
	_check(not _flight.is_flying() and _ended == [Reason.TIMEOUT], "het gio: %s" % [_ended])
	_flight.stop(Reason.TOGGLED)
	_check(_ended.size() == 1, "ended chi phat mot lan")
	await _setup()
	_health.take_damage(999.0)
	_check(not _flight.start(1), "chet thi khong bay")
	await _setup()
	_flight.start(1)
	_health.take_damage(999.0)
	_check(_ended == [Reason.DEAD], "chet thi tat bay")


func _test_mana_drain() -> void:
	await _setup()
	_flight.start(3)
	for i in 60:
		_flight.tick(1.0 / 60.0)
		_mana.tick(1.0 / 60.0)
	_check(absf(_mana.current - 96.0) < 0.05, "hut 4 mana/s, khong hoi: %s" % _mana.current)
	_mana.current = 0.01
	_flight.tick(0.1)
	_check(_ended == [Reason.NO_MANA], "het mana thi roi")


func _test_dash_heat() -> void:
	await _setup()
	_check(not _flight.try_dash(), "khong bay thi khong luot")
	_flight.start(3)
	_mana.max_mana = 999.0
	_mana.current = 999.0
	var costs: Array = []
	for i in 6:
		var before := _mana.current
		_check(_flight.try_dash(), "luot lan %d" % i)
		costs.append(roundi(before - _mana.current))
		_check(not _flight.try_dash(), "cach nhau toi thieu 0,3 s")
		_flight._dash_wait = 0.0  # bỏ qua khoảng nghỉ để xét riêng giá
	_check(costs == [8, 12, 16, 20, 24, 24], "gia theo nhiet: %s" % [costs])
	_check(_flight.heat == 4.0 and _dashes == 6, "toi da 4 vach, phat dashed")
	_flight.tick(1.5)
	_check(is_equal_approx(_flight.heat, 3.0), "1,5 s nguoi 1 vach")
	await _setup()
	_flight.start(3)
	_flight.try_dash()
	_flight.tick(1.5)
	var before := _mana.current
	_flight.try_dash()
	_check(is_equal_approx(before - _mana.current, 8.0), "bam nhip 1,5 s luon ton 8")
	_flight.tick(0.4)
	_mana.current = 5.0
	_check(not _flight.try_dash() and _denied == ["Hết mana."] and _flight.is_flying(), "thieu mana thi khong luot")


func _test_boost_drain() -> void:
	await _setup()
	_flight.start(3)
	_flight.set_boost_held(true)
	var spent: Array = []
	for second in 4:
		var before := _mana.current
		for i in 60:
			_flight.tick(1.0 / 60.0)
		spent.append(before - _mana.current)
	_check(spent[0] > 11.0 and spent[0] < 13.0, "giay dau ~12,5: %s" % [spent])
	_check(spent[1] > 8.0 and spent[1] < spent[0], "giam dan")
	_check(absf(spent[2] - 8.0) < 0.05 and absf(spent[3] - 8.0) < 0.05, "sau 2 s giu 8/s")
	_flight.set_boost_held(false)
	var before := _mana.current
	_flight.tick(1.0)
	_check(is_equal_approx(before - _mana.current, 4.0), "tha Q thi ve 4/s")


# ------------------------------------------------------------ gia hạn
func _test_sustain_request() -> void:
	await _setup_sustain()
	_flight.start(1)  # 12 s, ngưỡng 35% = 4,2 s
	_flight.tick(7.6)
	_check(_requests == 0 and not _flight.is_sustaining(), "chua toi nguong")
	_flight.tick(0.4)
	_check(_requests == 1 and _flight.is_sustaining() and _sustain.is_running(), "toi nguong thi phai go")
	var before := _mana.current
	_flight.tick(1.0)
	_flight.tick(4.0)
	_check(_requests == 1, "dung mot lan moi chu ky")
	_check(_flight.is_flying() and _flight.time_left == 0.0, "dang go thi chua roi vi het gio")
	_check(is_equal_approx(before - _mana.current, 20.0), "van hut mana khi go")
	_mana.current = 0.01
	_flight.tick(0.1)
	_check(_ended == [Reason.NO_MANA] and not _sustain.is_running(), "het mana thi van roi, huy luot go")


func _test_sustain_bonus() -> void:
	# [thời gian mỗi phím (µs), giây được cộng]
	for case in [[100_000, 16.0], [600_000, 10.0], [1_000_000, 10.0]]:
		await _setup_sustain()
		_flight.start(1)
		_flight.tick(8.0)
		var before := _mana.current
		_type_sustain(case[0])
		_check(_extensions == [case[1]] and is_equal_approx(_flight.time_left, 4.0 + case[1]), "cong gio: %s %s" % [case, _flight.time_left])
		_check(_mana.current == before and not _flight.is_sustaining(), "gia han khong ton mana")
	await _setup_sustain()
	_mana.max_mana = 999.0
	_mana.current = 999.0
	_flight.start(3)
	_flight.tick(13.2)
	_type_sustain(100_000)
	_check(_flight.time_left == 20.0 and _flight.duration == 20.0, "toi da 20 s")
	_flight.tick(13.2)
	_check(_requests == 2, "chu ky moi thi phai go lai")
	_flight.tick(18.0)
	_type_sustain(100_000)
	_check(_flight.is_flying() and _flight.time_left == 16.0, "go xong luc het gio van duoc cong")


func _test_sustain_fail() -> void:
	await _setup_sustain()
	_mana.max_mana = 999.0
	_mana.current = 999.0
	_flight.start(3)
	_flight.tick(13.2)  # còn 6,8 s
	var before := _mana.current
	_fail_sustain()
	_check(not _flight.is_sustaining() and _flight.is_flying() and _mana.current == before, "hong: khong mat them mana, van bay")
	_flight.tick(0.9)
	_check(not _sustain.is_running(), "cho 1 s moi thu lai")
	_flight.tick(0.2)
	_check(_sustain.is_running() and _requests == 1, "thu lai sau 1 s")
	_flight.tick(9.0)
	_fail_sustain()
	_check(_ended == [Reason.TIMEOUT] and _extensions.is_empty(), "hong khi het gio thi roi")


func _test_sustain_interrupts() -> void:
	await _setup_sustain()
	_mana.max_mana = 999.0
	_mana.current = 999.0
	_flight.start(3)
	_flight.tick(13.2)
	_health.take_damage(5.0)
	_check(_flight.is_flying() and not _sustain.is_running(), "bi danh: ngat luot go, van bay")
	_flight.tick(1.1)
	_check(_sustain.is_running(), "bi ngat thi thu lai")
	_flight.set_blocked(true)
	_check(not _sustain.is_running(), "mo tui thi huy luot go")
	_flight.tick(1.1)
	_check(not _sustain.is_running() and _flight.is_flying(), "con mo tui thi chua cho go")
	_flight.set_blocked(false)
	_flight.tick(0.05)
	_check(_sustain.is_running(), "dong tui thi go lai")
	paused = true
	paused = false
	_check(not _sustain.is_running(), "menu tam dung huy luot go")
	_flight.tick(1.1)
	_flight.stop(Reason.TOGGLED)
	_check(not _sustain.is_running() and not _flight.is_sustaining(), "tat bay thi huy luot go")
	_flight.start(3)
	_flight.tick(12.8)
	_check(not _sustain.is_running(), "chuyen bay moi tinh lai tu dau")


func _test_sustain_scene() -> void:
	await _spawn()
	_flight.timed_mode = true
	var sustain: CastChallenge = _flight.sustain
	_check(sustain != null and sustain != _caster.challenge, "player.tscn co CastChallenge rieng")
	var hud: ChallengeHud = _player.get_node("SustainHud")
	_flight.start(3)
	_flight.tick(13.2)
	_check(sustain.is_running() and hud.is_showing(), "HUD hien chu gia han")
	_check(not _caster.try_cast_slot(0) and _denied.back() == "Đang gia hạn bay.", "bam phep khac bi tu choi")
	_check(_flight.try_dash() and sustain.is_running(), "luot khong huy gia han")
	for key in RuneSequence.keys_for("VBG"):
		sustain.feed(key, true, Time.get_ticks_usec())
		sustain.feed(key, false, Time.get_ticks_usec())
	_check(_flight.time_left == 20.0, "go VBG thi duoc cong gio")
	_flight.tick(13.2)
	_player.get_node("UI/InventoryUI").opened.emit(true)
	_check(not sustain.is_running(), "InventoryUI da noi toi Flight")


# ------------------------------------------------------------ nối trong player.tscn
func _test_takeoff() -> void:
	await _spawn()
	_check(_caster.skill_bar.id_at(WIND_SLOT) != &"wind_ascend", "Phong Thang da roi thanh phep")
	_check(_mana.max_mana == 999.0, "mana tam 999")
	var shots: Array = []
	_caster.released.connect(func(_l: int, _y: float) -> void: shots.append(1))
	var before := _mana.current
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	await _frames(2)
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	await _frames(40)
	_check(_flight.is_flying() and _flight.duration == 0.0, "cat canh bam doi Space (khong dem gio)")
	_check(before - _mana.current >= FlightController.TAKEOFF_MANA_COST, "ton phi cat canh 10 mana")
	_check(_player.is_flying() and shots.is_empty(), "trang thai FLY, khong ban tia")
	_check(_player.global_position.y > 1.5, "lo xo bat len cao: %s" % _player.global_position.y)
	await _frames(40)
	var height := _player.global_position.y
	await _frames(60)
	_check(absf(_player.global_position.y - height) < 0.05, "lo lung, khong trong luc")


func _test_move_and_dash() -> void:
	await _spawn()
	_flight.timed_mode = true
	_flight.start(3)
	await _frames(40)
	Input.action_press("move_forward")
	await _frames(60)
	_check(absf(_player.velocity.z + 9.0) < 0.1, "W bay ngang 9 m/s: %s" % _player.velocity)
	Input.action_release("move_forward")
	await _frames(60)
	Input.action_press("roll")
	await _frames(3)
	_check(_player.velocity.length() > 17.0 and _dashes == 1, "Q luot 18 m/s: %s" % _player.velocity.length())
	_check(not _health.invulnerable, "luot khong bat tu")
	await _frames(40)
	_check(absf(_player.velocity.length() - 14.0) < 0.2, "giu Q: tang toc 14: %s" % _player.velocity.length())
	Input.action_release("roll")
	await _frames(90)
	_check(_player.velocity.length() < 0.1, "tha het thi dung")
	_player.apply_hit(5.0, Vector3(4, 0, 0), null)
	_check(_player.velocity.x > 3.9, "bi danh van bi day lui")
	_player.set_inventory_open(true)
	Input.action_press("jump")
	var height := _player.global_position.y
	var left := _flight.time_left
	await _frames(30)
	_check(absf(_player.global_position.y - height) < 0.05 and _flight.time_left < left, "mo tui: lo lung, dong ho van chay")
	Input.action_release("jump")


func _test_toggle_and_rules() -> void:
	await _spawn()
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	await _frames(2)
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	await _frames(30)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var combat: PlayerCombat = _player.get_node("Combat")
	_check(not combat.try_attack(), "chuot trai khong danh khi bay")
	Input.action_press("crouch")
	await _frames(2)
	Input.action_release("crouch")
	await _frames(2)
	Input.action_press("crouch")
	await _frames(2)
	Input.action_release("crouch")
	_check(_ended == [Reason.TOGGLED], "bam doi Ctrl giua troi thi tat bay")
	_check(not _player.is_flying(), "da ve trang thai thuong")
	await _frames(120)
	_check(_player.is_on_floor(), "roi xuong san")
	await _spawn()
	_flight.start(3)
	await _frames(30)
	_player.ragdoll()
	_check(_ended == [Reason.INTERRUPTED] and _player._state == _player.State.RAGDOLL, "goi ragdoll khi bay tat bay va vao RAGDOLL")


func _test_landing() -> void:
	await _spawn()
	_flight.start(3)
	await _frames(60)
	Input.action_press("crouch")
	await _frames(90)
	_check(_ended == [Reason.LANDED] and _player.is_on_floor(), "giu Ctrl toi san thi dap: %s" % [_ended])
	Input.action_release("crouch")
	await _spawn()
	_flight.start(3)
	await _frames(40)
	_player.global_position.y = 0.3
	Input.action_press("move_forward")
	await _frames(20)
	_check(_flight.is_flying(), "cham san khong giu Ctrl thi van bay")
	Input.action_release("move_forward")


func _test_death() -> void:
	await _spawn()
	var respawner: Respawner = _player.get_node("Respawner")
	respawner.respawn_timeout = 60.0
	_flight.start(3)
	await _frames(10)
	_player.global_position.y = 8.0
	await _frames(2)
	_health.take_damage(999.0)
	_check(_ended == [Reason.DEAD] and _player._state == _player.State.RAGDOLL, "chet tren khong: tat bay roi nga")
	await _frames(240)
	_check(_player.global_position.y < 1.5, "vien nang theo than xuong dat: %s" % _player.global_position.y)


func _test_camera() -> void:
	await _spawn()
	var rig: CameraRig = _player.get_node("CameraRig")
	var pitches: Array = []
	rig.pitch_changed.connect(func(p: float) -> void: pitches.append(p))
	_flight.start(3)
	rig.look(Vector2(0.0, -2.0))
	_check(is_equal_approx(rig.pitch(), 0.9), "khi bay ngang len toi 0,9")
	_check(not pitches.is_empty(), "phat pitch_changed")
	_flight.stop(Reason.TOGGLED)
	rig.look(Vector2(0.0, -0.01))
	_check(rig.pitch() > 0.8, "roi bay khong giat camera")
	await _frames(90)
	_check(is_equal_approx(rig.pitch(), 0.3), "kep muot ve 0,3: %s" % rig.pitch())


# ------------------------------------------------------------ tiện ích
func _clear() -> void:
	_release_all()
	for child in root.get_children():
		child.queue_free()
	await process_frame
	await physics_frame
	_ended = []
	_denied = []
	_dashes = 0


func _watch() -> void:
	_flight.ended.connect(func(reason: int) -> void: _ended.append(reason))
	_flight.dashed.connect(func() -> void: _dashes += 1)
	_flight.denied.connect(func(reason: String) -> void: _denied.append(reason))


func _setup() -> void:
	await _clear()
	_mana = Mana.new()
	_health = Health.new()
	_flight = FlightController.new()
	_flight.timed_mode = true
	_flight.mana = _mana
	_flight.health = _health
	for node in [_mana, _health, _flight]:
		root.add_child(node)
	await process_frame
	for node in [_mana, _flight]:
		node.set_process(false)
		node.set_physics_process(false)
	_mana.current = 100.0
	_watch()


func _setup_sustain() -> void:
	await _setup()
	_sustain = CastChallenge.new()
	_sustain.clock = func() -> int: return _now
	root.add_child(_sustain)
	_sustain.set_process(false)
	var flight := FlightController.new()
	flight.timed_mode = true
	flight.mana = _mana
	flight.health = _health
	flight.sustain = _sustain
	flight.sustain_profile = load("res://data/challenges/flight_sustain.tres")
	_flight.free()
	_flight = flight
	root.add_child(_flight)
	await process_frame
	_flight.set_physics_process(false)
	_mana.current = 100.0
	_requests = 0
	_extensions = []
	_flight.sustain_requested.connect(func() -> void: _requests += 1)
	_flight.extended.connect(func(seconds: float) -> void: _extensions.append(seconds))
	_watch()


func _type_sustain(step: int) -> void:
	for key in RuneSequence.keys_for("VBG"):
		_now += step
		_sustain.feed(key, true, _now)
		_sustain.feed(key, false, _now)


func _fail_sustain() -> void:
	_now += 2_000_000
	_sustain.tick(_now)


func _spawn() -> void:
	await _clear()
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	root.add_child(floor_body)
	_player = load("res://scenes/player/player.tscn").instantiate()
	root.add_child(_player)
	var inv := _player.get_node("Inventory") as Inventory
	var baton_idx: int = inv.bag.find(load("res://data/items/baton.tres"))
	if baton_idx >= 0:
		inv.quick_transfer(&"bag", baton_idx)
	await _frames(20)
	_flight = _player.get_node("Flight")
	_mana = _player.get_node("Mana")
	_health = _player.get_node("Health")
	_caster = _player.get_node("Spell")
	_caster.denied.connect(func(reason: String) -> void: _denied.append(reason))
	_watch()


func _type_sequence() -> void:
	for key in RuneSequence.keys_for(RuneSequence.effective(_caster.active_skill.sequence, _caster.all_z)):
		_caster.challenge.feed(key, true, Time.get_ticks_usec())
		_caster.challenge.feed(key, false, Time.get_ticks_usec())


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _release_all() -> void:
	for action in ["move_forward", "jump", "crouch", "roll"]:
		Input.action_release(action)
