extends "res://tests/test_base.gd"
## Test Đại kiếm Đợt A:
## 1) Nhảy chém (Space rồi Q khi khóa mục tiêu trên cao <= 10 m ngang, <= 7 m cao, 30 thể lực, 1 lần/lần rời đất)
## 2) Hạ Thiên Khôi sau 2 nhát nhảy chém (rơi 3 s)
## 3) Đỡ kiếm F (0,2 s đầu parry + riposte, giữ tiếp đỡ thường phía trước lọt 30%, tốn thể lực, không kết giới; gậy giữ F cũ)
## 4) Khoá E và ẩn 5 ô phép + ô F phép khi cầm đại kiếm, đổi lại gậy thì hiện lại.

var _player: CharacterBody3D
var _tree: AnimationTree


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _state() -> StringName:
	return (_tree.get("parameters/States/playback") as AnimationNodeStateMachinePlayback).get_current_node()


func _run() -> void:
	await _test_sky_grounding_unit()
	await _test_world_dot_a()
	print("greatsword_air_guard_test: %s (%d loi)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)


func _test_sky_grounding_unit() -> void:
	var sg := SkyGrounding.new()
	_check(sg.register_hit(false) == 0.0, "SkyGrounding: đánh dưới đất không tính")
	_check(sg.register_hit(true) == 0.0, "SkyGrounding: nhát 1 trên không chưa hạ")
	_check(is_equal_approx(sg.register_hit(true), SkyGrounding.GROUND_DURATION), "SkyGrounding: nhát 2 trên không trả 3.0 s")
	_check(sg.hits == 0, "SkyGrounding: reset sau khi hạ")


func _test_world_dot_a() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _frames(10)

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	_player = director.player as CharacterBody3D
	var boss := director.boss as Boss
	_tree = _player.get_node("Animator").find_children("*", "AnimationTree", true, false)[0]
	var inventory: Inventory = _player.get_node("Inventory")
	var stamina: Stamina = _player.get_node("Stamina")
	var health: Health = _player.get_node("Health")
	var mana: Mana = _player.get_node("Mana")
	var combat: PlayerCombat = _player.get_node("Combat")
	var kinetic: KineticGrasp = _player.get_node("KineticGrasp")
	var barrier: Barrier = _player.get_node("Barrier")
	var ward: WardCaster = _player.get_node("Ward")
	var sword_guard: SwordGuard = _player.get_node("SwordGuard")
	var skill_hud: Control = _player.get_node("UI/SkillBarHud")
	var ward_hud: Control = _player.get_node("UI/WardSlotHud")
	var lock_on: LockOn = _player.get_node("LockOn")
	var sword: ItemData = load("res://data/items/greatsword.tres")
	var baton: ItemData = load("res://data/items/baton.tres")
	inventory.quick_transfer(&"bag", inventory.bag.find(baton))
	await _frames(5)

	# Đảm bảo mặc định cầm gậy thì HUD phép hiện.
	_check(skill_hud.visible and ward_hud.visible, "Cầm gậy: 5 ô phép và ô F hiện")

	# Mặc đại kiếm từ ba lô.
	_check(inventory.quick_transfer(&"bag", inventory.bag.find(sword)), "Mặc đại kiếm thành công")
	await _frames(15)
	_check(not skill_hud.visible and not ward_hud.visible, "Cầm đại kiếm: ẩn 5 ô phép và ô F")
	_check(not ward.try_use(true) and not barrier.is_up(), "Cầm đại kiếm: WardCaster không dựng kết giới")

	# Khóa E (KineticGrasp): đặt một PhysicsDebris gần player nhưng try_grasp_or_launch vẫn phải trả false.
	var deb := PhysicsDebris.new()
	deb.configure_shape(Vector3(0.5, 0.5, 0.5), StandardMaterial3D.new(), 5.0, false)
	world.add_child(deb)
	deb.global_position = _player.global_position + Vector3(0.0, 0.5, -2.0)
	_check(not kinetic.try_grasp_or_launch() and not kinetic.has_held_debris(), "Cầm đại kiếm: khóa phím E (KineticGrasp)")
	deb.queue_free()

	# Chuyển Boss sang Thiên Khôi đang bay ở độ cao 4.4 m.
	var sky_profile: BossProfile = load("res://data/boss/profiles/sky_sovereign.tres")
	boss.apply_profile(sky_profile)
	boss.global_position = _player.global_position + Vector3(0.0, Boss.AERIAL_CRUISE_HEIGHT, -7.0)
	boss._aerial_mode = true
	boss._state = Boss.State.AERIAL

	# 1. Không khóa mục tiêu: nhảy rồi bấm Q không phóng.
	lock_on.target = null
	_player.set_lock_target(null)
	var stam0 := stamina.current
	Input.action_press("jump")
	await _frames(4)
	Input.action_release("jump")
	Input.action_press("roll")
	await _frames(2)
	Input.action_release("roll")
	_check(not _player.is_jump_slashing(), "Không khóa mục tiêu: Space + Q không nhảy chém")
	_check(is_equal_approx(stamina.current, stam0), "Không phóng thì không mất 30 thể lực")
	await _frames(45)

	# 2. Khóa mục tiêu ngoài tầm (> 14 m ngang): không phóng.
	boss.global_position = _player.global_position + Vector3(0.0, Boss.AERIAL_CRUISE_HEIGHT, -15.5)
	lock_on.target = boss
	_player.set_lock_target(boss)
	Input.action_press("jump")
	await _frames(4)
	Input.action_release("jump")
	Input.action_press("roll")
	await _frames(2)
	Input.action_release("roll")
	_check(not _player.is_jump_slashing(), "Ngoài tầm ngang > 14 m: không nhảy chém")
	await _frames(45)

	# 3. Khóa Thiên Khôi trong tầm (7 m ngang, 4.4 m cao): Space rồi Q phóng tới & chém nhát 1.
	boss.global_position = _player.global_position + Vector3(0.0, Boss.AERIAL_CRUISE_HEIGHT, -7.0)
	var boss_hp0 := boss.health.current
	stam0 = stamina.current
	Input.action_press("jump")
	await _frames(4)
	Input.action_release("jump")
	Input.action_press("roll")
	await _frames(2)
	Input.action_release("roll")
	_check(_player.is_jump_slashing(), "Có khóa mục tiêu trên cao: Space + Q kích hoạt nhảy chém")
	_check(not _player.is_flying(), "Đại kiếm vẫn không bay")
	_check(absf((stam0 - stamina.current) - _player.JUMP_SLASH_STAMINA) < 1.0,
		"Nhảy chém tốn 30 thể lực (mất %.1f)" % (stam0 - stamina.current))
	# Bấm Q lần 2 khi vẫn trên không: chỉ dùng 1 lần mỗi lần rời đất.
	await _frames(30)
	_check(not _player.is_jump_slashing(), "Sau 0,45 s kết thúc pha bay phóng")
	Input.action_press("roll")
	await _frames(2)
	Input.action_release("roll")
	_check(not _player.is_jump_slashing(), "Mỗi lần rời đất chỉ nhảy chém 1 lần")
	await _frames(40)
	_check(boss.health.current < boss_hp0, "Nhát nhảy chém 1 trúng Thiên Khôi (HP %.1f -> %.1f)" % [boss_hp0, boss.health.current])
	_check(boss._state == Boss.State.AERIAL, "Trúng 1 nhát nhảy chém Thiên Khôi vẫn bay")

	# 4. Nhát nhảy chém thứ 2 -> Hạ Thiên Khôi 3 s.
	_player.global_position = Vector3(0.0, 0.0, 0.0)
	boss.global_position = Vector3(0.0, Boss.AERIAL_CRUISE_HEIGHT, -7.0)
	await _frames(6)
	Input.action_press("jump")
	await _frames(4)
	Input.action_release("jump")
	Input.action_press("roll")
	await _frames(2)
	Input.action_release("roll")
	await _frames(50)
	_check(boss._aerial_land_left >= 2.0 and boss._state != Boss.State.AERIAL,
		"Trúng 2 nhát nhảy chém: Thiên Khôi rơi xuống đất (land_left=%.2f, state=%d)" % [boss._aerial_land_left, boss._state])

	# 5. Đỡ kiếm (F): 0,2 s đầu parry + riposte, giữ tiếp đỡ thường phía trước lọt 30%, sau lưng lọt 100%.
	lock_on.target = null
	_player.set_lock_target(null)
	_player.global_position = Vector3(0.0, 0.0, 0.0)
	_player.get_node("Body").rotation.y = 0.0
	await _frames(10)
	var mana0 := mana.current
	stam0 = stamina.current
	var hp0 := health.current
	var p_hurt := _player.get_node("Hurtbox") as Hurtbox

	Input.action_press("defense")
	await _frames(2)
	_check(sword_guard.is_guarding(), "Bắt đầu đỡ kiếm thành công")
	_check(is_equal_approx(mana.current, mana0), "Đỡ kiếm không tốn mana")
	_check(not barrier.is_up(), "Đỡ kiếm không dựng kết giới")
	_check(sword_guard.in_parry_window(), "Trong 0,2 s đầu đang ở cửa sổ parry")

	# Parry đòn cận chiến phía trước (0,2 s đầu).
	boss.set_ai_enabled(true)
	boss._think_left = 2.0
	var poise0 := boss._poise
	boss.global_position = Vector3(0.0, 0.0, -3.0)
	boss.hitbox.damage = 40.0
	boss.hitbox.global_position = p_hurt.global_position
	boss.hitbox.activate()
	await _frames(2)
	boss.hitbox.deactivate()
	_check(is_equal_approx(health.current, hp0), "Parry 0,2 s đầu: không mất máu")
	_check(sword_guard.has_riposte_window(), "Parry đúng: mở cửa sổ riposte")
	_check(boss._poise >= poise0 + 50.0 or boss._state == Boss.State.STAGGERED, "Parry cộng Poise lên Boss")

	# Tung riposte bằng chuột trái.
	Input.action_release("defense")
	boss_hp0 = boss.health.current
	boss.global_position = Vector3(0.0, 0.0, -1.6)
	_check(combat.try_riposte(), "Tung Riposte đại kiếm thành công")
	await _frames(4)
	_check(not sword_guard.has_riposte_window(), "Riposte đã tiêu thụ cửa sổ")
	_check(boss.health.current < boss_hp0, "Riposte đại kiếm gây sát thương lên Boss")
	await _frames(35)

	# Giữ tiếp quá 0,2 s -> đỡ thường: chỉ chắn phía trước, lọt 30% sát thương, tốn thể lực.
	Input.action_press("defense")
	await _frames(45)
	_check(sword_guard.is_guarding(), "Giơ kiếm đỡ lại")
	var pb := _tree.get("parameters/States/playback") as AnimationNodeStateMachinePlayback
	_check(_state() == &"HeavyGuard", "Đỡ kiếm: animation chuyển sang HeavyGuard (đang %s, path=%s)" % [_state(), pb.get_travel_path()])
	_check(not sword_guard.in_parry_window(), "Qua 0,2 s hết parry, sang đỡ thường")
	hp0 = health.current
	var stam_before_block := stamina.current
	p_hurt.hit(40.0, Vector3.BACK * 6.0, boss)
	_check(absf((hp0 - health.current) - 40.0 * SwordGuard.BLOCK_DAMAGE_LEAK) < 0.5,
		"Đỡ thường phía trước: lọt 30%% máu (mất %.1f)" % (hp0 - health.current))
	_check(stam_before_block - stamina.current >= SwordGuard.BLOCK_STAMINA_COST - 0.5,
		"Đỡ thường trúng đòn tốn thể lực")

	# Đòn từ sau lưng không được đỡ (lọt 100%).
	var behind := Node3D.new()
	world.add_child(behind)
	behind.global_position = _player.global_position + Vector3(0.0, 0.0, 4.0)
	hp0 = health.current
	p_hurt.hit(20.0, Vector3.ZERO, behind)
	_check(absf((hp0 - health.current) - 20.0) < 0.5, "Đỡ kiếm chỉ chắn phía trước, sau lưng lọt 100%%")
	behind.queue_free()
	Input.action_release("defense")
	await _frames(2)

	# 6. Đổi về gậy: HUD phép hiện lại, F dựng kết giới như cũ.
	_check(inventory.move(&"bag", inventory.bag.find(baton), &"equip", &"hand_right"), "Đổi lại gậy thành công")
	await _frames(10)
	_check(skill_hud.visible and ward_hud.visible, "Đổi về gậy: 5 ô phép và ô F hiện lại")
	_check(ward.try_use(true) and barrier.is_up(), "Đổi về gậy: F dựng lại kết giới cũ")

	world.queue_free()
	await _frames(2)
