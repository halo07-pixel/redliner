extends SceneTree
## Test cảm giác chơi: rung trauma của CameraRig, bảng ImpactTier, boss chớp trắng + giật lùi.
## Chạy: godot --headless --fixed-fps 60 -s tests/game_feel_test.gd

var _world: Node
var _boss
var _player
var _frame: int = 0
var _failures: int = 0
var _start_pos: Vector3


func _initialize() -> void:
	_test_tiers()
	_world = load("res://scenes/world.tscn").instantiate()
	root.add_child(_world)
	_boss = _world.get_node("Boss")
	_player = _world.get_node("Player")


func _test_tiers() -> void:
	_check(ImpactTier.level_for(10.0) == ImpactTier.Level.LIGHT, "10 sat thuong -> nhe")
	_check(ImpactTier.level_for(15.0) == ImpactTier.Level.MEDIUM, "15 sat thuong -> vua")
	_check(ImpactTier.level_for(30.0) == ImpactTier.Level.HEAVY, "30 sat thuong -> nang")
	var light: Dictionary = ImpactTier.for_damage(1.0)
	var heavy: Dictionary = ImpactTier.for_damage(99.0)
	_check(heavy["shake"].x > light["shake"].x and heavy["hit_stop"].y > light["hit_stop"].y, "nang manh hon nhe")
	_check(heavy["flash"] <= 1.0 and heavy["knockback"] > light["knockback"], "flash <= 1, knockback tang theo muc")


func _make_rig() -> CameraRig:
	var rig := CameraRig.new()
	var arm := SpringArm3D.new()
	arm.name = "SpringArm3D"
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	arm.add_child(cam)
	rig.add_child(arm)
	root.add_child(rig)
	return rig


func _test_trauma() -> void:
	var rig := _make_rig()
	var cam: Camera3D = rig.get_node("SpringArm3D/Camera3D")
	_check(rig.get_trauma() == 0.0, "luc dau trauma = 0")
	rig.shake(0.05, 0.3)
	var one := rig.get_trauma()
	_check(is_equal_approx(one * one * CameraRig.SHAKE_MAX_OFFSET, 0.05), "mot cu rung don co do lech dinh dung bang strength")
	rig.shake(0.05, 0.3)
	_check(rig.get_trauma() > one, "rung lien tiep CONG DON trauma")
	for i in 5:
		rig.shake(0.12, 0.3)
	_check(rig.get_trauma() <= 1.0, "trauma bi chan o 1.0")
	var peak := 0.0
	for i in 60:  # 1 giay o 60 FPS
		rig._update_shake(1.0 / 60.0)
		peak = maxf(peak, absf(cam.h_offset))
		_check(absf(cam.h_offset) <= CameraRig.SHAKE_MAX_OFFSET * 2.0 + 0.0001, "do lech trong gioi han")
	_check(peak > 0.0, "camera that su rung")
	_check(rig.get_trauma() == 0.0 and cam.h_offset == 0.0 and cam.v_offset == 0.0, "het duration thi tat han va ve 0")
	rig.shake_scale = 0.0
	rig.shake(0.1, 0.3)
	rig._update_shake(1.0 / 60.0)
	_check(cam.h_offset == 0.0 and cam.v_offset == 0.0, "shake_scale = 0 thi khong rung")
	rig.queue_free()


func _test_flight_camera() -> void:
	var rig := _make_rig()
	var arm: SpringArm3D = rig.get_node("SpringArm3D")
	var cam: Camera3D = rig.get_node("SpringArm3D/Camera3D")
	var zoom := arm.spring_length
	rig._process(1.0 / 60.0)
	_check(is_equal_approx(arm.spring_length, zoom), "khong lui thi tay don giu nguyen")
	rig.back_offset = 1.2
	rig._process(1.0 / 60.0)
	_check(is_equal_approx(arm.spring_length, zoom + 1.2), "lui theo toc do cong them vao tay don")
	rig.back_offset = 0.0
	rig._process(1.0 / 60.0)
	_check(is_equal_approx(arm.spring_length, zoom), "het lui thi ve dung muc zoom cua con lan")
	rig.fov_speed = 24.0
	rig.fov_boost = 8.0
	rig.fov_zoom = 9.8
	rig._update_shake(1.0 / 60.0)
	_check(cam.fov <= FlightFeel.FOV_TOTAL_MAX, "luot + nuoc rut + zoom phep khong vuot tran FOV: %s" % cam.fov)
	rig.fov_boost = 0.0
	rig.fov_zoom = 0.0
	rig.fov_speed = 6.0
	rig._update_shake(1.0 / 60.0)
	_check(is_equal_approx(cam.fov, 81.0), "FOV theo toc do mo rong goc nhin: %s" % cam.fov)
	rig.fov_speed = 0.0
	rig.rumble = 0.5
	var shaken := false
	for i in 30:
		rig._update_shake(1.0 / 60.0)
		shaken = shaken or absf(cam.h_offset) > 0.0
	_check(shaken, "rumble > 0 thi camera rung lien tuc")
	_check(rig.get_trauma() == 0.0, "rumble khong tao trauma")
	rig.rumble = 0.0
	rig._update_shake(1.0 / 60.0)
	_check(cam.h_offset == 0.0 and cam.v_offset == 0.0, "het rumble thi het rung")
	rig.queue_free()


func _physics_process(_delta: float) -> bool:
	_frame += 1
	if _frame == 2:
		_test_trauma()  # sau khi cây node đã _ready
		_test_flight_camera()
	if _frame == 20:
		_boss._state = _boss.State.CHASE
		_player.global_position = Vector3(0, 0.1, -3)
		_boss.velocity = Vector3.ZERO
		_start_pos = _boss.global_position
		_boss.health.take_damage(10.0, _player)
	if _frame == 21:
		_check(_boss.flash_amount > 0.3, "boss chop trang sau khi bi danh (flash=%.2f)" % _boss.flash_amount)
		var away: Vector3 = _start_pos - _player.global_position
		away.y = 0.0
		_check(Vector2(_boss.velocity.x, _boss.velocity.z).length() > 0.0, "boss bi giat lui khi dang CHASE")
		_check(_boss._state == _boss.State.CHASE, "bi danh khong doi trang thai")
		# Đang đánh thì KHÔNG bị giật lùi, đòn không bị hủy.
		_boss.flash_amount = 0.0
		var slam: BossAttack = null
		for a: BossAttack in _boss.attacks:
			if a.id == &"slam":
				slam = a
		var flat: Vector3 = _player.global_position - _boss.global_position
		flat.y = 0.0
		_boss._start_attack(slam, _player, flat)
		_boss.velocity = Vector3.ZERO
		_boss.health.take_damage(10.0, _player)
	if _frame == 22:
		_check(_boss._state == _boss.State.ATTACK, "dang dong don thi bi danh van giu don")
		_check(Vector2(_boss.velocity.x, _boss.velocity.z).length() < 0.5, "dang danh thi khong bi giat lui")
	if _frame == 40:
		_check(_boss.flash_amount < 0.05, "chop trang da tat")
		_world.queue_free()
	if _frame == 42:
		print("failures=", _failures)
		quit(1 if _failures > 0 else 0)
	return false


func _check(ok: bool, msg: String) -> void:
	if ok:
		print("PASS: ", msg)
	else:
		_failures += 1
		print("FAIL: ", msg)
