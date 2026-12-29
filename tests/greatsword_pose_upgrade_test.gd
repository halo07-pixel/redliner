extends "res://tests/test_base.gd"
## Kiểm chứng nâng cấp dáng & cơ chế Đại kiếm:
## 1) Dáng HeavyIdle vác vai (_hands_gap ~ 0.17, tay phải > 1.1m) + clip JumpSlashShot & DashSlashShot.
## 2) Tụ lực 3 tầng (Lv1/Lv2/Lv3 damage tăng dần, RMB aim tụ lực tức thì, GreatswordHud charge bar hiện/ẩn, Lv3 phóng sóng kiếm trúng mục tiêu xa).
## 3) Jump Slash tầm rộng 14m/9m và bám đuổi mục tiêu đang di chuyển trên không.
## 4) Parry 360° trong 0.20s đầu (đỡ đòn sau lưng) vs giữ đỡ ±70° sau 0.20s (đòn sau lưng lọt 100%).

var _player: CharacterBody3D
var _combat: PlayerCombat
var _tree: AnimationTree
var _skeleton: Skeleton3D


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _bone(n: String) -> Vector3:
	return (_skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone(n))).origin


func _hands_gap() -> float:
	return _bone("Socket_HandRight").distance_to(_bone("Socket_HandLeft"))


func _send_action(action: StringName, pressed: bool) -> void:
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	_combat._unhandled_input(ev)


