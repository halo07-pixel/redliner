extends SceneTree
## Test phép bay: đồng hồ, mana, nhiệt/giá lướt (FlightController) và nối dây thật trong player.tscn.
## Chạy: godot --headless --fixed-fps 60 -s tests/flight_test.gd

const Reason := FlightController.Reason
const WIND_SLOT := 2

var _failures: int = 0
var _flight: FlightController
var _mana: Mana
var _health: Health
var _ended: Array = []
var _dashes: int = 0
var _denied: Array = []
var _player: CharacterBody3D
var _caster: SpellCaster


func _initialize() -> void:
	await process_frame
	await _test_clock()
	await _test_mana_drain()
	await _test_dash_heat()
	await _test_boost_drain()
	await _test_takeoff()
	await _test_move_and_dash()
	await _test_toggle_and_rules()
	await _test_landing()
	await _test_death()
	await _test_camera()
	_release_all()
	print("Flight test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(1 if _failures > 0 else 0)


# ------------------------------------------------------------ FlightController
func _test_clock() -> void:
	for level in [1, 2, 3]:
		await _setup()
		_check(_flight.start(level) and is_equal_approx(_flight.time_left, [6.0, 8.0, 10.0][level - 1]), "thoi gian cap %d" % level)
	_check(not _flight.start(1), "dang bay thi khong bat dau lai")
	_flight.tick(9.9)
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


# ------------------------------------------------------------ nối trong player.tscn
func _test_takeoff() -> void:
	await _spawn()
	_check(_caster.skill_bar.id_at(WIND_SLOT) == &"wind_ascend", "Phong Thang o o 3")
	_check(_mana.max_mana == 999.0, "mana tam 999")
	var shots: Array = []
	_caster.released.connect(func(_l: int, _y: float) -> void: shots.append(1))
	var before := _mana.current
	_check(_caster.try_cast_slot(WIND_SLOT), "go phep bay")
	_check(is_equal_approx(before - _mana.current, 35.0), "ton 35 mana")
	_type_sequence()
	await _frames(90)
	_check(_flight.is_flying() and _flight.duration == 10.0, "cat canh cap 3")
	_check(_player.is_flying() and shots.is_empty(), "trang thai FLY, khong ban tia")
	_check(_player.global_position.y > 0.5, "nhac len khoi san: %s" % _player.global_position.y)
	var height := _player.global_position.y
	await _frames(60)
	_check(absf(_player.global_position.y - height) < 0.05, "lo lung, khong trong luc")


func _test_move_and_dash() -> void:
	await _spawn()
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
	_caster.try_cast_slot(WIND_SLOT)
	_type_sequence()
	await _frames(60)
	_check(not _caster.try_cast_slot(0) and _denied.back() == "Chưa đánh được khi bay.", "chua danh duoc khi bay")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var combat: PlayerCombat = _player.get_node("Combat")
	_check(not combat.try_attack(), "chuot trai khong danh khi bay")
	_check(_caster.try_cast_slot(WIND_SLOT) and _ended == [Reason.TOGGLED], "bam lai phim thi tat")
	_check(not _player.is_flying() and _caster.cooldown_left(&"wind_ascend") > 5.9, "hoi chieu 6 s tu luc ket thuc")
	await _frames(120)
	_check(_player.is_on_floor(), "roi xuong san")
	await _spawn()
	_flight.start(3)
	await _frames(30)
	Input.action_press("ragdoll")
	await _frames(2)
	Input.action_release("ragdoll")
	_check(_ended == [Reason.INTERRUPTED] and _player._state == _player.State.NORMAL, "R chi tat bay")


func _test_landing() -> void:
	await _spawn()
	_flight.start(3)
	await _frames(60)
	Input.action_press("crouch")
	await _frames(60)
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


func _spawn() -> void:
	await _clear()
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	root.add_child(floor_body)
	_player = load("res://scenes/player/player.tscn").instantiate()
	root.add_child(_player)
	await _frames(20)
	_flight = _player.get_node("Flight")
	_mana = _player.get_node("Mana")
	_health = _player.get_node("Health")
	_caster = _player.get_node("Spell")
	_caster.denied.connect(func(reason: String) -> void: _denied.append(reason))
	_watch()


func _type_sequence() -> void:
	for key in RuneSequence.keys_for(_caster.active_skill.sequence):
		_caster.challenge.feed(key, true, Time.get_ticks_usec())
		_caster.challenge.feed(key, false, Time.get_ticks_usec())


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _release_all() -> void:
	for action in ["move_forward", "jump", "crouch", "roll", "ragdoll"]:
		Input.action_release(action)


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)
