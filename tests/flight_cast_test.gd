extends "res://tests/test_base.gd"
## Test bắn phép khi bay: hướng hitbox theo pitch, tâm ngắm, hết giờ giữa lượt, hoãn gia hạn.
## Chạy: godot --headless --fixed-fps 60 -s tests/flight_cast_test.gd

## Ô 0 là Pháp Trận Xung Kích (tia). Ô 1 là Vạn Pháp Trận (BARRAGE, không bắn tia) nên không dùng ở đây.
const BEAM_SLOT := 0

var _player: CharacterBody3D
var _caster: SpellCaster
var _flight: FlightController
var _aim: FlightAim
var _rig: CameraRig
var _hitbox: Hitbox
var _shots: Array = []


func _initialize() -> void:
	await process_frame
	_test_angles()
	await _test_ground_unchanged()
	await _test_aim_down()
	await _test_hit_target()
	await _test_movement_while_casting()
	await _test_timeout_mid_cast()
	await _test_interrupts()
	await _test_sustain_waits()
	await _test_crosshair()
	for child in root.get_children():
		child.queue_free()
	await process_frame
	await process_frame
	print("Flight cast test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(1 if _failures > 0 else 0)


func _test_angles() -> void:
	var level := FlightAim.angles_to(Vector3.ZERO, Vector3(0, 0, -10))
	_check(is_zero_approx(level.x) and is_zero_approx(level.y), "thang truoc mat")
	var down := FlightAim.angles_to(Vector3(0, 10, 0), Vector3(-10, 0, 0))
	_check(is_equal_approx(down.x, PI * 0.5) and is_equal_approx(down.y, -PI * 0.25), "trai, chuc xuong 45: %s" % down)
	var steep := FlightAim.angles_to(Vector3(0, 100, 0), Vector3(0, 0, -1))
	_check(is_equal_approx(steep.y, -deg_to_rad(70.0)), "kep -70")
	_check(is_equal_approx(FlightAim.angles_to(Vector3.ZERO, Vector3(0, 100, -1)).y, deg_to_rad(70.0)), "kep +70")


func _test_ground_unchanged() -> void:
	await _spawn()
	_rig.look(Vector2(0.0, 0.8))  # cúi xuống
	await _frames(5)
	await _cast()
	_check(_shots.size() == 1 and _caster.aim_pitch == 0.0 and not _caster.aim_airborne, "duoi dat ban ngang")
	_check(is_zero_approx(_hitbox.rotation.x) and is_equal_approx(_hitbox.position.y, _caster.beam_height), "hitbox nhu cu")


func _test_aim_down() -> void:
	await _spawn()
	await _fly(10.0)
	_rig.look(Vector2(0.0, 0.5))
	await _frames(10)
	var spell_rig: SpellRig = _player.get_node("SpellRig")
	await _cast()
	_check(_shots.size() == 1, "ban duoc khi bay")
	_check(_caster.aim_airborne and _caster.aim_pitch < -0.5, "ngam chuc xuong: %s" % _caster.aim_pitch)
	_check(is_equal_approx(_hitbox.rotation.x, _caster.aim_pitch), "hitbox nghieng theo pitch")
	_check(_hitbox.position.y < _caster.beam_height - 3.0, "hitbox nam thap duoi nguc: %s" % _hitbox.position.y)
	_check(is_equal_approx(spell_rig.rotation.x, _caster.aim_pitch), "tia nghieng theo: %s" % spell_rig.rotation.x)
	_check(spell_rig._ring_ground.time > spell_rig._ring_ground.duration, "khong ve song dat khi tren khong")


## Boss giả (Hurtbox layer 4) ở dưới đất phía trước: bắn từ trên cao phải trúng, kể cả khi khóa mục tiêu.
func _test_hit_target() -> void:
	for locked in [false, true]:
		await _spawn()
		var target := _target(Vector3(0.0, 0.0, -9.0))
		await _fly(8.0)
		if locked:
			_player.get_node("LockOn").toggle()
		else:
			var camera := root.get_camera_3d()
			for i in 6:  # xoay dần tới khi tâm màn hình nằm trên bia
				var to := target.global_position + Vector3.UP * 1.5 - camera.global_position
				var forward := -camera.global_basis.z
				var delta := atan2(to.y, Vector2(to.x, to.z).length()) - asin(forward.y)
				_rig.look(Vector2(0.0, -delta))
				await _frames(8)
		await _frames(40)
		if locked:
			var crosshair: FlightCrosshair = _player.get_node("UI/FlightCrosshair")
			var on_target := root.get_camera_3d().unproject_position(CameraRig.lock_point_of(target))
			_check(crosshair.mark.distance_to(on_target) < 2.0, "khoa muc tieu: tam ngam bam diem khoa")
		await _cast()
		await _frames(10)
		var health: Health = target.get_node("Health")
		_check(health.current < health.max_health, "trung bia tu tren cao, khoa=%s pitch=%s" % [locked, _caster.aim_pitch])


func _test_movement_while_casting() -> void:
	await _spawn()
	await _fly(8.0)
	Input.action_press("move_forward")
	await _frames(40)
	_check(_caster.try_cast_slot(BEAM_SLOT), "go chuoi tren khong")
	await _frames(40)
	var expected_speed := maxf(_caster.active_skill.charge_move_speed, SpellCaster.AIR_CAST_MIN_SPEED)
	_check(absf(_player.velocity.length() - expected_speed) < 0.05, "toc do khi bay giu muot: %s" % _player.velocity.length())
	var height := _player.global_position.y
	_type()
	while _caster.phase != SpellCaster.Phase.RELEASE:
		await physics_frame
	await _frames(20)
	_check(_player.velocity.length() < 0.01 and absf(_player.global_position.y - height) < 0.1, "dung yen toi het RELEASE")
	Input.action_release("move_forward")


func _test_timeout_mid_cast() -> void:
	await _spawn()
	await _fly(10.0)
	_rig.look(Vector2(0.0, 0.5))
	await _frames(10)
	_caster.try_cast_slot(BEAM_SLOT)
	_flight.stop(FlightController.Reason.TIMEOUT)
	await _frames(10)
	_check(_caster.phase == SpellCaster.Phase.CHALLENGE and _player.velocity.y < -1.0, "het gio: roi, van dang go")
	_type()
	await _frames(40)
	_check(_shots.size() == 1 and _caster.aim_airborne and _caster.aim_pitch < -0.3, "ban duoc khi dang roi")


func _test_interrupts() -> void:
	await _spawn()
	await _fly(8.0)
	_caster.try_cast_slot(BEAM_SLOT)
	_check(_flight.try_dash() and _caster.phase == SpellCaster.Phase.IDLE, "Q huy luot go")
	await _frames(60)
	_caster.try_cast_slot(BEAM_SLOT)
	_player.get_node("Health").take_damage(5.0)
	_check(_caster.phase == SpellCaster.Phase.IDLE and _flight.is_flying(), "bi danh: ngat, van bay")


func _test_sustain_waits() -> void:
	await _spawn()
	_flight.timed_mode = true
	await _fly(8.0)
	_flight.time_left = 3.6  # ngưỡng của cấp 3 là 3,5 s
	_caster.try_cast_slot(BEAM_SLOT)
	await _frames(30)
	_check(not _flight.is_sustaining(), "dang thi trien thi hoan gia han")
	_type()
	while _caster.phase != SpellCaster.Phase.IDLE:
		await physics_frame
	await _frames(2)
	_check(_flight.is_sustaining(), "thi trien xong thi hien chuoi gia han")


func _test_crosshair() -> void:
	await _spawn()
	var crosshair: FlightCrosshair = _player.get_node("UI/FlightCrosshair")
	_check(not crosshair.visible, "duoi dat khong co tam ngam")
	_flight.start(3)
	_rig.look(Vector2(0.0, 0.5))
	await _fly(8.0)
	await _frames(10)
	_check(crosshair.visible and crosshair.in_range, "trong tam")
	_check(crosshair.mark.distance_to(root.get_visible_rect().size * 0.5) < 2.0, "khong khoa: tam o giua man hinh")
	_player.global_position.y = 39.0
	await _frames(10)
	_check(not crosshair.in_range, "bay cao hon tam thi xam")
	_flight.stop(FlightController.Reason.TOGGLED)
	_check(not crosshair.visible, "het bay thi an")


# ------------------------------------------------------------ tiện ích
func _spawn() -> void:
	Input.action_release("move_forward")
	for child in root.get_children():
		child.queue_free()
	await process_frame
	await physics_frame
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
	await _frames(30)
	_caster = _player.get_node("Spell")
	_caster.set_rune_enabled(true)
	_flight = _player.get_node("Flight")
	_aim = _player.get_node("FlightAim")
	_rig = _player.get_node("CameraRig")
	_hitbox = _player.get_node("Body/SpellHitbox")
	_shots = []
	_caster.released.connect(func(level: int, yaw: float) -> void: _shots.append([level, yaw]))


## Cất cánh (nếu chưa bay), đưa lên độ cao `height` và đứng yên.
func _fly(height: float) -> void:
	if not _flight.is_flying():
		_flight.start(3)
	await _frames(40)
	_player.global_position.y = height
	_player.velocity = Vector3.ZERO
	await _frames(20)


func _cast() -> void:
	_check(_caster.try_cast_slot(BEAM_SLOT), "bat dau phep")
	_type()
	var guard := 0
	while _shots.is_empty() and guard < 120:
		await physics_frame
		guard += 1
	await physics_frame


func _type() -> void:
	for key in RuneSequence.keys_for(RuneSequence.effective(_caster.active_skill.sequence, _caster.all_z)):
		_caster.challenge.feed(key, true, Time.get_ticks_usec())
		_caster.challenge.feed(key, false, Time.get_ticks_usec())


func _target(at: Vector3) -> Node3D:
	var target := Node3D.new()
	target.add_to_group(&"lock_target")
	var health := Health.new()
	health.name = "Health"
	health.max_health = 500.0
	target.add_child(health)
	var hurtbox := Hurtbox.new()
	hurtbox.collision_layer = 4
	hurtbox.collision_mask = 0
	hurtbox.monitoring = false
	hurtbox.health = health
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.7
	capsule.height = 3.0
	shape.shape = capsule
	shape.position.y = 1.5
	hurtbox.add_child(shape)
	target.add_child(hurtbox)
	root.add_child(target)
	target.global_position = at
	return target


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