func _run() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _frames(15)

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	_player = director.player as CharacterBody3D
	_combat = _player.get_node("Combat") as PlayerCombat
	var boss := director.boss as Boss
	var boss_health := boss.get_node("Health") as Health
	var stamina := _player.get_node("Stamina") as Stamina
	var guard := _player.get_node("SwordGuard") as SwordGuard
	var gs_hud := _player.get_node("UI/GreatswordHud") as GreatswordHud
	var inventory := _player.get_node("Inventory") as Inventory
	var sword: ItemData = load("res://data/items/greatsword.tres")

	_tree = _player.get_node("Animator").find_children("*", "AnimationTree", true, false)[0]
	_skeleton = _player.find_children("*", "Skeleton3D", true, false)[0]

	# Đại kiếm đã mặc sẵn từ đầu trận
	_check(_player.get_node("Loadout").main_weapon() == sword, "Mặc sẵn đại kiếm")
	await _frames(30)

	# 1) Dáng HeavyIdle vác vai 1 tay + JumpSlashShot & DashSlashShot clips
	var gap := _hands_gap()
	var rh_y := _bone("Socket_HandRight").y - _player.global_position.y
	_check(gap > 0.45, "HeavyIdle vác vai 1 tay: tay trái thả tự nhiên (gap=%.3f)" % gap)
	_check(rh_y > 1.1, "HeavyIdle vác vai: tay phải cao > 1.1m (đang %.3f)" % rh_y)
	_check(_tree.tree_root.has_node(&"JumpSlashShot"), "AnimationTree có node JumpSlashShot")
	_check(_tree.tree_root.has_node(&"DashSlashShot"), "AnimationTree có node DashSlashShot")
	_check(_tree.has_animation(&"gs/jump_slash"), "AnimationTree có clip gs/jump_slash")
	_check(_tree.has_animation(&"gs/dash_slash"), "AnimationTree có clip gs/dash_slash")

	# 2) Tụ lực 3 tầng + RMB aim + HUD charge bar + Lv3 wave
	var charge_bar := gs_hud.get("_charge_bar") as ProgressBar
	_check(charge_bar != null, "GreatswordHud có _charge_bar")
	if charge_bar:
		_check(not charge_bar.visible, "Charge bar ẩn khi chưa tụ lực")

	# Đặt boss ở cự ly chém gần để đo sát thương Lv1, Lv2, Lv3 bằng RMB (aim)
	_player.global_position = Vector3.ZERO
	_player.get_node("Body").rotation.y = 0.0
	boss.global_position = Vector3(0.0, 0.0, -2.0)

	# Lv1 qua RMB (nhấn & thả sớm ~ 0.1s)
	stamina.current = stamina.max_stamina
	var hp_before := boss_health.current
	_send_action(&"aim", true)
	await _frames(6)
	_check(bool(_combat.get(&"_gs_charging")), "RMB aim bắt đầu tụ lực tức thì")
	if charge_bar:
		_check(charge_bar.visible, "Charge bar hiện khi đang tụ lực")
	_send_action(&"aim", false)
	await _frames(28)
	var dmg_lv1 := hp_before - boss_health.current
	_check(dmg_lv1 > 0.0, "Tụ lực Lv1 qua RMB gây sát thương (%.1f)" % dmg_lv1)
	if charge_bar:
		_check(not charge_bar.visible, "Charge bar ẩn lại sau khi thả tụ lực")
	await _frames(45)

	# Lv2 qua RMB (giữ ~ 0.55s = 33 frames)
	stamina.current = stamina.max_stamina
	boss_health.current = boss_health.max_health
	hp_before = boss_health.current
	_send_action(&"aim", true)
	await _frames(33)
	_send_action(&"aim", false)
	await _frames(28)
	var dmg_lv2 := hp_before - boss_health.current
	_check(dmg_lv2 > dmg_lv1, "Tụ lực Lv2 (%.1f) > Lv1 (%.1f)" % [dmg_lv2, dmg_lv1])
	await _frames(45)

	# Lv3 qua RMB (giữ ~ 0.95s = 57 frames) + kiểm tra sóng kiếm xa 10m
	stamina.current = stamina.max_stamina
	boss_health.current = boss_health.max_health
	hp_before = boss_health.current
	_send_action(&"aim", true)
	await _frames(57)
	_send_action(&"aim", false)
	await _frames(28)
	var dmg_lv3 := hp_before - boss_health.current
	_check(dmg_lv3 > dmg_lv2, "Tụ lực Lv3 (%.1f) > Lv2 (%.1f)" % [dmg_lv3, dmg_lv2])
	await _frames(45)

	# Kiểm tra sóng kiếm Lv3 đánh trúng boss ở xa 10m (ngoài tầm chém cận chiến)
	var wave_hits: Array = []
	_combat.greatsword_wave_launched.connect(func(_o: Vector3, _d: Vector3) -> void: wave_hits.append(1))
	stamina.current = stamina.max_stamina
	boss_health.current = boss_health.max_health
	boss.global_position = Vector3(0.0, 0.0, -10.0)
	hp_before = boss_health.current
	_send_action(&"aim", true)
	await _frames(57)
	_send_action(&"aim", false)
	await _frames(28)
	var wave_dmg := hp_before - boss_health.current
	_check(wave_hits.size() == 1, "Lv3 phát tín hiệu greatsword_wave_launched (count=%d)" % wave_hits.size())
	_check(wave_dmg > 0.0, "Sóng kiếm Lv3 trúng mục tiêu xa 10m (dmg=%.1f)" % wave_dmg)
	await _frames(45)

	# 3) Jump Slash tầm rộng 14m / 9m + bám đuổi Sky Sovereign đang bay ngang
	stamina.current = stamina.max_stamina
	_player.global_position = Vector3(0.0, 0.0, 0.0)
	_player.velocity = Vector3.ZERO
	boss.global_position = Vector3(0.0, 6.0, -12.0)  # cách 12m ngang, cao 6m (lock point ~8m, trong tầm mới 14m/9m)
	var lock_on := _player.get_node("LockOn") as LockOn
	lock_on.target = boss
	_player.set_lock_target(boss)
	await _frames(4)
	Input.action_press("jump")
	await _frames(4)
	Input.action_release("jump")
	await _frames(6)
	Input.action_press("roll")
	await _frames(2)
	Input.action_release("roll")
	_check(bool(_player.call(&"is_jump_slashing")), "Jump Slash kích hoạt ở tầm 12m ngang / 6m cao")
	var v_initial := Vector3(_player.velocity.x, 0.0, _player.velocity.z)
	# Di chuyển Boss sang phải để kiểm tra bám đuổi
	boss.global_position = Vector3(6.0, 6.0, -12.0)
	await _frames(8)
	var v_tracked := Vector3(_player.velocity.x, 0.0, _player.velocity.z)
	_check(v_tracked.x > v_initial.x + 1.0, "Jump Slash đổi hướng bám theo Boss đang bay ngang (vx %.2f -> %.2f)" % [v_initial.x, v_tracked.x])
	await _frames(14)  # chờ đến JUMP_SLASH_STRIKE_AT (0.32s) để JumpSlashShot kích hoạt
	_check(bool(_tree.get("parameters/JumpSlashShot/active")), "JumpSlashShot phát khi Jump Slash")
	lock_on.target = null
	_player.set_lock_target(null)
	await _frames(35)

	# 4) Parry 360° trong 0.20s đầu vs Giữ đỡ ±70° sau 0.20s
	stamina.current = stamina.max_stamina
	_player.global_position = Vector3.ZERO
	_player.velocity = Vector3.ZERO
	await _frames(10)
	Input.action_press(&"defense")
	await _frames(3)  # ~0.05s < 0.20s
	_check(guard.in_parry_window(), "Đang trong cửa sổ Parry 0.20s")
	var rear_pos := _player.global_position + Vector3(0.0, 1.0, 3.0)  # phía sau lưng (+Z khi mặt hướng -Z)
	var parry_leaked := guard.intercept(50.0, rear_pos, Vector3.FORWARD)
	_check(is_zero_approx(parry_leaked) and guard.was_parried(), "Parry 360° đỡ được đòn từ sau lưng (leaked=%.1f)" % parry_leaked)

	# Chờ quá 0.20s -> vào trạng thái giữ đỡ thường (±70°)
	await _frames(14)  # thêm ~0.23s -> tổng ~0.28s > 0.20s
	_check(not guard.in_parry_window(), "Sau 0.20s hết cửa sổ Parry")
	var rear_leaked := guard.intercept(50.0, rear_pos, Vector3.FORWARD)
	_check(is_equal_approx(rear_leaked, 50.0), "Giữ đỡ ±70°: đòn sau lưng lọt 100%% (leaked=%.1f)" % rear_leaked)
	var front_pos := _player.global_position + Vector3(0.0, 1.0, -3.0)
	var front_leaked := guard.intercept(50.0, front_pos, Vector3.FORWARD)
	_check(front_leaked < 50.0 and guard.knockback_blocked(), "Giữ đỡ ±70°: đòn phía trước vẫn được đỡ (leaked=%.1f)" % front_leaked)
	Input.action_release(&"defense")
	guard.stop_guard()

	world.queue_free()
	await _frames(2)
	print("greatsword_pose_upgrade_test: %s (%d loi)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)
